// Icone, molle e piccoli aiuti condivisi dalle finestre.
'use strict'

const reduced = window.matchMedia('(prefers-reduced-motion: reduce)').matches

// Uno schermo con l'isola in alto a sinistra, al centro o a destra.
const screenIcon = (x) => '<rect x="2.500" y="4.500" width="19" height="15" rx="3" fill="none" stroke="currentColor" stroke-width="1.700"/>' +
  `<rect x="${x}" y="4.500" width="8" height="5.500" rx="1.500"/>`
// Una tazzina col manico e il vapore; piena quando il computer resta sveglio.
const cupIcon = (full) => `<path d="M4 9.500h12v5a4.500 4.500 0 0 1-4.500 4.500h-3A4.500 4.500 0 0 1 4 14.500z" ${full ? '' : 'fill="none" '}` +
  'stroke="currentColor" stroke-width="1.800" stroke-linejoin="round"/>' +
  '<path d="M16.500 10.800h1.200a2.300 2.300 0 0 1 0 4.600h-1.700M3.500 21.500h13M7.500 6.500c-.9-1.200.9-1.800 0-3M12 6.500c-.9-1.200.9-1.800 0-3" ' +
  'fill="none" stroke="currentColor" stroke-width="1.700" stroke-linecap="round"/>'
const ICONS = {
  cup: cupIcon(false),
  cupFull: cupIcon(true),
  clips: '<path d="M8.500 4.500H7a2.200 2.200 0 0 0-2.200 2.200v11.600A2.200 2.200 0 0 0 7 20.500h10a2.200 2.200 0 0 0 2.200-2.200V6.700A2.200 2.200 0 0 0 17 4.500h-1.500" fill="none" stroke="currentColor" stroke-width="1.800" stroke-linecap="round"/><rect x="8.500" y="2.500" width="7" height="4" rx="1.300"/><path d="M8.500 11.500h7M8.500 15.500h4.500" stroke="currentColor" stroke-width="1.700" stroke-linecap="round"/>',
  sideLeft: screenIcon(3),
  sideCenter: screenIcon(8),
  sideRight: screenIcon(13),
  play: '<path d="M7 4.8c0-1 1.1-1.6 2-1.1l10.2 7.2c.8.5.8 1.7 0 2.2L9 20.3c-.9.5-2-.1-2-1.1z"/>',
  pause: '<rect x="6" y="4" width="4.4" height="16" rx="1.4"/><rect x="13.6" y="4" width="4.4" height="16" rx="1.4"/>',
  next: '<path d="M2.5 6.6c0-.8.9-1.300 1.6-.9l7.4 5.4c.6.4.6 1.4 0 1.8l-7.4 5.4c-.7.4-1.6-.1-1.6-.9zM12.5 6.6c0-.8.9-1.3 1.6-.9l7.4 5.4c.6.4.6 1.4 0 1.8l-7.4 5.4c-.7.4-1.6-.1-1.6-.9z"/>',
  previous: '<path d="M21.5 6.6c0-.8-.9-1.3-1.6-.9l-7.4 5.4c-.6.4-.6 1.4 0 1.8l7.4 5.4c.7.4 1.6-.1 1.6-.9zM11.5 6.6c0-.8-.9-1.3-1.6-.9l-7.4 5.4c-.6.4-.6 1.4 0 1.8l7.4 5.4c.7.4 1.6-.1 1.6-.9z"/>',
  pin: '<path d="M9 3h6l-.8 6.2 3 3V14H13v6l-1 1.5-1-1.5v-6H6.800v-1.8l3-3z" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linejoin="round"/>',
  pinned: '<path d="M9 3h6l-.8 6.2 3 3V14H13v6l-1 1.5-1-1.5v-6H6.800v-1.8l3-3z" stroke="currentColor" stroke-width="1.7" stroke-linejoin="round"/>',
  note: '<path d="M10 4.5 20 2.8v13.4a3.2 2.8 0 1 1-1.8-2.5V7.3L11.800 8.400v9.800a3.2 2.8 0 1 1-1.800-2.500z"/>',
  close: '<path d="M6 6l12 12M18 6 6 18" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" fill="none"/>',
  frame: '<path d="M3 8V5a2 2 0 0 1 2-2h3M16 3h3a2 2 0 0 1 2 2v3M21 16v3a2 2 0 0 1-2 2h-3M8 21H5a2 2 0 0 1-2-2v-3" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" fill="none"/><circle cx="12" cy="12" r="2.4"/>',
  bolt: '<path d="M13.500 2 5 13.500h5.500L9.500 22 19 10h-6z"/>',
  sparkle: '<path d="M10 3l1.8 5.2L17 10l-5.2 1.8L10 17l-1.8-5.2L3 10l5.2-1.8zM18 14l.9 2.6 2.6.9-2.6.9L18 21l-.9-2.6-2.6-.9 2.6-.9z"/>',
  copy: '<rect x="8" y="8" width="12" height="13" rx="2.5" fill="none" stroke="currentColor" stroke-width="2"/><path d="M5 15.500V5a2 2 0 0 1 2-2h8" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"/>',
  check: '<path d="M4 12.500 9.500 18 20 6.500" fill="none" stroke="currentColor" stroke-width="2.600" stroke-linecap="round" stroke-linejoin="round"/>',
  restart: '<path d="M5.500 9a7.200 7.200 0 1 1-.700 4" fill="none" stroke="currentColor" stroke-width="2.200" stroke-linecap="round"/><path d="M4 3.500V10h6.500z"/>',
  minus: '<path d="M5 12h14" stroke="currentColor" stroke-width="2.600" stroke-linecap="round"/>',
  plus: '<path d="M5 12h14M12 5v14" stroke="currentColor" stroke-width="2.600" stroke-linecap="round"/>',
  smaller: '<path d="M2 18 6.500 7h1L12 18M3.600 14.500h6.800M15 12h7" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>',
  larger: '<path d="M2 18 6.500 7h1L12 18M3.600 14.500h6.800M15 12h7M18.500 8.500v7" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>',
  pencil: '<path d="M4 20l1-4.500L15.800 4.700a2.100 2.100 0 0 1 3 0l.5.500a2.100 2.100 0 0 1 0 3L8.500 19zM13.500 7l3.500 3.500" fill="none" stroke="currentColor" stroke-width="2" stroke-linejoin="round"/>',
  keys: '<path d="M3 5h18v14H3z M8.500 5v14 M15.500 5v14" fill="none" stroke="currentColor" stroke-width="1.800" stroke-linejoin="round"/><path d="M7 5h3v8H7zM14 5h3v8h-3z"/>',
  bubble: '<path d="M4 5h16v11H10l-5 4v-4H4z" fill="none" stroke="currentColor" stroke-width="1.900" stroke-linejoin="round"/><path d="M8 9h8M8 12h5" stroke="currentColor" stroke-width="1.900" stroke-linecap="round"/>',
  offline: '<path d="M3 9a14 14 0 0 1 18 0M6.500 12.800a9 9 0 0 1 11 0M10 16.600a3.500 3.500 0 0 1 4 0M4 3l16 18" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"/>',
}
const icon = (name, size) => `<svg viewBox="0 0 24 24" width="${size}" height="${size}" aria-hidden="true">${ICONS[name]}</svg>`

/** Crea un elemento; il testo passa sempre da textContent. */
function make(tag, className, text) {
  const node = document.createElement(tag)
  if (className) node.className = className
  if (text !== undefined) node.textContent = text
  return node
}
function iconButton(name, size, label, action) {
  const button = make('button', 'btn icon')
  button.style.width = `${size + 18}px`
  button.style.height = `${size + 11}px`
  button.title = label
  button.setAttribute('aria-label', label)
  button.innerHTML = icon(name, size + 1)
  button.dataset.icon = name
  if (action) button.addEventListener('click', action)
  return button
}
function setIcon(button, name, size, label) {
  if (label) { button.title = label; button.setAttribute('aria-label', label) }
  if (button.dataset.icon === name) return
  button.dataset.icon = name
  button.innerHTML = icon(name, size + 1)
}
function pill(label, action, className = 'pill') {
  const button = make('button', `btn ${className}`, label)
  button.addEventListener('click', action)
  return button
}
function copyButton(getText, label) {
  const button = make('button', 'btn small')
  const show = (done) => {
    button.innerHTML = icon(done ? 'check' : 'copy', 11)
    button.append(make('span', '', done ? 'Copiato' : label))
  }
  show(false)
  button.addEventListener('click', () => {
    bridge.send('copy', getText())
    show(true)
    setTimeout(() => show(false), 1300)
  })
  return button
}

/** Che cosa non va con Claude, e cosa fare. */
function problemView(problem, retry) {
  const box = make('div', 'problem')
  const title = (text) => box.append(make('b', '', text))
  const detail = (text) => box.append(make('p', '', text))
  const command = (text) => {
    box.append(make('code', '', text))
    const row = make('div', 'row')
    row.append(copyButton(() => text, 'Copia comando'), pill('Apri PowerShell', () => bridge.send('terminal'), 'small'))
    box.append(row)
  }
  if (problem.kind === 'notInstalled') {
    title('Claude Code non è installato')
    detail('Si installa una volta sola: incolla questo in PowerShell, poi riprova.')
    command('irm https://claude.ai/install.ps1 | iex')
  } else if (problem.kind === 'notLoggedIn') {
    title('Serve l\'accesso a Claude, una volta sola')
    detail('Incolla questo in PowerShell, accedi dal browser, poi torna qui e premi Invio.')
    command('& "$env:USERPROFILE\\.local\\bin\\claude.exe" auth login')
  } else if (problem.kind === 'noKey') {
    title('Manca la chiave API')
    detail('In config.json hai scelto l\'API di Claude: scrivi la chiave in claude.api.key, salva e riprova.')
    box.append(pill('Apri config.json', () => bridge.send('config')))
  } else if (problem.kind === 'badKey') {
    title('La chiave API non è valida')
    detail('Controlla la chiave in config.json, salva e riprova.')
    box.append(pill('Apri config.json', () => bridge.send('config')))
  } else if (problem.kind === 'config') {
    title('C\'è un errore in config.json')
    detail(problem.message)
    box.append(pill('Apri config.json', () => bridge.send('config')))
  } else {
    title('Qualcosa non ha funzionato')
    detail(problem.message)
    if (retry) box.append(pill('Riprova', retry))
  }
  return box
}

/** La curva di una molla smorzata, tradotta in linear() per le transizioni CSS. */
function springCurve(response, damping) {
  const stiffness = (2 * Math.PI / response) ** 2
  const friction = 4 * Math.PI * damping / response
  let x = 0, v = 0, t = 0
  const samples = [0]
  while (t < 2 && !(Math.abs(1 - x) < .001 && Math.abs(v) < .02)) {
    for (let i = 0; i < 8; i++) {
      v += (stiffness * (1 - x) - friction * v) * .001
      x += v * .001
    }
    t += .008
    samples.push(x)
  }
  const step = Math.max(1, Math.floor(samples.length / 40))
  const points = samples.filter((_, i) => i % step === 0).map((value) => +value.toFixed(4))
  points.push(1)
  return { easing: `linear(${points.join(', ')})`, duration: `${Math.round(t * 1000)}ms` }
}
for (const [name, response, damping] of [['content', .42, .86], ['open', .44, .74], ['press', .24, .62], ['lyrics', .62, .85]]) {
  const curve = reduced ? { easing: 'ease-in-out', duration: '200ms' } : springCurve(response, damping)
  document.documentElement.style.setProperty(`--s-${name}`, curve.easing)
  document.documentElement.style.setProperty(`--d-${name}`, curve.duration)
}

/** Molla che si può ridirigere in corsa senza scatti (per la forma dell'isola). */
class Spring {
  constructor(value) {
    this.value = value
    this.target = value
    this.velocity = 0
    this.tune(.44, .74)
  }
  tune(response, damping) {
    this.stiffness = (2 * Math.PI / response) ** 2
    this.friction = 4 * Math.PI * damping / response
  }
  to(target) { this.target = target }
  jump(value) { this.value = this.target = value; this.velocity = 0 }
  step(seconds) {
    if (reduced) { this.jump(this.target); return false }
    let left = Math.min(seconds, .05)
    while (left > 0) {
      const dt = Math.min(left, .004)
      this.velocity += (this.stiffness * (this.target - this.value) - this.friction * this.velocity) * dt
      this.value += this.velocity * dt
      left -= dt
    }
    if (Math.abs(this.target - this.value) < .05 && Math.abs(this.velocity) < .5) {
      this.jump(this.target)
      return false
    }
    return true
  }
}
