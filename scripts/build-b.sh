#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
pin=0fa421193212b3fb45c7f59ec53662cc2851fcc7
dir="$PWD/.build/omni-b"
mkdir -p "$dir/upstream"
curl --fail --location --retry 3 --silent --show-error "https://codeload.github.com/wasm-micro-runtime/wasm-micro-runtime/tar.gz/$pin" -o "$dir/source.tgz"
echo "b88e781ec4b27fc568de0f758a87dd1be13e8b275efaa32bcf9d5046493dc9e7  $dir/source.tgz" | shasum -a 256 -c -
tar -xzf "$dir/source.tgz" --strip-components=1 -C "$dir/upstream" "wasm-micro-runtime-$pin/core" "wasm-micro-runtime-$pin/build-scripts"
echo "e914fc66ff1672c76c6dd910a6773e784a9589594d98628d1a643a2f7e60fb43  RuntimeB/filter.wasm" | shasum -a 256 -c -
echo "eb63c90651aaad1d8d36a88759ce9b1521033df8cbf739ad23dd1a08f0df8166  RuntimeB/python.wasm" | shasum -a 256 -c -
python3 - > "$dir/guest.inc" <<'PY'
import pathlib
for name, filename in [('guest','filter'), ('python','python')]:
    data = pathlib.Path(f'RuntimeB/{filename}.wasm').read_bytes()
    print('static const unsigned char', name + '_image[] = {')
    for offset in range(0,len(data),64):
        print(','.join(map(str,data[offset:offset+64]))+',')
    print('};')
PY
flags=()
if [[ "$(uname)" == Darwin ]]; then
  flags=(-DCMAKE_SYSTEM_NAME=iOS -DCMAKE_OSX_ARCHITECTURES=arm64 -DCMAKE_OSX_SYSROOT=iphonesimulator -DCMAKE_OSX_DEPLOYMENT_TARGET=17.0 -DCMAKE_TRY_COMPILE_TARGET_TYPE=STATIC_LIBRARY)
fi
cmake -S RuntimeB -B "$dir" -DWAMR_ROOT_DIR="$dir/upstream" -DCMAKE_BUILD_TYPE=Release "${flags[@]}"
cmake --build "$dir" --parallel 3
