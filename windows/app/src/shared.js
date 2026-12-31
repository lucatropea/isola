// Logica senza schermo né rete, la stessa della versione Mac: la usano il processo
// principale, le finestre e le prove.
(function (root) {
  'use strict'

  // --- Riconoscere lo stesso brano scritto in modi diversi -----------------
  const inBrackets = /\s*[([][^()[\]]*\b(feat\.?|ft\.|featuring|with|remaster(ed)?|radio edit|single version|album version|mono|stereo|bonus track|from)(?![a-z])[^()[\]]*[)\]]/gi
  const afterDash = /\s+-\s+(from\b.*|[^-]*\b(remaster(ed)?|radio edit|single version|album version|mono|stereo|bonus track|feat\.?)(?![a-z]).*)$/i

  function cleanTitle(title) {
    const result = title.replace(inBrackets, '').replace(afterDash, '').trim()
    return result || title
  }
  // Solo lettere e numeri, senza accenti né maiuscole.
  function matchKey(text) {
    return String(text).normalize('NFKD').replace(/\p{M}/gu, '').toLowerCase().replace(/[^\p{L}\p{N}]/gu, '')
  }
  function sameTitle(first, second) {
    const a = matchKey(cleanTitle(first))
    const b = matchKey(cleanTitle(second))
    if (!a || !b) return first.toLowerCase() === second.toLowerCase()
    return a === b
  }
  function sameArtist(first, second) {
    const a = matchKey(first)
    const b = matchKey(second)
    if (a === b) return a.length > 0
    return Math.min(a.length, b.length) >= 4 && (a.includes(b) || b.includes(a))
  }

  // --- Quello che Windows racconta, rimesso in ordine ----------------------
  function tidyTrack(raw) {
    const track = { ...raw, title: raw.title.trim(), artist: (raw.artist || '').trim(), album: (raw.album || '').trim() }
    const app = String(raw.app || '').toLowerCase()
    // Apple Music per Windows mette "Artista — Album" tutto nel campo artista.
    if (app.includes('applemusic') && track.artist.includes(' — ')) {
      const [artist, ...rest] = track.artist.split(' — ')
      track.artist = artist.trim()
      if (!track.album) track.album = rest.join(' — ').trim()
    }
    // Nel browser (per esempio YouTube) spesso il titolo è "Artista - Canzone (video)".
    if (/chrome|msedge|firefox|308046b0af4a39cb|brave|opera|vivaldi/.test(app)) {
      track.title = track.title.replace(/\s*[([][^()[\]]*\b(official|ufficiale|video|audio|lyrics?|visualizer|hd|4k)\b[^()[\]]*[)\]]/gi, '').trim() || track.title
      track.artist = track.artist.replace(/\s*-\s*Topic$/i, '').replace(/\s*VEVO$/i, '').trim()
      const dash = track.title.match(/^(.+?)\s+[-–—]\s+(.+)$/)
      if (dash && !track.album) {
        track.artist = dash[1].trim()
        track.title = dash[2].trim()
      }
    }
    return track
  }
  const trackID = (t) => `${t.app}|${t.title}|${t.artist}|${t.album}`
  const isSong = (t) => !!t.artist && !/^(advertisement|pubblicità|spotify)$/i.test(t.title)

  /** Posizione stimata tra una lettura e l'altra. */
  function positionAt(track, now) {
    const elapsed = track.playing ? Math.max(0, (now - track.readAt) / 1000) : 0
    const value = Math.max(0, track.position + elapsed)
    return track.duration > 0 ? Math.min(track.duration, value) : value
  }
  function formatClock(seconds) {
    const total = Math.max(0, Math.floor(seconds))
    return `${Math.floor(total / 60)}:${String(total % 60).padStart(2, '0')}`
  }

  // --- BPM e tonalità -------------------------------------------------------
  const majorNames = ['Do', 'Re♭', 'Re', 'Mi♭', 'Mi', 'Fa', 'Fa♯', 'Sol', 'La♭', 'La', 'Si♭', 'Si']
  const minorNames = ['Do', 'Do♯', 'Re', 'Mi♭', 'Mi', 'Fa', 'Fa♯', 'Sol', 'Sol♯', 'La', 'Si♭', 'Si']
  const validPitch = (p) => Number.isInteger(p) && p >= 0 && p < 12

  function keyName(info, short) {
    if (!info || !validPitch(info.pitch)) return null
    if (info.mode === 1) return majorNames[info.pitch] + (short ? ' magg' : ' maggiore')
    if (info.mode === 0) return minorNames[info.pitch] + (short ? ' min' : ' minore')
    return majorNames[info.pitch]
  }
  /** Codice Camelot, quello usato dai DJ (La minore = 8A). */
  function camelot(info) {
    if (!info || !validPitch(info.pitch) || (info.mode !== 0 && info.mode !== 1)) return null
    const relativeMajor = info.mode === 1 ? info.pitch : (info.pitch + 3) % 12
    return `${((relativeMajor * 7 + 7) % 12) + 1}${info.mode === 1 ? 'B' : 'A'}`
  }

  // --- Testi: formato LRC ---------------------------------------------------
  function lrcSeconds(tag) {
    const parts = tag.split(':')
    if (parts.length !== 2 && parts.length !== 3) return null
    if (!/^\d+$/.test(parts[0])) return null
    const seconds = Number(parts[1].replace(',', '.'))
    if (parts[1] === '' || !Number.isFinite(seconds)) return null
    const hundredths = parts.length === 3 ? (Number(parts[2]) || 0) / 100 : 0
    return Number(parts[0]) * 60 + seconds + hundredths
  }
  function parseLRC(source) {
    let offset = 0
    const entries = []
    for (const line of String(source).split(/\r\n|\r|\n/)) {
      let rest = line
      const times = []
      while (rest[0] === '[' && rest.indexOf(']') > 0) {
        const end = rest.indexOf(']')
        const tag = rest.slice(1, end)
        const time = lrcSeconds(tag)
        if (time !== null) times.push(time)
        else if (!times.length && tag.toLowerCase().startsWith('offset:')) offset = (Number(tag.slice(7).trim()) || 0) / 1000
        else break
        rest = rest.slice(end + 1)
      }
      if (!times.length) continue
      let text = rest.replace(/<\d+:\d+(\.\d+)?>/g, '').trim()
      if (text === '♪' || text === '♫') text = ''
      for (const time of times) entries.push({ time, text })
    }
    entries.sort((a, b) => a.time - b.time)

    const result = []
    if (entries.length && entries[0].text && entries[0].time - offset > 4) result.push({ time: 0, text: '' })
    for (const entry of entries) {
      if (!entry.text && result.length && !result[result.length - 1].text) continue
      result.push({ time: Math.max(0, entry.time - offset), text: entry.text })
    }
    return result
  }
  /** Ultima riga già iniziata, oppure -1. */
  function activeLine(lines, time) {
    let low = 0
    let high = lines.length
    while (low < high) {
      const middle = (low + high) >> 1
      if (lines[middle].time <= time) low = middle + 1
      else high = middle
    }
    return low - 1
  }

  // --- Il motore del gobbo --------------------------------------------------
  const wordCount = (text) => String(text).split(/\s+/).filter(Boolean).length

  class ScrollClock {
    constructor() {
      this.base = 0
      this.since = null
      this.speed = 0 // punti al secondo
      this.limit = 0
    }
    get running() { return this.since !== null }
    position(now) {
      const moved = this.since === null ? 0 : (Math.max(0, now - this.since) / 1000) * this.speed
      return Math.min(Math.max(0, this.base + moved), Math.max(0, this.limit))
    }
    start(now) { if (this.since === null) this.since = now }
    stop(now) {
      this.base = this.position(now)
      this.since = null
    }
    move(value, now) {
      this.base = Math.min(Math.max(0, value), Math.max(0, this.limit))
      if (this.since !== null) this.since = now
    }
    // Cambiare velocità non deve far saltare il testo.
    setSpeed(value, now) {
      this.move(this.position(now), now)
      this.speed = value
    }
    static speedFor(height, text, wordsPerMinute) {
      const words = wordCount(text)
      if (!words || wordsPerMinute <= 0 || height <= 0) return 0
      return height / ((words / wordsPerMinute) * 60)
    }
  }

  // --- Risposte di Claude: testo e blocchi di codice -------------------------
  function splitAnswer(answer) {
    const blocks = []
    let lines = []
    let code = false
    const close = () => {
      const text = lines.join('\n').replace(/^\n+|\n+$/g, '')
      if (text) blocks.push({ text, code })
      lines = []
    }
    for (const line of String(answer).split('\n')) {
      if (line.trim().startsWith('```')) {
        close()
        code = !code
      } else lines.push(line)
    }
    close()
    return blocks
  }
  /** Grassetto, corsivo e codice in linea. I collegamenti restano testo semplice. */
  function inlineStyles(text) {
    const pieces = []
    const pattern = /(`[^`\n]+`)|(\*\*[^*\n]+\*\*)|((?<![\w*])\*[^*\s][^*\n]*\*(?![\w*]))|\[([^\]\n]+)\]\((https?:\/\/[^\s)]+)\)/g
    let last = 0
    let match
    while ((match = pattern.exec(text))) {
      if (match.index > last) pieces.push({ text: text.slice(last, match.index) })
      if (match[1]) pieces.push({ text: match[1].slice(1, -1), style: 'code' })
      else if (match[2]) pieces.push({ text: match[2].slice(2, -2), style: 'bold' })
      else if (match[3]) pieces.push({ text: match[3].slice(1, -1), style: 'italic' })
      else pieces.push({ text: match[4] === match[5] ? match[5] : `${match[4]} (${match[5]})` })
      last = pattern.lastIndex
    }
    if (last < text.length) pieces.push({ text: text.slice(last) })
    return pieces
  }

  /** Colore dominante della copertina (pixel RGBA), schiarito per stare bene sul nero. */
  function accentFrom(pixels) {
    let red = 0, green = 0, blue = 0, total = 0
    for (let i = 0; i < pixels.length; i += 4) {
      const r = pixels[i] / 255, g = pixels[i + 1] / 255, b = pixels[i + 2] / 255
      const high = Math.max(r, g, b)
      // I pixel colorati contano più dei grigi e del nero.
      const weight = (high - Math.min(r, g, b)) * high + 0.01
      red += r * weight
      green += g * weight
      blue += b * weight
      total += weight
    }
    if (!total) return '#ffffff'
    red /= total; green /= total; blue /= total
    const max = Math.max(red, green, blue), min = Math.min(red, green, blue), d = max - min
    let saturation = max ? d / max : 0
    if (saturation < 0.12) return '#ffffff'
    let hue = max === red ? ((green - blue) / d) % 6 : max === green ? (blue - red) / d + 2 : (red - green) / d + 4
    hue = (hue * 60 + 360) % 360
    saturation = Math.min(Math.max(saturation, 0.4), 0.75)
    const value = Math.max(max, 0.9)
    const channel = (n) => {
      const k = (n + hue / 60) % 6
      return Math.round(255 * value * (1 - saturation * Math.max(0, Math.min(k, 4 - k, 1))))
    }
    return '#' + [channel(5), channel(3), channel(1)].map((v) => v.toString(16).padStart(2, '0')).join('')
  }

  const api = {
    cleanTitle, matchKey, sameTitle, sameArtist, tidyTrack, trackID, isSong, positionAt, formatClock,
    keyName, camelot, parseLRC, activeLine, wordCount, ScrollClock, splitAnswer, inlineStyles, accentFrom,
  }
  if (typeof module === 'object' && module.exports) module.exports = api
  else root.Isola = api
})(this)
