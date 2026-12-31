// Il brano in corso: posizione, copertina, testo, BPM e tonalità (l'IslandModel del Mac).
'use strict'
const EventEmitter = require('node:events')
const { tidyTrack, trackID, isSong, positionAt } = require('./shared')

const rawKey = (t) => `${t.title}|${t.artist}|${t.album}`
// Cambiando brano o riducendo il player, Windows può non dire niente per un momento.
const GRACE = 2500

/** La lettura ripete quella di prima? (Lo stesso brano che ricomincia da capo è una notizia.) */
function sameReading(a, b) {
  if (!a || b.anchor === undefined || a.anchor !== b.anchor) return false
  // Posizione non aggiornata affatto (anche se è cambiato pausa/riproduci): non dice niente di nuovo.
  if (a.stamp === b.stamp) return true
  return a.playing === b.playing && b.anchor >= 1.5
}

class Music extends EventEmitter {
  constructor(media, services, delay = 350) {
    super()
    this.media = media
    this.services = services
    this.delay = delay
    this.track = null
    this.artwork = null
    this.lyrics = { state: 'missing' }
    this.info = { state: 'missing' }
    this.tempoFactor = 1
    this.unavailable = false
    this.fullscreen = false
    this.ignoreUntil = 0
    this.goneSince = null
    this.forceNext = false
    this.lastArt = null
    this.lyricsCache = new Map()
    this.infoCache = new Map()
    media.on('message', (message) => this.receive(message))
  }

  snapshot() {
    return {
      track: this.track, lyrics: this.lyrics, info: this.info,
      tempoFactor: this.tempoFactor, unavailable: this.unavailable,
    }
  }
  changed() { this.emit('change', this.snapshot()) }

  receive(message, now = Date.now()) {
    if (message.type === 'state') {
      this.unavailable = false
      if (!!message.fullscreen !== this.fullscreen) {
        this.fullscreen = !!message.fullscreen
        this.emit('fullscreen', this.fullscreen)
      }
      // Una lettura fatta subito dopo un comando è già superata.
      if (now >= this.ignoreUntil) this.apply(message.track, now)
    } else if (message.type === 'art') {
      this.lastArt = { key: rawKey(message), url: `data:${message.mime || 'image/png'};base64,${message.data}` }
      if (this.track && this.track.rawKey === this.lastArt.key) this.setArtwork(this.lastArt.url)
    } else if (message.type === 'error' && (message.command === 'seek' || message.command === 'toggle')) {
      // Il player non ha obbedito: torno subito a quello che dice lui.
      this.forceNext = true
      this.ignoreUntil = 0
    } else if (message.type === 'unavailable') {
      this.unavailable = true
      this.apply(null, now, 0)
      this.changed()
    }
  }

  setArtwork(url) {
    if (url === this.artwork) return
    this.artwork = url
    this.emit('artwork', url)
  }

  apply(raw, now, grace = GRACE) {
    if (!raw) {
      if (!this.track) return
      this.goneSince ??= now
      if (now - this.goneSince < grace) return
      this.goneSince = null
      this.track = null
      clearTimeout(this.timer)
      this.setArtwork(null)
      this.lyrics = { state: 'missing' }
      this.info = { state: 'missing' }
      return this.changed()
    }
    this.goneSince = null
    const next = tidyTrack(raw)
    next.readAt = now
    next.id = trackID(next)
    next.rawKey = rawKey(raw)
    const old = this.track
    next.reading = { stamp: raw.stamp, anchor: raw.anchor, playing: raw.playing }
    if (old && old.id === next.id) {
      // Spotify a volte ripete per un pezzo la stessa posizione vecchia, o non aggiorna
      // subito dopo un salto: se non c'è una notizia nuova continuo a contare da dove ero.
      if (!this.forceNext && sameReading(old.reading, next.reading)) {
        next.position = positionAt(old, now)
      } else if (old.playing && next.playing) {
        const predicted = positionAt(old, now)
        const drift = next.position - predicted
        // Piccoli scarti sono rumore della lettura: li correggo un poco alla volta.
        if (Math.abs(drift) < 0.35) next.position = predicted + drift * 0.25
      }
      this.forceNext = false
      this.track = next
      return this.changed()
    }
    this.forceNext = false
    this.track = next
    this.tempoFactor = 1
    this.setArtwork(this.lastArt?.key === next.rawKey ? this.lastArt.url : null)
    this.loadDetails(next)
  }

  loadDetails(track) {
    clearTimeout(this.timer)
    if (!isSong(track)) {
      this.lyrics = { state: 'missing' }
      this.info = { state: 'missing' }
      return this.changed()
    }
    this.lyrics = this.lyricsCache.get(track.id) || { state: 'loading' }
    this.info = this.infoCache.get(track.id) || { state: 'loading' }
    this.changed()
    if (this.lyricsCache.has(track.id) && this.infoCache.has(track.id)) return
    // Se si saltano brani in fretta, non interrogo i servizi per ognuno.
    this.timer = setTimeout(() => {
      this.load('lyrics', track, this.lyricsCache, this.services.lyrics)
      this.load('info', track, this.infoCache, this.services.songInfo)
    }, this.delay)
  }

  async load(field, track, cache, service) {
    if (cache.has(track.id)) return
    let result
    try {
      const value = await service(track)
      result = value ? { state: 'ready', value } : { state: 'missing' }
    } catch {
      result = { state: 'failed' }
    }
    if (result.state !== 'failed') {
      cache.set(track.id, result)
      if (cache.size > 200) cache.delete(cache.keys().next().value)
    }
    if (this.track?.id !== track.id) return
    this[field] = result
    this.changed()
    if (field === 'info') this.emit('info')
  }

  // --- Comandi ----------------------------------------------------------------

  playPause(now = Date.now()) {
    if (!this.track) return
    this.track = { ...this.track, position: positionAt(this.track, now), readAt: now, playing: !this.track.playing }
    this.ignoreUntil = now + 700
    this.media.send('toggle')
    this.changed()
  }
  next(now = Date.now()) {
    this.ignoreUntil = now + 200
    this.media.send('next')
  }
  previous(now = Date.now()) {
    this.ignoreUntil = now + 200
    this.media.send('prev')
  }
  seek(seconds, now = Date.now()) {
    if (!this.track) return
    const target = Math.max(0, Math.min(seconds, this.track.duration))
    this.track = { ...this.track, position: target, readAt: now }
    this.ignoreUntil = now + 900
    this.media.send(`seek ${target.toFixed(2)}`)
    this.changed()
  }
  retry() { if (this.track) this.loadDetails(this.track) }
  cycleTempo() {
    const bpm = this.info.state === 'ready' ? this.info.value.bpm : null
    if (!bpm) return
    this.tempoFactor = this.tempoFactor === 1 ? (bpm >= 115 ? 0.5 : 2) : 1
    this.changed()
  }
}

module.exports = { Music }
