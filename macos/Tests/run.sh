#!/bin/bash
# Compila ed esegue le prove della versione Mac (senza toccare l'app installata).
set -euo pipefail
cd "$(dirname "$0")/.."
work="$(mktemp -d)"
server=""
trap '[ -n "$server" ] && kill "$server" 2>/dev/null; rm -rf "$work"' EXIT

sources=()
for file in Sources/*.swift; do
    # App.swift contiene il punto di avvio dell'app.
    [ "$(basename "$file")" = App.swift ] || sources+=("$file")
done
for name in MusicTests ClaudeTests WidgetTests; do
    xcrun swiftc -swift-version 5 -parse-as-library "${sources[@]}" "Tests/$name.swift" -o "$work/$name"
done

"$work/MusicTests"
"$work/WidgetTests" ${SNAPSHOTS:+"$SNAPSHOTS"}

node ../test-support/fake-api.js > "$work/indirizzo" &
server=$!
for _ in $(seq 50); do [ -s "$work/indirizzo" ] && break; sleep 0.1; done
"$work/ClaudeTests" "$work" "$(cat "$work/indirizzo")"
