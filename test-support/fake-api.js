// Finta API di Claude per le prove, su questo computer: stampa il suo indirizzo e risponde a pezzi.
'use strict'
const http = require('node:http')

function start() {
  const server = http.createServer((request, response) => {
    let data = ''
    request.setEncoding('utf8')
    request.on('data', (piece) => { data += piece })
    request.on('end', () => {
      const fail = (status, type, message) => {
        response.writeHead(status, { 'content-type': 'application/json' })
        response.end(JSON.stringify({ type: 'error', error: { type, message } }))
      }
      if (request.method !== 'POST' || request.url !== '/v1/messages') return fail(404, 'not_found_error', 'indirizzo sbagliato')
      if (request.headers['x-api-key'] !== 'chiave-finta') return fail(401, 'authentication_error', 'invalid x-api-key')
      if (request.headers['anthropic-version'] !== '2023-06-01') return fail(400, 'invalid_request_error', 'manca la versione')
      const body = JSON.parse(data)
      server.last = body
      const last = body.messages.at(-1).content.at(-1).text
      if (last === 'rifiuta') return fail(529, 'overloaded_error', 'overloaded')

      response.writeHead(200, { 'content-type': 'text/event-stream' })
      const send = (event) => response.write(`event: ${event.type}\ndata: ${JSON.stringify(event)}\n\n`)
      const delta = (text) => send({ type: 'content_block_delta', index: 1, delta: { type: 'text_delta', text } })
      send({ type: 'message_start', message: { id: 'msg_finto', role: 'assistant', content: [] } })
      send({ type: 'content_block_delta', index: 0, delta: { type: 'thinking_delta', thinking: '' } })
      delta(`messaggi: ${body.messages.length}, `)
      setTimeout(() => {
        if (last === 'interrompi') return response.end()
        delta('chiave ok')
        send({ type: 'message_delta', delta: { stop_reason: last === 'vietato' ? 'refusal' : 'end_turn' }, usage: { output_tokens: 5 } })
        send({ type: 'message_stop' })
        response.end()
      }, 60)
    })
  })
  return new Promise((resolve) => server.listen(0, '127.0.0.1', () => {
    server.url = `http://127.0.0.1:${server.address().port}`
    resolve(server)
  }))
}

module.exports = { start }
if (require.main === module) start().then((server) => console.log(server.url))
