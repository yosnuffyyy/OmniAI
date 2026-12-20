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

Phase 6 exception to the reference inventory above: WAMR 2.4.6 is pinned for experimental builds only. The guest is first-party C compiled with Clang. The Linux CI comparison uses the Ubuntu runner's authenticated distribution packages for QEMU user mode and multilib. Neither QEMU nor iSH ships in the app. See [runtime review](RUNTIME_B.md).
