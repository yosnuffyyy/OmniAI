# OmniCode C · first Linux experiment

## Scope

Run an interpreted RV64 machine using the [TinyEMU sources and Linux fixtures](https://bellard.org/tinyemu/) on an ephemeral Ubuntu Actions worker. This experiment only uses fixed synthetic commands. Never attach user input, projects, accounts, downloads, tools or inference. No shared directory or network device is configured. The worker creates a separate network namespace and drops privileges before starting the test. These controls do not make the old emulator a hardened isolation boundary.

## What the workflow measures

- Start the emulator with 64 MiB of guest RAM and a temporary 4 MiB writable copy of the root disk. Time from process launch through the first Linux architecture result. Write and sync a marker, read it, and require a power-off signal and successful process exit.
- Collect changed 4 KiB pages after shutdown, up to 256 pages. Seal the ordered records with AES-256-GCM using a fresh key and nonce, binding the base disk digest and format. Delete the working copy. Check tamper rejection, reconstruct the disk and require a second boot, readback and clean shutdown.
- Bound each emulator process to 256 MiB address space, 40 seconds of CPU and a 60-second console deadline plus three seconds for exit. Bound combined console output to 64 KiB per boot. Log only classifications and measurements. Peak child RSS covers the emulator, excluding the host test harness.
- The Linux job publishes five counters in order (first and second command readiness in ms, peak RSS in KiB, sealed bytes and peak console bytes). Only successful reports are supplied to the matching simulator test builds. The app displays this build's report offline.

## Limits

The working disk is plaintext in a private tmpfs directory. The encrypted overlay and its random key exist only during the test. Recovery is a disk reboot within one harness session. No live VM state, durable key storage, encrypted live disk, phone performance, app isolation or distribution eligibility has been established. Do not extrapolate a single worker sample to device costs.
