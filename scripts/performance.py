"""Extract only synthetic aggregate timings. Reject incomplete or duplicate samples."""
import json
import os
import re
import statistics
import sys
from pathlib import Path

log, model, runtime = sys.argv[1:]
fields = ("replay_100_turns", "stop_and_join", "search_full_library", "format_json")
samples = []
pattern = re.compile(r"\bOMNI_PERF (\d+) (\d+) (\d+) (\d+) (\d+)\s*$")
with Path(log).open(encoding="utf-8", errors="replace") as lines:
    for line in lines:
        match = pattern.search(line)
        if match:
            number, *values = map(int, match.groups())
            if number != len(samples) + 1 or min(values) <= 0:
                raise SystemExit("Invalid performance sample")
            samples.append(dict(zip(fields, values)))
if len(samples) != 5:
    raise SystemExit("Expected five performance samples")
print(json.dumps({
    "schema": 1, "revision": os.getenv("GITHUB_SHA"), "simulator": model,
    "runtime": runtime, "build": "Release -O with testability",
    "unit": "ns", "samples": samples,
    "median": {key: statistics.median(s[key] for s in samples) for key in fields}
}, indent=2))
