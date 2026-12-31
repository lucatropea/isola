'use strict'
const S = window.Isola
const $ = (id) => document.getElementById(id)
let state = { shot: null, question: '', answer: '', waiting: false, problem: null, precise: false }
let answerShown = null
let problemShown = ''

const draft = $('draft')
const send = (text) => bridge.send('send', text ?? draft.value)

$('tools').append(
  iconButton('frame', 13, 'Inquadra un pezzo di schermo (Ctrl+Alt+S)', () => bridge.send('capture')),
  iconButton('close', 11, 'Chiudi (Esc)', () => bridge.send('close')),
)
$('shot-remove').addEventListener('click', () => bridge.send('removeShot'))
$('precise').addEventListener('click', () => bridge.send('precise'))
for (const [title, prompt] of [
  ['Spiegami', 'Spiegami cosa c\'è in questa immagine.'],
  ['Traduci', 'Traduci in italiano il testo di questa immagine.'],
  ['Riassumi', 'Riassumi in pochi punti il contenuto di questa immagine.'],
  ['Che errore è?', 'Che errore mostra questa immagine e come si risolve?'],
]) $('suggestions').append(pill(title, () => send(prompt)))
$('copy').append(copyButton(() => state.answer, 'Copia'))

draft.addEventListener('input', () => {
  bridge.send('draft', !draft.value)
  render()
})
document.addEventListener('keydown', (event) => {
  if (event.key === 'Escape') bridge.send('close')
  else if (event.key === 'Enter' && !event.shiftKey && !event.isComposing && document.activeElement === draft) send()
})

function renderAnswer() {
  if (answerShown === state.answer) return
  answerShown = state.answer
  const box = $('answer')
  const atBottom = box.scrollHeight - box.scrollTop - box.clientHeight < 30
  const nodes = S.splitAnswer(state.answer).map((block) => {
    if (block.code) {
      const wrap = make('div', 'block')
      wrap.append(make('pre', '', block.text), copyButton(() => block.text, 'Copia codice'))
      return wrap
    }
    const paragraph = make('p')
    for (const piece of S.inlineStyles(block.text)) {
      const tag = { bold: 'b', italic: 'i', code: 'code' }[piece.style]
      paragraph.append(tag ? make(tag, '', piece.text) : document.createTextNode(piece.text))
    }
    return paragraph
  })
  box.replaceChildren(...nodes)
  if (state.waiting && atBottom && box.scrollTop > 0) box.scrollTop = box.scrollHeight
}

function render() {
  $('shot').hidden = !state.shot
  if (state.shot) $('shot-image').src = state.shot.url
  draft.placeholder = state.question ? 'Chiedi ancora…' : state.shot ? 'Cosa vuoi sapere?' : 'Chiedi a Claude…'
  $('suggestions').hidden = !(state.shot && !state.question && !state.problem && !draft.value)
  $('response').hidden = !state.question && !state.problem
  $('question').hidden = !state.question
  $('question').textContent = state.question

  const signature = JSON.stringify(state.problem)
  if (signature !== problemShown) {
    problemShown = signature
    $('problem').replaceChildren(...(state.problem ? [problemView(state.problem, () => send())] : []))
  }
  $('problem').hidden = !state.problem
  $('pending').hidden = !(!state.problem && !state.answer && state.question)
  $('pending').classList.toggle('active', state.waiting)
  $('answer').hidden = !state.answer
  renderAnswer()

  const precise = $('precise')
  precise.innerHTML = icon(state.precise ? 'sparkle' : 'bolt', 11)
  precise.append(make('span', '', state.precise ? 'Preciso' : 'Veloce'))
  precise.title = state.precise ? 'Passa al modello veloce' : 'Passa al modello più preciso'
  const done = !!state.answer && !state.waiting
  $('copy').hidden = !done
  $('hint').hidden = done
}

// La zona che risponde al mouse è solo il fumetto.
new ResizeObserver(() => {
  const box = $('bubble')
  bridge.send('zone', { x: 30, y: 30, width: box.offsetWidth, height: box.offsetHeight })
}).observe($('bubble'))

bridge.on('ask', (next) => {
  state = next
  document.documentElement.style.setProperty('--accent', next.accent || '#ffffff')
  render()
})
bridge.on('reset', () => {
  draft.value = ''
  answerShown = null
  problemShown = ''
})
bridge.on('sent', () => { draft.value = '' })
bridge.on('draft', (text) => {
  draft.value = text
  bridge.send('draft', !text)
  render()
})
bridge.on('shown', (value) => {
  $('bubble').classList.toggle('shown', value)
  if (value) setTimeout(() => draft.focus(), 30)
})
bridge.on('focus', () => draft.focus())
bridge.on('pointer', () => {})
window.addEventListener('focus', () => draft.focus())
render()
