# What counts as working

**Portable evidence.** Eleven Swift tests cover admission, revocation, cancellation, route identity, response isolation, byte limits, draft capacity, deletion and local JSON handling. This exercises parts of P01 and P02. Provider credential reads, real network dispatch, raw stream decoding and hardware behavior remain untested.

**Simulator checks.** [OnboardingTests](../UITests/OnboardingTests.swift) drives a fresh install through the model guide, cloud preference, Back, offline choice, Keychain save, all five tabs, JSON error handling, draft entry and a privacy change. It checks the value after a large-text relaunch. The two simulator profiles and evidence collection are documented in [the toolchain guide](TOOLCHAIN.md). The app uses a real Keychain preference. This does not demonstrate protection of chat content.

Track each case as pending, passed, failed, blocked or skipped. Preserve the revision, toolchain, platform, fixture or authorized provider, steps, observed result and sanitized evidence.

## First milestone acceptance cases

| ID | Exercise | Required observation | Where |
|---|---|---|---|
| P01 | Table-test lock, Offline Only, wrong origin, unknown model, restricted plan and missing cost consent | Zero credential reads and zero sends on initial denial. A local request needs no provider secret. A permitted cloud request uses one verified route. | Portable unit tests |
| P02 | Revoke access while a send waits. Deliver late chunks after Stop, then start another turn. | Queued work cannot dispatch after revocation. Late data changes neither response. No automatic retry. | Deterministic concurrency tests |
| P03 | Split stream events inside Unicode characters, combine events, truncate the response and exceed the size limit | Exact text on valid input. Bounded failure on invalid input. No false completion. | Adapter fixtures |
| U01 | Fresh launch, valid key, invalid key, expired key, denied model, quota and network outage | Choose → Paste → Connect targets under one minute excluding provider delay and required consent. Distinct actionable errors, masked input, no key saved on failed validation. | UI tests and observed new users |
| U02 | Scroll up during a long reply, switch tabs, return, rotate, enlarge text and enable VoiceOver and Reduce Motion | Reading position and draft survive. Stop stays reachable. No clipped controls or per-token announcement flood. | Simulator and phone |
| S01 | Save a thread, interrupt it, lock, kill and reopen the app | Snapshot obscured, authentication enforced, only saved content restored, partial reply labeled and no duplicate request. | Phone |
| S02 | Repeat with synthetic markers in a temporary chat. Inspect app files, logs, indexes, caches, journals and backup selection. | No persistent temporary content. No plaintext saved content or secret markers outside approved protected storage. | Instrumented build and phone |
| S03 | Corrupt a saved record, change keys, interrupt migration and run out of disk | Explicit recovery state. No unsafe fallback, silent deletion or false save confirmation. | Storage integration |
| S04 | Enable Offline Only while connected, with pending downloads. Exercise model discovery, chat, Markdown, studios, voice, startup and each available runtime. | A known permitted test request verifies the observer before activation. Zero app-originated outbound requests while active. Recheck on relaunch and network changes. | Controlled traffic capture on phone |
| C01 | With explicit authorization, use one eligible key and send one small prompt to the selected model | Observe a genuine stream, Stop, reported usage if available and encrypted restoration. No fixture or alternate billing route. | Live device |

## Later checks that shape the foundation

| Area | Release evidence |
|---|---|
| Local AI and voice | After installation, airplane-mode chat and audible local voice work. Test interruption, route changes, microphone shutdown and repeated model switches. Independently exercise cloud realtime voice. |
| Create | Real supported outputs in each studio. Interrupt a video submission before acknowledgment and after receipt. Reopen without double submission. Inspect downloaded media and previews. |
| OmniCode | A malicious fixture cannot expand scope. A rejected diff leaves originals unchanged. Approved changes roll back. Each runtime reports actual supported tools, exits within limits and cannot retrieve provider credentials. |
| Release | Inspect clean install, upgrade, failure recovery, accessibility, privacy disclosures, notices, source obligations, region eligibility, entitlements and exact packaged modules. |

## Quality checks at every change

1. **Before merge.** State the user-visible behavior and risks. Add a regression case for each fixed defect. Run relevant portable tests, formatting, static checks, secret and dependency scans. Review new permissions and dependency provenance. Keep fixtures, sample keys and debug routes out of production.
2. **On a Mac.** Build the iOS target, run Swift Testing or XCTest and XCUITest, review snapshots at small and large text sizes in both appearances, and run applicable sanitizers and concurrency diagnostics. Exercise loading, empty, failure, cancel and recovery states.
3. **On the phone.** Measure Release builds on iPhone 16 Pro Max and a smaller supported device. Use the same 1,000-message synthetic history, timed token replay and scripted scrolling. Record five cold and five warm launches, time to interactive, peak memory, frame hitches and Stop latency. For voice add turn latency and audio dropouts. For local models and guests add load, throughput, heat and battery. Keep raw runs and distinguish local processing from network delay.
4. **Before release.** Compare repeatable workloads to the first accepted baseline. Investigate regressions before signing off. Set device-specific budgets from measurements. Require documented data flows, design and accessibility review, known limitations, resolved high-severity issues, licensing and distribution review. Missing essential evidence keeps the affected feature out of release.

The workload size and run count are proposed starting points. No performance numbers have been measured. Aim for smooth 60 fps interactions and up to 120 Hz on supported ProMotion displays when conditions allow. Report observed frame pacing separately.

### Phase 4 acceptance

- With synthetic data, check model routing, malformed input, job ID substitution, restored state, GET-only recovery, PCM framing and locally rendered WAVs. Exercise Sound Effects on both simulators.
- On a phone with explicit spending approval, try each cloud studio once. Confirm account access, MIME, preview and export. Reopen a pending video after locking and relaunching. Verify only the original POST is billed. Test interruption before the ID arrives and over-limit output.
- With a headset and speaker separately, verify permission denial, mute, server interruption, time limit, route change, offline policy and immediate microphone shutdown on background or lock. Verify provider-side retention settings independently. No live account or phone results are inferred from CI.

### Phase 4 editing and on-device voice

Run synthetic JPEG, WAV and H.264 edits on both simulators. Check dimensions, waveform, output duration, separate Library identities, and fail-closed voice eligibility on unsupported builds. The iOS 26 SDK job compiles the physical-device target. On a supported phone install US English speech assets first, then enable airplane mode and Offline Only. Verify two contextual turns, speech interruption, permission denial, background shutdown and no network traffic. Repeat without the model and expect no fallback. Check protected editing scratch files after lock and a forced exit. With separate approval, test ElevenLabs playback, account billing and retention. Never put account keys into CI.

### Phase 5 · Native project acceptance

Run the sample with no account. Reject the first JSON formatting diff, approve the second and undo it. Exercise denied paths, collisions, oversized files, invalid JSON, stale revisions, source mutations and links with synthetic projects. Check both simulator sizes and compile the local model code separately. On a phone test Files access denial, a changed source between review and apply, explicit export, lock and background cleanup. Test adversarial file instructions with Apple Intelligence in airplane mode. Confirm that no file or tool outside the selected text is reachable.

Verify an encrypted snapshot with project files and history under the existing vault tamper, rekey rejection and removal tests. Check UTF-16 highlighting offsets. Reject duplicate and unselected paths, invalid JSON and stale revisions without partial writes. Undo the full batch. Clone synthetic Git exports on macOS, run strict Git object validation, and compare the checkout and commit messages. On a compatible iPhone verify local multi-file suggestions, language availability and interruption. Exercise save, close, unlock, resume, delete and full erasure on hardware.

### Phase 6 experimental acceptance

Verify normal Release builds without B. In the experimental build check shell and path rejection, stage and output limits, Unicode, literal matching, non-matches, guest instruction exhaustion and clean restart. Run an actual pipeline from the sample project on compact and large simulators. Compare the same synthetic filter cases in the Linux probes. Test background clearing, cancellation latency, memory pressure, thermal behavior and lack of outbound traffic on a phone before distribution.

Check Python inline and project execution, error status before downstream filters, module enable/remove and persistence, unknown pins, folder traversal, mixed pipelines, guest imports, infinite loop termination and recovery. Exercise Packages and Python output on both simulators. Manually verify script review cancellation, VoiceOver, Reduce Motion and accessibility sizes on device before release.

### Phase 7 · First boot acceptance

Given a pinned clean root and no projects, start two fresh RV64 interpreter processes. Require Linux architecture output, a synced file, clean power-off, rejection of modified disk changes and the same file after authenticated disk recovery. Abort on excess time, console, memory or disk use. Reject malformed counters. Show both runs on compact and large simulators. Phone execution, interruption, key lifecycle and distribution require separate evidence.

For embedded C, verify the same C bridge on Linux and arm64 simulators, exercise interactive input and shutdown on both profiles and require the unsigned iPhone build. Write a synthetic marker, save the disk through VaultFile, reopen with a fresh guest, verify the marker and reject modified ciphertext. Check old Library snapshots, disk independence, erase and page limits. Before release, exercise passcode lock, interruption during save, cancellation and resource pressure on physical hardware.

### Phase 8 · Local AI acceptance

Verify SHA-256 before model parsing and on reuse. Compare greedy text against the published TinyStories reference, require real prompt continuation and cancellation, test invalid files, tamper rejection, stale completion after suspension, deletion, unsupported workload combinations and a denied download. On both simulator profiles test import, streaming and removal. On an eligible phone verify Apple model availability changes, airplane mode after installation, no outbound traffic while offline, download interruption, thermal load and model switching during voice and coding work.

For SmolLM2, run scripts/check-compact.sh on Linux and require both pinned formats to answer the France capital question with Paris. Exercise mismatched range rejection, interrupted transfer from a protected partial file through a fixture transport, authenticated Library round-trip and same-model resume. Inspect the Story, GGUF and MLX tabs on both simulator profiles. Check larger models on physical devices for peak memory, cancellation, real CDN resume, offline inference, thermal refusal, and backgrounding. A portable decoder pass does not measure iOS performance.

### Phase 9 · First optimization checks

Require testStreamingObservation and testReleaseWorkloads on both Release simulator profiles. Validate every replay result, the 20-turn boundary, Stop state, full Library matches and JSON round trip. Reject missing, duplicate, out-of-order or zero-duration samples. Preserve [raw measurements](PERFORMANCE_UI.md) per revision. Keep the single long-history rendering fixture, paced replay, launch repetitions and physical-device profiling separate from the bounded service replay.
