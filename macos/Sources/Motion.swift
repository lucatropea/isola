import AppKit
import SwiftUI

/// Tutte le molle in un posto: cambiando qui cambia il "carattere" dell'isola.
enum Motion {
    private static var reduced: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    private static func spring(_ response: Double, _ damping: Double) -> Animation {
        reduced ? .easeInOut(duration: 0.2) : .spring(response: response, dampingFraction: damping)
    }

    /// Apertura: un piccolo rimbalzo.
    static var open: Animation { spring(0.44, 0.74) }
    /// Chiusura: più asciutta, senza rimbalzo.
    static var close: Animation { spring(0.38, 0.92) }
    static var content: Animation { spring(0.42, 0.86) }
    static var lyrics: Animation { spring(0.62, 0.85) }
    static var press: Animation { spring(0.24, 0.62) }
}

struct BlurFade: ViewModifier {
    let blur: CGFloat
    let opacity: Double
    let scale: CGFloat

    func body(content: Content) -> some View {
        content.blur(radius: blur).opacity(opacity).scaleEffect(scale, anchor: .top)
    }
}

extension AnyTransition {
    /// Il contenuto entra sfocato e si mette a fuoco, ed esce in fretta.
    static var islandContent: AnyTransition {
        let hidden = BlurFade(blur: 10, opacity: 0, scale: 0.93)
        let shown = BlurFade(blur: 0, opacity: 1, scale: 1)
        return .asymmetric(
            insertion: .modifier(active: hidden, identity: shown).animation(Motion.content.delay(0.06)),
            removal: .modifier(active: hidden, identity: shown).animation(.easeOut(duration: 0.13)))
    }
}

struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.84 : 1)
            .opacity(configuration.isPressed ? 0.65 : 1)
            .animation(Motion.press, value: configuration.isPressed)
    }
}

struct HoverButton: View {
    let symbol: String
    let size: CGFloat
    let label: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: size + 18, height: size + 11)
                .background(Capsule().fill(Color.white.opacity(hovering ? 0.12 : 0)))
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .help(label)
        .accessibilityLabel(label)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: hovering)
        .animation(Motion.press, value: symbol)
    }
}

/// Barrette che pulsano al tempo del brano (stessa velocità, non per forza in fase).
struct Waveform: View {
    let color: Color
    let playing: Bool
    let bpm: Double?

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: !playing)) { context in
            HStack(spacing: 2) {
                ForEach(0..<5, id: \.self) { index in
                    Capsule()
                        .fill(color)
                        .frame(width: 2.5, height: height(index, context.date))
                }
            }
            .frame(height: 16)
        }
        .animation(Motion.content, value: playing)
    }

    private func height(_ index: Int, _ date: Date) -> CGFloat {
        guard playing else { return 3 }
        let time = date.timeIntervalSinceReferenceDate
        var pulse = 1.0
        if let bpm, bpm > 0 {
            let beat = time * bpm / 60
            pulse = 0.55 + 0.45 * exp(-3.5 * (beat - beat.rounded(.down)))
        }
        let wave = abs(sin(time * (3.6 + Double(index) * 1.3) + Double(index) * 2.1))
        return CGFloat(3 + 12 * wave * pulse)
    }
}

extension NSImage {
    /// Colore dominante della copertina, schiarito per stare bene sul nero.
    func accentColor() -> Color? {
        guard let source = cgImage(forProposedRect: nil, context: nil, hints: nil),
              let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let side = 24
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8,
                bytesPerRow: side * 4, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return false }
            context.draw(source, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return nil }

        var red = 0.0, green = 0.0, blue = 0.0, total = 0.0
        for start in stride(from: 0, to: pixels.count, by: 4) {
            let r = Double(pixels[start]) / 255
            let g = Double(pixels[start + 1]) / 255
            let b = Double(pixels[start + 2]) / 255
            let high = max(r, g, b)
            // I pixel colorati contano più dei grigi e del nero.
            let weight = (high - min(r, g, b)) * high + 0.01
            red += r * weight
            green += g * weight
            blue += b * weight
            total += weight
        }
        let average = NSColor(srgbRed: red / total, green: green / total, blue: blue / total, alpha: 1)
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
        average.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
        if saturation < 0.12 { return .white }
        return Color(
            hue: Double(hue),
            saturation: Double(min(max(saturation, 0.4), 0.75)),
            brightness: Double(max(brightness, 0.9)))
    }
}
