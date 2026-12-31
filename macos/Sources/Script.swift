import AppKit

struct ScriptResult {
    let output: String
    let failed: Bool
    let notAuthorized: Bool
}

enum Script {
    /// Esegue AppleScript fuori dal thread principale: un'app bloccata non blocca l'isola.
    static func run(_ source: String) async -> ScriptResult {
        await withCheckedContinuation { (continuation: CheckedContinuation<ScriptResult, Never>) in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(returning: runNow(source))
            }
        }
    }

    private static func runNow(_ source: String) -> ScriptResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", source]
        let out = Pipe()
        let err = Pipe()
        process.standardOutput = out
        process.standardError = err
        do {
            try process.run()
        } catch {
            return ScriptResult(output: "", failed: true, notAuthorized: false)
        }
        let outData = out.fileHandleForReading.readDataToEndOfFile()
        let errData = err.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        let output = String(decoding: outData, as: UTF8.self).trimmingCharacters(in: .newlines)
        let errors = String(decoding: errData, as: UTF8.self)
        return ScriptResult(
            output: output,
            failed: process.terminationStatus != 0,
            notAuthorized: errors.contains("-1743"))
    }
}

/// Va controllato prima di ogni script, altrimenti AppleScript aprirebbe l'app.
func isAppRunning(_ bundleID: String) -> Bool {
    !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
}
