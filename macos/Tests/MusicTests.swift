import Foundation

var failures = 0
var checks = 0

func check(_ condition: Bool, _ name: String) {
    checks += 1
    if !condition {
        failures += 1
        print("FALLITO:", name)
    }
}

@main
enum MusicTests {
    static func main() {
        // LRC (righe inventate)
        let lines = LRC.parse("""
        [ar:prova]
        [00:06.50] uno
        [00:09,00] <00:09.10>due
        [00:12.00][00:30.00] ritornello
        [00:15.00]
        [00:16.00] ♪
        [00:20:50] tre
        """)
        check(lines.map(\.text) == ["", "uno", "due", "ritornello", "", "tre", "ritornello"], "righe LRC: \(lines.map(\.text))")
        check(lines.map(\.time) == [0, 6.5, 9, 12, 15, 20.5, 30], "tempi LRC: \(lines.map(\.time))")
        check(lines.map(\.id) == Array(0..<lines.count), "indici")
        check(LRC.activeIndex(lines, at: 0) == 0, "indice a 0")
        check(LRC.activeIndex(lines, at: 9) == 2, "indice su inizio riga")
        check(LRC.activeIndex(lines, at: 999) == 6, "indice finale")
        check(LRC.activeIndex([], at: 3) == -1, "lista vuota")
        check(LRC.parse("[offset:+500]\n[00:02.00] a").first?.time == 1.5, "offset")
        check(LRC.parse("[00:01.00][Coro] a").first?.text == "[Coro] a", "parentesi nel testo")

        // Titoli e artisti
        check(Matching.cleanTitle("Canzone - Remastered 2011") == "Canzone", "remaster")
        check(Matching.cleanTitle("Canzone - 2011 Remaster") == "Canzone", "remaster 2")
        check(Matching.cleanTitle("Canzone (feat. Tizio)") == "Canzone", "feat")
        check(Matching.cleanTitle("Canzone (with Caio) - Radio Edit") == "Canzone", "with + edit")
        check(Matching.cleanTitle("Canzone - Live") == "Canzone - Live", "live resta")
        check(Matching.cleanTitle("(Without You) Canzone") == "(Without You) Canzone", "without resta")
        check(Matching.sameTitle("ZITTI E BUONI", "Zitti e buoni"), "maiuscole")
        check(Matching.sameArtist("Måneskin", "Maneskin"), "accenti")
        check(Matching.sameArtist("Marco Mengoni", "Mengoni"), "nome parziale")
        check(!Matching.sameArtist("Queen", "Que"), "troppo corto")

        // Tonalità e Camelot
        check(SongInfo(bpm: 100, pitch: 9, mode: 0).keyName == "La minore", "La minore")
        check(SongInfo(bpm: 100, pitch: 9, mode: 0).camelot == "8A", "8A")
        check(SongInfo(bpm: 100, pitch: 0, mode: 1).camelot == "8B", "8B")
        check(SongInfo(bpm: 100, pitch: 1, mode: 0).camelot == "12A", "Do♯m 12A")
        check(SongInfo(bpm: 100, pitch: 7, mode: 1).camelot == "9B", "Sol 9B")
        check(SongInfo(bpm: 100, pitch: nil, mode: 1).keyName == nil, "senza tonalità")

        // Lettura di Spotify e Musica (con la virgola decimale italiana)
        let now = Date()
        let spotify = MusicScripts.parse("playing\nT\nA\nAl\n200040\n12,5\nhttps://x\nspotify:track:abc", player: .spotify, now: now)
        check(spotify?.duration == 200.04 && spotify?.position == 12.5 && spotify?.spotifyID == "abc", "Spotify")
        check(abs((spotify?.position(at: now.addingTimeInterval(2)) ?? 0) - 14.5) < 0.001, "posizione stimata")
        check(spotify?.position(at: now.addingTimeInterval(9999)) == 200.04, "non oltre la fine")
        let music = MusicScripts.parse("paused\nT\nA\nAl\n200,5\n3", player: .music, now: now)
        check(music?.duration == 200.5 && music?.isPlaying == false && music?.spotifyID == nil, "Musica")
        check(MusicScripts.parse("stopped", player: .music, now: now) == nil, "fermo")
        check(MusicScripts.seek(to: 12.345) == "set player position to (1235 / 100)" || MusicScripts.seek(to: 12.345) == "set player position to (1234 / 100)", "seek")
        check(Web.url("https://a.b/c", [("q", "x + y & z")])?.absoluteString == "https://a.b/c?q=x%20%2B%20y%20%26%20z", "indirizzo: \(Web.url("https://a.b/c", [("q", "x + y & z")])?.absoluteString ?? "")")

        print("\(checks - failures)/\(checks) controlli superati")
        exit(failures == 0 ? 0 : 1)
    }
}
