import AppKit
import SwiftUI

struct AskView: View {
    @ObservedObject var model: AskModel
    /// Serve per usare lo stesso colore dell'isola.
    @ObservedObject var island: IslandModel
    let capture: () -> Void
    let close: () -> Void
    @FocusState private var focused: Bool
    @State private var answerHeight: CGFloat = 20

    static let width: CGFloat = 400

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            inputRow
            if showsSuggestions { suggestions }
            if !model.question.isEmpty || model.problem != nil { response }
            footer
        }
        .padding(14)
        .frame(width: Self.width)
        .background {
            ZStack {
                Color.black
                RadialGradient(
                    colors: [island.accent.opacity(0.2), .clear],
                    center: .bottomLeading, startRadius: 0, endRadius: 320)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color.white.opacity(0.1)))
        .shadow(color: .black.opacity(0.45), radius: 20, y: 10)
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .scaleEffect(model.shown ? 1 : 0.9, anchor: .topLeading)
        .blur(radius: model.shown ? 0 : 9)
        .opacity(model.shown ? 1 : 0)
        .animation(Motion.open, value: model.shown)
        .animation(Motion.content, value: model.question)
        .animation(Motion.content, value: model.problem)
        .animation(Motion.content, value: showsSuggestions)
        .onChange(of: model.turn) { focused = true }
    }

    private var showsSuggestions: Bool {
        model.shot != nil && model.question.isEmpty && model.problem == nil && model.draft.isEmpty
    }

    private var inputRow: some View {
        HStack(spacing: 10) {
            if let shot = model.shot {
                Image(nsImage: shot.preview)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 40, height: 40)
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .overlay(alignment: .topTrailing) {
                        Button { model.removeShot() } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(.white, .black.opacity(0.75))
                        }
                        .buttonStyle(PressStyle())
                        .offset(x: 5, y: -5)
                        .help("Togli l'immagine")
                    }
            }
            TextField(placeholder, text: $model.draft)
                .textFieldStyle(.plain)
                .font(.system(size: 15, weight: .medium))
                .focused($focused)
                .onSubmit { model.send() }
            HoverButton(symbol: "viewfinder", size: 13, label: "Inquadra un pezzo di schermo", action: capture)
            HoverButton(symbol: "xmark", size: 11, label: "Chiudi (Esc)", action: close)
        }
        .frame(minHeight: 40)
    }

    private var placeholder: String {
        if !model.question.isEmpty { return "Chiedi ancora…" }
        return model.shot == nil ? "Chiedi a Claude…" : "Cosa vuoi sapere?"
    }

    private var suggestions: some View {
        HStack(spacing: 6) {
            chip("Spiegami", "Spiegami cosa c'è in questa immagine.")
            chip("Traduci", "Traduci in italiano il testo di questa immagine.")
            chip("Riassumi", "Riassumi in pochi punti il contenuto di questa immagine.")
            chip("Che errore è?", "Che errore mostra questa immagine e come si risolve?")
        }
        .transition(.islandContent)
    }

    private func chip(_ title: String, _ prompt: String) -> some View {
        PillButton(title: title) { model.send(prompt) }
    }

    private var response: some View {
        VStack(alignment: .leading, spacing: 8) {
            Rectangle().fill(Color.white.opacity(0.1)).frame(height: 1)
            if !model.question.isEmpty {
                Text(model.question)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            if let problem = model.problem {
                ProblemView(problem: problem, accent: island.accent) { model.send() }
            } else if model.answer.isEmpty {
                PauseDots(active: model.waiting, color: island.accent)
            }
            if !model.answer.isEmpty {
                ScrollView(.vertical, showsIndicators: false) {
                    AnswerText(answer: model.answer)
                        .background(GeometryReader { geometry in
                            Color.clear.preference(key: HeightKey.self, value: geometry.size.height)
                        })
                }
                .frame(height: min(280, answerHeight))
                .onPreferenceChange(HeightKey.self) { answerHeight = $0 }
            }
        }
        .transition(.islandContent)
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Button { model.setPrecise(!model.precise) } label: {
                HStack(spacing: 4) {
                    Image(systemName: model.precise ? "sparkles" : "bolt.fill")
                    Text(model.precise ? "Preciso" : "Veloce")
                }
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(island.accent)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Capsule().fill(Color.white.opacity(0.09)))
            }
            .buttonStyle(PressStyle())
            .help(model.precise ? "Passa al modello veloce (Haiku)" : "Passa al modello più preciso (Sonnet)")
            Spacer()
            if !model.answer.isEmpty && !model.waiting {
                CopyButton(text: model.answer, title: "Copia")
            } else {
                Text("Invio per chiedere · Esc per chiudere")
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct HeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

struct CopyButton: View {
    let text: String
    let title: String
    @State private var copied = false

    var body: some View {
        Button {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
            copied = true
            Task {
                try? await Task.sleep(nanoseconds: 1_300_000_000)
                copied = false
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: copied ? "checkmark" : "doc.on.doc")
                Text(copied ? "Copiato" : title)
            }
            .font(.system(size: 10, weight: .semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Capsule().fill(Color.white.opacity(0.09)))
        }
        .buttonStyle(PressStyle())
    }
}

/// Grassetto, corsivo e codice; i collegamenti restano testo semplice e non si possono cliccare.
struct AnswerText: View {
    let answer: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(AnswerBlock.split(answer).enumerated()), id: \.offset) { item in
                if item.element.isCode {
                    VStack(alignment: .trailing, spacing: 4) {
                        Text(item.element.text)
                            .font(.system(size: 11.5, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        CopyButton(text: item.element.text, title: "Copia codice")
                    }
                    .padding(9)
                    .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.white.opacity(0.08)))
                } else {
                    Text(Self.styled(item.element.text))
                        .font(.system(size: 13))
                        .lineSpacing(2.5)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    static func styled(_ text: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        var value = (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
        for run in value.runs where run.link != nil {
            value[run.range].link = nil
        }
        return value
    }
}

struct ProblemView: View {
    let problem: AskModel.Problem
    let accent: Color
    let retry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            switch problem {
            case .screenPermission:
                title("Isola non può ancora vedere lo schermo")
                detail("Attiva Isola in Registrazione schermo, poi esci da Isola e riaprila.")
                PillButton(title: "Apri Impostazioni") { Capture.openSettings() }
            case .claude(.notInstalled):
                title("Claude Code non è installato")
                detail("Serve il programma claude nel Terminale.")
            case .claude(.notLoggedIn):
                title("Serve l'accesso a Claude, una volta sola")
                detail("Nel Terminale esegui questo comando, poi torna qui e premi Invio.")
                Text("claude auth login")
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(accent)
                    .textSelection(.enabled)
                HStack(spacing: 8) {
                    CopyButton(text: "claude auth login", title: "Copia comando")
                    PillButton(title: "Apri Terminale") {
                        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app"))
                    }
                }
            case .claude(.noKey):
                title("Manca la chiave API")
                detail("In config.json hai scelto l'API di Claude: scrivi la chiave in claude.api.key, salva e riprova.")
                PillButton(title: "Apri config.json") { Config.open() }
            case .claude(.badKey):
                title("La chiave API non è valida")
                detail("Controlla la chiave in config.json, salva e riprova.")
                PillButton(title: "Apri config.json") { Config.open() }
            case .claude(.config(let message)):
                title("C'è un errore in config.json")
                detail(message)
                PillButton(title: "Apri config.json") { Config.open() }
            case .claude(.other(let message)):
                title("Qualcosa non ha funzionato")
                detail(message)
                PillButton(title: "Riprova", action: retry)
            }
        }
    }

    private func title(_ text: String) -> some View {
        Text(text).font(.system(size: 13, weight: .semibold))
    }

    private func detail(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11.5))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}
