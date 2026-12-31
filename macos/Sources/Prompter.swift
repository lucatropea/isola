import AppKit
import SwiftUI

/// Il gobbo: testo, velocità e posizione.
@MainActor
final class PrompterModel: ObservableObject {
    @Published var text: String {
        didSet {
            guard text != oldValue else { return }
            UserDefaults.standard.set(text, forKey: "gobbo.testo")
            stop()
            clock.move(to: 0, at: Date())
            updateSpeed()
        }
    }
    @Published private(set) var wordsPerMinute: Double
    @Published private(set) var fontSize: Double
    @Published private(set) var clock = ScrollClock()
    @Published private(set) var countdown = 0

    private var textHeight = 0.0
    private var countdownTask: Task<Void, Never>?

    var playing: Bool { clock.isRunning || countdown > 0 }

    init() {
        let defaults = UserDefaults.standard
        text = defaults.string(forKey: "gobbo.testo") ?? ""
        let speed = defaults.double(forKey: "gobbo.parole")
        wordsPerMinute = speed > 0 ? speed : 130
        let size = defaults.double(forKey: "gobbo.dimensione")
        fontSize = size > 0 ? size : 22
    }

    /// La vista dice quanto è alto il testo impaginato.
    func measured(height: Double) {
        guard abs(height - textHeight) > 0.5 else { return }
        textHeight = height
        // Si ferma quando l'ultima riga è ancora in vista.
        clock.limit = max(0, height - fontSize * 1.4)
        updateSpeed()
    }

    func toggle() {
        playing ? stop() : play()
    }

    func play() {
        guard !playing, !text.isEmpty else { return }
        if clock.position(at: Date()) >= clock.limit - 0.5 { clock.move(to: 0, at: Date()) }
        guard clock.position(at: Date()) < 0.5 else {
            clock.start(at: Date())
            return
        }
        // Dall'inizio: tre secondi per guardare in camera.
        countdown = 3
        countdownTask = Task {
            while countdown > 0 {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if Task.isCancelled { return }
                countdown -= 1
            }
            clock.start(at: Date())
        }
    }

    func stop() {
        countdownTask?.cancel()
        countdown = 0
        clock.stop(at: Date())
    }

    func restart() {
        stop()
        clock.move(to: 0, at: Date())
    }

    func nudge(by points: Double) {
        let now = Date()
        clock.move(to: clock.position(at: now) + points, at: now)
    }

    func changeSpeed(by delta: Double) {
        wordsPerMinute = min(260, max(60, wordsPerMinute + delta))
        UserDefaults.standard.set(wordsPerMinute, forKey: "gobbo.parole")
        updateSpeed()
    }

    func changeSize(by delta: Double) {
        fontSize = min(34, max(16, fontSize + delta))
        UserDefaults.standard.set(fontSize, forKey: "gobbo.dimensione")
    }

    private func updateSpeed() {
        clock.setSpeed(
            ScrollClock.speed(height: textHeight, text: text, wordsPerMinute: wordsPerMinute), at: Date())
    }
}
