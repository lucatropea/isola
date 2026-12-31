#!/bin/bash
# Compila isola-media.exe da Linux. Su Windows basta: cargo build --release
# Servono il target x86_64-pc-windows-gnu e mingw-w64. Con un Rust senza quel target
# (per esempio quello di apt) indica i sorgenti della libreria standard in RUST_STD_SRC.
set -euo pipefail
cd "$(dirname "$0")"
export CARGO_TARGET_X86_64_PC_WINDOWS_GNU_LINKER=x86_64-w64-mingw32-gcc
extra=()
if [ -n "${RUST_STD_SRC:-}" ]; then
  export RUSTC_BOOTSTRAP=1 __CARGO_TESTS_ONLY_SRC_ROOT="$RUST_STD_SRC"
  extra=(-Zbuild-std=std,panic_unwind)
fi
"${CARGO:-cargo}" build --release --target x86_64-pc-windows-gnu "${extra[@]}" "$@"
mkdir -p ../app/bin
cp "${CARGO_TARGET_DIR:-target}"/x86_64-pc-windows-gnu/release/isola-media.exe ../app/bin/
