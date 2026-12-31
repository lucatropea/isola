import AppKit
import Carbon.HIToolbox
import Combine
import ServiceManagement
import SwiftUI

@main
enum IsolaMain {
    @MainActor
    static func main() {
        // Se Claude si chiude mentre gli scrivo, niente crash.
        signal(SIGPIPE, SIG_IGN)
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    private let model = IslandModel()
    private lazy var panel = IslandPanel(
        contentRect: NSRect(x: 0, y: 0, width: 740, height: 300),
        styleMask: [.borderless, .nonactivatingPanel],
        backing: .buffered, defer: false)
    private var statusItem: NSStatusItem?
    private lazy var ask = AskController(island: model)
    private lazy var prompter = PrompterController(island: model, islandPanel: panel)
    private var keys: [HotKey] = []
    private var awakeWatch: AnyCancellable?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let hosting = FirstClickHostingView(
            rootView: IslandView(model: model, prompter: prompter.prompter).ignoresSafeArea())
        hosting.sizingOptions = []
        panel.contentView = hosting
        placePanel()
        panel.orderFrontRegardless()

        NotificationCenter.default.addObserver(
            self, selector: #selector(placePanel),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)

        makeMenu()
        makeEditMenu()
        // La nota diventa una tazzina finché il Mac resta sveglio.
        awakeWatch = model.widgets.$awake.sink { [weak self] awake in
            self?.statusItem?.button?.image = NSImage(
                systemSymbolName: awake ? "cup.and.saucer.fill" : "music.note",
                accessibilityDescription: awake ? "Isola, il Mac resta sveglio" : "Isola")
        }
        keys = [
            HotKey(kVK_ANSI_C) { [weak self] in self?.ask.toggle() },
            HotKey(kVK_ANSI_S) { [weak self] in self?.ask.captureAndAsk() },
            HotKey(kVK_ANSI_G) { [weak self] in self?.prompter.toggle() },
        ].compactMap { $0 }
        model.start()
    }

    /// Non si vede, ma senza questo copia e incolla non funzionano nella finestra del gobbo.
    private func makeEditMenu() {
        let edit = NSMenu(title: "Modifica")
        edit.addItem(withTitle: "Annulla", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Taglia", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copia", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Incolla", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Seleziona tutto", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let item = NSMenuItem()
        item.submenu = edit
        let main = NSMenu()
        main.addItem(item)
        NSApp.mainMenu = main
    }

    /// Sceglie lo schermo col notch; se non c'è (Mac mini, iMac) usa quello principale.
    @objc private func placePanel() {
        let notched = NSScreen.screens.first { $0.notchSize != nil }
        guard let screen = notched ?? NSScreen.screens.first else { return }

        if let notch = screen.notchSize {
            model.notch = notch
            model.hasNotch = true
        } else {
            let menuBar = screen.frame.maxY - screen.visibleFrame.maxY
            model.notch = CGSize(width: 120, height: max(24, menuBar))
            model.hasNotch = false
        }

        // Un po' di margine per l'ombra e il rimbalzo.
        let width = Layout.openWidth + 60
        let height = model.notch.height + Layout.openBody + 36
        let frame = NSRect(
            x: screen.frame.midX - width / 2, y: screen.frame.maxY - height,
            width: width, height: height)
        panel.setFrame(frame, display: true)
    }

    private func makeMenu() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "music.note", accessibilityDescription: "Isola")

        let menu = NSMenu()
        menu.addItem(shortcutItem("Chiedi a Claude", #selector(askClaude), "c"))
        menu.addItem(shortcutItem("Inquadra e chiedi", #selector(captureAndAsk), "s"))
        menu.addItem(shortcutItem("Gobbo", #selector(togglePrompter), "g"))
        menu.addItem(menuItem("Testo del gobbo…", #selector(editPrompter)))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(menuItem("Mostra o nascondi", #selector(togglePanel)))
        menu.addItem(menuItem("Tieni aperta", #selector(togglePin)))
        menu.addItem(menuItem("Tieni sveglio il Mac", #selector(toggleAwake)))
        let widgets = NSMenu()
        widgets.addItem(menuItem("Caffè (tieni sveglio il Mac)", #selector(toggleCoffee)))
        widgets.addItem(menuItem("Appunti (ultime cose copiate)", #selector(toggleClipboard)))
        let widgetsItem = NSMenuItem(title: "Widget", action: nil, keyEquivalent: "")
        widgetsItem.submenu = widgets
        menu.addItem(widgetsItem)
        let login = menuItem("Apri all'avvio del Mac", #selector(toggleLogin(_:)))
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)
        menu.addItem(menuItem("Permessi di automazione…", #selector(openPrivacy)))
        menu.addItem(menuItem("Configurazione (chiave API, modelli)…", #selector(openConfig)))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Esci", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))

        item.menu = menu
        statusItem = item
    }

    private func menuItem(_ title: String, _ action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    private func shortcutItem(_ title: String, _ action: Selector, _ key: String) -> NSMenuItem {
        let item = menuItem(title, action)
        item.keyEquivalent = key
        item.keyEquivalentModifierMask = [.control, .option]
        return item
    }

    @objc private func askClaude() {
        ask.toggle()
    }

    @objc private func captureAndAsk() {
        ask.captureAndAsk()
    }

    @objc private func togglePrompter() {
        prompter.toggle()
    }

    @objc private func editPrompter() {
        prompter.edit()
    }

    @objc private func togglePanel() {
        if panel.isVisible {
            panel.orderOut(nil)
        } else {
            panel.orderFrontRegardless()
        }
    }

    @objc private func togglePin() {
        model.pinned.toggle()
    }

    @objc private func toggleAwake() {
        model.widgets.setAwake(!model.widgets.awake)
    }

    @objc private func toggleCoffee() {
        model.widgets.setCoffee(!model.widgets.coffee)
    }

    @objc private func toggleClipboard() {
        model.widgets.setClipboard(!model.widgets.clipboard)
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if menuItem.action == #selector(togglePin) {
            menuItem.state = model.pinned ? .on : .off
        } else if menuItem.action == #selector(toggleAwake) {
            menuItem.state = model.widgets.awake ? .on : .off
            menuItem.isHidden = !model.widgets.coffee
        } else if menuItem.action == #selector(toggleCoffee) {
            menuItem.state = model.widgets.coffee ? .on : .off
        } else if menuItem.action == #selector(toggleClipboard) {
            menuItem.state = model.widgets.clipboard ? .on : .off
        }
        return true
    }

    @objc private func toggleLogin(_ sender: NSMenuItem) {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            NSSound.beep()
        }
        sender.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    @objc private func openConfig() {
        Config.open()
    }

    @objc private func openPrivacy() {
        model.openPermissions()
    }
}
