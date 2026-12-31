import SwiftUI

/// Il gobbo dentro l'isola: la riga da leggere sta subito sotto la fotocamera.
struct PrompterView: View {
    @ObservedObject var model: IslandModel
    @ObservedObject var prompter: PrompterModel
    @State private var hovering = false

    var body: some View {
        VStack(spacing: 4) {
            Color.clear.frame(height: model.notch.height)
            page.frame(height: Layout.prompterText)
            controls
                .frame(height: 30)
                .opacity(hovering || !prompter.playing ? 1 : 0.18)
                .animation(Motion.content, value: hovering)
                .animation(Motion.content, value: prompter.playing)
        }
        .frame(width: Layout.prompterWidth)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
    }

    private var page: some View {
        TimelineView(.animation(paused: !prompter.clock.isRunning)) { context in
            Text(prompter.text.isEmpty ? "Scrivi o incolla il testo con la matita qui sotto." : prompter.text)
                .font(.system(size: prompter.fontSize, weight: .semibold))
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .frame(width: Layout.prompterWidth - 60)
                .fixedSize(horizontal: false, vertical: true)
                .background(GeometryReader { geometry in
                    Color.clear.preference(key: TextHeightKey.self, value: geometry.size.height)
                })
                .padding(.top, 3)
                .offset(y: -prompter.clock.position(at: context.date))
                .frame(minHeight: 0, maxHeight: .infinity, alignment: .top)
                .frame(maxWidth: .infinity)
        }
        .onPreferenceChange(TextHeightKey.self) { [prompter] height in
            Task { @MainActor in prompter.measured(height: height) }
        }
        .opacity(prompter.countdown > 0 ? 0.3 : 1)
        .clipped()
        .mask(LinearGradient(
            stops: [
                .init(color: .black, location: 0),
                .init(color: .black, location: 0.62),
                .init(color: .clear, location: 1),
            ],
            startPoint: .top, endPoint: .bottom))
        .overlay {
            if prompter.countdown > 0 {
                Text("\(prompter.countdown)")
                    .font(.system(size: 44, weight: .bold, design: .rounded))
                    .contentTransition(.numericText())
                    .animation(Motion.content, value: prompter.countdown)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { prompter.toggle() }
    }

    private var controls: some View {
        HStack(spacing: 4) {
            HoverButton(symbol: "arrow.counterclockwise", size: 12, label: "Dall'inizio") { prompter.restart() }
            HoverButton(
                symbol: prompter.playing ? "pause.fill" : "play.fill", size: 14,
                label: prompter.playing ? "Pausa (⌃⌥P)" : "Scorri (⌃⌥P)"
            ) {
                prompter.toggle()
            }
            Spacer()
            HoverButton(symbol: "minus", size: 11, label: "Più lento (⌃⌥↓)") { prompter.changeSpeed(by: -10) }
            Text("\(Int(prompter.wordsPerMinute)) parole/min")
                .font(.system(size: 10.5, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(.secondary)
            HoverButton(symbol: "plus", size: 11, label: "Più veloce (⌃⌥↑)") { prompter.changeSpeed(by: 10) }
            Spacer()
            HoverButton(symbol: "textformat.size.smaller", size: 12, label: "Testo più piccolo") {
                prompter.changeSize(by: -2)
            }
            HoverButton(symbol: "textformat.size.larger", size: 12, label: "Testo più grande") {
                prompter.changeSize(by: 2)
            }
            HoverButton(symbol: "square.and.pencil", size: 12, label: "Modifica il testo") { model.editPrompter() }
            HoverButton(symbol: "xmark", size: 11, label: "Chiudi il gobbo (⌃⌥G)") { model.closePrompter() }
        }
        .padding(.horizontal, 18)
    }
}

private struct TextHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}
