import Foundation

struct SongInfo: Equatable {
    let bpm: Double?
    /// 0 = Do, 1 = Do♯ … 11 = Si.
    let pitch: Int?
    /// 1 maggiore, 0 minore.
    let mode: Int?

    private static let majorNames = ["Do", "Re♭", "Re", "Mi♭", "Mi", "Fa", "Fa♯", "Sol", "La♭", "La", "Si♭", "Si"]
    private static let minorNames = ["Do", "Do♯", "Re", "Mi♭", "Mi", "Fa", "Fa♯", "Sol", "Sol♯", "La", "Si♭", "Si"]

    var keyName: String? { name(major: " maggiore", minor: " minore") }
    var shortKeyName: String? { name(major: " magg", minor: " min") }

    /// Codice Camelot, quello usato dai DJ (La minore = 8A).
    var camelot: String? {
        guard let pitch, (0..<12).contains(pitch), let mode, mode == 0 || mode == 1 else { return nil }
        let relativeMajor = mode == 1 ? pitch : (pitch + 3) % 12
        return "\((relativeMajor * 7 + 7) % 12 + 1)\(mode == 1 ? "B" : "A")"
    }

    private func name(major: String, minor: String) -> String? {
        guard let pitch, (0..<12).contains(pitch) else { return nil }
        switch mode {
        case 1: return SongInfo.majorNames[pitch] + major
        case 0: return SongInfo.minorNames[pitch] + minor
        default: return SongInfo.majorNames[pitch]
        }
    }
}

/// BPM e tonalità da ReccoBeats (reccobeats.com), senza chiave.
enum ReccoBeats {
    private static let base = "https://api.reccobeats.com/v1"

    private struct Features: Decodable {
        let tempo: Double?
        let key: Int?
        let mode: Int?
    }
    private struct FeatureList: Decodable {
        let content: [Features]
    }
    private struct Artist: Decodable {
        let name: String
    }
    private struct Item: Decodable {
        let id: String
        let trackTitle: String
        let durationMs: Double?
        let artists: [Artist]
    }
    private struct ItemList: Decodable {
        let content: [Item]
    }
    private struct Album: Decodable {
        let id: String
        let name: String
        let artists: [Artist]
    }
    private struct AlbumList: Decodable {
        let content: [Album]
    }

    static func info(for track: Track) async throws -> SongInfo? {
        if let id = track.spotifyID, let info = try await features(id) { return info }

        // Questa edizione manca (o il brano viene da Musica): cerco la stessa canzone
        // dentro l'album, che è la strada più rapida, poi per titolo.
        if let info = try await searchAlbum(track) { return info }
        return try await searchTitle(track)
    }

    private static func searchAlbum(_ track: Track) async throws -> SongInfo? {
        let query = [("searchText", track.album), ("size", "25")]
        guard !track.album.isEmpty,
              let url = Web.url("\(base)/album/search", query),
              let data = try await Web.get(url) else { return nil }
        let albums = try JSONDecoder().decode(AlbumList.self, from: data).content
            .filter { album in
                Matching.sameTitle(album.name, track.album)
                    && album.artists.contains { Matching.sameArtist($0.name, track.artist) }
            }
        for album in albums.prefix(2) {
            guard let url = Web.url("\(base)/album/\(album.id)/track", [("size", "50")]),
                  let data = try await Web.get(url) else { continue }
            let items = try JSONDecoder().decode(ItemList.self, from: data).content
            if let info = try await features(amongst: matches(items, track)) { return info }
        }
        return nil
    }

    private static func searchTitle(_ track: Track) async throws -> SongInfo? {
        let title = Matching.cleanTitle(track.title)
        for page in 0..<2 {
            let query = [("searchText", title), ("page", String(page)), ("size", "50")]
            guard let url = Web.url("\(base)/track/search", query),
                  let data = try await Web.get(url) else { break }
            let items = try JSONDecoder().decode(ItemList.self, from: data).content
            if items.isEmpty { break }
            let found = matches(items, track)
            if let info = try await features(amongst: found) { return info }
            if !found.isEmpty { break }
        }
        return nil
    }

    /// Stesso titolo, stesso artista e durata quasi identica, dal più vicino.
    private static func matches(_ items: [Item], _ track: Track) -> [Item] {
        func distance(_ item: Item) -> Double {
            guard let milliseconds = item.durationMs, track.duration > 0 else { return 0 }
            return abs(milliseconds / 1000 - track.duration)
        }
        return items
            .filter { item in
                Matching.sameTitle(item.trackTitle, track.title)
                    && item.artists.contains { Matching.sameArtist($0.name, track.artist) }
                    && distance(item) <= 5
            }
            .sorted { distance($0) < distance($1) }
    }

    private static func features(amongst items: [Item]) async throws -> SongInfo? {
        for item in items.prefix(3) {
            if let info = try await features(item.id) { return info }
        }
        return nil
    }

    private static func features(_ id: String) async throws -> SongInfo? {
        guard let url = Web.url("\(base)/audio-features", [("ids", id)]),
              let data = try await Web.get(url),
              let found = try JSONDecoder().decode(FeatureList.self, from: data).content.first
        else { return nil }
        let info = SongInfo(
            bpm: found.tempo.flatMap { $0 > 20 ? $0 : nil },
            pitch: found.key.flatMap { (0..<12).contains($0) ? $0 : nil },
            mode: found.mode)
        return info.bpm == nil && info.pitch == nil ? nil : info
    }
}
