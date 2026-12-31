// Tiene acceso isola-media.exe, che legge il brano da Windows, e ne ascolta le righe.
'use strict'
const { spawn } = require('node:child_process')
const EventEmitter = require('node:events')

class Media extends EventEmitter {
  constructor(program, patience = 8000) {
    super()
    this.program = program
    this.patience = patience
    this.stopped = false
    this.failures = 0
    this.browsers = false
    this.clipboard = false
  }

  start() {
    let command = this.program
    let args = []
    const env = { ...process.env }
    // Solo per le prove: un finto lettore scritto in JavaScript.
    if (command.endsWith('.js')) {
      args = [command]
      command = process.execPath
      env.ELECTRON_RUN_AS_NODE = '1'
    }
    let buffer = ''
    const child = spawn(command, args, { env, windowsHide: true, stdio: ['pipe', 'pipe', 'ignore'] })
    this.child = child
    this.emit('log', 'lettore avviato')
    // Di norma scrive ogni mezzo secondo. Se tace troppo è bloccato: lo chiudo e riparte.
    let heard = Date.now()
    const watchdog = setInterval(() => {
      if (Date.now() - heard < this.patience) return
      clearInterval(watchdog)
      this.emit('log', 'lettore bloccato: lo riavvio')
      child.kill()
    }, Math.min(2000, this.patience / 2))
    child.stdin.on('error', () => {})
    child.stdout.setEncoding('utf8')
    child.stdout.on('data', (data) => {
      heard = Date.now()
      buffer += data
      let end
      while ((end = buffer.indexOf('\n')) >= 0) {
        const line = buffer.slice(0, end)
        buffer = buffer.slice(end + 1)
        let message
        try { message = JSON.parse(line) } catch { continue }
        if (message.type === 'state') this.failures = 0
        this.emit('message', message)
      }
    })
    let over = false
    const gone = (reason) => {
      clearInterval(watchdog)
      if (over || this.stopped) return
      over = true
      this.failures += 1
      this.emit('log', `lettore chiuso (${reason?.message ?? reason})`)
      // Se continua a chiudersi (bloccato da un antivirus?) lo dico e riprovo di rado.
      if (this.failures === 3) this.emit('message', { type: 'unavailable', message: 'isola-media.exe si chiude subito' })
      this.timer = setTimeout(() => this.start(), this.failures < 3 ? 1000 : 30000)
    }
    child.on('error', gone)
    child.on('close', gone)
    if (this.browsers) this.send('browser 1')
    if (this.clipboard) this.send('clipboard 1')
  }

  send(command) {
    if (this.child?.stdin.writable) this.child.stdin.write(command + '\n')
  }

  setBrowsers(value) {
    this.browsers = value
    this.send(`browser ${value ? 1 : 0}`)
  }

  /** Con true avvisa quando viene copiato qualcosa (messaggio `clipboard`). */
  setClipboard(value) {
    this.clipboard = value
    this.send(`clipboard ${value ? 1 : 0}`)
  }

  stop() {
    this.stopped = true
    clearTimeout(this.timer)
    this.send('quit')
    this.child?.stdin.end()
  }
}

module.exports = { Media }
