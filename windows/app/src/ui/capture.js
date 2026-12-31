'use strict'
const image = document.getElementById('screen')
const box = document.getElementById('box')
const dim = document.getElementById('dim')
let start = null

const area = (event) => {
  const x = Math.min(start.x, event.clientX)
  const y = Math.min(start.y, event.clientY)
  return { x, y, width: Math.abs(event.clientX - start.x), height: Math.abs(event.clientY - start.y) }
}

/** Ritaglia alla risoluzione vera e rimpicciolisce i ritagli grandi: partono e vengono letti prima. */
function crop(rect) {
  const sx = image.naturalWidth / window.innerWidth
  const sy = image.naturalHeight / window.innerHeight
  const source = { x: rect.x * sx, y: rect.y * sy, width: rect.width * sx, height: rect.height * sy }
  const scale = Math.min(1, 1568 / Math.max(source.width, source.height))
  const canvas = document.createElement('canvas')
  canvas.width = Math.max(1, Math.round(source.width * scale))
  canvas.height = Math.max(1, Math.round(source.height * scale))
  canvas.getContext('2d').drawImage(image, source.x, source.y, source.width, source.height, 0, 0, canvas.width, canvas.height)
  let type = 'image/png'
  let url = canvas.toDataURL(type)
  if (url.length > 4_600_000) {
    type = 'image/jpeg'
    url = canvas.toDataURL(type, .85)
  }
  return { type, data: url.slice(url.indexOf(',') + 1), width: canvas.width, height: canvas.height }
}

window.addEventListener('pointerdown', (event) => {
  if (event.button !== 0) return bridge.send('captured', null)
  start = { x: event.clientX, y: event.clientY }
  document.body.setPointerCapture(event.pointerId)
})
window.addEventListener('pointermove', (event) => {
  if (!start) return
  const rect = area(event)
  dim.style.display = 'none'
  Object.assign(box.style, { display: 'block', left: `${rect.x}px`, top: `${rect.y}px`, width: `${rect.width}px`, height: `${rect.height}px` })
})
window.addEventListener('pointerup', (event) => {
  if (!start) return
  const rect = area(event)
  start = null
  // Un clic senza trascinare annulla.
  bridge.send('captured', rect.width < 6 || rect.height < 6 ? null : crop(rect))
})
window.addEventListener('keydown', (event) => { if (event.key === 'Escape') bridge.send('captured', null) })
bridge.on('screen', (url) => {
  image.onload = () => requestAnimationFrame(() => bridge.send('captureReady'))
  image.src = url
})
