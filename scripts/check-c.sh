#!/bin/bash
set -euo pipefail
umask 077
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
fetch() {
  curl --proto '=https' --fail --silent --show-error --retry 2 --max-time 60 \
    "https://bellard.org/tinyemu/$1.tar.gz" -o "$work/$1.tar.gz"
  echo "$2  $work/$1.tar.gz" | sha256sum -c -
  tar --no-same-owner -xzf "$work/$1.tar.gz" -C "$work"
}
emu=tinyemu-2019-12-21
guest=diskimage-linux-riscv-2018-09-23
fetch "$emu" be8351f2121819b3172fcedce5cb1826fa12c87da1b7ed98f269d3e802a05555
fetch "$guest" 808ecc1b32efdd76103172129b77b46002a616dff2270664207c291e4fde9e14
bash scripts/build-c.sh linux "$work/$emu" "$work/$guest"
make -C "$work/$emu" -j2 CONFIG_SLIRP= CONFIG_INT128= CONFIG_X86EMU= CONFIG_SDL= CONFIG_FS_NET= temu
/usr/bin/python3 -B -m unittest discover -s RuntimeC
# Isolate the network, then drop privileges before running any guest code.
sudo unshare --net -- setpriv --reuid="$(id -u)" --regid="$(id -g)" --clear-groups --no-new-privs \
  env -i PATH=/usr/bin:/bin /usr/bin/python3 -B RuntimeC/guest.py "$work/$emu/temu" "$work/$guest" > "$work/result"
grep -Ex 'report=[0-9]+(,[0-9]+){4}' "$work/result" | tee -a "$GITHUB_OUTPUT"
echo 'Boot and recovery to uname (ms), peak child RSS (KiB), sealed overlay and peak console (bytes)' >> "$GITHUB_STEP_SUMMARY"
cat "$work/result" >> "$GITHUB_STEP_SUMMARY"
