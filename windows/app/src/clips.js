// Le ultime cose copiate. Restano solo in memoria: chiudendo Isola spariscono.
'use strict'

const LIMIT = 20
const IMAGES = 5
const LONGEST = 500_000

class Clips {
  constructor() {
    this.items = []
    this.last = 0
  }

  /** `content`: { text } oppure { png, thumb, size }. Dà true se l'elenco è cambiato. */
  add(content) {
    const isText = typeof content.text === 'string'
    if (isText && (!content.text.trim() || content.text.length > LONGEST)) return false
    // La stessa cosa copiata di nuovo torna in cima invece di ripetersi.
    const key = isText ? `t:${content.text}` : `i:${content.size}:${content.thumb}`
    if (this.items[0]?.key === key) return false
    const old = this.items.find((item) => item.key === key)
    const item = old || { ...content, key, id: ++this.last }
    this.items = [item, ...this.items.filter((other) => other !== old)]
    // Le immagini pesano: ne tengo poche.
    let images = 0
    this.items = this.items.filter((other) => !other.thumb || ++images <= IMAGES).slice(0, LIMIT)
    return true
  }

  get(id) { return this.items.find((item) => item.id === id) }
  remove(id) { this.items = this.items.filter((item) => item.id !== id) }
  clear() { this.items = [] }

  /** Quello che serve alla finestra: un'anteprima, non tutto il testo. */
  view() {
    return this.items.map(({ id, text, thumb, size }) =>
      (thumb ? { id, thumb, size } : { id, text: text.trim().replace(/\s+/g, ' ').slice(0, 200), full: text.slice(0, 600) }))
  }
}

module.exports = { Clips, LIMIT, IMAGES }
