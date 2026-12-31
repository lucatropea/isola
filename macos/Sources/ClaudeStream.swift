import Foundation

/// Una riga di `claude --output-format stream-json`, ridotta a ciò che serve.
enum ClaudeLine: Equatable {
    case delta(String)
    case finished(text: String, isError: Bool)

    static func parse(_ line: String) -> ClaudeLine? {
        guard let data = line.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let type = object["type"] as? String
        else { return nil }
        switch type {
        case "stream_event":
            guard let event = object["event"] as? [String: Any],
                  event["type"] as? String == "content_block_delta",
                  let delta = event["delta"] as? [String: Any],
                  delta["type"] as? String == "text_delta",
                  let text = delta["text"] as? String
            else { return nil }
            return .delta(text)
        case "result":
            let subtype = object["subtype"] as? String ?? "success"
            let isError = (object["is_error"] as? Bool ?? false) || subtype != "success"
            return .finished(text: object["result"] as? String ?? "", isError: isError)
        default:
            return nil
        }
    }
}

enum ClaudeProblem: Equatable {
    case notInstalled
    case notLoggedIn
    case noKey
    case badKey
    case config(String)
    case other(String)

    static func classify(_ message: String) -> ClaudeProblem {
        let lower = message.lowercased()
        let signs = ["/login", "not logged in", "authentication", "oauth token", "invalid api key"]
        if signs.contains(where: lower.contains) { return .notLoggedIn }
        let clean = message.trimmingCharacters(in: .whitespacesAndNewlines)
        return .other(clean.isEmpty ? "Claude si è chiuso senza rispondere." : String(clean.suffix(300)))
    }
}

enum ClaudeInput {
    /// Il messaggio da scrivere sullo standard input: una riga di JSON.
    static func line(text: String, image: Data?, imageType: String = "image/png") -> Data {
        var content: [[String: Any]] = []
        if let image {
            content.append([
                "type": "image",
                "source": ["type": "base64", "media_type": imageType, "data": image.base64EncodedString()],
            ])
        }
        content.append(["type": "text", "text": text])
        let message: [String: Any] = [
            "type": "user",
            "message": ["role": "user", "content": content],
            "parent_tool_use_id": NSNull(),
        ]
        var data = (try? JSONSerialization.data(withJSONObject: message)) ?? Data()
        data.append(0x0A)
        return data
    }
}

/// Un pezzo di risposta: testo normale oppure un blocco di codice da copiare.
struct AnswerBlock: Equatable {
    let text: String
    let isCode: Bool

    static func split(_ answer: String) -> [AnswerBlock] {
        var blocks: [AnswerBlock] = []
        var lines: [String] = []
        var inCode = false
        func close() {
            let text = lines.joined(separator: "\n").trimmingCharacters(in: .newlines)
            if !text.isEmpty { blocks.append(AnswerBlock(text: text, isCode: inCode)) }
            lines = []
        }
        for line in answer.components(separatedBy: "\n") {
            if line.trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                close()
                inCode.toggle()
            } else {
                lines.append(line)
            }
        }
        close()
        return blocks
    }
}
