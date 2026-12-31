import Foundation

/// Il "motore" del gobbo: dove si trova il testo in un certo istante.
struct ScrollClock: Equatable {
    private(set) var base = 0.0
    private(set) var since: Date?
    /// Punti al secondo.
    private(set) var speed = 0.0
    var limit = 0.0

    var isRunning: Bool { since != nil }

    func position(at date: Date) -> Double {
        let moved = since.map { max(0, date.timeIntervalSince($0)) * speed } ?? 0
        return min(max(0, base + moved), max(0, limit))
    }

    mutating func start(at date: Date) {
        if since == nil { since = date }
    }

    mutating func stop(at date: Date) {
        base = position(at: date)
        since = nil
    }

    mutating func move(to value: Double, at date: Date) {
        base = min(max(0, value), max(0, limit))
        if since != nil { since = date }
    }

    /// Cambiare velocità non deve far saltare il testo.
    mutating func setSpeed(_ value: Double, at date: Date) {
        move(to: position(at: date), at: date)
        speed = value
    }

    /// Velocità con cui scorrere perché si leggano `wordsPerMinute` parole al minuto.
    static func speed(height: Double, text: String, wordsPerMinute: Double) -> Double {
        let words = wordCount(text)
        guard words > 0, wordsPerMinute > 0, height > 0 else { return 0 }
        return height / (Double(words) / wordsPerMinute * 60)
    }

    static func wordCount(_ text: String) -> Int {
        text.split(whereSeparator: \.isWhitespace).count
    }
}
