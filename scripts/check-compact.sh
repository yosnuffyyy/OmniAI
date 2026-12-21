#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
swiftc -O -whole-module-optimization -parse-as-library Core/{LocalAI,ModelAssets,CompactTokenizer,CompactLLM}.swift scripts/CompactSmoke.swift -o "$dir/probe"
cd "$dir"
./probe --manifest > files
while read -r url name size hash; do
  curl --proto '=https' --proto-redir '=https' --max-redirs 3 --retry 2 --max-time 150 --max-filesize "$size" -fsSL "$url" -o "$name"
  echo "$hash  $name" | sha256sum -c -
done < files
./probe
