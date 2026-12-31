import AppKit
import SwiftUI

struct ExpandedView: View {
    @ObservedObject var model: IslandModel
    @ObservedObject var widgets: Widgets

    var body: some View {
        VStack(spacing: 0) {
            TopBar(model: model).frame(height: model.notch.height)
            if let track = model.track {
                HStack(alignment: .top, spacing: 22) {
                    PlayerColumn(model: model, track: track).frame(width: 264)
                    Group {
                        if widgets.clipsOpen {
                            ClipsView(widgets: widgets, accent: model.accent).transition(.islandContent)
                        } else {
                            LyricsColumn(model: model, track: track).transition(.islandContent)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .padding(.horizontal, Layout.inset)
                .padding(.top, 10)
                .padding(.bottom, 14)
                .frame(height: Layout.openBody)
            } else if widgets.clipsOpen {
                ClipsView(widgets: widgets, accent: model.accent)
                    .padding(.horizontal, Layout.inset)
                    .padding(.top, 10)
                    .frame(height: Layout.openBody)
                    .transition(.islandContent)
            } else {
                EmptyStateView(model: model)
                    .frame(maxWidth: .infinity)
                    .frame(height: Layout.openBody)
            }
        }
        .frame(width: Layout.openWidth)
    }
}

struct TopBar: View {
    @ObservedObject var model: IslandModel

    var body: some View {
        HStack(spacing: 6) {
            if let track = model.track {
                Waveform(color: model.accent, playing: track.isPlaying, bpm: model.bpm)
                Text(track.player.name)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            WidgetButtons(widgets: model.widgets, accent: model.accent)
            HoverButton(
                symbol: model.pinned ? "pin.fill" : "pin", size: 11,
                label: model.pinned ? "Lascia chiudere" : "Tieni aperta"
            ) {
                model.pinned.toggle()
            }
        }
        .padding(.horizontal, Layout.inset)
    }
}

struct PlayerColumn: View {
    @ObservedObject var model: IslandModel
    let track: Track

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 12) {
                Color.clear.frame(width: Layout.coverSide, height: Layout.coverSide)
                VStack(alignment: .leading, spacing: 3) {
                    Marquee(text: track.title, width: Layout.titleWidth)
                    Text(track.artist)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(width: Layout.titleWidth, alignment: .leading)
                .help("\(track.title) · \(track.artist)")
                .id(track.id)
                .transition(.islandContent)
            }
            SongInfoRow(model: model)
            ProgressBar(model: model, track: track)
            Transport(model: model, track: track)
        }
        .animation(Motion.content, value: track.id)
    }
}

/// Il titolo su una riga; se non ci sta, scorre come in Musica di Apple.
struct Marquee: View {
    let text: String
    let width: CGFloat
    @State private var start = Date()

    private let gap: CGFloat = 36
    private let speed = 28.0
    private let pause = 2.2

    private var textWidth: CGFloat {
        let font = NSFont.systemFont(ofSize: 15, weight: .semibold)
        return ceil((text as NSString).size(withAttributes: [.font: font]).width)
    }

    var body: some View {
        let length = textWidth
        if length <= width || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            label.lineLimit(1).frame(width: width, alignment: .leading)
        } else {
            let distance = Double(length + gap)
            TimelineView(.animation) { context in
                let cycle = pause + distance / speed
                let time = context.date.timeIntervalSince(start).truncatingRemainder(dividingBy: cycle)
                let offset = CGFloat(max(0, time - pause) * speed)
                HStack(spacing: gap) {
                    label.fixedSize()
                    label.fixedSize()
                }
                .offset(x: -offset)
                .frame(width: width, alignment: .leading)
                .mask(fade(leading: offset > 1))
            }
        }
    }

    private var label: some View {
        Text(text).font(.system(size: 15, weight: .semibold))
    }

    /// Sfuma i bordi; a sinistra solo mentre il testo si muove.
    private func fade(leading: Bool) -> some View {
        LinearGradient(
            stops: [
                .init(color: leading ? .clear : .black, location: 0),
                .init(color: .black, location: 0.08),
                .init(color: .black, location: 0.9),
                .init(color: .clear, location: 1),
            ],
            startPoint: .leading, endPoint: .trailing)
    }
}

struct SongInfoRow: View {
    @ObservedObject var model: IslandModel

    var body: some View {
        HStack(spacing: 8) {
            switch model.info {
            case .loading:
                InfoChip(value: "···", label: "BPM")
                InfoChip(value: "···", label: "Tonalità")
            case .ready(let song):
                Button {
                    model.cycleTempo()
                } label: {
                    InfoChip(
                        value: model.bpm.map { "\(Int($0.rounded()))" } ?? "—",
                        label: model.tempoFactor == 1 ? "BPM" : (model.tempoFactor < 1 ? "BPM ÷2" : "BPM ×2"),
                        tint: model.accent)
                }
                .buttonStyle(PressStyle())
                .help("Clic per dimezzare o raddoppiare il tempo")
                InfoChip(
                    value: song.keyName ?? "—",
                    label: song.camelot.map { "Tonalità · \($0)" } ?? "Tonalità",
                    tint: model.accent)
            case .missing:
                InfoChip(value: "—", label: "BPM non trovati")
                InfoChip(value: "—", label: "Tonalità non trovata")
            case .failed:
                Button {
                    model.retryDetails()
                } label: {
                    InfoChip(value: "Riprova", label: "BPM e tonalità non caricati")
                }
                .buttonStyle(PressStyle())
            }
        }
        .animation(Motion.content, value: model.info)
        .animation(Motion.content, value: model.tempoFactor)
    }
}

struct InfoChip: View {
    let value: String
    let label: String
    var tint = Color.white

    var body: some View {
        VStack(spacing: 0) {
            Text(value)
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(tint)
                .contentTransition(.numericText())
            Text(label)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .frame(maxWidth: .infinity)
        .frame(height: 38)
        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.white.opacity(0.08)))
    }
}

/// Barra che scorre in continuo; si ingrossa al passaggio del mouse e si trascina.
struct ProgressBar: View {
    @ObservedObject var model: IslandModel
    let track: Track
    @State private var hovering = false

    var body: some View {
        let active = hovering || model.scrubPosition != nil
        return TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !track.isPlaying)) { _ in
            let position = model.scrubPosition ?? track.position(at: Date())
            VStack(spacing: 1) {
                GeometryReader { geometry in
                    let width = geometry.size.width
                    let fraction = track.duration > 0 ? CGFloat(position / track.duration) : 0
                    ZStack(alignment: .leading) {
                        Rectangle().fill(Color.white.opacity(0.18))
                        Rectangle()
                            .fill(Color.white.opacity(active ? 1 : 0.75))
                            .frame(width: width * min(1, max(0, fraction)))
                    }
                    .frame(height: active ? 8 : 4)
                    .clipShape(Capsule())
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { model.scrubPosition = time(at: $0.location.x, width: width) }
                            .onEnded { model.endScrub(at: time(at: $0.location.x, width: width)) })
                }
                .frame(height: 12)
                HStack {
                    Text(clock(position))
                    Spacer()
                    Text("-" + clock(track.duration - position))
                }
                .font(.system(size: 9.5, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(.secondary)
            }
        }
        .frame(height: 25)
        .onHover { hovering = $0 }
        .animation(Motion.press, value: active)
    }

    private func time(at x: CGFloat, width: CGFloat) -> Double {
        guard width > 0 else { return 0 }
        return Double(min(1, max(0, x / width))) * track.duration
    }

    private func clock(_ seconds: Double) -> String {
        let total = max(0, Int(seconds))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

struct Transport: View {
    @ObservedObject var model: IslandModel
    let track: Track

    var body: some View {
        HStack(spacing: 28) {
            HoverButton(symbol: "backward.fill", size: 14, label: "Brano precedente") { model.previous() }
            HoverButton(
                symbol: track.isPlaying ? "pause.fill" : "play.fill", size: 19,
                label: track.isPlaying ? "Pausa" : "Riproduci"
            ) {
                model.playPause()
            }
            HoverButton(symbol: "forward.fill", size: 14, label: "Brano successivo") { model.next() }
        }
        .frame(height: 30)
    }
}

struct PillButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(Capsule().fill(Color.white.opacity(0.13)))
        }
        .buttonStyle(PressStyle())
    }
}

struct EmptyStateView: View {
    @ObservedObject var model: IslandModel

    var body: some View {
        VStack(spacing: 14) {
            if let player = model.denied.first {
                Text("Isola non ha il permesso di leggere \(player.name)")
                    .font(.system(size: 13, weight: .semibold))
                PillButton(title: "Apri Impostazioni") { model.openPermissions() }
            } else {
                Image(systemName: "music.note")
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(.secondary)
                Text("Niente in riproduzione").font(.system(size: 13, weight: .semibold))
                HStack(spacing: 10) {
                    PillButton(title: "Apri Spotify") { model.open(.spotify) }
                    PillButton(title: "Apri Musica") { model.open(.music) }
                }
            }
        }
    }
}
