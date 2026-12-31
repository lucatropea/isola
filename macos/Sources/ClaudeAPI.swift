import Foundation

/// Una conversazione con Claude, da qualunque parte arrivi.
protocol ClaudeConversation: AnyObject {
    var isUsable: Bool { get }
    /// `handler` viene chiamato sul thread principale.
    func send(text: String, image: Data?, imageType: String, handler: @escaping (ClaudeSession.Event) -> Void)
    func close()
}

extension ClaudeSession: ClaudeConversation {}

/// Da Claude Code o dall'API, secondo config.json.
enum ClaudeSource {
    enum Opened {
        case ready(any ClaudeConversation)
        case problem(ClaudeProblem)
    }

    static func open(system: String, precise: Bool) -> Opened {
        let (config, error) = Config.load()
        if let error { return .problem(.config(error)) }
        if config.provider == "api" {
            if let problem = ClaudeAPI.check(config.api) { return .problem(problem) }
            let model = precise ? config.api.preciseModel : config.api.fastModel
            return .ready(ClaudeAPISession(api: config.api, system: system, model: model))
        }
        guard let program = ClaudeCLI.find() else { return .problem(.notInstalled) }
        let model = precise ? config.codePreciseModel : config.codeFastModel
        guard let session = try? ClaudeSession(executable: program, system: system, model: model) else {
            return .problem(.other("Non riesco ad avviare Claude."))
        }
        return .ready(session)
    }
}

enum ClaudeAPI {
    static let version = "2023-06-01"

    /// nil se va bene, altrimenti il problema da mostrare.
    static func check(
        _ api: Config.API, environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> ClaudeProblem? {
        if api.resolvedKey(environment).isEmpty { return .noKey }
        guard let url = URL(string: api.baseUrl), let host = url.host else {
            return .other("baseUrl in config.json non è un indirizzo valido.")
        }
        // La chiave non deve mai viaggiare in chiaro.
        let local = ["localhost", "127.0.0.1", "::1"].contains(host)
        guard url.scheme == "https" || (local && url.scheme == "http") else {
            return .other("baseUrl in config.json deve iniziare con https://")
        }
        return nil
    }

    static func body(_ api: Config.API, model: String, system: String, messages: [[String: Any]]) -> [String: Any] {
        var body: [String: Any] = [
            "model": model, "max_tokens": api.maxTokens, "system": system, "messages": messages, "stream": true,
        ]
        if !api.effort.isEmpty { body["output_config"] = ["effort": api.effort] }
        // Haiku 5.5 può rispondere subito, senza ragionare prima.
        if model.hasPrefix("claude-haiku-5-5") { body["thinking"] = ["type": "disabled"] }
        return body
    }

    static func problem(status: Int, type: String?, message: String?) -> ClaudeProblem {
        if status == 401 || type == "authentication_error" { return .badKey }
        if status == 429 || type == "rate_limit_error" {
            return .other("Troppe richieste all'API: aspetta un momento e riprova.")
        }
        if status == 529 || type == "overloaded_error" {
            return .other("L'API di Claude è sovraccarica: riprova tra poco.")
        }
        let detail = String((message ?? "").trimmingCharacters(in: .whitespacesAndNewlines).prefix(300))
        return .other(detail.isEmpty ? "L'API ha risposto con un errore (\(status))." : detail)
    }

    enum StreamEvent: Equatable {
        case delta(String)
        case stopped(String)
        case failed(ClaudeProblem)
    }

    /// Una riga `data:` del flusso di risposta.
    static func parse(_ line: String) -> StreamEvent? {
        guard line.hasPrefix("data:"),
              let object = (try? JSONSerialization.jsonObject(with: Data(line.dropFirst(5).utf8))) as? [String: Any]
        else { return nil }
        let delta = object["delta"] as? [String: Any]
        switch object["type"] as? String {
        case "content_block_delta":
            guard delta?["type"] as? String == "text_delta", let text = delta?["text"] as? String else { return nil }
            return .delta(text)
        case "message_delta":
            return (delta?["stop_reason"] as? String).map { .stopped($0) }
        case "error":
            let error = object["error"] as? [String: Any]
            return .failed(problem(status: 0, type: error?["type"] as? String, message: error?["message"] as? String))
        default:
            return nil
        }
    }
}

/// Claude direttamente dall'API di Anthropic, con una chiave dell'utente.
final class ClaudeAPISession: NSObject, ClaudeConversation, URLSessionTaskDelegate {
    private let api: Config.API
    private let system: String
    private let model: String
    private var messages: [[String: Any]] = []
    private var closed = false
    private var task: Task<Void, Never>?

    var isUsable: Bool { !closed }

    init(api: Config.API, system: String, model: String) {
        self.api = api
        self.system = system
        self.model = model
    }

    func send(text: String, image: Data?, imageType: String, handler: @escaping (ClaudeSession.Event) -> Void) {
        var content: [[String: Any]] = []
        if let image {
            content.append([
                "type": "image",
                "source": ["type": "base64", "media_type": imageType, "data": image.base64EncodedString()],
            ])
        }
        content.append(["type": "text", "text": text])
        let conversation = messages + [["role": "user", "content": content]]
        task = Task { @MainActor [weak self] in
            await self?.run(conversation) { event in
                guard let self, !self.closed else { return }
                handler(event)
            }
        }
    }

    func close() {
        closed = true
        task?.cancel()
    }

    // Con un rinvio la chiave finirebbe a un altro indirizzo.
    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }

    @MainActor
    private func run(_ conversation: [[String: Any]], tell: (ClaudeSession.Event) -> Void) async {
        var base = api.baseUrl
        while base.hasSuffix("/") { base.removeLast() }
        guard let url = URL(string: base + "/v1/messages") else {
            return tell(.failed(.other("baseUrl in config.json non è un indirizzo valido.")))
        }
        var request = URLRequest(url: url, timeoutInterval: 60)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue(api.resolvedKey(), forHTTPHeaderField: "x-api-key")
        request.setValue(ClaudeAPI.version, forHTTPHeaderField: "anthropic-version")
        request.httpBody = try? JSONSerialization.data(
            withJSONObject: ClaudeAPI.body(api, model: model, system: system, messages: conversation))

        var answer = ""
        var stop: String?
        do {
            let (bytes, response) = try await URLSession.shared.bytes(for: request, delegate: self)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard status == 200 else {
                var data = Data()
                for try await byte in bytes {
                    data.append(byte)
                    if data.count > 20_000 { break }
                }
                let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
                let error = object?["error"] as? [String: Any]
                return tell(.failed(ClaudeAPI.problem(
                    status: status, type: error?["type"] as? String, message: error?["message"] as? String)))
            }
            for try await line in bytes.lines {
                switch ClaudeAPI.parse(line) {
                case .delta(let text):
                    answer += text
                    tell(.delta(text))
                case .stopped(let reason):
                    stop = reason
                case .failed(let problem):
                    return tell(.failed(problem))
                case nil:
                    break
                }
            }
        } catch {
            return tell(.failed(.other("Non riesco a raggiungere l'API di Claude. Controlla la connessione.")))
        }
        switch stop {
        case nil:
            tell(.failed(.other("La risposta si è interrotta. Riprova.")))
        case "refusal":
            tell(.failed(.other("Claude ha preferito non rispondere a questa richiesta.")))
        case _ where answer.isEmpty:
            tell(.failed(.other("Risposta vuota: prova ad aumentare maxTokens in config.json.")))
        default:
            messages = conversation + [["role": "assistant", "content": answer]]
            tell(.done)
        }
    }
}
