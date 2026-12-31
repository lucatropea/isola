# Isola

Una "Dynamic Island" per il Mac: musica con testo, BPM e tonalità, domande al volo
a Claude (anche su un pezzo di schermo) e un gobbo sotto la fotocamera.

## Installazione

Il modo più semplice: scarica `Isola-macOS.zip` dalla
[pagina delle versioni](https://github.com/lucatropea/isola/releases/latest), estrailo e sposta
`Isola.app` in Applicazioni. La prima volta macOS la blocca perché non è firmata con un account
Apple: vai in Impostazioni di Sistema, Privacy e sicurezza, e scegli **Apri comunque**.

Per compilarla dai sorgenti:

1. Apri **Terminale**.
2. Scrivi `cd ` (con lo spazio), trascina la cartella `macos` nella finestra e premi Invio.
3. Scrivi `bash build.sh` e premi Invio.

**Non usare `sudo`:** l'app partirebbe come se l'utente fosse "root" e non troverebbe
il tuo accesso a Claude.

L'app finisce in `~/Applications/Isola.app` (sostituisce la versione precedente)
e si apre da sola. Serve macOS 14 o successivo.

Se Terminale risponde `Operation not permitted`, vai in Impostazioni di Sistema,
Privacy e sicurezza, File e cartelle, e consenti a Terminale la cartella Download.

## Collegare Claude (una volta sola)

Isola usa il programma `claude` (Claude Code) che hai già sul Mac, con il tuo account.
Nel Terminale:

    claude update
    claude auth login

Il primo comando lo aggiorna, il secondo apre il browser per l'accesso.
Così Isola non vede e non salva password o chiavi.

In alternativa puoi usare una chiave API di Anthropic, che si paga a consumo: menu con la nota
musicale, **Configurazione**, metti `"provider": "api"` e la chiave in `"key"`, poi salva.
Il file è in chiaro: non condividerlo. Tutte le opzioni sono nella
[guida](https://github.com/lucatropea/isola/blob/main/docs/CONFIGURATION.md).

## Scorciatoie

⌃ è il tasto Control, ⌥ è il tasto Option. Valgono in qualsiasi app.

| Tasti | Cosa fa |
|---|---|
| ⌃⌥C | Chiedi a Claude (fumetto accanto al puntatore) |
| ⌃⌥S | Inquadra un pezzo di schermo e chiedi |
| ⌃⌥G | Apre o chiude il gobbo |
| ⌃⌥P | Gobbo: scorri o pausa |
| ⌃⌥↑ e ⌃⌥↓ | Gobbo: più veloce o più lento |

Le ultime due righe funzionano solo col gobbo aperto. Le stesse voci sono nel menu
con la nota musicale.

## Chiedi a Claude

Premi ⌃⌥C, scrivi, premi Invio. La risposta compare mentre viene scritta, e puoi
fare altre domande di seguito. **Esc** o di nuovo ⌃⌥C per chiudere.

Con ⌃⌥S disegni un rettangolo sullo schermo: poi scrivi la domanda oppure tocca
Spiegami, Traduci, Riassumi o Che errore è?. Il pulsante col mirino dentro il
fumetto fa la stessa cosa.

In basso a sinistra scegli **Veloce** o **Preciso**. Cliccando altrove il fumetto si
chiude solo se non hai ancora scritto niente.

**Permesso per lo schermo.** La prima volta che usi ⌃⌥S, attiva Isola in
Impostazioni di Sistema, Privacy e sicurezza, Registrazione schermo e audio di
sistema, poi esci da Isola e riaprila. Se dopo una ricompilazione lo richiede ancora:

    tccutil reset ScreenCapture local.isola.app

**Cosa viene inviato.** La domanda e, se c'è, il ritaglio: solo quando premi Invio
o tocchi un suggerimento. Il file del ritaglio viene cancellato subito. Claude parte
senza strumenti: può rispondere, ma non può toccare il Mac. I messaggi contano nei
limiti del tuo piano Claude. Isola non salva le conversazioni.

## Gobbo

Premi ⌃⌥G. La prima volta si apre la finestra del testo: scrivilo, incollalo, oppure
dì di cosa parli e Claude prepara la scaletta. Poi **Avvia il gobbo**.

- Il testo sta sotto la fotocamera, così gli occhi restano in alto.
- Parte con un conto alla rovescia di tre secondi.
- Clic sul testo: pausa e ripresa. Due dita o rotella: ti sposti.
- Velocità in parole al minuto, due misure di carattere, matita per cambiare il testo.

Il gobbo è una finestra come le altre: **potrebbe vedersi** se condividi o registri
tutto lo schermo. Prova prima.

Col gobbo aperto la parte musica resta chiusa.

## Musica

- **Mouse sul notch:** si apre. Spostalo via e si richiude.
- **Puntina** in alto a destra: la tiene aperta.
- **Barra di avanzamento:** trascinala per spostarti nel brano.
- **Testo:** clicca una riga per saltare in quel punto.
- **BPM:** se sembrano il doppio o la metà di quelli giusti, cliccaci sopra.
- **Tonalità:** sotto c'è il codice Camelot, utile per mixare (per esempio 8A).

Alla prima richiesta clicca **Consenti** per Spotify e per Musica. Se hai negato per
sbaglio: menu con la nota musicale, "Permessi di automazione".

BPM e tonalità arrivano da [ReccoBeats](https://reccobeats.com) (stime, non dati
ufficiali), i testi da [LRCLIB](https://lrclib.net). Non per tutte le canzoni ci sono.
A questi servizi viene inviato solo il brano in ascolto (codice o titolo, artista,
album, durata) e, come ogni sito, vedono il tuo indirizzo IP.

## Widget

Nella barra dell'isola aperta ci sono due pulsanti:

- **Tazzina:** il Mac resta sveglio, schermo compreso, finché non la riclicchi o chiudi Isola.
  Con il coperchio chiuso il portatile va comunque in stop.
- **Appunti:** gli ultimi 20 testi e immagini copiati; un clic li ricopia. Restano solo in memoria
  e quello che i gestori di password segnano come privato è escluso.

Si accendono e si spengono dal menu con la nota musicale, alla voce **Widget**. Se macOS chiede
il permesso di leggere gli appunti da altre app, scegli di consentirlo.

## Disinstallare

Esci dal menu con la nota musicale e sposta `~/Applications/Isola.app` nel Cestino.

## Dove modificare

| Cosa | File |
|---|---|
| Scorciatoie | `Sources/App.swift`, `Sources/Prompter*.swift` |
| Fumetto | `Sources/AskView.swift` |
| Come risponde Claude | `Sources/AskModel.swift` |
| Gobbo | `Sources/PrompterView.swift`, `Sources/Prompter.swift` |
| Dimensioni e forma | `Sources/IslandView.swift` |
| Morbidezza delle animazioni | `Sources/Motion.swift` |
| Lettore e testo | `Sources/PlayerView.swift`, `Sources/LyricsView.swift` |
