// Finto isola-media.exe: stesse righe in uscita, stessi comandi in entrata. Brani inventati.
const fs = require('node:fs')
const path = require('node:path')
const songs = process.env.FAKE_SONGS ? JSON.parse(fs.readFileSync(process.env.FAKE_SONGS, 'utf8')) : [
  { title: 'Notte di Prova', artist: 'Gli Inventati', album: 'Dischi Immaginari', duration: 200 },
  { title: 'Un Titolo Davvero Molto Lungo Che Non Sta Nella Riga', artist: 'Orchestra Finta', album: 'Prove', duration: 185 },
]
let index = 0, position = Number(process.env.FAKE_POSITION) || 42, playing = process.env.FAKE_PAUSED !== '1', at = Date.now(), silent = process.env.FAKE_SILENT === '1'
const out = (value) => process.stdout.write(JSON.stringify(value) + '\n')
const now = () => position + (playing ? (Date.now() - at) / 1000 : 0)
let artSent = -1
let clipboard = false, copies = 0
// Le prove cambiano il comportamento scrivendo in un file.
let hung = false
const control = () => {
  try { return JSON.parse(fs.readFileSync(process.env.FAKE_CONTROL, 'utf8')) } catch { return {} }
}
function state() {
  const wanted = control()
  if (wanted.hang) hung = true
  if (hung) return
  if (wanted.fullscreen) return out({ type: 'state', track: null, fullscreen: true, front: 'Chrome_WidgetWin_1' })
  if (silent || wanted.gone) return out({ type: 'state', track: null, fullscreen: false })
  const song = songs[index]
  // Come Spotify: la posizione "vera" è quella dell'ultimo aggiornamento (anchor, stamp).
  // Con `frozen` ripete sempre quella, senza aggiungere il tempo passato.
  const position_ = wanted.frozen ? position : now()
  out({ type: 'state', fullscreen: process.env.FAKE_FULLSCREEN === '1', track: { app: 'Spotify.exe', appName: 'Spotify', ...song, position: position_, anchor: position, stamp: at, playing, canSeek: true } })
  if (artSent !== index) {
    artSent = index
    out({ type: 'art', title: song.title, artist: song.artist, album: song.album, mime: 'image/png', data: fs.readFileSync(song.cover || path.join(__dirname, 'copertina.png')).toString('base64') })
  }
}
let buffer = ''
process.stdin.on('data', (data) => {
  buffer += data
  let end
  while ((end = buffer.indexOf('\n')) >= 0) {
    const [command, value] = buffer.slice(0, end).split(' ')
    buffer = buffer.slice(end + 1)
    if (process.env.FAKE_LOG) fs.appendFileSync(process.env.FAKE_LOG, `${command} ${value || ''}\n`)
    if (command === 'quit') process.exit(0)
    if (command === 'clipboard') { clipboard = value === '1'; continue }
    if (command === 'toggle') { position = now(); at = Date.now(); playing = !playing }
    if (command === 'next') { index = (index + 1) % songs.length; position = songs[index].from || 0; at = Date.now(); playing = true }
    if (command === 'prev') { position = 0; at = Date.now() }
    if (command === 'seek') {
      if (control().noSeek) out({ type: 'error', command: 'seek', message: 'seek: il player non ha obbedito' })
      else { position = Number(value); at = Date.now() }
    }
    state()
  }
})
process.stdin.on('end', () => process.exit(0))
setInterval(state, 500)
// { copied: n, private: true }: è come se qualcuno avesse copiato qualcosa.
setInterval(() => {
  const wanted = control()
  if (!wanted.copied || wanted.copied === copies) return
  copies = wanted.copied
  if (clipboard) out({ type: 'clipboard', private: !!wanted.private, files: false })
}, 300)
state()
