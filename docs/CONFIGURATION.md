# Configuration

Isola works without any configuration. To use the Claude API, change models or set your own shortcuts, edit `config.json`.

## Where it is

Choose **Configurazione** in Isola's menu: it creates the file if needed and opens it.

| System | Path |
|---|---|
| Windows | `%APPDATA%\Isola\config.json` |
| macOS | `~/Library/Application Support/Isola/config.json` |

You only need the values you want to change. Anything missing, or of the wrong type, uses the default. The complete file with every default is [`config.example.json`](../config.example.json).

Claude settings apply to the next conversation. The `online` lookups apply from the next song on macOS; restart Isola on Windows to apply them right away. Shortcuts apply after a restart.

## Use the Claude API

1. Create a key in the [Claude Console](https://platform.claude.com).
2. Put this in `config.json`, with your key:

```json
{
  "claude": {
    "provider": "api",
    "api": { "key": "your-api-key" }
  }
}
```

API usage is billed to your API account, separately from a Claude subscription.

### Keep the key out of the file

Leave `key` empty and Isola reads the environment variable named in `keyEnv`, `ANTHROPIC_API_KEY` by default. Two things to know:

- On macOS, apps opened from the Finder don't see variables set in your shell profile, so the file is simpler there.
- Claude Code also reads `ANTHROPIC_API_KEY`. To avoid sharing it, use another name, for example `"keyEnv": "ISOLA_API_KEY"`.

If a key ends up somewhere public, delete it in the Console and create a new one.

## All options

### `claude`

| Option | Default | What it does |
|---|---|---|
| `provider` | `"claude-code"` | `"claude-code"` uses the installed `claude` program and its sign-in. `"api"` uses your API key. |
| `claudeCode.fastModel` | `"haiku"` | Model for **Veloce** answers. Accepts any model name Claude Code accepts. |
| `claudeCode.preciseModel` | `"sonnet"` | Model for **Preciso** answers and teleprompter scripts. |
| `api.key` | `""` | Your API key. Takes priority over the environment variable. |
| `api.keyEnv` | `"ANTHROPIC_API_KEY"` | Environment variable to read when `key` is empty. |
| `api.baseUrl` | `"https://api.anthropic.com"` | API address, for a gateway or proxy. Must use HTTPS, except on `localhost`. |
| `api.fastModel` | `"claude-haiku-5-5"` | Model for **Veloce** answers. |
| `api.preciseModel` | `"claude-sonnet-5-6"` | Model for **Preciso** answers and teleprompter scripts. |
| `api.effort` | `"low"` | How much work Claude puts into an answer. Set it to `""` for models that don't support effort. |
| `api.maxTokens` | `4096` | Upper limit for one answer, including any thinking. |

Current model names are in the [Claude models overview](https://platform.claude.com/docs/en/models/overview).

### `online`

| Option | Default | What it does |
|---|---|---|
| `lyrics` | `true` | Looks up lyrics on LRCLIB. |
| `songInfo` | `true` | Looks up BPM and key on ReccoBeats. |

### `shortcuts` (Windows only)

| Option | Default |
|---|---|
| `ask` | `"Control+Alt+C"` |
| `capture` | `"Control+Alt+S"` |
| `prompter` | `"Control+Alt+G"` |
| `prompterToggle` | `"Control+Alt+P"` |
| `prompterFaster` | `"Control+Alt+V"` |
| `prompterSlower` | `"Control+Alt+L"` |

Use the [Electron accelerator format](https://www.electronjs.org/docs/latest/api/accelerator), such as `"Control+Shift+Space"`. Set a shortcut to `""` to turn it off.

## If something is wrong

| Message in Isola | What to do |
|---|---|
| **Manca la chiave API** | `provider` is `"api"` but no key was found. Add it in `api.key`. |
| **La chiave API non è valida** | The API refused the key. Check that you copied all of it. |
| **C'è un errore in config.json** | The JSON is not valid, often because of a missing comma or quote. |
