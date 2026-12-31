import Foundation

enum Player: String, CaseIterable {
    case spotify = "com.spotify.client"
    case music = "com.apple.Music"

    var name: String { self == .spotify ? "Spotify" : "Musica" }

    /// Notifica che l'app manda quando cambia brano o stato.
    var changeNotification: String {
        self == .spotify ? "com.spotify.client.PlaybackStateChanged" : "com.apple.Music.playerInfo"
    }
}

struct Track: Equatable {
    let player: Player
    let title: String
    let artist: String
    let album: String
    let duration: Double
    let artworkURL: String
    /// Codice di Spotify ("spotify:track:…"), vuoto per Musica.
    let uri: String
    var position: Double
    var isPlaying: Bool
    var readAt: Date

    var id: String { "\(player.rawValue)|\(title)|\(artist)|\(album)" }

    var spotifyID: String? {
        let prefix = "spotify:track:"
        return uri.hasPrefix(prefix) ? String(uri.dropFirst(prefix.count)) : nil
    }

    /// Pubblicità e podcast non hanno testo né BPM.
    var isSong: Bool {
        !uri.hasPrefix("spotify:ad:") && !uri.hasPrefix("spotify:episode:")
    }

    /// Posizione stimata tra una lettura e l'altra.
    func position(at date: Date) -> Double {
        let elapsed = isPlaying ? max(0, date.timeIntervalSince(readAt)) : 0
        let value = max(0, position + elapsed)
        return duration > 0 ? min(duration, value) : value
    }
}

enum MusicScripts {
    static func read(_ player: Player) -> String {
        let extra = player == .spotify ? "(artwork url of t) & linefeed & (id of t)" : "\"\""
        return """
        tell application id "\(player.rawValue)"
            set s to player state as string
            if s is "stopped" then return "stopped"
            set t to current track
            return s & linefeed & (name of t) & linefeed & (artist of t) & linefeed & (album of t) & linefeed & (duration of t) & linefeed & (player position) & linefeed & \(extra)
        end tell
        """
    }

    static func command(_ command: String, for player: Player) -> String {
        "tell application id \"\(player.rawValue)\" to \(command)"
    }

    /// Frazione tra interi: così AppleScript non dipende dalla virgola o dal punto decimale.
    static func seek(to seconds: Double) -> String {
        "set player position to (\(Int((max(0, seconds) * 100).rounded())) / 100)"
    }

    /// Musica non dà un indirizzo della copertina: la salvo in un file temporaneo.
    static func musicArtwork(writingTo path: String) -> String {
        """
        tell application id "com.apple.Music"
            if (count of artworks of current track) is 0 then return "none"
            set d to raw data of artwork 1 of current track
        end tell
        set f to open for access (POSIX file "\(path)") with write permission
        try
            set eof f to 0
            write d to f
        end try
        close access f
        return "ok"
        """
    }

    static func parse(_ output: String, player: Player, now: Date) -> Track? {
        let fields = output.components(separatedBy: "\n")
        guard fields.count >= 6, fields[0] != "stopped" else { return nil }
        // Spotify dà la durata in millisecondi, Musica in secondi.
        let scale: Double = player == .spotify ? 1000 : 1
        return Track(
            player: player,
            title: fields[1],
            artist: fields[2],
            album: fields[3],
            duration: number(fields[4]) / scale,
            artworkURL: fields.count > 6 ? fields[6] : "",
            uri: fields.count > 7 ? fields[7] : "",
            position: number(fields[5]),
            isPlaying: fields[0] == "playing",
            readAt: now)
    }

    // Con il Mac in italiano AppleScript scrive i decimali con la virgola.
    private static func number(_ text: String) -> Double {
        Double(text.replacingOccurrences(of: ",", with: ".")) ?? 0
    }
}
