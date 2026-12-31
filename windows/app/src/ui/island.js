'use strict'
const S = window.Isola
const $ = (id) => document.getElementById(id)

const WINDOW_WIDTH = 740
const CENTER = WINDOW_WIDTH / 2
const GAP = 10 // distanza dai lati dello schermo
const SIZES = {
  idle: { w: 120, h: 6, top: 2, bottom: 3 },
  compact: { w: 224, h: 32, top: 6, bottom: 12 },
  peek: { w: 400, h: 90, top: 6, bottom: 22 },
  welcome: { w: 400, h: 90, top: 6, bottom: 22 },
  expanded: { w: 680, h: 248, top: 14, bottom: 30 },
  prompter: { w: 540, h: 206, top: 14, bottom: 30 },
}

const ui = {
  mode: null, expanded: false, peeking: false, welcome: false, lingering: false, pinned: false,
  prompting: false, inside: false, scrub: null, discreet: false, clips: false, copied: null,
}
let music = { track: null, lyrics: { state: 'missing' }, info: { state: 'missing' }, tempoFactor: 1, unavailable: false }
let timers = {}
const after = (name, ms, action) => {
  clearTimeout(timers[name])
  timers[name] = setTimeout(action, ms)
}

// ---------------------------------------------------------------- la forma
const shape = { x: new Spring(CENTER), w: new Spring(120), h: new Spring(6), top: new Spring(2), bottom: new Spring(3) }
const cover = { x: new Spring(CENTER - 4), y: new Spring(0), side: new Spring(8) }
const springs = [...Object.values(shape), ...Object.values(cover)]

// Dove l'isola è agganciata, in misure della finestra (lo decide il programma).
let place = { anchor: CENTER, min: 0, max: WINDOW_WIDTH, side: 'center', locked: false }
/** Il centro della forma: sull'aggancio, ma senza uscire dallo schermo quando si allarga. */
function centerFor(size) {
  const half = size.w / 2 + GAP
  return Math.min(Math.max(place.anchor, place.min + half), place.max - half)
}

function path() {
  const w = shape.w.value, h = Math.max(1, shape.h.value)
  const top = Math.max(0, Math.min(shape.top.value, h / 2))
  const bottom = Math.max(0, Math.min(shape.bottom.value, h - top))
  const l = shape.x.value - w / 2, r = shape.x.value + w / 2
  return `path("M ${l} 0 Q ${l + top} 0 ${l + top} ${top} L ${l + top} ${h - bottom} ` +
    `Q ${l + top} ${h} ${l + top + bottom} ${h} L ${r - top - bottom} ${h} ` +
    `Q ${r - top} ${h} ${r - top} ${h - bottom} L ${r - top} ${top} Q ${r - top} 0 ${r} 0 Z")`
}

function draw() {
  $('island').style.clipPath = path()
  $('content').style.transform = `translateX(${shape.x.value - CENTER}px)`
  const side = Math.max(1, cover.side.value)
  const style = $('cover').style
  style.width = style.height = `${side}px`
  style.borderRadius = `${side * .2}px`
  const scale = music.track && !music.track.playing && ui.mode === 'expanded' ? .88 : 1
  style.transform = `translate(${cover.x.value}px, ${cover.y.value}px) scale(${scale})`
}

function currentMode() {
  if (ui.prompting) return 'prompter'
  if (ui.expanded) return 'expanded'
  if (ui.welcome) return 'welcome'
  if (!music.track) return 'idle'
  if (ui.peeking) return 'peek'
  return !ui.discreet && (music.track.playing || ui.lingering) ? 'compact' : 'idle'
}

function coverTarget(mode, size) {
  const center = centerFor(size)
  const left = center - size.w / 2
  if (mode === 'compact') return { x: left + 6 + 23 - 11, y: 5, side: 22 }
  if (mode === 'peek') return { x: left + 20, y: 38, side: 40 }
  if (mode === 'expanded') return { x: left + 28, y: 42, side: 72 }
  return { x: center - 4, y: size.h / 2 - 4, side: 8 }
}

function render() {
  const mode = currentMode()
  const size = SIZES[mode]
  if (mode !== ui.mode) {
    const big = mode !== 'idle' && mode !== 'compact'
    // Apertura con un piccolo rimbalzo, chiusura più asciutta.
    for (const spring of springs) big ? spring.tune(.44, .74) : spring.tune(.38, .92)
    const wasHidden = ui.mode === null || ui.mode === 'idle' || ui.mode === 'welcome' || ui.mode === 'prompter'
    ui.mode = mode
    const target = coverTarget(mode, size)
    // Se la copertina non si vedeva, compare al suo posto invece di volare dal centro.
    if (wasHidden) for (const key of ['x', 'y', 'side']) cover[key].jump(target[key])
    if (mode === 'prompter') shape.x.jump(centerFor(size))
    for (const layer of document.querySelectorAll('.layer')) layer.classList.toggle('on', layer.id === mode)
    if (mode === 'expanded') requestAnimationFrame(() => { layoutTitle(); placeLyrics(true) })
  }
  shape.x.to(centerFor(size))
  for (const key of ['w', 'h', 'top', 'bottom']) shape[key].to(size[key])
  const target = coverTarget(mode, size)
  for (const key of ['x', 'y', 'side']) cover[key].to(target[key])

  $('shadow').classList.toggle('large', !['idle', 'compact'].includes(mode))
  $('glow').classList.toggle('on', mode === 'expanded' && !!music.track)
  const showCover = !!music.track && ['compact', 'peek', 'expanded'].includes(mode)
  $('cover').style.opacity = showCover ? 1 : 0
  $('cover').style.boxShadow = mode === 'expanded' ? '0 4px 26px color-mix(in srgb, var(--accent) 45%, transparent)' : 'none'
  zone()
  wake()
}

// La parte della finestra che risponde al mouse.
function zone() {
  const size = SIZES[ui.mode]
  const center = centerFor(size)
  const rect = ui.mode === 'idle'
    ? { x: center - 80, y: 0, width: 160, height: 8 }
    : { x: center - size.w / 2, y: 0, width: size.w, height: size.h }
  bridge.send('zone', rect)
}

// ---------------------------------------------------------- apri e chiudi
function setExpanded(value) {
  if (value === ui.expanded || (value && ui.prompting)) return
  ui.expanded = value
  if (value) {
    ui.peeking = false
    ui.welcome = false
  }
  render()
}

function hover(inside) {
  ui.inside = inside
  $('prompter').classList.toggle('hover', inside)
  updatePrompterState()
  clearTimeout(timers.hover)
  if (ui.prompting || press) return
  if (!inside && (ui.pinned || ui.scrub !== null)) return
  if (inside === ui.expanded) return
  // Su Windows in alto ci sono le schede delle finestre: un attimo in più prima di aprire.
  const wait = inside ? (ui.mode === 'idle' ? 120 : 260) : 380
  after('hover', wait, () => setExpanded(inside))
}

function setPinned(value) {
  ui.pinned = value
  setIcon(pinButton, value ? 'pinned' : 'pin', 11, value ? 'Lascia chiudere' : 'Tieni aperta')
  bridge.send('pinned', value)
  clearTimeout(timers.hover)
  if (value) setExpanded(true)
  else if (!ui.inside) setExpanded(false)
}

function peek(seconds) {
  if (ui.prompting) return
  ui.peeking = true
  after('peek', seconds * 1000, () => {
    ui.peeking = false
    render()
  })
  render()
}

function welcome() {
  ui.welcome = true
  after('welcome', 5000, () => {
    ui.welcome = false
    render()
  })
  render()
}

// --------------------------------------------------------------- la musica
const pinButton = iconButton('pin', 11, 'Tieni aperta', () => setPinned(!ui.pinned))
$('pin-slot').append(pinButton)
$('cover-note').innerHTML = icon('note', 22)

const previousButton = iconButton('previous', 14, 'Brano precedente', () => bridge.send('previous'))
const playButton = iconButton('play', 19, 'Riproduci', () => bridge.send('play'))
const nextButton = iconButton('next', 14, 'Brano successivo', () => bridge.send('next'))
$('transport').append(previousButton, playButton, nextButton)

for (const id of ['wave-compact', 'wave-top']) {
  for (let i = 0; i < 5; i++) $(id).append(document.createElement('i'))
}

const bpm = () => (music.info.state === 'ready' && music.info.value.bpm ? music.info.value.bpm * music.tempoFactor : null)

function chip(id, value, label, tinted, action) {
  const button = $(id)
  button.querySelector('b').textContent = value
  button.querySelector('small').textContent = label
  button.classList.toggle('tinted', tinted)
  button.classList.toggle('still', !action)
  button.onclick = action || null
}

function renderInfo() {
  const info = music.info
  $('key-chip').hidden = false
  if (info.state === 'loading') {
    chip('bpm-chip', '···', 'BPM')
    chip('key-chip', '···', 'Tonalità')
  } else if (info.state === 'ready') {
    const value = bpm()
    const factor = music.tempoFactor === 1 ? 'BPM' : music.tempoFactor < 1 ? 'BPM ÷2' : 'BPM ×2'
    chip('bpm-chip', value ? String(Math.round(value)) : '—', factor, true, () => bridge.send('tempo'))
    $('bpm-chip').title = 'Clic per dimezzare o raddoppiare il tempo'
    const code = S.camelot(info.value)
    chip('key-chip', S.keyName(info.value) || '—', code ? `Tonalità · ${code}` : 'Tonalità', true)
  } else if (info.state === 'failed') {
    chip('bpm-chip', 'Riprova', 'BPM e tonalità non caricati', false, () => bridge.send('retry'))
    $('key-chip').hidden = true
  } else {
    chip('bpm-chip', '—', 'BPM non trovati')
    chip('key-chip', '—', 'Tonalità non trovata')
  }
  const value = info.state === 'ready' ? bpm() : null
  $('peek-bpm').textContent = value ? `${Math.round(value)} BPM` : ''
  $('peek-key').textContent = info.state === 'ready' ? S.keyName(info.value, true) || '' : ''
}

/** Il titolo su una riga; se non ci sta, scorre come in Musica di Apple. */
let marquee = null
let titleShown = null
function layoutTitle(force) {
  const title = music.track?.title || ''
  if (!force && title === titleShown) return
  const track = $('title-track')
  marquee?.cancel()
  marquee = null
  track.replaceChildren(make('span', '', title))
  const width = track.firstChild.offsetWidth
  if (!width) { titleShown = null; return }
  titleShown = title
  const long = width > 180
  $('title').classList.toggle('long', long)
  if (!long || reduced) return
  track.append(make('span', '', title))
  const distance = width + 36
  const scroll = (distance / 28) * 1000
  marquee = track.animate(
    [{ transform: 'translateX(0)', offset: 0 }, { transform: 'translateX(0)', offset: 2200 / (2200 + scroll) },
      { transform: `translateX(-${distance}px)`, offset: 1 }],
    { duration: 2200 + scroll, iterations: Infinity })
}

// --- testo --------------------------------------------------------------
let lyricsKey = ''
let lines = []
let rows = []
let activeRow = null
let lyricsHover = false

function renderLyrics() {
  const lyrics = music.lyrics
  const key = `${music.track?.id}|${lyrics.state}`
  if (key === lyricsKey) return
  lyricsKey = key
  lines = []
  rows = []
  activeRow = null
  const host = $('lyrics')
  const view = make('div', 'lyric-view')
  const message = (name, text, retry) => {
    view.classList.add('message')
    view.innerHTML = icon(name, 26)
    view.append(make('span', '', text))
    if (retry) view.append(pill('Riprova', () => bridge.send('retry')))
  }
  if (lyrics.state === 'loading') {
    view.classList.add('placeholder')
    for (const width of [250, 190, 270, 150]) {
      const bar = document.createElement('i')
      bar.style.width = `${width}px`
      view.append(bar)
    }
  } else if (lyrics.state === 'failed') {
    message('offline', 'Testo non caricato', true)
  } else if (lyrics.state === 'ready' && lyrics.value.kind === 'synced') {
    view.classList.add('synced', 'fade')
    const column = make('div', 'lines')
    lines = lyrics.value.lines
    rows = lines.map((line) => {
      const row = make('div', 'line', line.text)
      if (!line.text) {
        const dots = make('div', 'dots')
        dots.append(make('i'), make('i'), make('i'))
        row.append(dots)
      }
      row.addEventListener('click', () => bridge.send('seek', line.time))
      column.append(row)
      return row
    })
    view.append(column)
    view.addEventListener('mouseenter', () => { lyricsHover = true; placeLyrics(true) })
    view.addEventListener('mouseleave', () => { lyricsHover = false; placeLyrics(true) })
  } else if (lyrics.state === 'ready' && lyrics.value.kind === 'plain') {
    view.classList.add('plain', 'fade')
    view.append(make('small', '', 'TESTO NON SINCRONIZZATO'))
    for (const line of lyrics.value.lines) view.append(make('p', '', line))
  } else if (lyrics.state === 'ready') {
    message('keys', 'Brano strumentale')
  } else {
    message('bubble', 'Testo non disponibile')
  }
  host.replaceChildren(view)
  if (rows.length) placeLyrics(true)
}

/** La riga attuale resta ferma a metà; le altre scorrono a cascata, sfocate. */
function placeLyrics(force) {
  if (!rows.length || !music.track) return
  // La riga si accende un attimo prima di essere cantata.
  const position = ui.scrub ?? S.positionAt(music.track, Date.now())
  const active = S.activeLine(lines, position + .25)
  if (!force && active === activeRow) return
  activeRow = active
  const host = $('lyrics')
  const current = rows[Math.max(active, 0)]
  if (!host.clientHeight) { activeRow = null; return }
  const shift = host.clientHeight * .4 - (current.offsetTop + current.offsetHeight / 2)
  rows.forEach((row, index) => {
    const isActive = index === active
    const distance = Math.abs(index - active)
    const visible = distance <= 9 || lyricsHover
    const resting = index < active ? .22 : .38
    row.style.transitionDelay = `${Math.min(Math.max(index - active, 0), 5) * 30}ms, 0s, 0s`
    row.style.transform = `translateY(${shift}px) scale(${isActive ? 1 : .94})`
    row.style.opacity = isActive ? 1 : visible ? (lyricsHover ? .6 : resting) : 0
    row.style.filter = isActive || lyricsHover || !visible ? 'blur(0)' : `blur(${Math.min(distance * .6, 2.4)}px)`
    const dots = row.querySelector('.dots')
    if (dots) dots.classList.toggle('active', isActive)
  })
}

function renderEmpty() {
  const empty = $('empty')
  const signature = music.unavailable ? 'unavailable' : 'silence'
  if (empty.dataset.signature === signature) return
  empty.dataset.signature = signature
  empty.replaceChildren()
  if (music.unavailable) {
    empty.append(make('b', '', 'Non riesco a leggere il player di Windows'))
    empty.append(make('p', 'secondary', 'Serve Windows 10 (1809) o più recente. Se un antivirus ha bloccato isola-media.exe, consentilo e riapri Isola.'))
    return
  }
  const note = make('span', 'secondary')
  note.innerHTML = icon('note', 34)
  const row = make('div', 'row')
  row.append(pill('Apri Spotify', () => bridge.send('openPlayer', 'spotify')), pill('Apri Apple Music', () => bridge.send('openPlayer', 'apple')))
  empty.append(note, make('b', '', 'Niente in riproduzione'), row)
}

function update(next) {
  const old = music.track
  music = next
  const track = music.track
  const changed = track?.id !== old?.id

  if (!track) {
    ui.lingering = false
    ui.peeking = false
    ui.scrub = null
  } else if (changed) {
    ui.lingering = false
    ui.scrub = null
  } else if (old.playing && !track.playing) {
    // In pausa da poco: l'isola resta compatta ancora un po'.
    ui.lingering = true
    after('linger', 30000, () => { ui.lingering = false; render() })
  } else if (track.playing) {
    ui.lingering = false
    clearTimeout(timers.linger)
  }

  if (!track) renderEmpty()
  arrange()
  $('wave-top').hidden = !track
  $('player-name').textContent = track?.appName || ''
  $('peek-title').textContent = track?.title || ''
  $('peek-artist').textContent = track?.artist || ''
  $('artist').textContent = track?.artist || ''
  $('names').title = track ? `${track.title} · ${track.artist}` : ''
  setIcon(playButton, track?.playing ? 'pause' : 'play', 19, track?.playing ? 'Pausa' : 'Riproduci')
  if (changed) {
    $('names').classList.add('swap')
    requestAnimationFrame(() => requestAnimationFrame(() => $('names').classList.remove('swap')))
  }
  if (changed || titleShown !== track?.title) layoutTitle(changed)
  renderInfo()
  renderLyrics()
  placeLyrics(true)
  if (changed && track?.playing && !ui.expanded) peek(4.5)
  render()
}

function setArtwork(url) {
  const image = $('cover-image')
  if (!url) {
    image.removeAttribute('src')
    setAccent('#ffffff')
    return
  }
  image.src = url
  const probe = new Image()
  probe.onload = () => {
    const canvas = document.createElement('canvas')
    canvas.width = canvas.height = 24
    const context = canvas.getContext('2d', { willReadFrequently: true })
    context.drawImage(probe, 0, 0, 24, 24)
    setAccent(S.accentFrom(context.getImageData(0, 0, 24, 24).data))
  }
  probe.src = url
}
function setAccent(color) {
  document.documentElement.style.setProperty('--accent', color)
  bridge.send('accent', color)
}

// --- barra di avanzamento -------------------------------------------------
const bar = $('bar')
const timeAt = (event) => {
  const box = bar.getBoundingClientRect()
  return Math.min(1, Math.max(0, (event.clientX - box.left) / box.width)) * (music.track?.duration || 0)
}
bar.addEventListener('pointerdown', (event) => {
  if (!music.track?.duration) return
  bar.setPointerCapture(event.pointerId)
  ui.scrub = timeAt(event)
  $('progress').classList.add('active')
  bridge.send('held', true)
  wake()
})
bar.addEventListener('pointermove', (event) => {
  if (ui.scrub !== null) ui.scrub = timeAt(event)
})
const release = (event, commit) => {
  if (ui.scrub === null) return
  if (commit) bridge.send('seek', timeAt(event))
  // Un attimo perché arrivi la nuova posizione, senza far saltare la barra.
  after('scrub', 120, () => {
    ui.scrub = null
    $('progress').classList.remove('active')
    if (!ui.inside) hover(false)
  })
  bridge.send('held', false)
}
bar.addEventListener('pointerup', (event) => release(event, true))
bar.addEventListener('pointercancel', (event) => release(event, false))
bar.addEventListener('lostpointercapture', (event) => release(event, false))

// ---------------------------------------------------------------- widget
let widgets = { coffee: false, clipboard: false, awake: false }
let clips = []
const cupButton = iconButton('cup', 12, 'Tieni sveglio il PC', () => bridge.send('awake'))
const clipsButton = iconButton('clips', 12, 'Ultime cose copiate', () => {
  ui.clips = !ui.clips
  arrange()
})
$('widgets').append(cupButton, clipsButton)
$('compact-cup').innerHTML = icon('cupFull', 13)

/** Gli appunti stanno al posto del testo; senza musica prendono tutto lo spazio. */
function arrange() {
  const track = !!music.track
  const open = ui.clips && widgets.clipboard
  $('music').hidden = !track
  $('empty').hidden = track || open
  $('lyrics').style.visibility = open ? 'hidden' : ''
  const opening = open && $('clips').hidden
  $('clips').hidden = !open
  $('clips').classList.toggle('wide', !track)
  cupButton.hidden = !widgets.coffee
  clipsButton.hidden = !widgets.clipboard
  $('widgets').hidden = !widgets.coffee && !widgets.clipboard
  setIcon(cupButton, widgets.awake ? 'cupFull' : 'cup', 12,
    widgets.awake ? 'Il PC resta sveglio: clic per lasciarlo riposare' : 'Tieni sveglio il PC')
  cupButton.classList.toggle('current', widgets.awake)
  cupButton.setAttribute('aria-pressed', widgets.awake)
  clipsButton.classList.toggle('current', open)
  clipsButton.setAttribute('aria-pressed', open)
  $('compact-cup').hidden = !widgets.awake
  if (opening) renderClips()
}

function renderClips() {
  if ($('clips').hidden) return
  const scroll = $('clips').querySelector('.list')?.scrollTop || 0
  if (!clips.length) {
    const empty = make('div', 'message')
    empty.innerHTML = icon('clips', 26)
    empty.append(make('span', '', 'Quello che copi compare qui'))
    return $('clips').replaceChildren(empty)
  }
  const top = make('div', 'top')
  top.append(make('small', '', 'COPIATI DI RECENTE'), pill('Svuota', () => bridge.send('clipsClear'), 'small'))
  const list = make('div', 'list')
  for (const clip of clips) {
    const row = make('div', 'clip')
    const main = make('button', 'use')
    main.title = clip.thumb ? 'Copia di nuovo l\'immagine' : clip.full
    const mark = make('span', 'mark')
    if (ui.copied === clip.id) mark.innerHTML = icon('check', 13)
    else if (clip.thumb) {
      const image = make('img')
      image.src = clip.thumb
      image.alt = ''
      mark.append(image)
    } else mark.innerHTML = icon('copy', 12)
    main.append(mark, make('span', 'one-line', ui.copied === clip.id ? 'Copiato, ora incolla dove vuoi' : clip.text || `Immagine ${clip.size}`))
    main.addEventListener('click', () => {
      ui.copied = clip.id
      after('copied', 1300, () => { ui.copied = null; renderClips() })
      bridge.send('clip', clip.id)
      renderClips()
    })
    row.append(main, iconButton('close', 8, 'Togli dall\'elenco', () => bridge.send('clipRemove', clip.id)))
    list.append(row)
  }
  $('clips').replaceChildren(top, list)
  list.scrollTop = scroll
}

// ------------------------------------------------------ spostare l'isola
const sideButtons = {
  left: iconButton('sideLeft', 11, 'Metti a sinistra', () => bridge.send('side', 'left')),
  center: iconButton('sideCenter', 11, 'Rimetti al centro', () => bridge.send('side', 'center')),
  right: iconButton('sideRight', 11, 'Metti a destra', () => bridge.send('side', 'right')),
}
$('sides').append(...Object.values(sideButtons))
const markSide = () => {
  for (const [side, button] of Object.entries(sideButtons)) button.classList.toggle('current', side === place.side)
}
markSide()

let press = null
const grabbable = (event) => !event.target.closest('button, #bar, .line, #page, .plain, #clips')
const island = $('island')
island.addEventListener('pointerdown', (event) => {
  if (event.button !== 0 || place.locked || !grabbable(event)) return
  press = { x: event.screenX, y: event.screenY, moving: false }
  island.setPointerCapture(event.pointerId)
  clearTimeout(timers.hover)
})
island.addEventListener('pointermove', (event) => {
  if (!press || press.moving || Math.hypot(event.screenX - press.x, event.screenY - press.y) < 6) return
  press.moving = true
  bridge.send('held', true)
  bridge.send('drag', { moved: event.screenX - press.x })
})
function endPress() {
  if (!press) return
  const moved = press.moving
  press = null
  if (moved) {
    bridge.send('drag', 'end')
    bridge.send('held', false)
  }
  hover(ui.inside)
}
for (const name of ['pointerup', 'pointercancel', 'lostpointercapture']) island.addEventListener(name, endPress)
island.addEventListener('dblclick', (event) => {
  if (!place.locked && grabbable(event)) bridge.send('side', 'center')
})

/** L'aggancio è cambiato: forma e copertina si spostano insieme, senza molle. */
function moveTo(next) {
  const size = SIZES[ui.mode]
  const before = centerFor(size)
  place = next
  const delta = centerFor(size) - before
  for (const spring of [shape.x, cover.x]) {
    spring.value += delta
    spring.target += delta
  }
  markSide()
  draw()
  zone()
}

// ------------------------------------------------------------------ gobbo
const clock = new S.ScrollClock()
const prompt = { text: '', speed: 130, size: 22, countdown: 0, height: 0 }
let countdownTimer

const restartButton = iconButton('restart', 12, 'Dall\'inizio', () => { restart(); })
const startButton = iconButton('play', 14, 'Scorri (Ctrl+Alt+P)', () => toggle())
const speedLabel = make('span', 'num')
const spacer = () => make('span', 'spacer')
$('controls').append(
  restartButton, startButton, spacer(),
  iconButton('minus', 11, 'Più lento (Ctrl+Alt+L)', () => changeSpeed(-10)), speedLabel,
  iconButton('plus', 11, 'Più veloce (Ctrl+Alt+V)', () => changeSpeed(10)), spacer(),
  iconButton('smaller', 12, 'Testo più piccolo', () => changeSize(-2)),
  iconButton('larger', 12, 'Testo più grande', () => changeSize(2)),
  iconButton('pencil', 12, 'Modifica il testo', () => bridge.send('prompter', 'edit')),
  iconButton('close', 11, 'Chiudi il gobbo (Ctrl+Alt+G)', () => bridge.send('prompter', 'close')),
)
const playing = () => clock.running || prompt.countdown > 0

function measure() {
  const script = $('script')
  script.textContent = prompt.text || 'Scrivi o incolla il testo con la matita qui sotto.'
  script.style.fontSize = `${prompt.size}px`
  prompt.height = script.offsetHeight
  // Si ferma quando l'ultima riga è ancora in vista.
  clock.limit = prompt.text ? Math.max(0, prompt.height - prompt.size * 1.45) : 0
  clock.setSpeed(S.ScrollClock.speedFor(prompt.height, prompt.text, prompt.speed), Date.now())
  speedLabel.textContent = `${prompt.speed} parole/min`
  drawScript()
}
function drawScript() {
  $('script').style.transform = `translateY(${-clock.position(Date.now())}px)`
}
function updatePrompterState() {
  setIcon(startButton, playing() ? 'pause' : 'play', 14, playing() ? 'Pausa (Ctrl+Alt+P)' : 'Scorri (Ctrl+Alt+P)')
  $('prompter').classList.toggle('reading', playing() && !ui.inside)
  $('prompter').classList.toggle('counting', prompt.countdown > 0)
  $('count').textContent = prompt.countdown || ''
}
function play() {
  if (playing() || !prompt.text) return
  if (clock.position(Date.now()) >= clock.limit - .5) clock.move(0, Date.now())
  if (clock.position(Date.now()) < .5) {
    // Dall'inizio: tre secondi per guardare in camera.
    prompt.countdown = 3
    countdownTimer = setInterval(() => {
      prompt.countdown -= 1
      if (!prompt.countdown) {
        clearInterval(countdownTimer)
        clock.start(Date.now())
        wake()
      }
      updatePrompterState()
    }, 1000)
  } else {
    clock.start(Date.now())
    wake()
  }
  updatePrompterState()
}
function stop() {
  clearInterval(countdownTimer)
  prompt.countdown = 0
  clock.stop(Date.now())
  updatePrompterState()
}
const toggle = () => (playing() ? stop() : play())
function restart() {
  stop()
  clock.move(0, Date.now())
  drawScript()
}
function changeSpeed(by) {
  prompt.speed = Math.min(260, Math.max(60, prompt.speed + by))
  bridge.send('prefs', { speed: prompt.speed })
  measure()
}
function changeSize(by) {
  prompt.size = Math.min(34, Math.max(16, prompt.size + by))
  bridge.send('prefs', { size: prompt.size })
  measure()
}
function setText(text) {
  if (text === prompt.text) return
  prompt.text = text
  stop()
  clock.move(0, Date.now())
  measure()
}
$('page').addEventListener('click', toggle)
$('prompter').addEventListener('wheel', (event) => {
  clock.move(clock.position(Date.now()) + event.deltaY * .4, Date.now())
  drawScript()
}, { passive: true })

function prompter(action) {
  if (action === 'open' || action === 'start') {
    const wasPrompting = ui.prompting
    clearTimeout(timers.hover)
    ui.prompting = true
    ui.expanded = false
    ui.peeking = false
    ui.welcome = false
    if (ui.pinned) setPinned(false)
    if (!wasPrompting || action === 'start') restart()
    render()
    measure()
    if (action === 'start') play()
  } else if (action === 'close') {
    stop()
    ui.prompting = false
    render()
  } else if (action === 'toggle') toggle()
  else if (action === 'faster') changeSpeed(10)
  else if (action === 'slower') changeSpeed(-10)
  else if (action === 'pause') stop()
}

// ------------------------------------------------------------- animazioni
let running = false
let last = 0
let lastWave = 0

function wave(now) {
  const track = music.track
  const beat = bpm()
  const seconds = now / 1000
  for (const id of ['wave-compact', 'wave-top']) {
    $(id).childNodes.forEach((node, index) => {
      if (!node.style) return
      let height = 3
      if (track?.playing) {
        let pulse = 1
        if (beat) {
          const value = seconds * beat / 60
          pulse = .55 + .45 * Math.exp(-3.5 * (value - Math.floor(value)))
        }
        height = 3 + 12 * Math.abs(Math.sin(seconds * (3.6 + index * 1.3) + index * 2.1)) * pulse
      }
      node.style.height = `${height}px`
    })
  }
}

function progress() {
  const track = music.track
  if (!track) return
  const position = ui.scrub ?? S.positionAt(track, Date.now())
  $('fill').style.transform = `scaleX(${track.duration > 0 ? Math.min(1, position / track.duration) : 0})`
  $('elapsed').textContent = S.formatClock(position)
  $('remaining').textContent = track.duration > 0 ? `-${S.formatClock(track.duration - position)}` : ''
}

function frame(time) {
  const seconds = Math.min(.05, (time - last) / 1000)
  last = time
  let moving = false
  for (const spring of springs) moving = spring.step(seconds) || moving
  draw()
  const playingMusic = !!music.track?.playing && ['compact', 'expanded'].includes(ui.mode)
  if (time - lastWave > 40) {
    lastWave = time
    wave(Date.now())
  }
  if (ui.mode === 'expanded') {
    progress()
    placeLyrics()
  }
  if (clock.running) {
    drawScript()
    if (clock.position(Date.now()) >= clock.limit && clock.limit > 0) stop()
  }
  running = moving || playingMusic || ui.scrub !== null || clock.running
  if (running) requestAnimationFrame(frame)
}

function wake() {
  if (running) return
  running = true
  requestAnimationFrame((time) => {
    last = time
    frame(time)
  })
}

// --------------------------------------------------------------- messaggi
let greeted = false
bridge.on('settings', (settings) => {
  prompt.speed = settings.speed
  prompt.size = settings.size
  prompt.text = settings.text
  ui.discreet = !!settings.discreet
  measure()
  if (!greeted) {
    greeted = true
    welcome()
  }
})
bridge.on('music', update)
bridge.on('artwork', setArtwork)
bridge.on('info', () => { if (ui.peeking) peek(3.5) })
bridge.on('pointer', hover)
bridge.on('widgets', (value) => {
  widgets = value
  if (!widgets.clipboard) ui.clips = false
  arrange()
})
bridge.on('clips', (value) => { clips = value; renderClips() })
bridge.on('place', moveTo)
bridge.on('pin', () => setPinned(!ui.pinned))
bridge.on('welcome', welcome)
bridge.on('discreet', (value) => { ui.discreet = value; render() })
bridge.on('text', setText)
bridge.on('prompter', prompter)

renderEmpty()
arrange()
render()
