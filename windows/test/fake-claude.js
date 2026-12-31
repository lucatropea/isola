// Finto `claude`: legge una riga JSON e risponde a pezzi come quello vero.
const fs = require('node:fs')
if (process.env.FAKE_CLAUDE_ARGS) fs.writeFileSync(process.env.FAKE_CLAUDE_ARGS, JSON.stringify(process.argv.slice(2)))
const out = (value) => process.stdout.write(JSON.stringify(value) + '\n')
const delta = (text) => out({ type: 'stream_event', event: { type: 'content_block_delta', delta: { type: 'text_delta', text } } })
let buffer = ''
process.stdin.on('data', (data) => {
  buffer += data
  let end
  while ((end = buffer.indexOf('\n')) >= 0) {
    const message = JSON.parse(buffer.slice(0, end))
    buffer = buffer.slice(end + 1)
    const content = message.message.content
    const question = content.find((c) => c.type === 'text').text
    const image = content.find((c) => c.type === 'image')
    if (question === 'accesso') {
      out({ type: 'result', subtype: 'success', is_error: true, result: 'Invalid API key · Please run /login' })
      continue
    }
    if (question === 'muto') continue
    const answers = process.env.FAKE_ANSWERS ? JSON.parse(fs.readFileSync(process.env.FAKE_ANSWERS, 'utf8')) : {}
    const pace = Number(process.env.FAKE_PACE) || 20
    const answer = answers[question] || (image
      ? `Vedo un'immagine di ${Math.round(image.source.data.length * 0.75 / 1024)} KB.`
      : 'Per vedere l\'indirizzo IP del PC apri **PowerShell** e scrivi:\n```powershell\nipconfig\n```\nCerca la riga `IPv4`. [link](https://esempio.invalid)')
    const pieces = answer.match(/[\s\S]{1,12}/g)
    pieces.forEach((piece, i) => setTimeout(() => delta(piece), pace * i))
    setTimeout(() => out({ type: 'result', subtype: 'success', is_error: false, result: answer }), pace * pieces.length + 30)
  }
})
process.stdin.on('end', () => process.exit(0))
