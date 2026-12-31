import AppKit
import SwiftUI

/// La forma del notch: angoli alti concavi, angoli bassi arrotondati.
struct NotchShape: Shape {
    var topRadius: CGFloat
    var bottomRadius: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(topRadius, bottomRadius) }
        set {
            topRadius = newValue.first
            bottomRadius = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let left = rect.minX + topRadius
        let right = rect.maxX - topRadius
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: left, y: rect.minY + topRadius), control: CGPoint(x: left, y: rect.minY))
        path.addLine(to: CGPoint(x: left, y: rect.maxY - bottomRadius))
        path.addQuadCurve(to: CGPoint(x: left + bottomRadius, y: rect.maxY), control: CGPoint(x: left, y: rect.maxY))
        path.addLine(to: CGPoint(x: right - bottomRadius, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: right, y: rect.maxY - bottomRadius), control: CGPoint(x: right, y: rect.maxY))
        path.addLine(to: CGPoint(x: right, y: rect.minY + topRadius))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY), control: CGPoint(x: right, y: rect.minY))
        path.closeSubpath()
        return path
    }
}

enum IslandMode: Equatable {
    case idle, compact, peek, expanded, prompter
}

enum Layout {
    static let openWidth: CGFloat = 680
    static let openBody: CGFloat = 216
    static let inset: CGFloat = 28
    static let coverSide: CGFloat = 72
    /// Larghezza di titolo e artista accanto alla copertina.
    static let titleWidth: CGFloat = 180
    static let prompterWidth: CGFloat = 540
    static let prompterText: CGFloat = 132

    /// Larghezza di ciascuna "ala" ai lati del notch.
    static func wing(_ notch: CGSize) -> CGFloat { notch.height + 14 }

    static func size(_ mode: IslandMode, notch: CGSize) -> CGSize {
        switch mode {
        case .idle: return CGSize(width: notch.width + 12, height: notch.height)
        case .compact: return CGSize(width: notch.width + 12 + 2 * wing(notch), height: notch.height)
        case .peek: return CGSize(width: max(notch.width + 200, 400), height: notch.height + 58)
        case .expanded: return CGSize(width: openWidth, height: notch.height + openBody)
        case .prompter: return CGSize(width: prompterWidth, height: notch.height + prompterText + 42)
        }
    }
}

struct IslandView: View {
    @ObservedObject var model: IslandModel
    @ObservedObject var prompter: PrompterModel

    private var mode: IslandMode {
        if model.prompting { return .prompter }
        if model.expanded { return .expanded }
        guard let track = model.track else { return .idle }
        if model.peeking { return .peek }
        return track.isPlaying || model.lingering ? .compact : .idle
    }

    var body: some View {
        VStack(spacing: 0) {
            island
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var island: some View {
        let mode = self.mode
        let size = Layout.size(mode, notch: model.notch)
        let big = mode == .expanded || mode == .prompter
        let large = big || mode == .peek
        let shape = NotchShape(
            topRadius: big ? 14 : 6,
            bottomRadius: big ? 30 : (mode == .peek ? 22 : 12))

        return ZStack(alignment: .top) {
            content(mode)
            CoverView(model: model, mode: mode)
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .background {
            ZStack {
                Color.black
                // Un alone del colore della copertina, solo da aperta.
                RadialGradient(
                    colors: [model.accent.opacity(0.2), .clear],
                    center: .bottomLeading, startRadius: 0, endRadius: 380)
                    .opacity(mode == .expanded && model.track != nil ? 1 : 0)
                    .animation(.easeInOut(duration: 0.6), value: model.accent)
            }
        }
        .clipShape(shape)
        .contentShape(shape)
        .shadow(color: .black.opacity(large ? 0.4 : 0), radius: 14, y: 7)
        .onHover { inside in model.hover(inside) }
        .animation(large ? Motion.open : Motion.close, value: mode)
    }

    @ViewBuilder
    private func content(_ mode: IslandMode) -> some View {
        switch mode {
        case .idle:
            if !model.hasNotch {
                ClockView().frame(height: model.notch.height).transition(.islandContent)
            }
        case .compact:
            CompactView(model: model).transition(.islandContent)
        case .peek:
            PeekView(model: model).transition(.islandContent)
        case .expanded:
            ExpandedView(model: model, widgets: model.widgets).transition(.islandContent)
        case .prompter:
            PrompterView(model: model, prompter: prompter).transition(.islandContent)
        }
    }
}

/// Un'unica copertina che vola tra le tre posizioni.
struct CoverView: View {
    @ObservedObject var model: IslandModel
    let mode: IslandMode

    private var side: CGFloat {
        switch mode {
        case .idle, .prompter: return 8
        case .compact: return model.notch.height - 10
        case .peek: return 40
        case .expanded: return Layout.coverSide
        }
    }

    private var center: CGPoint {
        let size = Layout.size(mode, notch: model.notch)
        let left = -size.width / 2
        switch mode {
        case .idle, .prompter: return CGPoint(x: 0, y: model.notch.height / 2)
        case .compact: return CGPoint(x: left + 6 + Layout.wing(model.notch) / 2, y: model.notch.height / 2)
        case .peek: return CGPoint(x: left + 20 + side / 2, y: model.notch.height + 6 + side / 2)
        case .expanded: return CGPoint(x: left + Layout.inset + side / 2, y: model.notch.height + 10 + side / 2)
        }
    }

    var body: some View {
        let paused = model.track?.isPlaying == false
        return ZStack {
            if let image = model.artwork {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
                    .id(ObjectIdentifier(image))
                    .transition(.opacity)
            } else {
                Color.white.opacity(0.12)
                Image(systemName: "music.note").font(.system(size: side * 0.42, weight: .semibold))
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: side * 0.2, style: .continuous))
        .shadow(color: model.accent.opacity(mode == .expanded ? 0.45 : 0), radius: 13, y: 4)
        // Come in Musica: in pausa la copertina si fa un po' più piccola.
        .scaleEffect(paused && mode == .expanded ? 0.88 : 1)
        .opacity(mode == .idle || mode == .prompter || model.track == nil ? 0 : 1)
        .offset(x: center.x, y: center.y - side / 2)
        .animation(Motion.press, value: paused)
        .animation(.easeInOut(duration: 0.35), value: model.artwork)
        .allowsHitTesting(false)
    }
}

struct ClockView: View {
    var body: some View {
        TimelineView(.everyMinute) { context in
            Text(context.date, format: .dateTime.hour().minute())
                .font(.system(size: 12, weight: .medium))
        }
    }
}

/// Ai lati del notch: copertina (la disegna CoverView) e barrette.
struct CompactView: View {
    @ObservedObject var model: IslandModel

    var body: some View {
        HStack(spacing: 0) {
            Spacer(minLength: 0)
            Waveform(color: model.accent, playing: model.track?.isPlaying == true, bpm: model.bpm)
                .frame(width: Layout.wing(model.notch))
        }
        .padding(.trailing, 6)
        .frame(width: Layout.size(.compact, notch: model.notch).width, height: model.notch.height)
    }
}

/// Appare qualche secondo a ogni cambio brano.
struct PeekView: View {
    @ObservedObject var model: IslandModel

    var body: some View {
        HStack(spacing: 10) {
            Color.clear.frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(model.track?.title ?? "").font(.system(size: 13, weight: .semibold)).lineLimit(1)
                Text(model.track?.artist ?? "").font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            if case .ready(let song) = model.info {
                VStack(alignment: .trailing, spacing: 2) {
                    if let bpm = model.bpm {
                        Text("\(Int(bpm.rounded())) BPM")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(model.accent)
                    }
                    if let key = song.shortKeyName {
                        Text(key).font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
                    }
                }
                .fixedSize()
                .transition(.islandContent)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, model.notch.height + 6)
        .frame(width: Layout.size(.peek, notch: model.notch).width)
        .animation(Motion.content, value: model.info)
    }
}
