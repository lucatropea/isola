import SwiftUI

struct LyricsColumn: View {
    @ObservedObject var model: IslandModel
    let track: Track

    var body: some View {
        ZStack {
            switch model.lyrics {
            case .loading:
                LyricsPlaceholder().transition(.islandContent)
            case .ready(.synced(let lines)):
                SyncedLyrics(model: model, track: track, lines: lines)
                    .id(track.id)
                    .transition(.islandContent)
            case .ready(.plain(let lines)):
                PlainLyrics(lines: lines)
                    .id(track.id)
                    .transition(.islandContent)
            case .ready(.instrumental):
                LyricsMessage(symbol: "pianokeys", text: "Brano strumentale").transition(.islandContent)
            case .missing:
                LyricsMessage(symbol: "quote.bubble", text: "Testo non disponibile").transition(.islandContent)
            case .failed:
                LyricsMessage(symbol: "wifi.exclamationmark", text: "Testo non caricato") {
                    model.retryDetails()
                }
                .transition(.islandContent)
            }
        }
        .animation(Motion.content, value: model.lyrics)
    }
}

struct SyncedLyrics: View {
    @ObservedObject var model: IslandModel
    let track: Track
    let lines: [LyricLine]
    /// La riga si accende un attimo prima di essere cantata.
    private let lead = 0.25

    var body: some View {
        TimelineView(.explicit(schedule)) { _ in
            let position = model.scrubPosition ?? track.position(at: Date())
            LyricsScroller(
                lines: lines,
                active: LRC.activeIndex(lines, at: position + lead),
                accent: model.accent,
                seek: { model.seek(to: $0) })
        }
    }

    /// Un aggiornamento proprio all'inizio di ogni riga, senza controllare di continuo.
    private var schedule: [Date] {
        let now = Date()
        guard track.isPlaying else { return [now] }
        let position = track.position(at: now)
        let waits = lines.map { $0.time - lead - position }.filter { $0 > 0 }
        return [now] + waits.map { now.addingTimeInterval($0 + 0.01) }
    }
}

private let lyricsFade = LinearGradient(
    stops: [
        .init(color: .clear, location: 0),
        .init(color: .black, location: 0.16),
        .init(color: .black, location: 0.8),
        .init(color: .clear, location: 1),
    ],
    startPoint: .top, endPoint: .bottom)

/// La riga attuale resta ferma a metà; le altre scorrono a cascata, sfocate.
struct LyricsScroller: View {
    let lines: [LyricLine]
    let active: Int
    let accent: Color
    let seek: (Double) -> Void
    @State private var heights: [Int: CGFloat] = [:]
    @State private var hovering = false
    private let spacing: CGFloat = 12

    var body: some View {
        GeometryReader { geometry in
            let shift = geometry.size.height * 0.4 - center(of: max(active, 0))
            VStack(alignment: .leading, spacing: spacing) {
                ForEach(lines) { line in
                    row(line)
                        .onGeometryChange(for: CGFloat.self) { proxy in
                            proxy.size.height
                        } action: { height in
                            heights[line.id] = height
                        }
                        .offset(y: shift)
                        .animation(Motion.lyrics.delay(delay(line.id)), value: active)
                }
            }
            .frame(width: geometry.size.width, alignment: .leading)
            .opacity(heights.isEmpty ? 0 : 1)
        }
        .clipped()
        .mask(lyricsFade)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.2), value: hovering)
    }

    private func row(_ line: LyricLine) -> some View {
        let isActive = line.id == active
        let distance = abs(line.id - active)
        let visible = distance <= 9 || hovering
        let resting = line.id < active ? 0.22 : 0.38
        return Group {
            if line.text.isEmpty {
                PauseDots(active: isActive, color: accent)
            } else {
                Text(line.text)
                    .font(.system(size: 18, weight: .bold))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .opacity(isActive ? 1 : (visible ? (hovering ? 0.6 : resting) : 0))
        .blur(radius: isActive || hovering || !visible ? 0 : min(CGFloat(distance) * 0.6, 2.4))
        .scaleEffect(isActive ? 1 : 0.94, anchor: .leading)
        .contentShape(Rectangle())
        .onTapGesture { seek(line.time) }
    }

    private func center(of index: Int) -> CGFloat {
        var y: CGFloat = 0
        for line in lines where line.id < index {
            y += (heights[line.id] ?? 22) + spacing
        }
        return y + (heights[index] ?? 22) / 2
    }

    private func delay(_ id: Int) -> Double {
        Double(min(max(id - active, 0), 5)) * 0.03
    }
}

/// Tre puntini che respirano durante le parti senza voce.
struct PauseDots: View {
    let active: Bool
    let color: Color

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !active)) { context in
            HStack(spacing: 6) {
                ForEach(0..<3, id: \.self) { index in
                    Circle()
                        .fill(active ? color : Color.white)
                        .frame(width: 8, height: 8)
                        .opacity(active ? glow(context.date, index) : 1)
                }
            }
            .frame(height: 22)
        }
    }

    private func glow(_ date: Date, _ index: Int) -> Double {
        0.65 + 0.35 * sin(date.timeIntervalSinceReferenceDate * 3.2 - Double(index) * 0.9)
    }
}

struct PlainLyrics: View {
    let lines: [String]

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 5) {
                Text("TESTO NON SINCRONIZZATO")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.secondary)
                ForEach(Array(lines.enumerated()), id: \.offset) { item in
                    Text(item.element.isEmpty ? " " : item.element)
                        .font(.system(size: 14, weight: .semibold))
                        .opacity(0.8)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 22)
        }
        .mask(lyricsFade)
    }
}

struct LyricsPlaceholder: View {
    private let widths: [CGFloat] = [250, 190, 270, 150]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20.0)) { context in
            VStack(alignment: .leading, spacing: 18) {
                ForEach(0..<widths.count, id: \.self) { index in
                    Capsule()
                        .fill(Color.white.opacity(shade(context.date, index)))
                        .frame(width: widths[index], height: 12)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }

    private func shade(_ date: Date, _ index: Int) -> Double {
        0.11 + 0.06 * sin(date.timeIntervalSinceReferenceDate * 3.5 - Double(index) * 0.7)
    }
}

struct LyricsMessage: View {
    let symbol: String
    let text: String
    var retry: (() -> Void)?

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 24, weight: .semibold))
            Text(text).font(.system(size: 13, weight: .semibold))
            if let retry {
                PillButton(title: "Riprova", action: retry)
            }
        }
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
