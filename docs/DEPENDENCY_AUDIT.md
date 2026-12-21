# Dependency decisions

OmniCore has **zero external package dependencies**. Swift Testing is supplied by the toolchain. No scanner, skill, guest, model weight or third-party SDK is linked into the package.

The [upstream inventory](../tools/upstreams.json) resolves 44 project URLs from the directive to Git HEAD revisions. These are reference snapshots only. Reachability does not verify maintenance, ownership, license compatibility or release suitability. Before importing any component, verify its publisher, pinned release, checksums or signatures, supported targets, transitive licenses, advisories, privacy effects, attribution and source obligations.

| Category | Phase 0 disposition |
|---|---|
| UI, animation, syntax, Git, terminal and snapshot libraries | REFERENCE_ONLY. No binary dependencies before a real feature and comparison with system APIs. |
| SwiftUI, Foundation and Security | System frameworks for native layout, JSON and one Keychain preference. No vendored copies. CryptoKit, JavaScriptCore, SQLCipher and wrapper decisions remain open. |
| MASVS and MASTG | REFERENCE_ONLY for the threat model. Control-by-control review remains open. |
| MobSF, SwiftLint, Periphery, XcodeBuildMCP | Optional developer tooling. No local Mac or Docker host verified. Hosted builds use Xcode directly. |
| AI SDKs, local model engines, WASI, Linux userspace and full emulators | REFERENCE_ONLY. Benchmarks, isolation and licensing decisions pending. No guest packages installed into Windows. |

## Scanner dependency incident

OSV found six advisories in the initial 68-package Semgrep Python installation. Five affected mcp 1.29.0, including two high severity, and one affected wcmatch 8.5.2. The upstream wrapper constrained both versions. Removed the wrapper and those two packages with pip in the dedicated environment. Remaining unused virtual environment files stay ignored. No changes to system Python.

The installer now downloads only the hash-pinned Semgrep wheel without dependencies and extracts the native engine and DLLs. OSV found no issue for that one PyPI version. The check does not cover embedded DLLs or Swift code. The Semgrep rule detects console print calls only. Expand coverage as sensitive APIs appear.

Phase 6 exception to the reference inventory above: WAMR 2.4.6 is pinned for experimental builds only. The filter guest is first-party C compiled with Clang. The Linux CI comparison uses the Ubuntu runner's authenticated distribution packages for QEMU user mode and multilib. Neither QEMU nor iSH ships in the app. See [runtime review](RUNTIME_B.md).

The second experimental guest links [PocketPy v2.2.1](https://github.com/pocketpy/pocketpy/releases/tag/v2.2.1) (MIT), WASI libc and compiler builtins. See [component notices](../RuntimeB/PYTHON-NOTICES.txt). Release asset hashes are pinned in scripts/build-python.ps1 and the compiled module hash is pinned in scripts/build-b.sh. Repository advisories and a two-import allowlist check do not constitute a C memory safety audit. No downloaded Python packages, package hooks or guest file imports. The three optional modules are first-party source embedded in the reviewed guest.

Phase 7 uses [TinyEMU](https://bellard.org/tinyemu/) 2019-12-21 (MIT) and the author's 2018-09-23 Linux image in the Ubuntu experiment and opt-in iOS test builds. SHA-256 pins in scripts/check-c.sh match locally inspected HTTPS downloads. These legacy fixtures lack a current security review and are unsuitable for arbitrary input. Use the Ubuntu system Python cryptography package for AES-GCM. Do not redistribute the emulator or image as app assets. Audit riscv-pk, Linux, BusyBox, root packages, corresponding source and notices before any distribution decision.

scripts/build-c.sh compiles selected source units from the same pinned archives, redirects diagnostics, allocations and interpreter termination through local handlers and embeds the three RV64 images. Excludes the CLI, host disk and directory backends, HTTP, SDL, user networking and x86 emulation. No release linkage. The bridge runs in process and the legacy components remain a distribution and isolation risk.

Phase 8 adds no provider SDK or executable model packages. [karpathy/tinyllamas](https://huggingface.co/karpathy/tinyllamas/tree/0bd21da7698eaf29a0d7de3992de8a46ef624add/stories260K) declares MIT. TinyStories metadata and the two binary digests are pinned in Core/ModelAssets.swift and the Apple test script. CI retrieves these files for tests only. The normal app retrieves them only by explicit selection. The Swift decoder implements the fixed tensor layout independently. Apple manages the system model. See [local model notes](LOCAL_AI.md).

The two SmolLM2 Instruct conversions linked in [local model notes](LOCAL_AI.md) declare Apache-2.0. Core/ModelAssets.swift pins each filename, revision, size and SHA-256. No remote code or package installation is involved. CI fetches these public files into a temporary directory and checks digests before inference. The app does not redistribute them.
