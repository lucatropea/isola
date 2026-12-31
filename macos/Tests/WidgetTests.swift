import AppKit
import SwiftUI

var passed = 0
var failed = 0
func check(_ name: String, _ condition: Bool) {
    if condition { passed += 1 } else { failed += 1; print("FALLITO:", name) }
}

/// Le app che macOS tiene in conto per non andare in stop.
func assertions() -> String {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
    process.arguments = ["-g", "assertions"]
    let pipe = Pipe()
    process.standardOutput = pipe
    try? process.run()
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return String(decoding: data, as: UTF8.self)
}

@main
enum WidgetTests {
    @MainActor
    static func main() {
        NSApplication.shared.setActivationPolicy(.prohibited)
        // Appunti e preferenze a parte: niente di quello che c'è sul Mac viene toccato.
        let board = NSPasteboard(name: NSPasteboard.Name("isola-prove-\(UUID().uuidString)"))
        let suite = "isola-prove-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer {
            board.releaseGlobally()
            defaults.removePersistentDomain(forName: suite)
        }
        board.clearContents()
        board.setString("copiato prima", forType: .string)

        let widgets = Widgets(pasteboard: board, defaults: defaults)
        func titles() -> [String] { widgets.clips.items.map(\.title) }
        func copy(_ text: String, extra: NSPasteboard.PasteboardType? = nil) {
            board.clearContents()
            board.setString(text, forType: .string)
            if let extra { board.setString("", forType: extra) }
            widgets.checkPasteboard()
        }
        widgets.checkPasteboard()
        check("accesi di partenza", widgets.coffee && widgets.clipboard && !widgets.awake)
        check("quello di prima non conta", titles().isEmpty)
        copy("uno")
        copy("due\n   righe")
        check("ultimi in cima, su una riga", titles() == ["due righe", "uno"])
        for type in Widgets.privateTypes { copy("segreto", extra: type) }
        copy("file.txt", extra: .fileURL)
        copy("   \n")
        check("privati, file e vuoti esclusi", titles() == ["due righe", "uno"])
        copy("uno")
        check("niente doppioni", titles() == ["uno", "due righe"])

        let picture = NSImage(size: NSSize(width: 40, height: 20), flipped: false) { rect in
            NSColor.systemOrange.setFill()
            rect.fill()
            return true
        }
        board.clearContents()
        board.setData(picture.tiffRepresentation!, forType: .tiff)
        widgets.checkPasteboard()
        check("immagine", titles().first?.hasPrefix("Immagine") == true && widgets.clips.items[0].thumbnail != nil)

        widgets.use(widgets.clips.items[2])
        check("un clic ricopia il testo intero", board.string(forType: .string) == "due\n   righe")
        check("e torna in cima", titles().first == "due righe" && titles().count == 3)
        widgets.use(widgets.clips.items.first { $0.thumbnail != nil }!)
        check("un clic ricopia l'immagine", board.data(forType: .png) != nil)
        widgets.remove(widgets.clips.items[0])
        check("si toglie una voce", titles().count == 2)

        var list = ClipList()
        for i in 0..<ClipList.images + 3 { list.add(.image(png: Data([UInt8(i)]), width: 1, height: 1)) }
        check("poche immagini", list.items.count == ClipList.images)
        for i in 0..<ClipList.limit + 5 { list.add(.text("voce \(i)")) }
        check("elenco limitato", list.items.count == ClipList.limit)

        // Caffè: lo chiedo a macOS.
        widgets.setAwake(true)
        let powered = assertions()
        check("macOS sa che deve restare sveglio\n\(powered)", widgets.awake && powered.contains(Widgets.assertionName))
        if let folder = CommandLine.arguments.dropFirst().first { pictures(folder, widgets) }
        widgets.setCoffee(false)
        check("widget spento: può dormire", !widgets.awake && !assertions().contains(Widgets.assertionName))

        widgets.setClipboard(false)
        copy("non lo deve vedere")
        check("appunti spenti: dimentica e non legge", titles().isEmpty)
        let again = Widgets(pasteboard: board, defaults: defaults)
        check("la scelta resta", !again.coffee && !again.clipboard)

        print("widget, prove superate:", passed, "fallite:", failed)
        exit(failed == 0 ? 0 : 1)
    }

    /// Immagini dell'isola aperta senza musica, per controllare l'aspetto.
    @MainActor
    static func pictures(_ folder: String, _ widgets: Widgets) {
        let view = VStack(spacing: 12) {
            HStack { Spacer(); WidgetButtons(widgets: widgets, accent: .orange) }
            ClipsView(widgets: widgets, accent: .orange).frame(height: 180)
        }
        .padding(24)
        .frame(width: 400, height: 260)
        .foregroundStyle(.white)
        .background(Color.black)
        .environment(\.colorScheme, .dark)
        let host = NSHostingView(rootView: view)
        host.frame = NSRect(x: 0, y: 0, width: 400, height: 260)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(1))
        guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        host.cacheDisplay(in: host.bounds, to: bitmap)
        try? bitmap.representation(using: .png, properties: [:])?
            .write(to: URL(fileURLWithPath: "\(folder)/widget.png"))
    }
}
