// Claude direttamente dall'API di Anthropic, con una chiave dell'utente.
// Stessa forma della Session di claude.js: send(testo, immagine, handler) e close().
'use strict'
const { apiKey } = require('./config')

const VERSION = '2023-06-01'

/** null se va bene, altrimenti il problema da mostrare. */
function check(api, env = process.env) {
  if (!apiKey(api, env)) return { kind: 'noKey' }
  let url
  try { url = new URL(api.baseUrl) } catch { return { kind: 'other', message: 'baseUrl in config.json non è un indirizzo valido.' } }
  const local = ['localhost', '127.0.0.1', '[::1]'].includes(url.hostname)
  // La chiave non deve mai viaggiare in chiaro.
  if (url.protocol !== 'https:' && !(local && url.protocol === 'http:')) {
    return { kind: 'other', message: 'baseUrl in config.json deve iniziare con https://' }
  }
  return null
}

function requestBody(api, model, system, messages) {
  const body = { model, max_tokens: api.maxTokens, system, messages, stream: true }
  if (api.effort) body.output_config = { effort: api.effort }
  // Haiku 5.5 può rispondere subito, senza ragionare prima.
  if (model.startsWith('claude-haiku-5-5')) body.thinking = { type: 'disabled' }
  return body
}

function describe(status, type, message) {
  if (status === 401 || type === 'authentication_error') return { kind: 'badKey' }
  if (status === 429 || type === 'rate_limit_error') return { kind: 'other', message: 'Troppe richieste all\'API: aspetta un momento e riprova.' }
  if (status === 529 || type === 'overloaded_error') return { kind: 'other', message: 'L\'API di Claude è sovraccarica: riprova tra poco.' }
  const detail = String(message || '').trim().slice(0, 300)
  return { kind: 'other', message: detail || `L'API ha risposto con un errore (${status}).` }
}

/** Divide un flusso SSE negli oggetti JSON delle righe `data:`. */
class EventReader {
  constructor() { this.buffer = '' }
  push(text) {
    this.buffer += text
    const events = []
    let end
    while ((end = this.buffer.indexOf('\n')) >= 0) {
      const line = this.buffer.slice(0, end).trimEnd()
      this.buffer = this.buffer.slice(end + 1)
      if (!line.startsWith('data:')) continue
      try { events.push(JSON.parse(line.slice(5))) } catch {}
    }
    return events
  }
}

class ApiSession {
  constructor(api, system, model, { env = process.env, fetcher = fetch } = {}) {
    this.api = api
    this.key = apiKey(api, env)
    this.system = system
    this.model = model
    this.fetcher = fetcher
    this.messages = []
    this.closed = false
  }

  get usable() { return !this.closed }

  async send(text, image, handler) {
    const content = []
    if (image) content.push({ type: 'image', source: { type: 'base64', media_type: image.type, data: image.data } })
    content.push({ type: 'text', text })
    const messages = [...this.messages, { role: 'user', content }]
    this.abort = new AbortController()
    const tell = (event) => { if (!this.closed) handler(event) }

    let answer = ''
    try {
      const response = await this.fetcher(`${this.api.baseUrl.replace(/\/+$/, '')}/v1/messages`, {
        method: 'POST',
        headers: { 'content-type': 'application/json', 'x-api-key': this.key, 'anthropic-version': VERSION },
        body: JSON.stringify(requestBody(this.api, this.model, this.system, messages)),
        signal: this.abort.signal,
        // Con un rinvio la chiave finirebbe a un altro indirizzo.
        redirect: 'error',
      })
      if (!response.ok) {
        const error = (await response.json().catch(() => null))?.error
        return tell({ failed: describe(response.status, error?.type, error?.message) })
      }
      const reader = new EventReader()
      const decoder = new TextDecoder()
      let stop = null
      for await (const chunk of response.body) {
        for (const event of reader.push(decoder.decode(chunk, { stream: true }))) {
          if (event.type === 'content_block_delta' && event.delta?.type === 'text_delta') {
            answer += event.delta.text
            tell({ delta: event.delta.text })
          } else if (event.type === 'message_delta') {
            stop = event.delta?.stop_reason ?? stop
          } else if (event.type === 'error') {
            return tell({ failed: describe(0, event.error?.type, event.error?.message) })
          }
        }
      }
      if (stop === null) return tell({ failed: { kind: 'other', message: 'La risposta si è interrotta. Riprova.' } })
      if (stop === 'refusal') return tell({ failed: { kind: 'other', message: 'Claude ha preferito non rispondere a questa richiesta.' } })
      if (!answer) return tell({ failed: { kind: 'other', message: 'Risposta vuota: prova ad aumentare maxTokens in config.json.' } })
      this.messages = [...messages, { role: 'assistant', content: answer }]
      tell({ done: true })
    } catch {
      tell({ failed: { kind: 'other', message: 'Non riesco a raggiungere l\'API di Claude. Controlla la connessione.' } })
    }
  }

  close() {
    this.closed = true
    this.abort?.abort()
  }
}

module.exports = { ApiSession, EventReader, check, describe, requestBody }
