import AppKit
import SwiftUI

enum Loadable<Value: Equatable>: Equatable {
    case loading
    case ready(Value)
    case missing
    case failed
}

@MainActor
final class IslandModel: NSObject, ObservableObject {
    @Published private(set) var expanded = false
    @Published private(set) var peeking = false
    /// In pausa da poco: l'isola resta compatta ancora un po'.
    @Published private(set) var lingering = false
    @Published private(set) var track: Track?
    @Published private(set) var artwork: NSImage?
    @Published private(set) var accent = Color.white
    @Published private(set) var lyrics: Loadable<Lyrics> = .missing
    @Published private(set) var info: Loadable<SongInfo> = .missing
    /// 0,5 · 1 · 2: l'analisi a volte conta il tempo doppio o dimezzato.
    @Published private(set) var tempoFactor = 1.0
    /// App per cui macOS ha negato il permesso di automazione.
    @Published private(set) var denied: Set<Player> = []
    @Published var scrubPosition: Double?
    @Published var pinned = false {
        didSet {
            if pinned != oldValue { pinChanged() }
        }
    }
    /// Il gobbo occupa l'isola al posto della musica.
    @Published private(set) var prompting = false
    let widgets = Widgets()
    var editPrompter: () -> Void = {}
    var closePrompter: () -> Void = {}
    @Published var notch = CGSize(width: 190, height: 32)
    @Published var hasNotch = false

    var bpm: Double? {
        if case .ready(let song) = info, let value = song.bpm { return value * tempoFactor }
        return nil
    }

    private var ticker: Timer?
    private var reading = false
    private var readAgain = false
    private var lastRead = Date.distantPast
    private var lastCommand = Date.distantPast
    private var pausedAt = Date.distantPast
    private var failures = 0
    private var pointerInside = false
    private var hoverTask: Task<Void, Never>?
    private var peekTask: Task<Void, Never>?
    private var artworkTask: Task<Void, Never>?
    private var detailsTask: Task<Void, Never>?
    private var lyricsCache: [String: Loadable<Lyrics>] = [:]
    private var infoCache: [String: Loadable<SongInfo>] = [:]

    func start() {
        // Spotify e Musica avvisano da soli quando cambia qualcosa.
        for player in Player.allCases {
            DistributedNotificationCenter.default().addObserver(
                self, selector: #selector(playerChanged),
                name: Notification.Name(player.changeNotification), object: nil,
                suspensionBehavior: .deliverImmediately)
        }
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        ticker = timer
        widgets.start()
        refresh()
    }

    @objc private func playerChanged() {
        refresh()
    }

    private func tick() {
        let now = Date()
        if lingering && now.timeIntervalSince(pausedAt) > 30 { lingering = false }
        // Aperta: una lettura al secondo, per tenere il testo a tempo.
        if now.timeIntervalSince(lastRead) >= (expanded ? 0.95 : 2.95) { refresh() }
    }

    // MARK: - Lettura del player

    func refresh() {
        guard !reading else {
            readAgain = true
            return
        }
        reading = true
        lastRead = Date()
        Task {
            let started = Date()
            var found: [Track] = []
            for player in Player.allCases where isAppRunning(player.rawValue) {
                let before = Date()
                let result = await Script.run(MusicScripts.read(player))
                let moment = before.addingTimeInterval(Date().timeIntervalSince(before) * 0.7)
                setDenied(player, result.notAuthorized)
                if let read = MusicScripts.parse(result.output, player: player, now: moment) {
                    found.append(read)
                    failures = 0
                } else if result.failed, !result.notAuthorized, failures < 3,
                          let current = track, current.player == player {
                    // Errore momentaneo (per esempio durante il cambio brano): tengo quello di prima.
                    failures += 1
                    found.append(current)
                }
            }
            // Una lettura partita prima di un comando è già superata.
            if started >= lastCommand {
                let choice = found.first { $0.isPlaying }
                    ?? found.first { $0.id == track?.id }
                    ?? found.first
                apply(choice)
            }
            reading = false
            if readAgain {
                readAgain = false
                refresh()
            }
        }
    }

    private func apply(_ read: Track?) {
        guard var new = read else {
            if track != nil { clearTrack() }
            return
        }
        if let old = track, old.id == new.id {
            if old.isPlaying && new.isPlaying {
                let predicted = old.position(at: new.readAt)
                let drift = new.position - predicted
                // Piccoli scarti sono rumore della lettura: li correggo un poco alla volta.
                if abs(drift) < 0.35 { new.position = predicted + drift * 0.25 }
            }
            updateLinger(wasPlaying: old.isPlaying, isPlaying: new.isPlaying)
            track = new
            return
        }

        track = new
        tempoFactor = 1
        scrubPosition = nil
        lingering = false
        if new.isPlaying && !expanded { peek(for: 4.5) }
        loadArtwork(new)
        loadDetails(new)
    }

    private func clearTrack() {
        peekTask?.cancel()
        artworkTask?.cancel()
        detailsTask?.cancel()
        track = nil
        artwork = nil
        accent = .white
        lyrics = .missing
        info = .missing
        peeking = false
        lingering = false
        scrubPosition = nil
    }

    private func updateLinger(wasPlaying: Bool, isPlaying: Bool) {
        if wasPlaying && !isPlaying {
            pausedAt = Date()
            lingering = true
        } else if isPlaying {
            lingering = false
        }
    }

    private func setDenied(_ player: Player, _ value: Bool) {
        if value && !denied.contains(player) {
            denied.insert(player)
        } else if !value && denied.contains(player) {
            denied.remove(player)
        }
    }

    // MARK: - Copertina, testo, BPM e tonalità

    private func loadArtwork(_ current: Track) {
        artworkTask?.cancel()
        artworkTask = Task {
            var image: NSImage?
            if current.player == .spotify {
                let address = current.artworkURL.replacingOccurrences(of: "http://", with: "https://")
                if address.hasPrefix("https://"), let url = URL(string: address),
                   let response = try? await URLSession.shared.data(from: url) {
                    image = NSImage(data: response.0)
                }
            } else {
                let path = NSTemporaryDirectory() + "isola-copertina"
                let result = await Script.run(MusicScripts.musicArtwork(writingTo: path))
                if result.output == "ok", let data = FileManager.default.contents(atPath: path) {
                    image = NSImage(data: data)
                }
            }
            guard !Task.isCancelled, track?.id == current.id else { return }
            artwork = image
            accent = image?.accentColor() ?? .white
        }
    }

    private func loadDetails(_ current: Track) {
        detailsTask?.cancel()
        guard current.isSong else {
            lyrics = .missing
            info = .missing
            return
        }
        lyrics = lyricsCache[current.id] ?? .loading
        info = infoCache[current.id] ?? .loading
        if lyricsCache[current.id] != nil && infoCache[current.id] != nil { return }

        detailsTask = Task {
            // Se si saltano brani in fretta, non interrogo i servizi per ognuno.
            try? await Task.sleep(nanoseconds: 350_000_000)
            if Task.isCancelled { return }
            async let text: Void = loadLyrics(current)
            async let numbers: Void = loadInfo(current)
            _ = await (text, numbers)
        }
    }

    private func loadLyrics(_ current: Track) async {
        guard lyricsCache[current.id] == nil else { return }
        let result: Loadable<Lyrics>
        do {
            if Config.load().config.lyrics, let value = try await LRCLib.lyrics(for: current) {
                result = .ready(value)
            } else {
                result = .missing
            }
        } catch {
            result = .failed
        }
        guard !Task.isCancelled, track?.id == current.id else { return }
        if result != .failed { lyricsCache[current.id] = result }
        lyrics = result
    }

    private func loadInfo(_ current: Track) async {
        guard infoCache[current.id] == nil else { return }
        let result: Loadable<SongInfo>
        do {
            if Config.load().config.songInfo, let value = try await ReccoBeats.info(for: current) {
                result = .ready(value)
            } else {
                result = .missing
            }
        } catch {
            result = .failed
        }
        guard !Task.isCancelled, track?.id == current.id else { return }
        if result != .failed { infoCache[current.id] = result }
        info = result
        // Lascio il tempo di leggere BPM e tonalità appena arrivano.
        if peeking { peek(for: 3.5) }
    }

    func retryDetails() {
        if let current = track { loadDetails(current) }
    }

    func cycleTempo() {
        guard case .ready(let song) = info, let value = song.bpm else { return }
        tempoFactor = tempoFactor == 1 ? (value >= 115 ? 0.5 : 2) : 1
    }

    // MARK: - Apertura e chiusura

    func setPrompting(_ value: Bool) {
        hoverTask?.cancel()
        peekTask?.cancel()
        peeking = false
        expanded = false
        pinned = false
        prompting = value
    }

    func hover(_ inside: Bool) {
        pointerInside = inside
        hoverTask?.cancel()
        if prompting { return }
        if !inside && (pinned || scrubPosition != nil) { return }
        if inside == expanded { return }
        hoverTask = Task {
            try? await Task.sleep(nanoseconds: inside ? 140_000_000 : 380_000_000)
            guard !Task.isCancelled else { return }
            setExpanded(inside)
        }
    }

    private func setExpanded(_ value: Bool) {
        guard value != expanded, !(value && prompting) else { return }
        expanded = value
        if value {
            peekTask?.cancel()
            peeking = false
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            refresh()
        }
    }

    private func pinChanged() {
        hoverTask?.cancel()
        if pinned {
            setExpanded(true)
        } else if !pointerInside {
            setExpanded(false)
        }
    }

    private func peek(for seconds: Double) {
        guard !prompting else { return }
        peekTask?.cancel()
        peeking = true
        peekTask = Task {
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard !Task.isCancelled else { return }
            peeking = false
        }
    }

    // MARK: - Comandi

    func playPause() {
        guard var current = track else { return }
        let now = Date()
        current.position = current.position(at: now)
        current.readAt = now
        current.isPlaying.toggle()
        updateLinger(wasPlaying: !current.isPlaying, isPlaying: current.isPlaying)
        track = current
        send("playpause", to: current.player)
    }

    func next() {
        if let player = track?.player { send("next track", to: player) }
    }

    func previous() {
        if let player = track?.player { send("previous track", to: player) }
    }

    func seek(to seconds: Double) {
        guard var current = track else { return }
        let target = max(0, min(seconds, current.duration))
        current.position = target
        current.readAt = Date()
        track = current
        send(MusicScripts.seek(to: target), to: current.player)
    }

    func endScrub(at seconds: Double) {
        seek(to: seconds)
        scrubPosition = nil
        if !pointerInside { hover(false) }
    }

    private func send(_ command: String, to player: Player) {
        guard isAppRunning(player.rawValue) else { return }
        lastCommand = Date()
        Task {
            _ = await Script.run(MusicScripts.command(command, for: player))
            lastCommand = Date()
            try? await Task.sleep(nanoseconds: 220_000_000)
            refresh()
        }
    }

    func open(_ player: Player) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: player.rawValue) else {
            NSSound.beep()
            return
        }
        NSWorkspace.shared.openApplication(
            at: url, configuration: NSWorkspace.OpenConfiguration(), completionHandler: nil)
    }

    func openPermissions() {
        let address = "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation"
        if let url = URL(string: address) {
            NSWorkspace.shared.open(url)
        }
    }
}
