import AppKit
import SwiftUI

/// Finestra del fumetto: riceve la tastiera senza togliere il primo piano all'app in uso.
final class AskPanel: NSPanel {
    var onEscape: (() -> Void)?

    override init(
        contentRect: NSRect, styleMask style: NSWindow.StyleMask,
        backing backingStoreType: NSWindow.BackingStoreType, defer flag: Bool
    ) {
        super.init(contentRect: contentRect, styleMask: style, backing: backingStoreType, defer: flag)
        isFloatingPanel = true
        level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 4)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
    }

    override var canBecomeKey: Bool { true }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown && event.keyCode == 53 {
            onEscape?()
            return
        }
        super.sendEvent(event)
    }

    // L'app non è "attiva", quindi copia e incolla vanno inoltrati a mano.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection([.command, .control, .option]) == .command {
            let actions: [String: Selector] = [
                "x": #selector(NSText.cut(_:)), "c": #selector(NSText.copy(_:)),
                "v": #selector(NSText.paste(_:)), "a": #selector(NSText.selectAll(_:)),
                "z": Selector(("undo:")),
            ]
            if let key = event.charactersIgnoringModifiers?.lowercased(), let action = actions[key],
               NSApp.sendAction(action, to: nil, from: self) {
                return true
            }
        }
        return super.performKeyEquivalent(with: event)
    }
}

@MainActor
final class AskController: NSObject {
    let model = AskModel()
    private let island: IslandModel
    private var capturing = false
    private var created: AskPanel?

    private let size = NSSize(width: AskView.width + 60, height: 560)

    init(island: IslandModel) {
        self.island = island
    }

    private var panel: AskPanel {
        if let created { return created }
        let panel = AskPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        let view = AskView(
            model: model, island: island,
            capture: { [weak self] in self?.captureAndAsk() },
            close: { [weak self] in self?.close() })
            .padding(30)
            .frame(width: size.width, height: size.height, alignment: .top)
        let hosting = FirstClickHostingView(rootView: view)
        hosting.sizingOptions = []
        panel.contentView = hosting
        panel.onEscape = { [weak self] in self?.close() }
        NotificationCenter.default.addObserver(
            self, selector: #selector(lostFocus), name: NSWindow.didResignKeyNotification, object: panel)
        created = panel
        return panel
    }

    /// Scorciatoia "chiedi": apre il fumetto accanto al puntatore, o lo chiude.
    func toggle() {
        if panel.isVisible && model.shown {
            close()
        } else {
            open(shot: nil)
        }
    }

    /// Scorciatoia "inquadra e chiedi": mirino, poi il fumetto con l'immagine.
    func captureAndAsk() {
        guard !capturing else { return }
        let wasOpen = panel.isVisible && model.shown
        guard Capture.allowed else {
            Capture.request()
            if !wasOpen { open(shot: nil) }
            model.report(.screenPermission)
            return
        }
        capturing = true
        panel.orderOut(nil)
        Task {
            let shot = await Capture.selection()
            capturing = false
            if wasOpen {
                if let shot { model.attach(shot) }
                show()
            } else if let shot {
                open(shot: shot)
            }
        }
    }

    func close() {
        model.shown = false
        model.close()
        Task {
            try? await Task.sleep(nanoseconds: 180_000_000)
            if !model.shown { panel.orderOut(nil) }
        }
    }

    private func open(shot: Shot?) {
        model.start(shot: shot)
        place(near: NSEvent.mouseLocation)
        show()
    }

    private func show() {
        panel.makeKeyAndOrderFront(nil)
        DispatchQueue.main.async { [model] in
            model.shown = true
            model.turn += 1
        }
        // La prima volta il campo può non esistere ancora: ci riprovo appena c'è,
        // così si può scrivere subito senza cliccare.
        Task {
            try? await Task.sleep(nanoseconds: 60_000_000)
            guard model.shown, let root = panel.contentView, let field = Self.textField(in: root) else { return }
            if field.currentEditor() == nil { panel.makeFirstResponder(field) }
        }
    }

    static func textField(in view: NSView) -> NSTextField? {
        if let field = view as? NSTextField, field.isEditable { return field }
        for child in view.subviews {
            if let found = textField(in: child) { return found }
        }
        return nil
    }

    /// Sotto e a destra del puntatore, restando tutto dentro lo schermo.
    private func place(near point: NSPoint) {
        let screen = NSScreen.screens.first { $0.frame.contains(point) } ?? NSScreen.screens[0]
        let area = screen.visibleFrame
        let x = min(max(point.x - 18, area.minX - 20), area.maxX - size.width + 20)
        let top = min(max(point.y + 18, area.minY + size.height - 90), area.maxY + 20)
        panel.setFrame(NSRect(x: x, y: top - size.height, width: size.width, height: size.height), display: true)
    }

    @objc private func lostFocus() {
        // Clic altrove: si chiude solo se non c'è niente da perdere.
        if model.shown && model.isEmpty && !capturing { close() }
    }
}
