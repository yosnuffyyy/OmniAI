# OmniAI defensive review

Scope covers the local changes over ebfcbd5, including the Swift files under App and Core, test gates and dependency configuration. Acceptance requires clearing visible content on uncertain erase, preserving committed encrypted records on verification errors, keeping disclosure checks effective and distinguishing current guarantees from planned integrations. This is a targeted control review against [OWASP MASVS](https://mas.owasp.org/MASVS/), not certification.

## Findings and changes

- **AUTH-2, STORAGE-2 — stale session after an uncertain erase.** A synthetic store returned a storage error and subsequently reported no configuration. The previous session retained its draft and remained unlocked. The regression in Tests/VaultTests.swift failed both assertions before the fix. Core/VaultSession.swift now invalidates the workspace, clears the shelf and locks on storage errors in an enabled session. The regression passes. Authentication cancellation remains distinct from storage failure.
- **CRYPTO-2, STORAGE-1 — preserve committed data.** Setup previously used a file existence probe during cleanup even after a completed write. File visibility is an unreliable commit signal. App/VaultStore.swift now restricts rollback to setup and the write itself. Once that write returns, a verification failure retains the key and file. This change passed syntax parsing and source review. A real iOS write followed by an interrupted read remains a device check.
- **STORAGE-2 — logging coverage.** The Swift console rule previously covered print and debugPrint. It now includes NSLog, dump and os_log. A synthetic file produced three expected matches. The rule cannot establish absence of disclosures through other logging APIs, OS snapshots, keyboard features or external copies.

## Control inventory

| Area | Observed behavior and limits |
|---|---|
| Credentials and Keychain | No provider entry, secret retrieval or API adapter. PrivacyPreference uses a non-synchronized device-only item while unlocked. VaultStore uses a separate non-synchronized passcode-dependent device-only key and [user presence](https://developer.apple.com/documentation/security/secaccesscontrolcreateflags/userpresence). Device passcode fallback and re-enrollment are intentional. No provider-key isolation claim. |
| Encryption at rest | Opt-in single-file Library database. CryptoKit AES-GCM with a random 256-bit key, automatic nonce generation, version-bound authenticated data, schema and size checks. Atomic ciphertext writes use complete file protection and a backup-excluded parent. Temporary editor data is outside the persistent database. The v2 file layer rotates derived keys on writes and supports bounded attachments. Root-key replacement, anti-rollback, backup contents and device-level deletion remain unverified. |
| NETWORK-1 and NETWORK-2 | No provider transport or custom trust handler and no ATS exception observed. Source links use HTTPS. TLS authentication, redirect policy and any pinning for provider endpoints cannot be tested until a transport exists. |
| End-to-end encryption | No peer messaging protocol. Neither local encryption nor HTTPS constitutes an E2EE guarantee. |
| Local inference, agents and prompts | No local model engine, guest runtime, agent tools or model-driven permission parser. Native RequestGate defaults to locked and offline, validates route eligibility, cost and credential origin and rechecks revocation before dispatch. These are policy tests only. Offline traffic, guest isolation and prompt injection resistance need integration tests before those features ship. |
| Supply chain | SwiftPM has no external runtime packages. Workflow actions use revision pins and read-only repository access. Restoration scripts check scanner hashes. OSV covers the retained Semgrep wheel lock only. Local developer plugins and all transitive tools are outside that result. |

## Verification record

The original local review ran before migration and attachment coverage. Windows scripts/check.ps1 passed 16 tests each in Debug and Release, formatting and parsing. Gitleaks, offline Trivy secret checks, Semgrep Core and the limited offline OSV scan completed without reported findings. No provider traffic, real credentials, external targets or paid requests. The installed Codex Security check-skills workflow is for skill review only. No full Codex Security application scan was run.

Before release, run the Apple suite on this revision, including the CryptoKit lifecycle case. Inject verification failure after the first write, retry after unlock and confirm the original Library returns. On a dedicated device test biometrics, cancellation, background snapshots, passcode removal, backup exclusion, interrupted erase and reinstall using only synthetic data. See [storage checks](STORAGE.md).
