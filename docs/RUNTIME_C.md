# OmniCode C · experimental

## Embedded iOS build

The OMNI_C build links a static TinyEMU RV64 interpreter on arm64 with a pinned BIOS, kernel and 4 MiB root. The console starts a real Linux guest locally. No JIT, host shell, shared host filesystem, project mounts, model connection or network device. Swift admits fixed BusyBox commands and limited text writes to /omni_NAME. A serial actor runs bounded slices off the UI actor. Sessions pause between commands. The header identifies the disk. Stop, closing or deactivation discards unsaved changes.

Use `PHONE=compact bash scripts/check-apple.sh` for the simulator on a Mac with the configured SDK, or `bash scripts/build-device-c.sh` for the unsigned arm64 build. Both fetch pinned dependencies at build time. For private device testing use the same Debug build settings with your signing team and device destination. Do not distribute this experimental build. No image or guest executable is uploaded as a CI artifact.

The two Library slots record independently versioned 4 KiB page changes after sync and clean shutdown. Each permits 256 changed pages including filesystem metadata. Keys, device authentication, backup exclusion and atomic authenticated ciphertext writes come from the existing Library. Disk contents are plaintext in memory while running. Library limits still apply. Unsupported checkpoints fail closed. A failed save retains the previous disk. Explicit erase removes a slot from the encrypted database. It does not guarantee flash sanitization.

The interpreter has 64 MiB guest RAM, an 80 MiB allocation budget plus a separate disk, 192 input bytes, 64 KiB per response and eight history entries. A 12-second deadline and 6,000-slice cap apply per exchange. The host checks cancellation between slices. These are cooperative controls inside the app process, not an OS security boundary. No arbitrary executables or imported disks. Physical device heat, latency, lock behavior, memory pressure and redistribution review remain open.

## Separate CI reference experiment

### Scope

Run an interpreted RV64 machine using the [TinyEMU sources and Linux fixtures](https://bellard.org/tinyemu/) on an ephemeral Ubuntu Actions worker. This experiment only uses fixed synthetic commands. Never attach user input, projects, accounts, downloads, tools or inference. No shared directory or network device is configured. The worker creates a separate network namespace and drops privileges before starting the test. These controls do not make the old emulator a hardened isolation boundary.

### What the reference job measures

- Start the emulator with 64 MiB of guest RAM and a temporary 4 MiB writable copy of the root disk. Time from process launch through the first Linux architecture result. Write and sync a marker, read it, and require a power-off signal and successful process exit.
- Collect changed 4 KiB pages after shutdown, up to 256 pages. Seal the ordered records with AES-256-GCM using a fresh key and nonce, binding the base disk digest and format. Delete the working copy. Check tamper rejection, reconstruct the disk and require a second boot, readback and clean shutdown.
- Bound each emulator process to 256 MiB address space, 40 seconds of CPU and a 60-second console deadline plus three seconds for exit. Bound combined console output to 64 KiB per boot. Log only classifications and measurements. Peak child RSS covers the emulator, excluding the host test harness.
- The Linux job publishes five counters in order (first and second command readiness in ms, peak RSS in KiB, sealed bytes and peak console bytes). Only successful reports are supplied to the matching simulator test builds. The app displays this build's report offline.

### Reference job limits

The working disk is plaintext in a private tmpfs directory. The encrypted overlay and its random key exist only during the test. Recovery is a disk reboot within one harness session. No live VM state, durable key storage, encrypted live disk, phone performance, app isolation or distribution eligibility has been established. Do not extrapolate a single worker sample to device costs.
