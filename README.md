<div align="center">

<img src="windows/app/assets/icon.png" width="96" alt="">

# Isola

**A Dynamic Island-style app for Windows and macOS.**<br>
Your music, synced lyrics, quick answers from Claude and a teleprompter, at the top of your screen.

[![Build](https://github.com/lucatropea/isola/actions/workflows/build.yml/badge.svg)](https://github.com/lucatropea/isola/actions/workflows/build.yml)
[![Latest release](https://img.shields.io/github/v/release/lucatropea/isola)](https://github.com/lucatropea/isola/releases/latest)
![Windows 10 and 11](https://img.shields.io/badge/Windows-10%20%7C%2011-0078D4)
![macOS 14 or later](https://img.shields.io/badge/macOS-14%2B-000000)

[**Download for Windows**](https://github.com/lucatropea/isola/releases/latest/download/Isola-Windows.zip) ·
[**Download for macOS**](https://github.com/lucatropea/isola/releases/latest/download/Isola-macOS.zip) ·
[Configuration](docs/CONFIGURATION.md) ·
[Development](docs/DEVELOPMENT.md)

<img src="docs/media/music.gif" width="840" alt="The island opens under the mouse and shows the cover, BPM, key and scrolling lyrics. Skipping to the next song changes its colors.">

</div>

Isola brings the idea of the iPhone's Dynamic Island to your computer. It stays small while music plays, opens when you hover over it, and gets out of the way when you don't need it.

## Features

### Music
Cover art, playback controls and a progress bar for Spotify and Apple Music, with lyrics that scroll in time, BPM and musical key when they are available. Click a line to jump to it. On Windows it also works with other players that use the system media controls.

### Ask Claude
Press a shortcut anywhere, type a question and read the answer as it is written.

<img src="docs/media/ask.gif" width="640" alt="A small bubble opens, a question is typed and the answer appears with a code block to copy.">

### Capture and ask
Draw a rectangle on the screen, then ask about it: explain it, translate it, or find out what an error means.

<img src="docs/media/capture.gif" width="760" alt="An error message in a terminal is selected and Claude explains how to fix it.">

### Teleprompter
Your script scrolls right under the webcam, at the speed you choose. Paste your own text, or tell Claude the topic and let it write a draft.

<img src="docs/media/teleprompter.gif" width="760" alt="A script counts down and then scrolls at the top center of the screen.">

<details>
<summary>See the script editor</summary>
<br>
<img src="docs/media/editor.png" width="420" alt="The script editor, with a field to ask Claude for a draft.">
</details>

### Widgets
Two small buttons in the island, each of which you can turn off.

- **Coffee:** click the cup and your computer stays awake, screen included, until you click it again or quit Isola. A laptop still sleeps when you close the lid.
- **Clipboard:** your last 20 copied texts and images. Click one to copy it again.

<img src="docs/media/widgets.gif" width="760" alt="The coffee cup is switched on, then the list of copied items opens and one is copied again.">

Choose the ones you want from Isola's menu, under **Widget**.

### Put it where you like (Windows)
Drag the island along the top of the screen. It snaps to the left, center and right, and a double click brings it back to the center.

<img src="docs/media/move.gif" width="760" alt="The island is dragged to the left edge and sent back to the center.">

<sub>The clips show the real Windows app with made-up songs, lyrics and answers. The interface is in Italian.</sub>

## Install

### Windows 10 (1809 or later) and 11, 64-bit
1. Download [Isola-Windows.zip](https://github.com/lucatropea/isola/releases/latest/download/Isola-Windows.zip) and extract the whole folder to a place where it can stay.
2. Open `Isola.exe`.
3. The app is not signed, so Windows may show "Windows protected your PC": choose **More info**, then **Run anyway**.

To start it with Windows, right-click its icon near the clock and turn on **Apri all'avvio di Windows**.

### macOS 14 or later, Apple silicon and Intel
1. Download [Isola-macOS.zip](https://github.com/lucatropea/isola/releases/latest/download/Isola-macOS.zip), extract it and move `Isola.app` to Applications.
2. Open it. The app is not notarized, so macOS blocks it the first time: go to **System Settings > Privacy & Security** and choose **Open Anyway**.
3. Allow it to control Spotify or Music when macOS asks.

You can also build it yourself with `bash macos/build.sh`.

## Connect Claude

Music and the teleprompter work without Claude. For questions and script drafts, choose one:

| | Claude Code (default) | Claude API |
|---|---|---|
| **You need** | [Claude Code](https://code.claude.com/docs) installed and signed in | An API key from the [Claude Console](https://platform.claude.com) |
| **Set up** | Run `claude auth login` once | Set `provider` to `"api"` and add your key in `config.json` |
| **Usage** | Counts toward your Claude plan | Billed to your API account |

Open `config.json` from Isola's menu with **Configurazione**:

```json
{
  "claude": {
    "provider": "api",
    "api": { "key": "your-api-key" }
  }
}
```

Models, shortcuts and every other option are described in the [configuration guide](docs/CONFIGURATION.md).

> [!IMPORTANT]
> `config.json` is stored as plain text on your computer. Don't share it, and never commit it.

## Shortcuts

| | Windows | macOS |
|---|---|---|
| Ask Claude | <kbd>Ctrl</kbd> <kbd>Alt</kbd> <kbd>C</kbd> | <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>C</kbd> |
| Capture and ask | <kbd>Ctrl</kbd> <kbd>Alt</kbd> <kbd>S</kbd> | <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>S</kbd> |
| Open or close the teleprompter | <kbd>Ctrl</kbd> <kbd>Alt</kbd> <kbd>G</kbd> | <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>G</kbd> |
| Teleprompter: play or pause | <kbd>Ctrl</kbd> <kbd>Alt</kbd> <kbd>P</kbd> | <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>P</kbd> |
| Teleprompter: faster, slower | <kbd>Ctrl</kbd> <kbd>Alt</kbd> <kbd>V</kbd>, <kbd>L</kbd> | <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>↑</kbd>, <kbd>↓</kbd> |

On Windows you can change them in `config.json`.

## Privacy

- **Songs:** title, artist, album and duration go to [LRCLIB](https://lrclib.net) for lyrics and [ReccoBeats](https://reccobeats.com) for BPM and key. You can turn off either one.
- **Claude:** your question and the area you captured are sent only when you ask. Claude has no tools here: it can answer, but it can't touch your computer.
- **Clipboard:** what you copy stays in memory on your computer and is forgotten when you quit Isola or turn the widget off. Items that password managers mark as private are skipped.
- **Nothing else:** Isola has no account, no analytics and no server of its own, and it doesn't save your conversations.

## Project layout

```
macos/          Mac app, in Swift and SwiftUI
windows/app/    Windows app, in Electron
windows/helper/ Small Rust program that reads the Windows media controls
windows/demo/   Script that records the clips above
docs/           Configuration and development guides
```

See the [development guide](docs/DEVELOPMENT.md) to build and test it, and the [changelog](CHANGELOG.md) for what's new.

## Credits

Lyrics come from [LRCLIB](https://lrclib.net), BPM and key from [ReccoBeats](https://reccobeats.com) (estimates, not official data).

Isola is an independent project, not affiliated with Apple, Spotify, Microsoft or Anthropic. All trademarks belong to their owners.
