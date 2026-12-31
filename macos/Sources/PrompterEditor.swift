import AppKit
import SwiftUI

/// Claude scrive la scaletta direttamente nel gobbo.
@MainActor
final class ScriptWriter: ObservableObject {
    @Published var topic = ""
    @Published private(set) var writing = false
    @Published private(set) var problem: AskModel.Problem?
    /// Il testo di prima, per tornare indietro.
    @Published private(set) var previous: String?

    private var session: (any ClaudeConversation)?
    private var received = ""
    private let prompter: PrompterModel

    static let system = """
    Scrivi testi da leggere ad alta voce su un gobbo elettronico. Italiano parlato e naturale, \
    frasi brevi, un capoverso per ogni idea. Nessun titolo, nessun elenco puntato, nessuna \
    indicazione di scena, nessun commento prima o dopo. Circa 150 parole, salvo richiesta diversa.
    """

    init(prompter: PrompterModel) {
        self.prompter = prompter
    }

    func write() {
        let request = topic.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !request.isEmpty, !writing else { return }
        problem = nil
        let new: any ClaudeConversation
        switch ClaudeSource.open(system: Self.system, precise: true) {
        case .ready(let conversation): new = conversation
        case .problem(let reason):
            problem = .claude(reason)
            return
        }
        session = new
        writing = true
        let before = prompter.text
        received = ""
        new.send(text: request, image: nil, imageType: "image/png") { [weak self] event in
            MainActor.assumeIsolated {
                guard let self, self.session === new else { return }
                switch event {
                case .delta(let piece):
                    if self.received.isEmpty && !before.isEmpty { self.previous = before }
                    self.received += piece
                    self.prompter.text = self.received
                case .done:
                    self.finish()
                case .failed(let reason):
                    self.problem = .claude(reason)
                    self.finish()
                }
            }
        }
    }

    func restore() {
        if let previous { prompter.text = previous }
        previous = nil
    }

    func finish() {
        session?.close()
        session = nil
        writing = false
    }
}

struct PrompterEditorView: View {
    @ObservedObject var prompter: PrompterModel
    @ObservedObject var writer: ScriptWriter
    let start: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextEditor(text: $prompter.text)
                .font(.system(size: 15))
                .lineSpacing(4)
                .scrollContentBackground(.hidden)
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.07)))
                .disabled(writer.writing)
            HStack(spacing: 8) {
                PillButton(title: "Incolla dagli appunti") {
                    if let text = NSPasteboard.general.string(forType: .string) { prompter.text = text }
                }
                if writer.previous != nil && !writer.writing {
                    PillButton(title: "Ripristina il testo di prima") { writer.restore() }
                }
                Spacer()
                Text(summary).font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
            }
            HStack(spacing: 8) {
                TextField("Di cosa parli? Claude prepara la scaletta", text: $writer.topic)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Color.white.opacity(0.07)))
                    .onSubmit { writer.write() }
                PillButton(title: writer.writing ? "Scrivo…" : "Prepara") { writer.write() }
            }
            if let problem = writer.problem {
                ProblemView(problem: problem, accent: .white) { writer.write() }
            }
            HStack {
                Spacer()
                PillButton(title: "Avvia il gobbo", action: start)
            }
        }
        .padding(18)
        .frame(minWidth: 480, minHeight: 440)
        .background(Color.black)
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
    }

    private var summary: String {
        let words = ScrollClock.wordCount(prompter.text)
        let seconds = Int((Double(words) / prompter.wordsPerMinute * 60).rounded())
        return "\(words) parole · circa \(seconds / 60):\(String(format: "%02d", seconds % 60))"
    }
}

/// Apre e chiude il gobbo, la sua finestra di modifica e le scorciatoie che servono solo lì.
@MainActor
final class PrompterController: NSObject, NSWindowDelegate {
    let prompter = PrompterModel()
    private let island: IslandModel
    private let islandPanel: NSWindow
    private lazy var writer = ScriptWriter(prompter: prompter)
    private var editor: NSWindow?
    private var keys: [HotKey] = []
    private var scrollMonitor: Any?

    init(island: IslandModel, islandPanel: NSWindow) {
        self.island = island
        self.islandPanel = islandPanel
        super.init()
        island.editPrompter = { [weak self] in self?.edit() }
        island.closePrompter = { [weak self] in self?.close() }
    }

    func toggle() {
        island.prompting ? close() : open()
    }

    func open() {
        guard !island.prompting else { return }
        island.setPrompting(true)
        islandPanel.orderFrontRegardless()
        prompter.restart()
        keys = [
            HotKey(35) { [weak self] in self?.prompter.toggle() },  // P
            HotKey(126) { [weak self] in self?.prompter.changeSpeed(by: 10) },  // freccia su
            HotKey(125) { [weak self] in self?.prompter.changeSpeed(by: -10) },  // freccia giù
        ].compactMap { $0 }
        // La rotella (o due dita) sposta il testo.
        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            guard let self, event.window === self.islandPanel else { return event }
            let step = event.hasPreciseScrollingDeltas ? 1.0 : 12.0
            self.prompter.nudge(by: -Double(event.scrollingDeltaY) * step)
            return nil
        }
        if prompter.text.isEmpty { edit() }
    }

    func close() {
        prompter.stop()
        island.setPrompting(false)
        keys.forEach { $0.release() }
        keys = []
        if let scrollMonitor { NSEvent.removeMonitor(scrollMonitor) }
        scrollMonitor = nil
        editor?.close()
    }

    func edit() {
        prompter.stop()
        if editor == nil {
            let view = PrompterEditorView(prompter: prompter, writer: writer) { [weak self] in
                self?.editor?.close()
                self?.open()
                self?.prompter.restart()
                self?.prompter.play()
            }
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 520, height: 480),
                styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
                backing: .buffered, defer: false)
            window.title = "Testo del gobbo"
            window.appearance = NSAppearance(named: .darkAqua)
            window.backgroundColor = .black
            window.titlebarAppearsTransparent = true
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: view)
            window.delegate = self
            window.center()
            editor = window
        }
        NSApp.activate(ignoringOtherApps: true)
        editor?.makeKeyAndOrderFront(nil)
        editor?.orderFrontRegardless()
    }

    func windowWillClose(_ notification: Notification) {
        writer.finish()
    }
}
