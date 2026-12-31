// Prova completa: avvia l'app vera con player, testi e Claude finti, la usa e fotografa le finestre.
const path = require('node:path')
const fs = require('node:fs')
const out = process.env.SHOTS || path.join(__dirname, 'shots')
fs.mkdirSync(out, { recursive: true })
process.env.ISOLA_MEDIA = path.join(__dirname, 'fake-media.js')
process.env.ISOLA_CLAUDE = path.join(__dirname, 'fake-claude.js')
process.env.FAKE_LOG = path.join(out, 'comandi.log')
process.env.FAKE_CONTROL = path.join(out, 'controllo.json')
fs.rmSync(process.env.FAKE_CONTROL, { force: true })
const control = (value) => fs.writeFileSync(process.env.FAKE_CONTROL, JSON.stringify(value))
process.env.FAKE_CLAUDE_ARGS = path.join(out, 'argomenti.json')
fs.rmSync(process.env.FAKE_LOG, { force: true })

const { app } = require('electron')
app.setPath('userData', fs.mkdtempSync(path.join(require('node:os').tmpdir(), 'isola-prova-')))
const services = require('../app/src/services')
services.lyrics = async (track) => {
  await wait(80)
  const words = ['questa riga è inventata', 'serve solo per la prova', '', 'la seconda strofa arriva adesso, ed è un po\' più lunga delle altre',
    'un altro verso finto', 'il testo scorre piano', 'ancora una riga', 'e poi la fine']
  return { kind: 'synced', lines: words.map((text, i) => ({ time: 30 + i * 6, text })) }
}
services.songInfo = async () => ({ bpm: 122.4, pitch: 9, mode: 0 })
const main = require('../app/src/main')

const wait = (ms) => new Promise((r) => setTimeout(r, ms))
const problems = []
// Un errore nella prova la ferma subito, invece di lasciarla appesa.
process.on('unhandledRejection', (error) => {
  console.log('NO  prova interrotta:', error.stack || error)
  app.exit(1)
})
const check = (name, value) => {
  console.log(`${value ? 'ok ' : 'NO '} ${name}`)
  if (!value) problems.push(name)
}

app.on('web-contents-created', (_e, contents) => {
  contents.on('console-message', (details) => {
    if (details.level === 'error' || details.level === 'warning') { console.log('PAGINA:', details.message); problems.push(details.message) }
  })
})

const js = (window, code) => window.webContents.executeJavaScript(code)
async function shot(window, name) {
  const image = await window.webContents.capturePage()
  fs.writeFileSync(path.join(out, `${name}.png`), image.toPNG())
}
async function click(window, selector) {
  const box = await js(window, `(() => { const r = document.querySelector(${JSON.stringify(selector)}).getBoundingClientRect(); return { x: Math.round(r.x + r.width / 2), y: Math.round(r.y + r.height / 2) } })()`)
  window.webContents.sendInputEvent({ type: 'mouseMove', ...box })
  window.webContents.sendInputEvent({ type: 'mouseDown', button: 'left', clickCount: 1, ...box })
  window.webContents.sendInputEvent({ type: 'mouseUp', button: 'left', clickCount: 1, ...box })
  await wait(250)
}
const log = () => (fs.existsSync(process.env.FAKE_LOG) ? fs.readFileSync(process.env.FAKE_LOG, 'utf8') : '')

app.whenReady().then(async () => {
  await wait(1800)
  const { island, askWindow } = main.parts()
  const mode = () => js(island, 'document.querySelector(".layer.on")?.id')

  // --- isola
  check('brano letto', (await js(island, 'document.getElementById("peek-title").textContent')) === 'Notte di Prova')
  await shot(island, '1-anteprima')
  await wait(4500)
  check('compatta mentre suona', (await mode()) === 'compact')
  await shot(island, '2-compatta')

  island.webContents.send('pointer', true)
  await wait(1300)
  check('si apre al passaggio', (await mode()) === 'expanded')
  await shot(island, '3-aperta')
  check('BPM mostrati', (await js(island, 'document.querySelector("#bpm-chip b").textContent')) === '122')
  check('tonalità mostrata', (await js(island, 'document.querySelector("#key-chip b").textContent + "|" + document.querySelector("#key-chip small").textContent')) === 'La minore|Tonalità · 8A')
  check('testo sincronizzato', (await js(island, 'document.querySelectorAll(".line").length')) >= 8)
  check('riga attiva', (await js(island, '[...document.querySelectorAll(".line")].filter(r => r.style.opacity === "1").length')) === 1)

  await click(island, '#bpm-chip')
  check('BPM dimezzati col clic', (await js(island, 'document.querySelector("#bpm-chip b").textContent')) === '61')
  await click(island, '#bpm-chip')

  await click(island, '#transport .btn:nth-child(2)')
  await wait(500)
  check('pausa', log().includes('toggle') && (await js(island, 'document.querySelector("#transport .btn:nth-child(2)").dataset.icon')) === 'play')
  await shot(island, '4-pausa')
  await click(island, '#transport .btn:nth-child(2)')

  await click(island, '.line:nth-child(5)')
  check('clic su una riga: salto', /seek 5[34]/.test(log()))

  const bar = await js(island, '(() => { const r = document.getElementById("bar").getBoundingClientRect(); return { x: r.x + r.width * 0.75, y: r.y + r.height / 2 } })()')
  for (const [type, extra] of [['mouseDown', { clickCount: 1 }], ['mouseUp', { clickCount: 1 }]]) island.webContents.sendInputEvent({ type, button: 'left', x: Math.round(bar.x), y: Math.round(bar.y), ...extra })
  await wait(700)
  check('barra: salto a tre quarti', /seek (149|150|151)\./.test(log()))

  await click(island, '#transport .btn:nth-child(3)')
  await wait(1500)
  check('brano successivo', (await js(island, 'document.getElementById("artist").textContent')) === 'Orchestra Finta')
  await shot(island, '5-titolo-lungo')

  await click(island, '#pin-slot .btn')
  island.webContents.send('pointer', false)
  await wait(900)
  check('puntina: resta aperta', (await mode()) === 'expanded')
  await click(island, '#pin-slot .btn')
  island.webContents.send('pointer', false)
  await wait(1200)
  check('si richiude', (await mode()) !== 'expanded')

  // --- chiedi a Claude
  main.toggleBubble()
  await wait(900)
  check('fumetto aperto', askWindow.isVisible())
  check('cursore nel campo', (await js(askWindow, 'document.activeElement.id')) === 'draft')
  await shot(askWindow, '6-fumetto')
  await askWindow.webContents.insertText('Qual è il mio indirizzo IP?')
  askWindow.webContents.sendInputEvent({ type: 'keyDown', keyCode: 'Enter' })
  await wait(1500)
  check('risposta arrivata', (await js(askWindow, 'document.getElementById("answer").textContent')).includes('PowerShell'))
  check('blocco di codice', (await js(askWindow, 'document.querySelector("#answer pre")?.textContent')) === 'ipconfig')
  check('nessun collegamento cliccabile', (await js(askWindow, 'document.querySelectorAll("#answer a").length')) === 0)
  await shot(askWindow, '7-risposta')
  const argv = JSON.parse(fs.readFileSync(process.env.FAKE_CLAUDE_ARGS, 'utf8'))
  check('Claude senza strumenti', argv[argv.indexOf('--tools') + 1] === '' && argv.includes('--strict-mcp-config'))
  check('modello veloce', argv[argv.indexOf('--model') + 1] === 'haiku')

  await askWindow.webContents.insertText('accesso')
  askWindow.webContents.sendInputEvent({ type: 'keyDown', keyCode: 'Enter' })
  await wait(900)
  check('avviso di accesso', (await js(askWindow, 'document.getElementById("problem").textContent')).includes('auth login'))
  check('la domanda torna nel campo', (await js(askWindow, 'document.getElementById("draft").value')) === 'accesso')
  await shot(askWindow, '8-accesso')
  askWindow.webContents.sendInputEvent({ type: 'keyDown', keyCode: 'Escape' })
  await wait(700)
  check('Esc chiude', !askWindow.isVisible())

  // --- Claude dall'API, con config.json
  const configFile = path.join(app.getPath('userData'), 'config.json')
  const configure = (value) => fs.writeFileSync(configFile, JSON.stringify(value))
  const question = async (text) => {
    await askWindow.webContents.insertText(text)
    askWindow.webContents.sendInputEvent({ type: 'keyDown', keyCode: 'Enter' })
    await wait(900)
  }
  const server = await require('../../test-support/fake-api').start()
  configure({ claude: { provider: 'api', api: { keyEnv: '', baseUrl: server.url } } })
  main.toggleBubble()
  await wait(800)
  check('API senza chiave: lo dice', (await js(askWindow, 'document.getElementById("problem").textContent')).includes('Manca la chiave API'))
  await shot(askWindow, '8b-manca-chiave')
  configure({ claude: { provider: 'api', api: { key: 'chiave-finta', baseUrl: server.url } } })
  await question('prova')
  check('API: risposta', (await js(askWindow, 'document.getElementById("answer").textContent')) === 'messaggi: 1, chiave ok')
  await question('ancora')
  check('API: ricorda la conversazione', (await js(askWindow, 'document.getElementById("answer").textContent')) === 'messaggi: 3, chiave ok')
  check('API: modello veloce', server.last.model === 'claude-haiku-5-5')
  main.handlers.close()
  await wait(400)
  fs.writeFileSync(configFile, '{"claude":')
  main.toggleBubble()
  await wait(700)
  check('config.json rotto: lo dice', (await js(askWindow, 'document.getElementById("problem").textContent')).includes('config.json'))
  main.handlers.close()
  await wait(400)
  fs.rmSync(configFile)
  server.close()

  // --- inquadra e chiedi
  const capture = main.captureAndAsk()
  await wait(1500)
  const overlay = main.parts().overlay
  check('mirino aperto', !!overlay)
  if (overlay) {
    const events = [['mouseDown', 100, 100], ['mouseMove', 300, 220], ['mouseMove', 460, 320]]
    for (const [type, x, y] of events) { overlay.webContents.sendInputEvent({ type, x, y, button: 'left', clickCount: 1, modifiers: type === 'mouseMove' ? ['leftButtonDown'] : [] }); await wait(120) }
    await shot(overlay, '9-mirino')
    overlay.webContents.sendInputEvent({ type: 'mouseUp', x: 460, y: 320, button: 'left', clickCount: 1 })
  }
  await capture
  await wait(900)
  check('ritaglio nel fumetto', (await js(askWindow, '!document.getElementById("shot").hidden && !document.getElementById("suggestions").hidden')))
  await shot(askWindow, '10-ritaglio')
  await click(askWindow, '#suggestions .btn')
  await wait(1200)
  check('domanda con immagine', (await js(askWindow, 'document.getElementById("answer").textContent')).includes('immagine di'))
  main.handlers.close()
  await wait(500)

  // --- gobbo
  main.handlers.text('Ciao a tutti. Questa è una prova del gobbo sotto la webcam.\n\nLeggo con calma, una frase alla volta, guardando in camera.\n\n'.repeat(3), null)
  main.togglePrompter()
  await wait(1000)
  check('gobbo aperto', (await mode()) === 'prompter')
  await shot(island, '11-gobbo')
  island.webContents.send('prompter', 'toggle')
  await wait(500)
  check('conto alla rovescia', (await js(island, 'document.getElementById("count").textContent')) === '3' || (await js(island, 'document.getElementById("count").textContent')) === '2')
  await wait(4200)
  const moved = await js(island, 'document.getElementById("script").style.transform')
  check('il testo scorre', /-\d/.test(moved))
  await shot(island, '12-gobbo-scorre')
  island.webContents.send('pointer', true)
  await wait(300)
  await click(island, '#controls .btn[title^="Più veloce"]')
  check('velocità aumentata', (await js(island, 'document.querySelector("#controls .num").textContent')) === '140 parole/min')
  main.editText()
  await wait(1500)
  const editor = main.parts().editorWindow
  check('editor aperto col testo', !!editor && (await js(editor, 'document.getElementById("text").value')).startsWith('Ciao a tutti'))
  await js(editor, 'document.getElementById("topic").value = "le prove"')
  await click(editor, '#write')
  await wait(1500)
  check('Claude scrive la scaletta', main.settings.text.includes('PowerShell') && (await js(editor, '!document.getElementById("restore").hidden')))
  await shot(editor, '13-editor')
  await click(editor, '#start')
  await wait(800)
  check('avvia dal gestore testo', !main.parts().editorWindow && (await mode()) === 'prompter')
  main.togglePrompter()
  await wait(900)
  check('gobbo chiuso', (await mode()) !== 'prompter')

  // --- quello che poteva andare storto
  const artist = () => js(island, 'document.getElementById("artist").textContent')
  const before = await artist()
  control({ gone: true })
  await wait(1200)
  check('brano sparito un attimo: resta', (await artist()) === before && !!main.parts().music.track)
  control({})
  await wait(900)
  control({ gone: true })
  await wait(4200)
  check('player chiuso davvero: si svuota', !main.parts().music.track)
  control({})
  await wait(1200)
  check('il player torna: si riprende', !!main.parts().music.track)

  control({ fullscreen: true })
  await wait(1500)
  check('schermo intero: nascosta', !island.isVisible())
  main.settings.hideFullscreen = false
  await wait(1500)
  check('opzione spenta: resta visibile', island.isVisible())
  main.settings.hideFullscreen = true
  await wait(1500)
  control({})
  await wait(1500)
  check('fine schermo intero: torna', island.isVisible())

  island.hide()
  await wait(1500)
  check('finestra nascosta da fuori: ricompare', island.isVisible())

  // --- il player ripete la stessa posizione vecchia: la barra va avanti lo stesso
  const where = () => js(island, 'document.getElementById("elapsed").textContent')
  island.webContents.send('pointer', true)
  await wait(900)
  control({ frozen: true })
  const t0 = main.parts().music.track
  const start = require('../app/src/shared').positionAt(t0, Date.now())
  await wait(3000)
  const later = require('../app/src/shared').positionAt(main.parts().music.track, Date.now())
  check('posizione ripetuta: continua ad avanzare', later - start > 2.5)
  control({ noSeek: true })
  const before_ = require('../app/src/shared').positionAt(main.parts().music.track, Date.now())
  main.handlers.seek(150)
  await wait(1600)
  const after_ = require('../app/src/shared').positionAt(main.parts().music.track, Date.now())
  check('salto rifiutato: torna la posizione vera', after_ < 100 && after_ >= before_ - 3)
  control({})
  main.handlers.seek(150)
  await wait(1600)
  check('salto accettato', require('../app/src/shared').positionAt(main.parts().music.track, Date.now()) > 150)
  island.webContents.send('pointer', false)
  await wait(900)

  // --- widget: caffè e appunti
  const { ClipboardItem, clipboard, powerSaveBlocker } = require('electron')
  let copies = 0
  // Aspetta quanto serve: sui server di GitHub gli appunti sono lenti.
  const until = async (condition) => {
    for (let i = 0; i < 50 && !(await condition()); i++) await wait(100)
    return condition()
  }
  const copied = async (write, more = {}) => {
    const before = JSON.stringify(main.clips.view())
    await write()
    control({ copied: ++copies, ...more })
    await wait(800)
    if (!more.private && main.settings.widgets.clipboard) await until(() => JSON.stringify(main.clips.view()) !== before)
  }
  const listed = () => js(island, '[...document.querySelectorAll("#clips .use")].map(b => b.innerText.trim())')
  const visible = (selector) => js(island, `!!document.querySelector(${JSON.stringify(selector)})?.offsetParent`)
  island.webContents.send('pointer', true)
  await wait(1000)
  await click(island, '#widgets .btn:nth-child(1)')
  check('caffè acceso', powerSaveBlocker.isStarted(main.parts().blocker) && await js(island, 'document.querySelector("#widgets .btn").classList.contains("current")'))
  await copied(() => clipboard.writeText('primo testo copiato'))
  await copied(() => clipboard.writeText('segreto-del-gestore-di-password'), { private: true })
  check('appunti: la password non toglie la copia di prima', main.clips.view().length === 1)
  await copied(() => clipboard.writeText('https://esempio.invalid/una/pagina?molto=lunga&che=non&ci=sta&tutta&in=una&riga'))
  await copied(() => clipboard.write([new ClipboardItem({ 'image/png': new Blob([fs.readFileSync(path.join(__dirname, 'copertina.png'))], { type: 'image/png' }) })]))
  await click(island, '#widgets .btn:nth-child(2)')
  await wait(500)
  let list = await listed()
  check(`appunti: ultimi in cima, privati esclusi (${list.length})`, list.length === 3 && list[0].startsWith('Immagine') && list[2] === 'primo testo copiato')
  check('appunti al posto del testo', await visible('#clips') && await js(island, 'getComputedStyle(document.getElementById("lyrics")).visibility') === 'hidden')
  await shot(island, '13a-appunti')
  await click(island, '#clips .clip:nth-child(3) .use')
  check('appunti: conferma', (await listed())[0].startsWith('Copiato'))
  check('appunti: un clic ricopia', await until(async () => await clipboard.readText() === 'primo testo copiato'))
  await wait(1500)
  check('appunti: quello usato torna in cima', (await listed())[0] === 'primo testo copiato')
  await click(island, '#clips .clip:nth-child(1) .icon')
  check('appunti: si toglie una voce', (await listed()).length === 2)
  control({ gone: true, copied: copies })
  await wait(4500)
  check('senza musica gli appunti restano', await visible('#clips.wide') && !(await visible('#empty')))
  await shot(island, '13b-appunti-senza-musica')
  control({ copied: copies })
  await wait(1500)
  await click(island, '#clips .top .btn')
  check('appunti: svuota', (await listed()).length === 0)
  await shot(island, '13c-appunti-vuoti')
  island.webContents.send('pointer', false)
  await wait(1600)
  check('tazzina anche da chiusa', await visible('#compact-cup'))
  await shot(island, '13d-tazzina')
  main.setWidget('coffee', false)
  main.setWidget('clipboard', false)
  await wait(300)
  check('widget spenti: niente pulsanti, il PC può dormire', main.parts().blocker === null && await js(island, 'document.getElementById("widgets").hidden && document.getElementById("clips").hidden && document.getElementById("compact-cup").hidden'))
  await copied(() => clipboard.writeText('non lo deve vedere'))
  const script = main.settings.text
  await main.handlers.paste()
  check('incolla nel gobbo', main.settings.text === 'non lo deve vedere')
  main.handlers.text(script, null)
  check('appunti spenti: non legge niente', main.clips.view().length === 0)
  check('scelta salvata', main.settings.widgets.coffee === false && main.settings.widgets.clipboard === false)
  main.setWidget('coffee', true)
  main.setWidget('clipboard', true)
  await wait(300)
  check('widget riaccesi', await js(island, '!document.getElementById("widgets").hidden'))
  control({ copied: copies })

  // --- spostare l'isola (con il mouse vero di Xvfb)
  const { screen } = require('electron')
  const { execFileSync } = require('node:child_process')
  const mouse = (...args) => execFileSync('xdotool', args.map(String))
  const area = screen.getPrimaryDisplay().workArea
  // Dove sta la forma sullo schermo, come la vede la pagina.
  const shapeOn = async () => {
    const clip = await js(island, 'document.getElementById("island").style.clipPath')
    const numbers = clip.match(/-?[\d.]+/g).map(Number)
    const xs = []
    const parts = clip.match(/[MLQ] [^MLQZ"]+/g)
    for (const part of parts) {
      const values = part.slice(2).trim().split(/\s+/).map(Number)
      for (let i = 0; i < values.length; i += 2) xs.push(values[i])
    }
    const x = island.getBounds().x
    return { left: x + Math.min(...xs), right: x + Math.max(...xs), center: x + (Math.min(...xs) + Math.max(...xs)) / 2, numbers }
  }
  mouse('mousemove', 700, 600)
  await wait(1200)
  main.setSide('left')
  await wait(1500)
  let shape = await shapeOn()
  check(`a sinistra (${Math.round(shape.left)})`, Math.abs(shape.left - (area.x + 10)) < 3)
  await shot(island, '14-sinistra')
  island.webContents.send('pointer', true)
  await wait(1300)
  shape = await shapeOn()
  check(`aperta a sinistra resta nello schermo (${Math.round(shape.left)}–${Math.round(shape.right)})`, shape.left >= area.x + 8 && shape.right - shape.left > 670)
  await shot(island, '15-sinistra-aperta')
  await click(island, '#sides .btn:nth-child(3)')
  await wait(1200)
  shape = await shapeOn()
  check(`pulsante "destra" (${Math.round(shape.right)})`, Math.abs(shape.right - (area.x + area.width - 10)) < 3)
  await shot(island, '16-destra-aperta')
  await click(island, '#sides .btn:nth-child(2)')
  island.webContents.send('pointer', false)
  await wait(1500)
  shape = await shapeOn()
  check(`pulsante "centro" (${Math.round(shape.center)})`, Math.abs(shape.center - (area.x + area.width / 2)) < 3)

  // trascinamento vero: premo sulla pillola e sposto il mouse
  const drag = async (dx) => {
    shape = await shapeOn()
    const from = Math.round(shape.center)
    mouse('mousemove', from, area.y + 14)
    await wait(120)
    mouse('mousedown', 1)
    await wait(80)
    for (let i = 1; i <= 12; i++) { mouse('mousemove', Math.round(from + (dx * i) / 12), area.y + 14 + (i % 2)); await wait(30) }
    await wait(200)
    mouse('mouseup', 1)
    await wait(200)
    mouse('mousemove', 700, 700)
    await wait(1400)
    return shapeOn()
  }
  shape = await drag(260)
  check(`trascinata dove voglio (${Math.round(shape.center)})`, main.settings.position.side === 'free' && Math.abs(shape.center - (area.x + area.width / 2 + 260)) < 25)
  shape = await drag(500)
  check('trascinata al bordo: si aggancia a destra', main.settings.position.side === 'right' && Math.abs(shape.right - (area.x + area.width - 10)) < 3)
  shape = await drag(Math.round(area.x + area.width / 2 - shape.center) + 15)
  check('vicino al centro: si aggancia al centro', main.settings.position.side === 'center' && Math.abs(shape.center - (area.x + area.width / 2)) < 3)

  main.settings.locked = true
  main.setSide('center')
  await wait(500)
  shape = await drag(300)
  check('bloccata: non si sposta', main.settings.position.side === 'center' && Math.abs(shape.center - (area.x + area.width / 2)) < 3)
  main.settings.locked = false
  main.setSide('left')
  await wait(800)
  main.togglePrompter()
  await wait(1300)
  shape = await shapeOn()
  check('il gobbo resta al centro, sotto la webcam', Math.abs(shape.center - (area.x + area.width / 2)) < 3)
  main.togglePrompter()
  await wait(1300)
  shape = await shapeOn()
  check('chiuso il gobbo, torna a sinistra', Math.abs(shape.left - (area.x + 10)) < 3)
  main.setSide('center')
  await wait(800)

  control({ hang: true })
  await wait(1500)
  control({})
  await wait(11000)
  const title = await js(island, 'document.getElementById("peek-title").textContent')
  main.handlers.next()
  await wait(1500)
  check('lettore bloccato: riparte e i brani cambiano', (await js(island, 'document.getElementById("peek-title").textContent')) !== title)
  const diary = fs.readFileSync(path.join(app.getPath('userData'), 'diario.txt'), 'utf8')
  check('diario scritto, senza titoli', diary.includes('lettore bloccato') && diary.includes('schermo intero: Chrome') && !diary.includes('Notte di Prova'))

  console.log(problems.length ? `\nPROBLEMI: ${problems.length}` : '\nTUTTO OK')
  app.exit(problems.length ? 1 : 0)
})
