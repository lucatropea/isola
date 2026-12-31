'use strict'
// Prove delle parti senza finestre. Testi e risposte sono inventati.
const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs')
const os = require('node:os')
const path = require('node:path')
const S = require('../app/src/shared')
const services = require('../app/src/services')
const claude = require('../app/src/claude')

test('titoli ripuliti e brani riconosciuti', () => {
  assert.ok(S.sameTitle('Notte di Prova - Remastered 2011', 'Notte di Prova'))
  assert.ok(S.sameArtist('Gli Inventati feat. Qualcuno', 'gli inventati'))
  const apple = S.tidyTrack({ app: 'AppleInc.AppleMusicWin_x!App', title: 'Notte', artist: 'Gli Inventati — Dischi', album: '' })
  assert.equal(apple.artist, 'Gli Inventati')
  assert.equal(apple.album, 'Dischi')
})

test('tempo, tonalità e Camelot', () => {
  assert.equal(S.formatClock(75), '1:15')
  assert.equal(S.keyName({ pitch: 9, mode: 0 }), 'La minore')
  assert.equal(S.camelot({ pitch: 9, mode: 0 }), '8A')
  assert.equal(S.camelot({ pitch: 0, mode: 1 }), '8B')
  assert.equal(S.positionAt({ position: 10, playing: true, duration: 100, readAt: 1000 }, 3000), 12)
  assert.equal(S.positionAt({ position: 10, playing: false, duration: 100, readAt: 1000 }, 3000), 10)
})

test('testo sincronizzato', () => {
  const lines = S.parseLRC('[00:05.00]riga finta uno\n[00:09.50]riga finta due\n[ar:nessuno]')
  // Il primo verso arriva dopo più di 4 secondi: davanti ci sono i puntini dell'intro.
  assert.deepEqual(lines.map((l) => l.time), [0, 5, 9.5])
  assert.equal(S.activeLine(lines, 2), 0)
  assert.equal(S.activeLine(lines, 9.6), 2)
})

test('risposte: codice, grassetto e collegamenti solo come testo', () => {
  const blocks = S.splitAnswer('prima\n```sh\nls\n```\ndopo')
  assert.deepEqual(blocks.map((b) => [b.code, b.text]), [[false, 'prima'], [true, 'ls'], [false, 'dopo']])
  const pieces = S.inlineStyles('vai **qui** su [sito](https://esempio.invalid) con `x`')
  assert.equal(pieces.map((p) => p.text).join(''), 'vai qui su sito (https://esempio.invalid) con x')
  assert.equal(pieces.find((p) => p.text === 'qui').style, 'bold')
})

test('scorrimento del gobbo', () => {
  const clock = new S.ScrollClock()
  clock.limit = 100
  clock.setSpeed(10, 0)
  clock.start(0)
  assert.equal(clock.position(3000), 30)
  clock.stop(3000)
  assert.equal(clock.position(9000), 30)
  clock.move(500, 9000)
  assert.equal(clock.position(9000), 100)
})

const answer = (status, body) => ({ status, ok: status >= 200 && status < 300, json: async () => body, headers: { get: () => null } })

test('testi: corrispondenza esatta, ricerca e niente', async () => {
  const track = { title: 'Notte di Prova', artist: 'Gli Inventati', album: 'Dischi', duration: 200 }
  const exact = await services.lyrics(track, async () => answer(200, { syncedLyrics: '[00:01.00]riga finta', duration: 200, trackName: 'Notte di Prova', artistName: 'Gli Inventati' }))
  assert.equal(exact.kind, 'synced')
  const none = await services.lyrics(track, async (url) => (String(url).includes('/search') ? answer(200, []) : answer(404, {})))
  assert.equal(none, null)
  await assert.rejects(services.lyrics(track, async () => answer(500, {})))
})

test('claude si trova nei posti di Windows', () => {
  const env = { USERPROFILE: 'C:\\Users\\prova', PATH: 'C:\\altro' }
  const here = 'C:\\Users\\prova\\.local\\bin\\claude.exe'
  assert.equal(claude.find(env, (p) => p === here, 'win32'), here)
  assert.equal(claude.find(env, () => false, 'win32'), null)
})

test('claude senza strumenti, righe lette, accesso riconosciuto', () => {
  const args = claude.args('sistema', 'haiku')
  assert.equal(args[args.indexOf('--tools') + 1], '')
  assert.ok(args.includes('--strict-mcp-config'))
  assert.deepEqual(claude.parseLine('{"type":"stream_event","event":{"type":"content_block_delta","delta":{"type":"text_delta","text":"ciao"}}}'), { delta: 'ciao' })
  assert.equal(claude.parseLine('non json'), null)
  assert.equal(claude.classify('Invalid API key · Please run /login').kind, 'notLoggedIn')
  assert.equal(claude.classify('boh').kind, 'other')
})

test('un brano sparito un istante non azzera niente', () => {
  const media = Object.assign(new (require('node:events'))(), { send() {} })
  const { Music } = require('../app/src/music')
  const music = new Music(media, { lyrics: async () => null, songInfo: async () => null }, 10_000)
  const track = { app: 'Spotify.exe', appName: 'Spotify', title: 'Notte', artist: 'Gli Inventati', album: 'D', duration: 100, position: 1, playing: true }
  music.receive({ type: 'state', track }, 1000)
  music.receive({ type: 'state', track: null }, 1500)
  music.receive({ type: 'state', track: null }, 3500)
  assert.equal(music.track.title, 'Notte')
  music.receive({ type: 'state', track: { ...track, title: 'Alba' } }, 3900)
  assert.equal(music.track.title, 'Alba')
  music.receive({ type: 'state', track: null }, 5000)
  assert.equal(music.track.title, 'Alba')
  music.receive({ type: 'state', track: null }, 7600)
  assert.equal(music.track, null)
  clearTimeout(music.timer)
})

test('posizione ripetuta, ripartenza, pausa e salto rifiutato', () => {
  const media = Object.assign(new (require('node:events'))(), { send: () => {} })
  const { Music } = require('../app/src/music')
  const music = new Music(media, { lyrics: async () => null, songInfo: async () => null }, 10_000)
  const read = (now, anchor, stamp, playing = true, position = anchor) => music.receive({
    type: 'state',
    track: { app: 'Spotify.exe', title: 'Brano Finto', artist: 'Nessuno', album: '', duration: 200, position, playing, anchor, stamp, canSeek: true },
  }, now)
  const at = (now) => S.positionAt(music.track, now)
  read(1000, 30, 1)
  read(4000, 30, 1)
  assert.equal(at(4000), 33, 'stessa lettura: conta da dove era')
  read(5000, 30, 2)
  assert.equal(at(5000), 34, 'ora nuova ma stessa posizione vecchia')
  read(6000, 30, 2, false)
  assert.equal(at(9000), 35, 'pausa senza aggiornare la posizione: non torna indietro')
  read(10_000, 30, 2, true)
  assert.equal(at(12_000), 37, 'riprende da dove era')
  read(13_000, 0, 3)
  assert.equal(at(13_000), 0, 'il brano ricomincia da capo')
  read(14_000, 80, 4)
  assert.equal(at(14_000), 80, 'salto fatto nel player')
  music.seek(150, 15_000)
  media.emit('message', { type: 'error', command: 'seek' })
  read(15_200, 80, 4, true, 81.2)
  assert.equal(at(15_200), 81.2, 'salto rifiutato: vale quello che dice il player')
})

const config = require('../app/src/config')
const api = require('../app/src/claude-api')

test('config.json: valori di partenza, scelte dell\'utente, errori', () => {
  const folder = fs.mkdtempSync(path.join(os.tmpdir(), 'isola-config-'))
  const file = path.join(folder, 'config.json')
  assert.deepEqual(config.load(file), { config: config.DEFAULTS, error: null })
  config.create(file)
  assert.deepEqual(config.load(file), { config: config.DEFAULTS, error: null })

  const write = (text) => fs.writeFileSync(file, text)
  write('\uFEFF{"claude":{"provider":"api","api":{"key":"x","maxTokens":"tanti"}},"online":{"lyrics":false},"ignoto":1}')
  const { config: mine, error } = config.load(file)
  assert.equal(error, null)
  assert.equal(mine.claude.provider, 'api')
  assert.equal(mine.claude.api.maxTokens, 4096)
  assert.equal(mine.online.lyrics, false)
  assert.equal(mine.ignoto, undefined)
  config.create(file)
  assert.equal(config.load(file).config.claude.provider, 'api', 'non riscrive un file che c\'è già')

  write('{"claude":{"api":{"key":"segreta"')
  const broken = config.load(file)
  assert.ok(broken.error && !broken.error.includes('segreta'))
  write('{"claude":{"provider":"boh"}}')
  assert.match(config.load(file).error, /boh/)
})

test('config.example.json è uguale ai valori di partenza', () => {
  const example = JSON.parse(fs.readFileSync(path.join(__dirname, '../../config.example.json'), 'utf8'))
  assert.deepEqual(example, config.DEFAULTS)
})

test('chiave API: file, ambiente, indirizzo sicuro', () => {
  const base = config.DEFAULTS.claude.api
  assert.equal(api.check(base, {}).kind, 'noKey')
  assert.equal(api.check(base, { ANTHROPIC_API_KEY: 'e' }), null)
  assert.equal(config.apiKey({ ...base, key: 'f' }, { ANTHROPIC_API_KEY: 'e' }), 'f')
  assert.equal(api.check({ ...base, key: 'f', baseUrl: 'http://esempio.invalid' }, {}).kind, 'other')
  assert.equal(api.requestBody(base, 'claude-haiku-5-5', 's', []).thinking.type, 'disabled')
  assert.equal(api.requestBody(base, 'claude-sonnet-5-6', 's', []).thinking, undefined)
})

test('conversazione con l\'API: pezzi, memoria, immagine, errori', async () => {
  const server = await require('../../test-support/fake-api').start()
  const settings = { ...config.DEFAULTS.claude.api, key: 'chiave-finta', baseUrl: `${server.url}/` }
  const talk = (session, text, image) => new Promise((resolve) => {
    const events = []
    session.send(text, image, (event) => {
      events.push(event)
      if (event.done || event.failed) resolve(events)
    })
  })
  const text = (events) => events.map((e) => e.delta || '').join('')
  try {
    const session = new api.ApiSession(settings, 'sistema', 'claude-haiku-5-5')
    assert.equal(text(await talk(session, 'uno')), 'messaggi: 1, chiave ok')
    assert.equal(text(await talk(session, 'due', { type: 'image/png', data: 'AA==' })), 'messaggi: 3, chiave ok')
    assert.equal(server.last.system, 'sistema')
    assert.equal(server.last.messages[1].role, 'assistant')
    assert.equal(server.last.messages[2].content[0].source.media_type, 'image/png')
    assert.match((await talk(session, 'rifiuta')).at(-1).failed.message, /sovraccarica/)
    assert.match((await talk(session, 'interrompi')).at(-1).failed.message, /interrotta/)
    assert.match((await talk(session, 'vietato')).at(-1).failed.message, /non rispondere/)
    // Dopo un errore la conversazione resta quella buona.
    assert.equal(text(await talk(session, 'tre')), 'messaggi: 5, chiave ok')
    const wrong = new api.ApiSession({ ...settings, key: 'altra' }, 's', 'm')
    assert.deepEqual(await talk(wrong, 'uno'), [{ failed: { kind: 'badKey' } }])
  } finally {
    server.close()
  }
  const away = new api.ApiSession({ ...settings, baseUrl: 'http://127.0.0.1:9' }, 's', 'm')
  assert.match((await talk(away, 'uno')).at(-1).failed.message, /raggiungere/)
})

test('appunti: ordine, doppioni, limiti, anteprima', () => {
  const { Clips, LIMIT, IMAGES } = require('../app/src/clips')
  const clips = new Clips()
  const texts = () => clips.view().map((item) => item.text)
  assert.equal(clips.add({ text: '  \n ' }), false, 'il vuoto non conta')
  clips.add({ text: 'uno' })
  clips.add({ text: 'due\n  righe' })
  assert.equal(clips.add({ text: 'due\n  righe' }), false)
  assert.deepEqual(texts(), ['due righe', 'uno'])
  const first = clips.view()[1].id
  clips.add({ text: 'uno' })
  assert.deepEqual(texts(), ['uno', 'due righe'], 'la stessa cosa torna in cima')
  assert.equal(clips.view()[0].id, first)
  assert.equal(clips.get(clips.view()[1].id).text, 'due\n  righe', 'il testo intero resta com\'era')
  clips.remove(first)
  assert.deepEqual(texts(), ['due righe'])
  for (let i = 0; i < IMAGES + 3; i++) clips.add({ png: {}, thumb: `t${i}`, size: '1 × 1' })
  assert.equal(clips.view().filter((item) => item.thumb).length, IMAGES)
  assert.ok(texts().includes('due righe'), 'le immagini non spingono fuori il testo')
  for (let i = 0; i < LIMIT + 5; i++) clips.add({ text: `voce ${i}` })
  assert.equal(clips.view().length, LIMIT)
  clips.clear()
  assert.deepEqual(clips.view(), [])
})
