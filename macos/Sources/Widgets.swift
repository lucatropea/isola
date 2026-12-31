import AppKit
import IOKit.pwr_mgt
import SwiftUI

/// Una cosa copiata di recente.
struct Clip: Identifiable, Equatable {
    enum Content: Equatable {
        case text(String)
        case image(png: Data, width: Int, height: Int)
    }

    let id: Int
    let content: Content
    var thumbnail: NSImage?

    static func == (a: Clip, b: Clip) -> Bool { a.id == b.id }

    /// Una riga sola, per l'elenco.
    var title: String {
        switch content {
        case .text(let text):
            return String(text.prefix(600)).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        case .image(_, let width, let height):
            return "Immagine \(width) × \(height)"
        }
    }
}

/// Le ultime cose copiate. Restano solo in memoria: chiudendo Isola spariscono.
struct ClipList {
    static let limit = 20
    static let images = 5
    static let longest = 500_000

    private(set) var items: [Clip] = []
    private var last = 0

    /// Dà true se l'elenco è cambiato.
    @discardableResult
    mutating func add(_ content: Clip.Content, thumbnail: NSImage? = nil) -> Bool {
        if case .text(let text) = content,
           text.count > Self.longest || text.allSatisfy(\.isWhitespace) { return false }
        if items.first?.content == content { return false }
        // La stessa cosa copiata di nuovo torna in cima invece di ripetersi.
        if let index = items.firstIndex(where: { $0.content == content }) {
            items.insert(items.remove(at: index), at: 0)
            return true
        }
        last += 1
        items.insert(Clip(id: last, content: content, thumbnail: thumbnail), at: 0)
        // Le immagini pesano: ne tengo poche.
        var images = 0
        items = items.filter { clip in
            guard case .image = clip.content else { return true }
            images += 1
            return images <= Self.images
        }
        items = Array(items.prefix(Self.limit))
        return true
    }

    mutating func remove(_ id: Int) { items.removeAll { $0.id == id } }
    mutating func clear() { items = [] }
}

/// I pulsanti in più nella barra dell'isola, da accendere e spegnere dal menu.
@MainActor
final class Widgets: ObservableObject {
    @Published private(set) var coffee: Bool
    @Published private(set) var clipboard: Bool
    /// Il Mac resta sveglio finché non lo si toglie o si chiude Isola.
    @Published private(set) var awake = false
    @Published private(set) var clips = ClipList()
    @Published var showingClips = false
    /// macOS può chiedere il permesso per leggere gli appunti, e l'utente può negarlo.
    @Published private(set) var denied = false

    var clipsOpen: Bool { clipboard && showingClips }

    private let pasteboard: NSPasteboard
    private let defaults: UserDefaults
    private var seen: Int
    private var timer: Timer?
    private var assertion: IOPMAssertionID?

    init(pasteboard: NSPasteboard = .general, defaults: UserDefaults = .standard) {
        self.pasteboard = pasteboard
        self.defaults = defaults
        // Accesi finché non li spegni.
        coffee = defaults.object(forKey: "widget.coffee") as? Bool ?? true
        clipboard = defaults.object(forKey: "widget.clipboard") as? Bool ?? true
        // Conta quello che si copia da adesso in poi.
        seen = pasteboard.changeCount
    }

    func start() {
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in self?.checkPasteboard() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    // MARK: - Caffè

    func setCoffee(_ on: Bool) {
        coffee = on
        defaults.set(on, forKey: "widget.coffee")
        if !on { setAwake(false) }
    }

    func setAwake(_ on: Bool) {
        if on, assertion == nil {
            // Lo stesso che fa il comando caffeinate: con lo schermo acceso non va in stop neanche il Mac.
            var id = IOPMAssertionID(0)
            let result = IOPMAssertionCreateWithName(
                kIOPMAssertPreventUserIdleDisplaySleep as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
                Self.assertionName as CFString, &id)
            if result == kIOReturnSuccess { assertion = id }
        } else if !on, let id = assertion {
            IOPMAssertionRelease(id)
            assertion = nil
        }
        awake = assertion != nil
    }

    static let assertionName = "Isola coffee widget"

    // MARK: - Appunti

    func setClipboard(_ on: Bool) {
        clipboard = on
        defaults.set(on, forKey: "widget.clipboard")
        // Spento vuol dire anche dimenticare.
        clips.clear()
        showingClips = false
        denied = false
        seen = pasteboard.changeCount
    }

    func checkPasteboard() {
        guard clipboard, pasteboard.changeCount != seen else { return }
        seen = pasteboard.changeCount
        #if compiler(>=6.1)
        if #available(macOS 15.4, *) {
            denied = pasteboard.accessBehavior == .alwaysDeny
            if denied { return }
        }
        #endif
        guard let content = Self.read(pasteboard) else { return }
        var thumbnail: NSImage?
        if case .image(let png, _, _) = content { thumbnail = Self.thumbnail(png) }
        clips.add(content, thumbnail: thumbnail)
    }

    /// I gestori di password segnano così quello che copiano: non lo leggo nemmeno. Vedi nspasteboard.org
    static let privateTypes = ["ConcealedType", "TransientType", "AutoGeneratedType"]
        .map { NSPasteboard.PasteboardType("org.nspasteboard.\($0)") }

    static func read(_ pasteboard: NSPasteboard) -> Clip.Content? {
        let types = pasteboard.types ?? []
        guard !types.contains(where: privateTypes.contains), !types.contains(.fileURL) else { return nil }
        if let text = pasteboard.string(forType: .string), !text.isEmpty { return .text(text) }
        var png = pasteboard.data(forType: .png)
        if png == nil, let tiff = pasteboard.data(forType: .tiff) {
            png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:])
        }
        guard let png, let bitmap = NSBitmapImageRep(data: png) else { return nil }
        return .image(png: png, width: bitmap.pixelsWide, height: bitmap.pixelsHigh)
    }

    static func thumbnail(_ png: Data) -> NSImage? {
        guard let image = NSImage(data: png), image.size.width > 0, image.size.height > 0 else { return nil }
        let height: CGFloat = 48
        let size = NSSize(width: max(1, image.size.width * height / image.size.height), height: height)
        return NSImage(size: size, flipped: false) { rect in
            image.draw(in: rect)
            return true
        }
    }

    func use(_ clip: Clip) {
        pasteboard.clearContents()
        switch clip.content {
        case .text(let text): pasteboard.setString(text, forType: .string)
        case .image(let png, _, _): pasteboard.setData(png, forType: .png)
        }
        // L'ho scritto io: non serve rileggerlo.
        seen = pasteboard.changeCount
        clips.add(clip.content)
    }

    func remove(_ clip: Clip) { clips.remove(clip.id) }
    func clear() { clips.clear() }
}

/// I pulsanti nella barra in alto.
struct WidgetButtons: View {
    @ObservedObject var widgets: Widgets
    let accent: Color

    var body: some View {
        HStack(spacing: 2) {
            if widgets.coffee {
                HoverButton(
                    symbol: widgets.awake ? "cup.and.saucer.fill" : "cup.and.saucer", size: 11,
                    label: widgets.awake ? "Il Mac resta sveglio: clic per lasciarlo riposare" : "Tieni sveglio il Mac"
                ) { widgets.setAwake(!widgets.awake) }
                    .foregroundStyle(widgets.awake ? accent : .white.opacity(0.7))
            }
            if widgets.clipboard {
                HoverButton(symbol: "list.clipboard", size: 11, label: "Ultime cose copiate") {
                    withAnimation(Motion.content) { widgets.showingClips.toggle() }
                }
                .foregroundStyle(widgets.showingClips ? accent : .white.opacity(0.7))
            }
        }
    }
}

/// L'elenco delle cose copiate, al posto del testo della canzone.
struct ClipsView: View {
    @ObservedObject var widgets: Widgets
    let accent: Color
    @State private var copied: Int?

    var body: some View {
        if widgets.clips.items.isEmpty {
            VStack(spacing: 10) {
                Image(systemName: "list.clipboard").font(.system(size: 24))
                Text(widgets.denied
                     ? "Permetti a Isola di leggere gli appunti in Impostazioni, Privacy e sicurezza"
                     : "Quello che copi compare qui")
                    .font(.system(size: 13, weight: .semibold))
                    .multilineTextAlignment(.center)
            }
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(spacing: 4) {
                HStack {
                    Text("COPIATI DI RECENTE").font(.system(size: 9, weight: .bold)).foregroundStyle(.secondary)
                    Spacer()
                    Button { widgets.clear() } label: {
                        Text("Svuota")
                            .font(.system(size: 10, weight: .semibold))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(.white.opacity(0.1)))
                    }
                    .buttonStyle(PressStyle())
                }
                .padding(.leading, 8)
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 0) {
                        ForEach(widgets.clips.items) { clip in
                            ClipRow(clip: clip, accent: accent, copied: copied == clip.id) {
                                use(clip)
                            } remove: {
                                withAnimation(Motion.content) { widgets.remove(clip) }
                            }
                        }
                    }
                    .padding(.bottom, 10)
                }
            }
        }
    }

    private func use(_ clip: Clip) {
        withAnimation(Motion.content) {
            widgets.use(clip)
            copied = clip.id
        }
        Task {
            try? await Task.sleep(for: .seconds(1.3))
            if copied == clip.id { copied = nil }
        }
    }
}

struct ClipRow: View {
    let clip: Clip
    let accent: Color
    let copied: Bool
    let use: () -> Void
    let remove: () -> Void
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 0) {
            Button(action: use) {
                HStack(spacing: 9) {
                    ZStack {
                        Color.white.opacity(0.08)
                        if copied {
                            Image(systemName: "checkmark").font(.system(size: 11, weight: .bold))
                        } else if let thumbnail = clip.thumbnail {
                            Image(nsImage: thumbnail).resizable().scaledToFill()
                        } else {
                            Image(systemName: "doc.on.doc").font(.system(size: 10, weight: .medium))
                        }
                    }
                    .foregroundStyle(accent)
                    .frame(width: 24, height: 24)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    Text(copied ? "Copiato, ora incolla dove vuoi" : clip.title)
                        .font(.system(size: 12.5, weight: .medium))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 8)
                .frame(height: 32)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if hovering {
                HoverButton(symbol: "xmark", size: 8, label: "Togli dall'elenco", action: remove)
                    .padding(.trailing, 4)
            }
        }
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(.white.opacity(hovering ? 0.1 : 0)))
        .onHover { hovering = $0 }
    }
}
