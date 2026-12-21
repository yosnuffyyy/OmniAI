"""Synthetic Linux boot probe. Never accepts projects or interactive commands."""
import hashlib
import os
from pathlib import Path
import select
import shutil
import subprocess
import sys
import tempfile
import time

from cryptography.exceptions import InvalidTag
from cryptography.hazmat.primitives.ciphers.aead import AESGCM

SIZE = 4 * 1024 * 1024
LIMIT = 65536
PAGE = 4096
MAX_DELTA = 256 * (PAGE + 2)


def binding(base):
    if len(base) != SIZE:
        raise ValueError("Unexpected root size")
    return b"OmniC/rv64/disk/v1" + hashlib.sha256(base).digest()


def seal(key, base, disk):
    aad = binding(base)
    if len(disk) != SIZE:
        raise ValueError("Unexpected disk size")
    delta = bytearray()
    for offset in range(0, SIZE, PAGE):
        block = disk[offset:offset + PAGE]
        if block != base[offset:offset + PAGE]:
            if len(delta) >= MAX_DELTA:
                raise ValueError("Overlay budget exceeded")
            delta.extend((offset // PAGE).to_bytes(2, "big"))
            delta.extend(block)
    nonce = os.urandom(12)
    return nonce + key.encrypt(nonce, bytes(delta), aad)


def restore(key, base, blob):
    if not 28 <= len(blob) <= MAX_DELTA + 28:
        raise ValueError("Invalid checkpoint size")
    delta = key.decrypt(blob[:12], blob[12:], binding(base))
    if len(delta) % (PAGE + 2):
        raise ValueError("Incomplete page")
    disk = bytearray(base)
    previous = -1
    for start in range(0, len(delta), PAGE + 2):
        offset = int.from_bytes(delta[start:start + 2], "big") * PAGE
        if not previous < offset < SIZE:
            raise ValueError("Invalid page order or index")
        disk[offset:offset + PAGE] = delta[start + 2:start + 2 + PAGE]
        previous = offset
    return bytes(disk)


class Console:
    def __init__(self):
        self.data = bytearray()

    def feed(self, chunk):
        if len(self.data) + len(chunk) > LIMIT:
            raise BufferError("Console budget exceeded")
        self.data.extend(chunk)


def boot(folder, emulator, recovery):
    import resource

    def limits():
        resource.setrlimit(resource.RLIMIT_CORE, (0, 0))
        resource.setrlimit(resource.RLIMIT_AS, (256 << 20, 256 << 20))
        resource.setrlimit(resource.RLIMIT_CPU, (40, 40))
        resource.setrlimit(resource.RLIMIT_FSIZE, (SIZE, SIZE))

    start = time.monotonic()
    stream = Console()
    with subprocess.Popen([emulator, "-rw", "machine.cfg"], cwd=folder,
                          stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                          stderr=subprocess.STDOUT, env={"LANG": "C"},
                          preexec_fn=limits) as child:
        def wait_for(marker, stage):
            while marker not in stream.data:
                left = 60 - (time.monotonic() - start)
                if left <= 0 or not select.select([child.stdout], [], [], left)[0]:
                    raise TimeoutError(stage + " timed out")
                chunk = os.read(child.stdout.fileno(), 2048)
                if not chunk:
                    raise RuntimeError(stage + " exited early")
                stream.feed(chunk)

        def send(line):
            child.stdin.write(line + b"\n")
            child.stdin.flush()

        try:
            wait_for(b"# ", "boot")
            send(b"/bin/busybox uname -sm")
            wait_for(b"Linux riscv64", "architecture")
            ready = round(1000 * (time.monotonic() - start))
            if recovery:
                send(b"/bin/busybox cat /omni-test")
            else:
                send(b"echo omni-'checkpoint' > /omni-test && /bin/busybox sync && /bin/busybox cat /omni-test")
            wait_for(b"omni-checkpoint", "recovery" if recovery else "write")
            send(b"/bin/busybox poweroff -f")
            wait_for(b"Power off.", "shutdown")
            if child.wait(timeout=3) != 0:
                raise RuntimeError("Unclean shutdown")
        except BaseException:
            child.kill()
            child.wait()
            # Only classify known failures. Never emit raw console bytes.
            for marker in (b"Kernel panic", b"not found", b"Read-only file system",
                           b"applet not found", b"login:", b"No such file", b"reboot:"):
                if marker in stream.data:
                    print("Diagnostic:", marker.decode(), file=sys.stderr)
            print("Console bytes:", len(stream.data), file=sys.stderr)
            raise
    return ready, len(stream.data)


def probe():
    import resource

    emulator = Path(sys.argv[1]).resolve()
    images = Path(sys.argv[2])
    base = (images / "root-riscv64.bin").read_bytes()
    binding(base)
    key = AESGCM(AESGCM.generate_key(bit_length=256))
    with tempfile.TemporaryDirectory(dir="/dev/shm") as path:
        folder = Path(path)
        for name in ("bbl64.bin", "kernel-riscv64.bin"):
            shutil.copyfile(images / name, folder / name)
        (folder / "machine.cfg").write_text("""{
            version: 1, machine: "riscv64", memory_size: 64,
            bios: "bbl64.bin", kernel: "kernel-riscv64.bin",
            cmdline: "console=hvc0 root=/dev/vda rw init=/bin/sh",
            drive0: { file: "root.bin" }
        }""")
        disk = folder / "root.bin"
        disk.write_bytes(base)
        first, a = boot(folder, emulator, False)
        checkpoint = seal(key, base, disk.read_bytes())
        disk.unlink()
        try:
            restore(key, base, checkpoint[:-1] + bytes([checkpoint[-1] ^ 1]))
        except InvalidTag:
            pass
        else:
            raise RuntimeError("Modified checkpoint accepted")
        disk.write_bytes(restore(key, base, checkpoint))
        second, b = boot(folder, emulator, True)
    rss = resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss
    print(f"report={first},{second},{rss},{len(checkpoint)},{max(a,b)}")


if __name__ == "__main__":
    probe()
