#!/bin/bash
# Roda os testes. Com apenas as Command Line Tools, o Swift Testing precisa dos caminhos explícitos.
set -euo pipefail
cd "$(dirname "$0")/.."

DEV="$(xcode-select -p)"
FLAGS=()
if [[ "$DEV" == *CommandLineTools* ]]; then
    FW="$DEV/Library/Developer/Frameworks"
    LIB="$DEV/Library/Developer/usr/lib"
    FLAGS=(-Xswiftc -F -Xswiftc "$FW"
           -Xlinker -F -Xlinker "$FW"
           -Xlinker -rpath -Xlinker "$FW"
           -Xlinker -rpath -Xlinker "$LIB")
fi

echo "[1/1] Compilando e executando os testes…"
swift test ${FLAGS[@]+"${FLAGS[@]}"} "$@"
