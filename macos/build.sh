#!/bin/bash
# Compila Isola.
#   bash build.sh            la installa in ~/Applications e la apre
#   bash build.sh --package  crea dist/Isola-macOS.zip (Apple silicon e Intel), senza installare
set -euo pipefail
cd "$(dirname "$0")"

package=false
[ "${1:-}" = "--package" ] && package=true

# Con sudo i file diventano di root e l'app parte credendo che tu sia "root".
if [ "$(id -u)" = 0 ]; then
    echo "Lancia lo script senza sudo."
    exit 1
fi

if ! xcrun --find swiftc >/dev/null 2>&1; then
    echo "Mancano gli strumenti di Apple. Si apre una finestra: clicca Installa,"
    echo "aspetta che finisca e poi rilancia: bash build.sh"
    xcode-select --install || true
    exit 1
fi

compile() { # architettura, file da creare
    xcrun swiftc -O -swift-version 5 -parse-as-library -target "$1-apple-macosx14.0" Sources/*.swift -o "$2"
}

assemble() { # programma, cartella Isola.app
    mkdir -p "$2/Contents/MacOS"
    cp "$1" "$2/Contents/MacOS/Isola"
    cp Info.plist "$2/Contents/Info.plist"
    codesign --force --sign - "$2"
}

mkdir -p build
rm -f build/Isola build/Isola-arm64 build/Isola-x86_64
echo "Compilo (può volerci un minuto)..."

if $package; then
    compile arm64 build/Isola-arm64
    compile x86_64 build/Isola-x86_64
    xcrun lipo -create build/Isola-arm64 build/Isola-x86_64 -output build/Isola
    rm -rf dist
    assemble build/Isola dist/Isola.app
    ditto -c -k --keepParent dist/Isola.app dist/Isola-macOS.zip
    echo "Fatto: dist/Isola-macOS.zip"
    exit 0
fi

APP="$HOME/Applications/Isola.app"
if [ -d "$APP" ] && [ ! -O "$APP" ]; then
    echo "Isola era stata installata con sudo. Esegui una volta questa riga"
    echo "(chiede la password del Mac), poi rilancia lo script:"
    echo "    sudo chown -R $(id -un) \"$APP\" \"$PWD\""
    exit 1
fi
# Non sovrascrivere un'eventuale altra app che si chiama Isola.
if [ -d "$APP" ] && ! grep -q "local.isola.app" "$APP/Contents/Info.plist" 2>/dev/null; then
    echo "In $APP c'è già un'app diversa: spostala e rilancia."
    exit 1
fi

compile "$(uname -m)" build/Isola
pkill -x Isola 2>/dev/null || true
assemble build/Isola "$APP"
open "$APP"
echo "Fatto. Porta il mouse in alto al centro dello schermo."
