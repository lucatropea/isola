// Claude passa dal programma `claude` (Claude Code) già installato, con l'accesso
// dell'utente: Isola non vede e non conserva password o chiavi.
'use strict'
const { spawn } = require('node:child_process')
const fs = require('node:fs')
const path = require('node:path')

function find(env = process.env, exists = fs.existsSync, platform = process.platform) {
  if (env.ISOLA_CLAUDE) return env.ISOLA_CLAUDE
  const p = platform === 'win32' ? path.win32 : path.posix
  const name = platform === 'win32' ? 'claude.exe' : 'claude'
  const places = []
  if (env.USERPROFILE || env.HOME) places.push(p.join(env.USERPROFILE || env.HOME, '.local', 'bin', name))
  if (platform === 'win32') {
    if (env.LOCALAPPDATA) places.push(p.join(env.LOCALAPPDATA, 'Microsoft', 'WinGet', 'Links', name))
    if (env.APPDATA) places.push(p.join(env.APPDATA, 'npm', 'node_modules', '@anthropic-ai', 'claude-code', 'bin', name))
  }
  for (const folder of String(env.PATH || env.Path || '').split(p.delimiter)) {
    if (folder) places.push(p.join(folder, name))
  }
  return places.find((place) => exists(place)) || null
}

// Nessuno strumento, nessun connettore, nessuna impostazione personale: Claude può solo
// rispondere con del testo, anche se sullo schermo c'è scritto "fai questo".
const args = (system, model) => [
  '-p', '--input-format', 'stream-json', '--output-format', 'stream-json', '--verbose',
  '--include-partial-messages', '--model', model, '--effort', 'low', '--tools', '', '--strict-mcp-config',
  '--setting-sources', '', '--system-prompt', system, '--no-session-persistence',
]

/** Una riga di `claude --output-format stream-json`, ridotta a ciò che serve. */
function parseLine(line) {
  let object
  try { object = JSON.parse(line) } catch { return null }
  if (object?.type === 'stream_event') {
    const delta = object.event?.type === 'content_block_delta' ? object.event.delta : null
    return delta?.type === 'text_delta' && typeof delta.text === 'string' ? { delta: delta.text } : null
  }
  if (object?.type === 'result') {
    const error = !!object.is_error || (object.subtype ?? 'success') !== 'success'
    return { finished: typeof object.result === 'string' ? object.result : '', error }
  }
  return null
}

function classify(message) {
  const lower = String(message).toLowerCase()
  const signs = ['/login', 'not logged in', 'authentication', 'oauth token', 'invalid api key']
  if (signs.some((sign) => lower.includes(sign))) return { kind: 'notLoggedIn' }
  const clean = String(message).trim()
  return { kind: 'other', message: clean ? clean.slice(-300) : 'Claude si è chiuso senza rispondere.' }
}

/** Il messaggio da scrivere sullo standard input: una riga di JSON. */
function inputLine(text, image) {
  const content = []
  if (image) content.push({ type: 'image', source: { type: 'base64', media_type: image.type, data: image.data } })
  content.push({ type: 'text', text })
  return JSON.stringify({ type: 'user', message: { role: 'user', content }, parent_tool_use_id: null }) + '\n'
}

/**
 * Un processo `claude` che resta acceso per la conversazione: si avvia mentre scrivi,
 * così quando premi Invio è già pronto.
 */
class Session {
  constructor(program, system, model, folder) {
    this.closed = false
    this.handler = null
    this.buffer = ''
    this.errors = ''
    let command = program
    let commandArgs = args(system, model)
    // Solo per le prove: un finto `claude` scritto in JavaScript.
    if (program.endsWith('.js')) {
      command = process.execPath
      commandArgs = [program, ...commandArgs]
    }
    this.process = spawn(command, commandArgs, {
      cwd: folder,
      // Senza ragionamento lungo la prima parola arriva prima.
      env: { ...process.env, MAX_THINKING_TOKENS: '0', ...(program.endsWith('.js') ? { ELECTRON_RUN_AS_NODE: '1' } : {}) },
      windowsHide: true,
      stdio: ['pipe', 'pipe', 'pipe'],
    })
    this.process.stdout.setEncoding('utf8')
    this.process.stderr.setEncoding('utf8')
    this.process.stdout.on('data', (data) => this.consume(data))
    this.process.stderr.on('data', (data) => { this.errors = (this.errors + data).slice(-2000) })
    this.process.stdin.on('error', () => {})
    this.exited = false
    this.process.on('error', (error) => {
      this.exited = true
      this.errors = error.message
      this.ended()
    })
    // `close` arriva dopo le ultime righe.
    this.process.on('close', () => {
      this.exited = true
      this.ended()
    })
  }

  get usable() { return !this.exited && !this.closed }

  send(text, image, handler) {
    this.handler = handler
    this.streamed = false
    if (this.exited) return queueMicrotask(() => this.ended())
    this.process.stdin.write(inputLine(text, image))
  }

  consume(data) {
    this.buffer += data
    let end
    while ((end = this.buffer.indexOf('\n')) >= 0) {
      const line = this.buffer.slice(0, end)
      this.buffer = this.buffer.slice(end + 1)
      const parsed = parseLine(line)
      if (!parsed) continue
      if ('delta' in parsed) {
        this.streamed = true
        this.handler?.({ delta: parsed.delta })
      } else if (parsed.error) {
        this.finish({ failed: classify(parsed.finished || this.errors) })
      } else {
        if (!this.streamed && parsed.finished) this.handler?.({ delta: parsed.finished })
        this.finish({ done: true })
      }
    }
  }

  ended() {
    if (this.handler) this.finish({ failed: classify(this.errors) })
  }

  finish(event) {
    const handler = this.handler
    this.handler = null
    handler?.(event)
  }

  close() {
    if (this.closed) return
    this.closed = true
    this.handler = null
    this.process.stdin.end()
    if (!this.exited) this.process.kill()
  }
}

module.exports = { find, args, parseLine, classify, inputLine, Session }
