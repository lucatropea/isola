import Foundation

struct LyricLine: Equatable, Identifiable {
    let id: Int
    let time: Double
    /// Vuoto = pausa strumentale.
    let text: String
}

enum Lyrics: Equatable {
    case synced([LyricLine])
    case plain([String])
    case instrumental
}

/// Formato LRC: "[01:02.50] riga di testo".
enum LRC {
    static func parse(_ source: String) -> [LyricLine] {
        var offset = 0.0
        var entries: [(time: Double, text: String)] = []

        for line in source.split(whereSeparator: { $0.isNewline }) {
            var rest = line
            var times: [Double] = []
            while rest.first == "[", let end = rest.firstIndex(of: "]") {
                let tag = rest[rest.index(after: rest.startIndex)..<end]
                if let time = seconds(tag) {
                    times.append(time)
                } else if times.isEmpty, tag.lowercased().hasPrefix("offset:") {
                    offset = (Double(tag.dropFirst(7).trimmingCharacters(in: .whitespaces)) ?? 0) / 1000
                } else {
                    break
                }
                rest = rest[rest.index(after: end)...]
            }
            guard !times.isEmpty else { continue }
            var text = String(rest)
                .replacingOccurrences(of: "<\\d+:\\d+(\\.\\d+)?>", with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespaces)
            if text == "♪" || text == "♫" { text = "" }
            for time in times { entries.append((time, text)) }
        }
        entries.sort { $0.time < $1.time }

        var result: [(time: Double, text: String)] = []
        if let first = entries.first, !first.text.isEmpty, first.time - offset > 4 {
            result.append((0, ""))
        }
        for entry in entries {
            if entry.text.isEmpty, let last = result.last, last.text.isEmpty { continue }
            result.append((max(0, entry.time - offset), entry.text))
        }
        return result.enumerated().map {
            LyricLine(id: $0.offset, time: $0.element.time, text: $0.element.text)
        }
    }

    /// Ultima riga già iniziata, oppure -1.
    static func activeIndex(_ lines: [LyricLine], at time: Double) -> Int {
        var low = 0
        var high = lines.count
        while low < high {
            let middle = (low + high) / 2
            if lines[middle].time <= time {
                low = middle + 1
            } else {
                high = middle
            }
        }
        return low - 1
    }

    private static func seconds(_ tag: Substring) -> Double? {
        let parts = tag.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2 || parts.count == 3,
              let minutes = Int(parts[0]),
              let seconds = Double(parts[1].replacingOccurrences(of: ",", with: "."))
        else { return nil }
        let hundredths = parts.count == 3 ? (Double(parts[2]) ?? 0) / 100 : 0
        return Double(minutes) * 60 + seconds + hundredths
    }
}

/// Testi dall'archivio pubblico LRCLIB (lrclib.net).
enum LRCLib {
    private struct Record: Decodable {
        let trackName: String?
        let artistName: String?
        let duration: Double?
        let instrumental: Bool?
        let plainLyrics: String?
        let syncedLyrics: String?
    }

    /// nil = il brano non è nell'archivio.
    static func lyrics(for track: Track) async throws -> Lyrics? {
        var query = [("track_name", track.title), ("artist_name", track.artist), ("album_name", track.album)]
        let length = Int(track.duration.rounded())
        if length > 0 { query.append(("duration", String(length))) }

        var exact: Record?
        if let url = Web.url("https://lrclib.net/api/get", query), let data = try await Web.get(url) {
            exact = try? JSONDecoder().decode(Record.self, from: data)
        }
        if let exact {
            if let lines = synced(exact) { return .synced(lines) }
            if exact.instrumental == true { return .instrumental }
        }

        // La corrispondenza esatta non ha i tempi: cerco tra le altre versioni.
        var found: [Record] = []
        do {
            let search = [("track_name", Matching.cleanTitle(track.title)), ("artist_name", track.artist)]
            if let url = Web.url("https://lrclib.net/api/search", search), let data = try await Web.get(url) {
                found = (try? JSONDecoder().decode([Record].self, from: data)) ?? []
            }
        } catch {
            if let text = exact?.plainLyrics, !text.isEmpty { return .plain(split(text)) }
            throw error
        }

        func distance(_ record: Record) -> Double {
            abs((record.duration ?? 0) - track.duration)
        }
        let matches = found
            .filter {
                Matching.sameArtist($0.artistName ?? "", track.artist)
                    && Matching.sameTitle($0.trackName ?? "", track.title)
            }
            .sorted { distance($0) < distance($1) }

        // I tempi valgono solo se la durata coincide quasi al secondo.
        for record in matches where distance(record) <= 3 {
            if let lines = synced(record) { return .synced(lines) }
        }
        if let text = exact?.plainLyrics, !text.isEmpty { return .plain(split(text)) }
        for record in matches where distance(record) <= 12 {
            if let text = record.plainLyrics, !text.isEmpty { return .plain(split(text)) }
        }
        if matches.contains(where: { $0.instrumental == true && distance($0) <= 3 }) {
            return .instrumental
        }
        return nil
    }

    private static func synced(_ record: Record) -> [LyricLine]? {
        let lines = LRC.parse(record.syncedLyrics ?? "")
        return lines.contains { !$0.text.isEmpty } ? lines : nil
    }

    private static func split(_ text: String) -> [String] {
        text.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
    }
}
