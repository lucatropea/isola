'use strict'
const S = window.Isola
const $ = (id) => document.getElementById(id)
let speed = 130

function summary() {
  const words = S.wordCount($('text').value)
  const seconds = Math.round((words / speed) * 60)
  $('summary').textContent = `${words} parole · circa ${S.formatClock(seconds)}`
}
$('text').addEventListener('input', () => {
  bridge.send('text', $('text').value)
  summary()
})
$('paste').addEventListener('click', () => bridge.send('paste'))
$('restore').addEventListener('click', () => bridge.send('restore'))
const write = () => bridge.send('write', $('topic').value)
$('write').addEventListener('click', write)
$('topic').addEventListener('keydown', (event) => { if (event.key === 'Enter' && !event.isComposing) write() })
$('start').addEventListener('click', () => bridge.send('start'))

bridge.on('settings', (settings) => {
  speed = settings.speed
  $('text').value = settings.text
  summary()
})
bridge.on('text', (text) => {
  $('text').value = text
  if ($('text').readOnly) $('text').scrollTop = $('text').scrollHeight
  summary()
})
bridge.on('writer', (state) => {
  $('text').readOnly = state.writing
  $('paste').disabled = state.writing
  $('write').textContent = state.writing ? 'Scrivo…' : 'Prepara'
  $('restore').hidden = !state.canRestore
  $('problem').replaceChildren(...(state.problem ? [problemView(state.problem, write)] : []))
})
