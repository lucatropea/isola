import Carbon.HIToolbox
import Foundation

/// Scorciatoie valide in tutto il Mac. Passano da Carbon: non serve il permesso di Accessibilità.
final class HotKey {
    private static var actions: [UInt32: () -> Void] = [:]
    private static var nextID: UInt32 = 1
    private static var installed = false

    private let id: UInt32
    private var reference: EventHotKeyRef?

    init?(_ keyCode: Int, modifiers: Int = controlKey | optionKey, action: @escaping () -> Void) {
        HotKey.install()
        id = HotKey.nextID
        HotKey.nextID += 1
        let status = RegisterEventHotKey(
            UInt32(keyCode), UInt32(modifiers), EventHotKeyID(signature: 0x49534F4C, id: id),
            GetApplicationEventTarget(), 0, &reference)
        guard status == noErr else { return nil }
        HotKey.actions[id] = action
    }

    func release() {
        if let reference { UnregisterEventHotKey(reference) }
        reference = nil
        HotKey.actions[id] = nil
    }

    private static func fire(_ id: UInt32) {
        DispatchQueue.main.async { actions[id]?() }
    }

    private static func install() {
        guard !installed else { return }
        installed = true
        var spec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ -> OSStatus in
            var pressed = EventHotKeyID()
            let status = GetEventParameter(
                event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                nil, MemoryLayout<EventHotKeyID>.size, nil, &pressed)
            if status == noErr { HotKey.fire(pressed.id) }
            return noErr
        }, 1, &spec, nil, nil)
    }
}
