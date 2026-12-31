import Foundation

/// Claude passa dal programma `claude` (Claude Code) già installato, con l'accesso dell'utente:
/// Isola non vede e non conserva password o chiavi.
enum ClaudeCLI {
    static func find() -> URL? {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let places = [
            "\(home)/.local/bin/claude", "/opt/homebrew/bin/claude",
            "/usr/local/bin/claude", "\(home)/.claude/local/claude",
        ]
        return places.first { FileManager.default.isExecutableFile(atPath: $0) }
            .map { URL(fileURLWithPath: $0) }
    }

    /// Nessuno strumento, nessun connettore, nessuna impostazione personale: Claude può solo
    /// rispondere con del testo, anche se sullo schermo c'è scritto "fai questo".
    static func arguments(system: String, model: String) -> [String] {
        [
            "-p", "--input-format", "stream-json", "--output-format", "stream-json", "--verbose",
            "--include-partial-messages", "--model", model, "--effort", "low", "--tools", "", "--strict-mcp-config",
            "--setting-sources", "", "--system-prompt", system, "--no-session-persistence",
        ]
    }

    static func environment(_ base: [String: String]) -> [String: String] {
        var values = base
        // Il nome utente vero, non quello ereditato da chi ha aperto l'app: dopo un
        // `sudo` arriva "root" e claude non trova l'accesso nel Portachiavi.
        if let entry = getpwuid(getuid()) {
            values["USER"] = String(cString: entry.pointee.pw_name)
            values["LOGNAME"] = String(cString: entry.pointee.pw_name)
            values["HOME"] = String(cString: entry.pointee.pw_dir)
        }
        let home = values["HOME"] ?? FileManager.default.homeDirectoryForCurrentUser.path
        values["PATH"] = "\(home)/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"
        // Senza ragionamento lungo la prima parola arriva prima.
        values["MAX_THINKING_TOKENS"] = "0"
        return values
    }

    /// Cartella vuota in cui lavorare, per non leggere file di progetto.
    static func folder() -> URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let folder = support.appendingPathComponent("Isola", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }
}

/// Un processo `claude` che resta acceso per la conversazione: si avvia mentre scrivi,
/// così quando premi Invio è già pronto.
final class ClaudeSession {
    enum Event: Equatable {
        case delta(String)
        case done
        case failed(ClaudeProblem)
    }

    private let process = Process()
    private let input = Pipe()
    private let output = Pipe()
    private let errors = Pipe()
    private let queue = DispatchQueue(label: "local.isola.claude")
    private let writer = DispatchQueue(label: "local.isola.claude.scrittura")
    private var buffer = Data()
    private var errorText = ""
    private var handler: ((Event) -> Void)?
    private var streamed = false
    private var closed = false

    var isUsable: Bool { process.isRunning && !closed }

    init(executable: URL, system: String, model: String) throws {
        process.executableURL = executable
        process.arguments = ClaudeCLI.arguments(system: system, model: model)
        process.environment = ClaudeCLI.environment(ProcessInfo.processInfo.environment)
        process.currentDirectoryURL = ClaudeCLI.folder()
        process.standardInput = input
        process.standardOutput = output
        process.standardError = errors
        output.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty else {
                handle.readabilityHandler = nil
                return
            }
            self?.queue.async { self?.consume(data) }
        }
        errors.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty else {
                handle.readabilityHandler = nil
                return
            }
            self?.queue.async {
                guard let self else { return }
                self.errorText = String((self.errorText + String(decoding: data, as: UTF8.self)).suffix(2000))
            }
        }
        process.terminationHandler = { [weak self] _ in
            // Un attimo perché arrivino le ultime righe.
            self?.queue.asyncAfter(deadline: .now() + 0.3) { self?.ended() }
        }
        try process.run()
    }

    /// `handler` viene chiamato sul thread principale.
    func send(text: String, image: Data?, imageType: String, handler: @escaping (Event) -> Void) {
        let line = ClaudeInput.line(text: text, image: image, imageType: imageType)
        queue.async {
            self.handler = handler
            self.streamed = false
            guard self.process.isRunning else {
                self.ended()
                return
            }
            // Un'immagine può riempire il canale: scrivo a parte per non bloccare la lettura.
            self.writer.async {
                do {
                    try self.input.fileHandleForWriting.write(contentsOf: line)
                } catch {
                    self.queue.async { self.ended() }
                }
            }
        }
    }

    func close() {
        queue.async {
            guard !self.closed else { return }
            self.closed = true
            self.handler = nil
            self.output.fileHandleForReading.readabilityHandler = nil
            self.errors.fileHandleForReading.readabilityHandler = nil
            if self.process.isRunning { self.process.terminate() }
            self.writer.async { try? self.input.fileHandleForWriting.close() }
        }
    }

    private func consume(_ data: Data) {
        buffer.append(data)
        while let end = buffer.firstIndex(of: 0x0A) {
            let line = String(decoding: buffer[buffer.startIndex..<end], as: UTF8.self)
            buffer.removeSubrange(buffer.startIndex...end)
            switch ClaudeLine.parse(line) {
            case .delta(let text):
                streamed = true
                emit(.delta(text))
            case .finished(let text, let isError):
                if isError {
                    finish(.failed(.classify(text.isEmpty ? errorText : text)))
                } else {
                    if !streamed && !text.isEmpty { emit(.delta(text)) }
                    finish(.done)
                }
            case nil:
                break
            }
        }
    }

    private func ended() {
        guard handler != nil else { return }
        finish(.failed(.classify(errorText)))
    }

    private func emit(_ event: Event) {
        let handler = self.handler
        DispatchQueue.main.async { handler?(event) }
    }

    private func finish(_ event: Event) {
        emit(event)
        handler = nil
    }
}
