// Records the README clips: runs the real app with a fake player, made-up songs and scripted
// answers, moves the mouse and films the screen. See windows/demo/record.sh.
'use strict'
const { spawn, execFileSync } = require('node:child_process')
const fs = require('node:fs')
const os = require('node:os')
const path = require('node:path')

const out = process.env.DEMO_OUT
const SCALE = Number(process.env.DEMO_SCALE)
const only = (process.env.DEMO_ONLY || '').split(',').filter(Boolean)
const work = fs.mkdtempSync(path.join(os.tmpdir(), 'isola-demo-'))
execFileSync('python3', [path.join(__dirname, 'covers.py'), work])

const songs = [
  { title: 'Luci di Mezzanotte', artist: 'Marea Finta', album: 'Prove Generali', duration: 214, cover: path.join(work, 'cover-1.png') },
  { title: 'Onda Lunga', artist: 'Porto Immaginario', album: 'Fondali', duration: 187, from: 30, cover: path.join(work, 'cover-2.png') },
]
const lines = {
  'Luci di Mezzanotte': [
    'Questa strofa è solo un esempio', 'scritta apposta per la demo', 'ogni riga arriva a tempo',
    'e si accende quando tocca a lei', 'puoi cliccarla per saltare lì', 'il resto aspetta sfumato', 'fino alla prossima strofa',
  ],
  'Onda Lunga': [
    'Altra canzone, altri colori', 'il testo riparte da solo', 'la tinta viene dalla copertina', 'e anche queste righe', 'sono inventate',
    'una dopo l\'altra', 'senza fretta', 'come le onde', 'che tornano a riva', 'e poi ripartono', 'un verso ancora', 'per la dimostrazione',
    'resta in alto', 'sempre a portata', 'di uno sguardo', 'e quando serve', 'si fa piccola', 'finché suona', 'la canzone finta',
  ],
}
const answers = {
  'Come trovo i file più grandi in una cartella?':
    'Con **PowerShell**, dalla cartella che ti interessa:\n```powershell\ngci -r -file | sort Length -desc | select -first 10 FullName, Length\n```\nTi mostra i 10 file più pesanti, anche nelle sottocartelle.',
  'Che errore mostra questa immagine e come si risolve?':
    'A Python manca il pacchetto **Flask**. Installalo così:\n```powershell\npython -m pip install flask\n```\nPoi rilancia `python app.py`. Se usi un ambiente virtuale, attivalo prima.',
}
const file = (name, value) => { const p = path.join(work, name); fs.writeFileSync(p, JSON.stringify(value)); return p }
Object.assign(process.env, {
  ISOLA_MEDIA: path.join(__dirname, '../test/fake-media.js'),
  ISOLA_CLAUDE: path.join(__dirname, '../test/fake-claude.js'),
  FAKE_SONGS: file('songs.json', songs), FAKE_ANSWERS: file('answers.json', answers),
  FAKE_CONTROL: path.join(work, 'control.json'),
  FAKE_POSITION: '58', FAKE_PACE: '95',
})

const { app, BrowserWindow, screen } = require('electron')
app.setPath('userData', path.join(work, 'data'))
fs.mkdirSync(path.join(work, 'data'))
const services = require('../app/src/services')
services.lyrics = async (track) => ({
  kind: 'synced',
  lines: lines[track.title].map((text, i) => ({ text, time: (track.title === 'Onda Lunga' ? 28 : 56) + i * 3.2 })),
})
services.songInfo = async (track) => (track.title === 'Onda Lunga' ? { bpm: 96, pitch: 2, mode: 1 } : { bpm: 122, pitch: 9, mode: 0 })
const main = require('../app/src/main')

process.on('unhandledRejection', (error) => { console.error('Error:', error.message); app.exit(1) })
const wait = (ms) => new Promise((resolve) => setTimeout(resolve, ms))
const run = (args) => new Promise((resolve) => spawn('xdotool', args.map(String)).on('close', resolve))
const px = (value) => Math.round(value * SCALE)
let at = { x: 760, y: 560 }

/** Moves the mouse along a smooth path, like a hand would. */
async function glide(x, y, ms = 600) {
  const steps = Math.max(2, Math.round(ms / 16))
  const args = []
  for (let i = 1; i <= steps; i++) {
    const t = i / steps
    const ease = t < .5 ? 4 * t ** 3 : 1 - (-2 * t + 2) ** 3 / 2
    args.push('mousemove', px(at.x + (x - at.x) * ease), px(at.y + (y - at.y) * ease), 'sleep', '0.014')
  }
  at = { x, y }
  await run(args)
}
const press = () => run(['mousedown', 1])
const release = () => run(['mouseup', 1])
async function click() { await press(); await wait(70); await release() }

async function center(window, selector) {
  const box = await window.webContents.executeJavaScript(
    `(() => { const r = document.querySelector(${JSON.stringify(selector)}).getBoundingClientRect(); return { x: r.x + r.width / 2, y: r.y + r.height / 2 } })()`)
  const bounds = window.getBounds()
  return [bounds.x + box.x, bounds.y + box.y]
}
async function type(window, text) {
  for (const letter of text) {
    await window.webContents.insertText(letter)
    await wait(28 + Math.random() * 30)
  }
}

async function scene(name, action) {
  if (only.length && !only.includes(name)) return
  await wait(500)
  const { width, height } = screen.getPrimaryDisplay().size
  const camera = spawn('ffmpeg', [
    '-y', '-loglevel', 'error', '-f', 'x11grab', '-framerate', '30', '-draw_mouse', '1',
    '-video_size', `${px(width)}x${px(height)}`, '-i', process.env.DISPLAY,
    '-c:v', 'libx264', '-preset', 'ultrafast', '-qp', '0', path.join(out, `${name}.mkv`),
  ], { stdio: ['pipe', 'inherit', 'inherit'] })
  const over = new Promise((resolve) => camera.on('close', resolve))
  await wait(700)
  await action()
  camera.stdin.write('q')
  await over
  console.log('clip', name)
}

app.whenReady().then(async () => {
  // The backdrop is the real desktop background, so nothing can end up behind it.
  const page = new BrowserWindow({ width: 1280, height: 800, show: false, frame: false, webPreferences: { offscreen: true } })
  await page.loadFile(path.join(__dirname, 'backdrop.html'))
  for (const name of ['', 'terminal']) {
    await page.webContents.executeJavaScript(`document.body.className = "${name}"`)
    await wait(400)
    fs.writeFileSync(path.join(work, `desktop-${name}.png`), (await page.webContents.capturePage()).toPNG())
  }
  page.destroy()
  const desktop = (name) => execFileSync('feh', ['--no-fehbg', '--bg-fill', path.join(work, `desktop-${name}.png`)])
  desktop('')
  execFileSync('xsetroot', ['-cursor_name', 'left_ptr'])
  const { island, askWindow } = main.parts()
  const middle = screen.getPrimaryDisplay().size.width / 2
  await glide(760, 560, 50)
  await wait(6500)

  await scene('music', async () => {
    await glide(middle, 12, 700)
    await wait(3600)
    await glide(...await center(island, '#transport .btn:nth-child(3)'), 600)
    await click()
    await wait(3600)
    await glide(820, 520, 600)
    await wait(1500)
  })

  await scene('widgets', async () => {
    const { clipboard } = require('electron')
    const copy = async (text) => { await clipboard.writeText(text); fs.writeFileSync(process.env.FAKE_CONTROL, JSON.stringify({ copied: ++copies })); await wait(650) }
    let copies = 0
    for (const text of ['Via Immaginaria 12, Milano', 'python -m pip install flask', 'https://esempio.invalid/ricette/focaccia', 'Ci vediamo alle 18 davanti al cinema']) await copy(text)
    await glide(middle, 12, 600)
    await wait(1100)
    await glide(...await center(island, '#widgets .btn:nth-child(1)'), 500)
    await click()
    await wait(1100)
    await glide(...await center(island, '#widgets .btn:nth-child(2)'), 350)
    await click()
    await wait(1300)
    await glide(...await center(island, '#clips .clip:nth-child(3) .use'), 600)
    await click()
    await wait(1900)
    await glide(820, 520, 600)
    await wait(1700)
  })
  // The other clips start with an empty clipboard and no coffee.
  for (const widget of ['coffee', 'clipboard']) { main.setWidget(widget, false); main.setWidget(widget, true) }
  await wait(600)

  await scene('ask', async () => {
    await glide(470, 210, 300)
    main.toggleBubble()
    await wait(700)
    await type(askWindow, 'Come trovo i file più grandi in una cartella?')
    await wait(250)
    askWindow.webContents.sendInputEvent({ type: 'keyDown', keyCode: 'Enter' })
    await wait(4300)
  })
  main.handlers.close()

  desktop('terminal')
  await glide(300, 500, 100)
  await wait(800)
  await scene('capture', async () => {
    const done = main.captureAndAsk()
    await wait(900)
    await glide(202, 432, 500)
    await press()
    await glide(700, 562, 900)
    await release()
    await done
    await wait(900)
    await glide(...await center(askWindow, '#suggestions .btn:nth-child(4)'), 600)
    await click()
    await wait(4300)
  })
  main.handlers.close()
  desktop('')
  await glide(760, 560, 100)
  await wait(700)

  main.handlers.text('Ciao a tutti e benvenuti! Oggi vi mostro Isola, una piccola app che vive in cima allo schermo.\n\n' +
    'Il testo scorre piano sotto la webcam, così leggo senza mai abbassare lo sguardo.\n\nSe serve, cambio la velocità mentre parlo.', null)
  if (!only.length || only.includes('editor')) {
    main.editText()
    await wait(1500)
    fs.writeFileSync(path.join(out, 'editor.png'), (await main.parts().editorWindow.webContents.capturePage()).toPNG())
    main.parts().editorWindow.close()
    await wait(500)
  }
  await scene('teleprompter', async () => {
    main.togglePrompter()
    await wait(900)
    island.webContents.send('prompter', 'toggle')
    await wait(9500)
  })
  main.togglePrompter()
  await wait(1200)

  await scene('move', async () => {
    await glide(middle - 40, 14, 500)
    await press()
    await glide(190, 14, 1000)
    await release()
    await wait(250)
    await glide(300, 480, 450)
    await wait(1100)
    await glide(330, 14, 450)
    await wait(1100)
    await glide(...await center(island, '#sides .btn:nth-child(2)'), 500)
    await click()
    await wait(500)
    await glide(820, 520, 500)
    await wait(1400)
  })
  fs.rmSync(work, { recursive: true, force: true })
  app.exit(0)
})
