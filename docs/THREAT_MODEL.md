# Threat model and protection inventory

**Draft before implementation.** These controls require tests. Map them to applicable [OWASP MASVS controls](https://mas.owasp.org/MASVS/) and record independent review before making public security claims.

The user chooses the destination, the content to share and the actions to allow. The native app enforces those decisions. Treat providers, models, Markdown, imports, downloaded weights, tools and guest output as untrusted inputs. The app cannot guarantee confidentiality on a compromised or unlocked device.

| Asset or event | Failure to prevent | Proposed control and proof |
|---|---|---|
| Provider credentials | A key reaches another host, the log, a model or a guest | Use a non-synchronizing [device-only Keychain item](https://developer.apple.com/documentation/security/ksecattraccessiblewhenunlockedthisdeviceonly) per credential and approved origin. Restrict access to the credential service. Test redirects, replacement, local removal, reinstall and synthetic secret scans. |
| Conversations, drafts, metadata, indexes and job IDs | A journal, migration or search leaks plaintext | Evaluate authenticated encrypted storage, including side files, before selecting a database. Separate versioned storage keys from provider secrets. Test interruption, tampering, wrong keys, uniqueness requirements, rotation and recovery without destructive reset. |
| Attachments, media and transcripts | Thumbnails, decode files, caches or backups expose private content | Prefer bounded in-memory processing. Require reviewed authenticated large-file handling, iOS file protection, protected previews and backup exclusion. Inspect temporary directories after crash and recovery. Explain that exported copies leave app protection. |
| Lock, multitasking and device loss | App snapshots, continued capture or cached data reveal content | Obscure sensitive scenes on inactivity. On lock stop audio and sensitive work, clear accessible plaintext and require reauthentication. Test passcode fallback, changed biometric enrollment, missing keys and inaccessible data. Do not promise screenshot prevention. |
| Network and cost | A remote link, retry, new endpoint or delayed task bypasses consent | Validate destination, scheme, credentials, operation, cost and permission at dispatch. Refuse unrelated redirects. Block automatic external content. Revoke queued work and stop active transfers before indicating Offline Only is active. Inspect traffic with networking available. |
| Projects, diffs, terminal and guest disks | Imported instructions or output escalates permission or changes original files | Restrict paths, links, archives and tools to the authorized copy. Encrypt staged files, history, checkpoints and overlays. Deny guest access to native secrets and network by default. Test revocation, quotas, output limits, concurrent edits and rollback. |
| Model files, dependencies and build artifacts | An untrusted download loads code or exhausts memory | Verify upstream, revision, integrity, license and format. Limit size and parsing. No downloaded native model code. Test malformed input and inspect each release binary. |

## Limits to communicate

- Temporary chats leave no persistent content in the app. A cloud provider may retain submitted data under its own terms. A provider receives readable input for inference even when transport is encrypted.
- Offline Only must block all app-initiated traffic, including background jobs and guests. Airplane mode alone cannot prove that the app enforces the switch.
- No developer recovery key. Document recovery and possible data loss before choosing lock and key replacement behavior. Confirm destructive deletion, remove associated keys when appropriate and explain limitations of flash storage and exported copies.
- A guest boundary inside the same process is a design risk. Require isolation evidence and independent review before exposing it to untrusted projects. Keep the runtime out of PAL while unresolved.
