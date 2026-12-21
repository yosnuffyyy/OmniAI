#!/bin/bash
# Build an offline interpreter only. No command-line host, external filesystems or network providers.
set -euo pipefail
cd "$(dirname "$0")/.."
sdk=$1
out="$PWD/.build/omni-c-$sdk"
mkdir -p "$out"
if [[ "$sdk" == linux ]]; then
  src=$2
  images=$3
  cc=(clang)
  prefix=
  section='.section .rodata'
else
  case "$sdk" in
    iphoneos) target=arm64-apple-ios17.0 ;;
    iphonesimulator) target=arm64-apple-ios17.0-simulator ;;
    *) exit 1 ;;
  esac
  fetch() {
    curl --proto '=https' --fail --silent --show-error --retry 2 --max-time 60 \
      "https://bellard.org/tinyemu/$1.tar.gz" -o "$out/$1.tar.gz"
    echo "$2  $out/$1.tar.gz" | shasum -a 256 -c -
    tar -xzf "$out/$1.tar.gz" -C "$out"
  }
  fetch tinyemu-2019-12-21 be8351f2121819b3172fcedce5cb1826fa12c87da1b7ed98f269d3e802a05555
  fetch diskimage-linux-riscv-2018-09-23 808ecc1b32efdd76103172129b77b46002a616dff2270664207c291e4fde9e14
  src="$out/tinyemu-2019-12-21"
  images="$out/diskimage-linux-riscv-2018-09-23"
  cc=(xcrun --sdk "$sdk" clang -target "$target" -isysroot "$(xcrun --sdk "$sdk" --show-sdk-path)")
  prefix=_
  section='.section __TEXT,__const'
fi

cat > "$out/images.s" <<EOF
$section
.p2align 4
.globl ${prefix}oc_bios
${prefix}oc_bios:
.incbin "$images/bbl64.bin"
.p2align 4
.globl ${prefix}oc_kernel
${prefix}oc_kernel:
.incbin "$images/kernel-riscv64.bin"
.p2align 4
.globl ${prefix}oc_image
${prefix}oc_image:
.incbin "$images/root-riscv64.bin"
EOF
"${cc[@]}" -c "$out/images.s" -o "$out/images.o"
# TinyEMU uses one GNU byteswap helper. Use Clang on both test and device builds.
mkdir -p "$out/compat"
printf '%s\n' '#pragma once' '#define bswap_32(x) __builtin_bswap32(x)' > "$out/compat/byteswap.h"
flags=(-I"$out/compat" -O2 -fno-strict-aliasing -fwrapv -DCONFIG_RISCV_MAX_XLEN=64 -I"$src")
"${cc[@]}" "${flags[@]}" -c RuntimeC/bridge.c -o "$out/bridge.o"
objects=("$out/images.o" "$out/bridge.o")
for unit in riscv_cpu32 riscv_cpu64 riscv_machine cutils pci fs iomem simplefb softfp virtio; do
  source=$unit
  unit_flags=(-include "$PWD/RuntimeC/limits_guest.h")
  case "$unit" in
    riscv_cpu*) source=riscv_cpu; unit_flags+=("-DMAX_XLEN=${unit#riscv_cpu}");;
  esac
  sed '/^#include <assert.h>/d' "$src/$source.c" > "$out/$unit.c"
  "${cc[@]}" "${flags[@]}" "${unit_flags[@]}" -c "$out/$unit.c" -o "$out/$unit.o"
  objects+=("$out/$unit.o")
done
if [[ "$sdk" == linux ]]; then
  clang -Wl,-z,noexecstack RuntimeC/probe.c "${objects[@]}" -lm -o "$out/probe"
  sudo unshare --net -- setpriv --reuid="$(id -u)" --regid="$(id -g)" --clear-groups --no-new-privs \
    env -i PATH=/usr/bin:/bin timeout 35 "$out/probe"
else
  xcrun libtool -static -o "$out/libOmniLinux.a" "${objects[@]}"
fi
