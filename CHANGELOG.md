# Changelog

All notable changes to Isola are listed here. Versions follow [Semantic Versioning](https://semver.org).

## [3.3.1] - 2026-12-31

### Added
- Coffee and clipboard widgets, introduced in 3.3.0.

### Fixed
- Windows: copying something and then a password right after no longer removes the first item from the list.

## [3.3.0] - 2026-12-31

### Added
- Coffee widget: a small cup that keeps the computer awake.
- Clipboard widget: the last 20 copied texts and images, kept in memory only. Items marked as private by password managers are skipped.
- "Widget" menu to turn each one on or off.

### Fixed
- Windows: "Incolla dagli appunti" in the teleprompter editor now pastes the copied text.

## [3.2.0] - 2026-12-31

First public version of the code, for Windows and macOS.

### Added
- `config.json`: choose between Claude Code and the Claude API, set your API key, models and limits, and turn online lookups off.
- Custom keyboard shortcuts on Windows.
- "Configurazione" menu item that creates and opens the file.
- Ready-made downloads for Windows (x64) and macOS (Apple silicon and Intel).

## [3.1.0] - 2026-12-30 (Windows)

### Added
- The island can be dragged, snapped to the left, center or right, and locked in place.

### Fixed
- Playback commands no longer wait for the current song to be read.
- The progress bar no longer jumps back when the player reports an old position.

## [3.0.1] - 2026-12-29 (Windows)

### Fixed
- The island no longer disappears when a player is minimized to the desktop.

## [3.0.0] - 2026-12-29

### Added
- "Ask Claude", "Capture and ask" and the teleprompter.
- Windows version.
