// Testi da LRCLIB (lrclib.net), BPM e tonalità da ReccoBeats (reccobeats.com): senza chiave.
'use strict'
const { cleanTitle, sameTitle, sameArtist, parseLRC } = require('./shared')

const AGENT = `Isola/${require('../package.json').version} (https://github.com/lucatropea/isola)`
const pause = (ms) => new Promise((resolve) => setTimeout(resolve, ms))

/** null se non c'è nulla (404). Se il servizio chiede di rallentare, ritenta una volta. */
async function getJSON(base, query, fetcher = fetch) {
  const url = new URL(base)
  for (const [name, value] of query) url.searchParams.set(name, value)
  for (let attempt = 0; attempt < 2; attempt++) {
    const response = await fetcher(url, { headers: { 'User-Agent': AGENT }, signal: AbortSignal.timeout(15000) })
    if (response.status === 200) return response.json()
    if (response.status === 404) return null
    if (response.status !== 429 || attempt > 0) throw new Error(`HTTP ${response.status}`)
    const wait = Number(response.headers.get('retry-after')) || 2
    await pause(Math.min(Math.max(wait, 1), 10) * 1000)
  }
  throw new Error('HTTP 429')
}

// --- Testi ------------------------------------------------------------------

function synced(record) {
  const lines = parseLRC(record.syncedLyrics || '')
  return lines.some((line) => line.text) ? lines : null
}
const splitPlain = (text) => text.split('\n').map((line) => line.trim())

/** null = il brano non è nell'archivio. */
async function lyrics(track, fetcher = fetch) {
  const length = Math.round(track.duration)
  let exact = null
  // La ricerca esatta vuole tutti i dati: senza album o durata passo alla ricerca.
  if (track.album && length > 0) {
    const query = [['track_name', track.title], ['artist_name', track.artist], ['album_name', track.album], ['duration', String(length)]]
    exact = await getJSON('https://lrclib.net/api/get', query, fetcher)
  }
  if (exact) {
    const lines = synced(exact)
    if (lines) return { kind: 'synced', lines }
    if (exact.instrumental) return { kind: 'instrumental' }
  }

  // La corrispondenza esatta non ha i tempi: cerco tra le altre versioni.
  let found = []
  try {
    const search = [['track_name', cleanTitle(track.title)], ['artist_name', track.artist]]
    found = (await getJSON('https://lrclib.net/api/search', search, fetcher)) || []
  } catch (error) {
    if (exact && exact.plainLyrics) return { kind: 'plain', lines: splitPlain(exact.plainLyrics) }
    throw error
  }

  const distance = (record) => (track.duration > 0 ? Math.abs((record.duration || 0) - track.duration) : 0)
  const matches = found
    .filter((r) => sameArtist(r.artistName || '', track.artist) && sameTitle(r.trackName || '', track.title))
    .sort((a, b) => distance(a) - distance(b))

  // I tempi valgono solo se la durata coincide quasi al secondo.
  for (const record of matches.filter((r) => track.duration > 0 && distance(r) <= 3)) {
    const lines = synced(record)
    if (lines) return { kind: 'synced', lines }
  }
  if (exact && exact.plainLyrics) return { kind: 'plain', lines: splitPlain(exact.plainLyrics) }
  for (const record of matches.filter((r) => distance(r) <= 12)) {
    if (record.plainLyrics) return { kind: 'plain', lines: splitPlain(record.plainLyrics) }
  }
  if (matches.some((r) => r.instrumental && distance(r) <= 3)) return { kind: 'instrumental' }
  return null
}

// --- BPM e tonalità ---------------------------------------------------------

const RECCO = 'https://api.reccobeats.com/v1'

/** Stesso titolo, stesso artista e durata quasi identica, dal più vicino. */
function matching(items, track) {
  const distance = (item) =>
    item.durationMs && track.duration > 0 ? Math.abs(item.durationMs / 1000 - track.duration) : 0
  return items
    .filter((item) => sameTitle(item.trackTitle, track.title) &&
      item.artists.some((a) => sameArtist(a.name, track.artist)) && distance(item) <= 5)
    .sort((a, b) => distance(a) - distance(b))
}

async function features(id, fetcher) {
  const found = (await getJSON(`${RECCO}/audio-features`, [['ids', id]], fetcher))?.content?.[0]
  if (!found) return null
  const bpm = typeof found.tempo === 'number' && found.tempo > 20 ? found.tempo : null
  const pitch = Number.isInteger(found.key) && found.key >= 0 && found.key < 12 ? found.key : null
  return bpm === null && pitch === null ? null : { bpm, pitch, mode: found.mode ?? null }
}
async function firstFeatures(items, fetcher) {
  for (const item of items.slice(0, 3)) {
    const info = await features(item.id, fetcher)
    if (info) return info
  }
  return null
}

async function songInfo(track, fetcher = fetch) {
  // Cerco la canzone dentro l'album, che è la strada più rapida, poi per titolo.
  if (track.album) {
    const albums = ((await getJSON(`${RECCO}/album/search`, [['searchText', track.album], ['size', '25']], fetcher))?.content || [])
      .filter((a) => sameTitle(a.name, track.album) && a.artists.some((x) => sameArtist(x.name, track.artist)))
    for (const album of albums.slice(0, 2)) {
      const items = (await getJSON(`${RECCO}/album/${encodeURIComponent(album.id)}/track`, [['size', '50']], fetcher))?.content || []
      const info = await firstFeatures(matching(items, track), fetcher)
      if (info) return info
    }
  }
  const title = cleanTitle(track.title)
  for (let page = 0; page < 2; page++) {
    const query = [['searchText', title], ['page', String(page)], ['size', '50']]
    const items = (await getJSON(`${RECCO}/track/search`, query, fetcher))?.content
    if (!items || !items.length) break
    const found = matching(items, track)
    const info = await firstFeatures(found, fetcher)
    if (info) return info
    if (found.length) break
  }
  return null
}

module.exports = { getJSON, lyrics, songInfo }
