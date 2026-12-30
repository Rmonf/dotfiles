#!/usr/bin/env bash
set -euo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"
for frag in "$DIR"/*.frag; do
    out="${frag}.qsb"
    /usr/lib/qt6/bin/qsb --glsl "100es,120,150,300es,330,440" -o "$out" "$frag"
    echo "Compiled $out"
done
