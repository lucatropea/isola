// Le scelte che si cambiano a mano: config.json, nella cartella dati dell'app.
// Si rilegge a ogni domanda, quindi per Claude non serve riavviare Isola.
'use strict'
const fs = require('node:fs')

const DEFAULTS = {
  claude: {
    // "claude-code": il programma `claude` con il tuo accesso. "api": una chiave API di Anthropic.
    provider: 'claude-code',
    claudeCode: { fastModel: 'haiku', preciseModel: 'sonnet' },
    api: {
      key: '',
      keyEnv: 'ANTHROPIC_API_KEY',
      baseUrl: 'https://api.anthropic.com',
      fastModel: 'claude-haiku-5-5',
      preciseModel: 'claude-sonnet-5-6',
      effort: 'low',
      maxTokens: 4096,
    },
  },
  online: { lyrics: true, songInfo: true },
  shortcuts: {
    ask: 'Control+Alt+C',
    capture: 'Control+Alt+S',
    prompter: 'Control+Alt+G',
    prompterToggle: 'Control+Alt+P',
    prompterFaster: 'Control+Alt+V',
    prompterSlower: 'Control+Alt+L',
  },
}

const isObject = (value) => value !== null && typeof value === 'object' && !Array.isArray(value)

/** I valori dell'utente sopra quelli di partenza; quelli del tipo sbagliato non contano. */
function merge(base, custom) {
  if (!isObject(custom)) return structuredClone(base)
  const result = {}
  for (const [key, value] of Object.entries(base)) {
    const wanted = Object.hasOwn(custom, key) ? custom[key] : undefined
    if (isObject(value)) result[key] = merge(value, wanted)
    else result[key] = typeof wanted === typeof value ? wanted : value
  }
  return result
}

/** { config, error }: con un file illeggibile valgono i valori di partenza. */
function load(file) {
  let text
  try {
    text = fs.readFileSync(file, 'utf8')
  } catch (error) {
    if (error.code === 'ENOENT') return { config: merge(DEFAULTS), error: null }
    return { config: merge(DEFAULTS), error: error.message }
  }
  try {
    // Il Blocco note può aggiungere un BOM all'inizio.
    const config = merge(DEFAULTS, JSON.parse(text.replace(/^\uFEFF/, '')))
    if (!['claude-code', 'api'].includes(config.claude.provider)) {
      return { config, error: `provider sconosciuto: "${config.claude.provider}"` }
    }
    return { config, error: null }
  } catch (error) {
    // Il messaggio di JSON.parse riporta un pezzo del file: potrebbe esserci la chiave.
    const place = /position (\d+)/.exec(error.message)
    const line = place ? ` (riga ${text.slice(0, Number(place[1])).split('\n').length})` : ''
    return { config: merge(DEFAULTS), error: `il JSON non è valido${line}` }
  }
}

/** Crea il file la prima volta, da modificare con un editor. */
function create(file) {
  try {
    fs.writeFileSync(file, JSON.stringify(DEFAULTS, null, 2) + '\n', { flag: 'wx', mode: 0o600 })
  } catch (error) {
    if (error.code !== 'EEXIST') throw error
  }
}

/** La chiave API: prima quella del file, poi la variabile d'ambiente. */
function apiKey(api, env = process.env) {
  return (api.key || (api.keyEnv && env[api.keyEnv]) || '').trim()
}

module.exports = { DEFAULTS, load, create, merge, apiKey }
