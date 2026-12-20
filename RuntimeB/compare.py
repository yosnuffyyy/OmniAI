"""Cold, standalone filter probes on CI fixtures. No user input or host shell."""
import os
from pathlib import Path
import statistics
import subprocess
import tempfile
import time

root = Path(".build/omni-b").resolve()
backends = {
    "WAMR classic": [str(root / "probe")],
    "QEMU i386": ["/usr/bin/qemu-i386", str(root / "filter32")],
}
fixture = ("β\nred\nred\nblue\n" * 1024).encode()
cases = [
    ("cat", b"c", fixture),
    ("wc -l", b"l", b"4096\n"),
    ("wc -w", b"w", b"4096\n"),
    ("wc -c", b"b", b"16384\n"),
    ("head -n 2", b"h2", "β\nred\n".encode()),
    ("tail -n 1", b"t1", b"blue\n"),
    ("grep red", b"gred", b"red\nred\n" * 1024),
    ("grep no match", b"gabsent", b""),
    ("uniq", b"u", "β\nred\nblue\n".encode() * 1024),
]
report = [
    "### Experimental B · Linux runner",
    "Same 16 KiB synthetic payload per case. Each measurement starts a fresh process.",
    "Median elapsed includes launcher overhead. Peak RSS includes the runtime and process.",
    "", "| Engine | Matches | Median ms | Max RSS KiB |", "|---|---:|---:|---:|",
]
with tempfile.TemporaryDirectory() as work:
    for engine, command in backends.items():
        elapsed, rss = [], []
        for label, prefix, expected in cases:
            start = time.perf_counter_ns()
            result = subprocess.run(
                ["/usr/bin/time", "-o", "rss", "-f", "%M", *command],
                cwd=work, input=prefix + b"\n" + fixture, capture_output=True,
                env={"LC_ALL": "C"}, timeout=8, check=False,
            )
            elapsed.append((time.perf_counter_ns()-start)/1e6)
            rss.append(int((Path(work)/"rss").read_text().splitlines()[-1]))
            if result.returncode or result.stdout != expected:
                raise SystemExit(f"{engine} {label} failed: exit {result.returncode}, length {len(result.stdout)}, {result.stderr[:240]!r}")
        report.append(f"| {engine} | {len(cases)}/{len(cases)} | {statistics.median(elapsed):.2f} | {max(rss)} |")
report.append("\nQEMU is a Linux-only translation comparator. Neither result predicts phone performance.")
print("\n".join(report))
with open(os.environ["GITHUB_STEP_SUMMARY"], "a") as out:
    print("\n".join(report), file=out)
