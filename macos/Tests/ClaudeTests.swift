import AppKit

var passed = 0
var failed = 0
func check(_ name: String, _ condition: Bool) {
    if condition { passed += 1 } else { failed += 1; print("FALLITO:", name) }
}

/// Esegue una sessione e raccoglie gli eventi finché non finisce.
func run(_ session: any ClaudeConversation, text: String, image: Data? = nil, seconds: Double = 20) -> [ClaudeSession.Event] {
    var events: [ClaudeSession.Event] = []
    var over = false
    session.send(text: text, image: image, imageType: "image/png") { event in
        events.append(event)
        if case .delta = event {} else { over = true }
    }
    let end = Date().addingTimeInterval(seconds)
    while !over && Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
    return events
}

func script(_ folder: URL, _ name: String, _ body: String) -> URL {
    let url = folder.appendingPathComponent(name)
    try! "#!/bin/bash\n\(body)\n".write(to: url, atomically: true, encoding: .utf8)
    try! FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
    return url
}

@main
enum ClaudeTests {
    static func main() {
        signal(SIGPIPE, SIG_IGN)
        let folder = URL(fileURLWithPath: CommandLine.arguments[1])

        // Lettura delle righe
        let delta = #"{"type":"stream_event","event":{"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"ciao"}}}"#
        let thinking = #"{"type":"stream_event","event":{"type":"content_block_delta","delta":{"type":"thinking_delta","thinking":"mm"}}}"#
        let good = #"{"type":"result","subtype":"success","is_error":false,"result":"ciao"}"#
        let bad = #"{"type":"result","subtype":"success","is_error":true,"result":"Not logged in · Please run /login"}"#
        check("pezzo di testo", ClaudeLine.parse(delta) == .delta("ciao"))
        check("ragionamento ignorato", ClaudeLine.parse(thinking) == nil)
        check("fine", ClaudeLine.parse(good) == .finished(text: "ciao", isError: false))
        check("errore", ClaudeLine.parse(bad) == .finished(text: "Not logged in · Please run /login", isError: true))
        check("riga di sistema", ClaudeLine.parse(#"{"type":"system","subtype":"init"}"#) == nil)
        check("riga rotta", ClaudeLine.parse("{non json") == nil)
        check("non collegato", ClaudeProblem.classify("Not logged in · Please run /login") == .notLoggedIn)
        check("altro errore", ClaudeProblem.classify("Qualcosa è andato storto") == .other("Qualcosa è andato storto"))

        // Messaggio inviato
        let line = ClaudeInput.line(text: "che cos'è?\nseconda riga", image: Data([1, 2, 3]))
        check("una sola riga", line.filter { $0 == 0x0A }.count == 1 && line.last == 0x0A)
        let object = try! JSONSerialization.jsonObject(with: line) as! [String: Any]
        let content = (object["message"] as! [String: Any])["content"] as! [[String: Any]]
        check("immagine e testo", content.count == 2 && content[0]["type"] as? String == "image"
              && (content[0]["source"] as! [String: Any])["data"] as? String == "AQID"
              && content[1]["text"] as? String == "che cos'è?\nseconda riga")

        // Argomenti: niente strumenti
        let arguments = ClaudeCLI.arguments(system: "s", model: "haiku")
        check("senza strumenti", arguments.firstIndex(of: "--tools").map { arguments[$0 + 1] } == "")
        check("senza connettori", arguments.contains("--strict-mcp-config") && !arguments.contains("--bare"))

        // Anche se l'app è stata aperta con sudo, claude riceve il nome vero
        let fixed = ClaudeCLI.environment(["USER": "root", "LOGNAME": "root", "HOME": "/var/root"])
        check("nome utente vero", fixed["USER"] == NSUserName() && fixed["LOGNAME"] == NSUserName())
        check("cartella vera", fixed["HOME"] == NSHomeDirectory())

        // Blocchi di codice
        let blocks = AnswerBlock.split("Usa questo:\n```bash\nls -la\n```\nFatto.")
        check("tre blocchi", blocks == [
            AnswerBlock(text: "Usa questo:", isCode: false), AnswerBlock(text: "ls -la", isCode: true),
            AnswerBlock(text: "Fatto.", isCode: false),
        ])
        check("codice ancora aperto", AnswerBlock.split("```\necho 1") == [AnswerBlock(text: "echo 1", isCode: true)])

        // Sessione completa con un finto claude
        let ok = script(folder, "finto-ok", """
        read -r line
        printf '%s\\n' '{"type":"system","subtype":"init"}'
        printf '%s\\n' '{"type":"stream_event","event":{"type":"content_block_delta","delta":{"type":"text_delta","text":"uno "}}}'
        sleep 0.2
        printf '%s\\n' '{"type":"stream_event","event":{"type":"content_block_delta","delta":{"type":"text_delta","text":"due"}}}'
        printf '%s\\n' '{"type":"result","subtype":"success","is_error":false,"result":"uno due"}'
        read -r line
        printf '%s\\n' '{"type":"result","subtype":"success","is_error":false,"result":"seconda risposta"}'
        cat > /dev/null
        """)
        let session = try! ClaudeSession(executable: ok, system: "s", model: "haiku")
        check("prima risposta", run(session, text: "a") == [.delta("uno "), .delta("due"), .done])
        check("domanda successiva", run(session, text: "b") == [.delta("seconda risposta"), .done])
        session.close()

        let count = folder.appendingPathComponent("byte.txt")
        let big = script(folder, "finto-grande", """
        head -n 1 | wc -c > '\(count.path)'
        printf '%s\\n' '{"type":"result","subtype":"success","is_error":false,"result":"ok"}'
        """)
        let bigSession = try! ClaudeSession(executable: big, system: "s", model: "haiku")
        let bigEvents = run(bigSession, text: "x", image: Data(count: 3_000_000))
        let bytes = Int((try? String(contentsOf: count, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "") ?? 0
        check("immagine grande inviata intera", bigEvents == [.delta("ok"), .done] && bytes > 4_000_000)

        let broken = script(folder, "finto-rotto", "read -r line\necho 'Error: unknown option' >&2\nexit 1")
        let brokenSession = try! ClaudeSession(executable: broken, system: "s", model: "haiku")
        check("chiusura improvvisa", run(brokenSession, text: "a") == [.failed(.other("Error: unknown option"))])

        let gone = script(folder, "finto-chiuso", "exit 0")
        let goneSession = try! ClaudeSession(executable: gone, system: "s", model: "haiku")
        Thread.sleep(forTimeInterval: 0.6)
        check("già chiuso", run(goneSession, text: "a").count == 1)

        // Configurazione
        let (standard, noError) = Config.parse(Data(Config.template.utf8))
        check("modello di config.json uguale ai valori di partenza", noError == nil && standard == Config())
        let (custom, _) = Config.parse(Data(#"{"claude":{"provider":"api","api":{"key":" k ","maxTokens":"x"}},"online":{"lyrics":false}}"#.utf8))
        check("scelte dell'utente", custom.provider == "api" && custom.api.resolvedKey([:]) == "k" && !custom.lyrics && custom.songInfo)
        check("tipo sbagliato ignorato", custom.api.maxTokens == 4096)
        check("json rotto", Config.parse(Data("{".utf8)).error != nil)
        check("provider sconosciuto", Config.parse(Data(#"{"claude":{"provider":"boh"}}"#.utf8)).error != nil)
        check("chiave dall'ambiente", Config.API().resolvedKey(["ANTHROPIC_API_KEY": "e"]) == "e")

        // API: richiesta, righe ed errori
        check("senza chiave", ClaudeAPI.check(Config.API(), environment: [:]) == .noKey)
        var clear = Config.API()
        clear.key = "k"
        check("indirizzo sicuro", ClaudeAPI.check(clear) == nil)
        clear.baseUrl = "http://esempio.invalid"
        check("niente chiave in chiaro", ClaudeAPI.check(clear) != nil)
        let fast = ClaudeAPI.body(Config.API(), model: "claude-haiku-5-5", system: "s", messages: [])
        let careful = ClaudeAPI.body(Config.API(), model: "claude-sonnet-5-6", system: "s", messages: [])
        check("ragionamento spento solo dove si può", fast["thinking"] != nil && careful["thinking"] == nil)
        check("pezzo dall'API", ClaudeAPI.parse(#"data: {"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"ciao"}}"#) == .delta("ciao"))
        check("fine dall'API", ClaudeAPI.parse(#"data: {"type":"message_delta","delta":{"stop_reason":"end_turn"}}"#) == .stopped("end_turn"))
        check("altre righe", ClaudeAPI.parse("event: ping") == nil && ClaudeAPI.parse(#"data: {"type":"ping"}"#) == nil)
        check("chiave sbagliata", ClaudeAPI.problem(status: 401, type: nil, message: nil) == .badKey)

        // Conversazione completa con una finta API sul Mac
        if CommandLine.arguments.count > 2 {
            var api = Config.API()
            api.key = "chiave-finta"
            api.baseUrl = CommandLine.arguments[2]
            let talk = ClaudeAPISession(api: api, system: "s", model: "claude-haiku-5-5")
            check("API: prima risposta", run(talk, text: "a") == [.delta("messaggi: 1, "), .delta("chiave ok"), .done])
            check("API: ricorda la conversazione", run(talk, text: "b", image: Data([1])).first == .delta("messaggi: 3, "))
            api.key = "sbagliata"
            check("API: chiave rifiutata", run(ClaudeAPISession(api: api, system: "s", model: "m"), text: "a") == [.failed(.badKey)])
            api.baseUrl = "http://127.0.0.1:9"
            check("API: non raggiungibile", run(ClaudeAPISession(api: api, system: "s", model: "m"), text: "a").count == 1)
        }

        // Scorrimento del gobbo
        let start = Date(timeIntervalSince1970: 1000)
        var clock = ScrollClock()
        clock.limit = 500
        clock.setSpeed(10, at: start)
        clock.start(at: start)
        check("avanza", abs(clock.position(at: start.addingTimeInterval(3)) - 30) < 0.001)
        clock.setSpeed(20, at: start.addingTimeInterval(3))
        check("cambio velocità senza salti", abs(clock.position(at: start.addingTimeInterval(3)) - 30) < 0.001)
        check("poi più veloce", abs(clock.position(at: start.addingTimeInterval(4)) - 50) < 0.001)
        clock.stop(at: start.addingTimeInterval(4))
        check("fermo in pausa", abs(clock.position(at: start.addingTimeInterval(60)) - 50) < 0.001)
        clock.move(to: 9999, at: start)
        check("non oltre la fine", clock.position(at: start) == 500)
        clock.move(to: -5, at: start)
        check("non prima dell'inizio", clock.position(at: start) == 0)
        let words = Array(repeating: "parola", count: 130).joined(separator: " ")
        check("130 parole in un minuto", abs(ScrollClock.speed(height: 600, text: words, wordsPerMinute: 130) - 10) < 0.001)
        check("testo vuoto", ScrollClock.speed(height: 600, text: "  ", wordsPerMinute: 130) == 0)

        // Ritaglio dello schermo
        let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 3000, pixelsHigh: 2000, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        let shot = Capture.shrink(bitmap.representation(using: .png, properties: [:])!)
        check("ritaglio rimpicciolito", shot.map { max($0.preview.size.width, $0.preview.size.height) } == 1568)
        check("ritaglio in png", shot?.type == "image/png")
        check("dati non validi", Capture.shrink(Data([0, 1, 2])) == nil)

        print("prove superate:", passed, "fallite:", failed)
        exit(failed == 0 ? 0 : 1)
    }
}
