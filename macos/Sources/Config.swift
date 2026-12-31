import AppKit

/// Le scelte che si cambiano a mano: ~/Library/Application Support/Isola/config.json.
/// Stesso formato della versione Windows. Si rilegge a ogni domanda, senza riavviare Isola.
struct Config: Equatable {
    struct API: Equatable {
        var key = ""
        var keyEnv = "ANTHROPIC_API_KEY"
        var baseUrl = "https://api.anthropic.com"
        var fastModel = "claude-haiku-5-5"
        var preciseModel = "claude-sonnet-5-6"
        var effort = "low"
        var maxTokens = 4096

        /// Prima la chiave del file, poi la variabile d'ambiente.
        func resolvedKey(_ environment: [String: String] = ProcessInfo.processInfo.environment) -> String {
            let value = key.isEmpty ? (environment[keyEnv] ?? "") : key
            return value.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    var provider = "claude-code"
    var codeFastModel = "haiku"
    var codePreciseModel = "sonnet"
    var api = API()
    var lyrics = true
    var songInfo = true

    static var file: URL { ClaudeCLI.folder().appendingPathComponent("config.json") }

    /// Con un file illeggibile valgono i valori di partenza, e `error` dice perché.
    static func load(_ file: URL = Config.file) -> (config: Config, error: String?) {
        guard FileManager.default.fileExists(atPath: file.path) else { return (Config(), nil) }
        guard let data = try? Data(contentsOf: file) else { return (Config(), "non riesco a leggere il file") }
        return parse(data)
    }

    static func parse(_ data: Data) -> (config: Config, error: String?) {
        var config = Config()
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return (config, "il JSON non è valido")
        }
        func set<Value>(_ target: inout Value, _ object: [String: Any]?, _ name: String) {
            if let value = object?[name] as? Value { target = value }
        }
        let claude = root["claude"] as? [String: Any]
        set(&config.provider, claude, "provider")
        let code = claude?["claudeCode"] as? [String: Any]
        set(&config.codeFastModel, code, "fastModel")
        set(&config.codePreciseModel, code, "preciseModel")
        let api = claude?["api"] as? [String: Any]
        set(&config.api.key, api, "key")
        set(&config.api.keyEnv, api, "keyEnv")
        set(&config.api.baseUrl, api, "baseUrl")
        set(&config.api.fastModel, api, "fastModel")
        set(&config.api.preciseModel, api, "preciseModel")
        set(&config.api.effort, api, "effort")
        set(&config.api.maxTokens, api, "maxTokens")
        let online = root["online"] as? [String: Any]
        set(&config.lyrics, online, "lyrics")
        set(&config.songInfo, online, "songInfo")
        guard ["claude-code", "api"].contains(config.provider) else {
            return (config, "provider sconosciuto: \"\(config.provider)\"")
        }
        return (config, nil)
    }

    static let template = """
    {
      "claude": {
        "provider": "claude-code",
        "claudeCode": {
          "fastModel": "haiku",
          "preciseModel": "sonnet"
        },
        "api": {
          "key": "",
          "keyEnv": "ANTHROPIC_API_KEY",
          "baseUrl": "https://api.anthropic.com",
          "fastModel": "claude-haiku-5-5",
          "preciseModel": "claude-sonnet-5-6",
          "effort": "low",
          "maxTokens": 4096
        }
      },
      "online": {
        "lyrics": true,
        "songInfo": true
      }
    }

    """

    /// Crea il file la prima volta e lo apre in TextEdit.
    static func open() {
        let file = Config.file
        if !FileManager.default.fileExists(atPath: file.path) {
            // Può contenere la chiave: lo legge solo l'utente.
            FileManager.default.createFile(
                atPath: file.path, contents: Data(template.utf8), attributes: [.posixPermissions: 0o600])
        }
        NSWorkspace.shared.open(
            [file], withApplicationAt: URL(fileURLWithPath: "/System/Applications/TextEdit.app"),
            configuration: NSWorkspace.OpenConfiguration())
    }
}
