# Library storage and recovery

Use test content until the physical device checks below are complete.

## User choices

By default, closing the process discards the session. Enabling storage requires a confirmation and system authentication. It imports the current Library, including favorites. Only Add to Library saves editor content. Lock now, entering the background or loss of protected data closes the workspace and discards unsaved edits. Return through Unlock. The device authenticates with Face ID, Touch ID or its passcode. A scene cover hides the workspace when inactive. It does not prevent screenshots.

The key requires [user presence](https://developer.apple.com/documentation/security/secaccesscontrolcreateflags/userpresence). Changes to enrolled faces or fingerprints do not invalidate this policy. Anyone who can authenticate with the current device credentials can unlock. The app has no biometric templates or independent password. The [passcode-dependent, device-only Keychain class](https://support.apple.com/guide/security/secb0694df1a/web) means removing the passcode can invalidate access. There is no recovery key, synchronization or supported transfer.

## Data flow

- The store creates a random 256-bit key in a separate, non-synchronizing Keychain item. The unlocked session retains a working key. Lock drops it and invalidates pending authentication. Swift and OS memory copies cannot be guaranteed to be overwritten.
- A single bounded record database holds at most 32 entries of 32 KiB each. CryptoKit AES-GCM authenticates the versioned snapshot with a fixed application and format identifier. The file contains the combined nonce, ciphertext and tag. Atomic replacement writes ciphertext only. There is no separate plaintext index or journal.
- The LibraryVault folder in Application Support is marked excluded from backup. Creation checks the flag and requests complete file protection. The record schema remains v1. On first successful unlock of an original file, authentication and schema checks precede atomic migration to the v2 envelope. A fresh 32-byte salt per write and separate Library and attachment contexts feed CryptoKit HKDF-SHA256. Each write uses a new derived AES-256-GCM key and authenticates the header. Decryption is checked before replacement. The Keychain root does not rotate on save. Unknown versions and malformed records fail closed. Authentication does not protect against restoration of an older valid snapshot.
- Clearing drafts writes an empty Library while retaining the key. Erase encrypted Library requires confirmation and device authentication, removes the key and directory, then returns to temporary mode. Partial failures may require retrying erase. A surviving key without a file, including after reinstall, needs explicit cleanup. Flash blocks, screenshots and external copies cannot be recalled.
- On read errors, retry with the phone unlocked. Never erase a Library you still need. Missing keys and damaged files may be unrecoverable.

The file layer supports encrypted attachments up to 16 MiB each. A native UUID binds each file to its identity. Studio output uses these attachments. The encrypted shelf holds prompts, options and job IDs. Playback uses memory. Removing an entry commits the shelf first, then removes its file. A crash or failed deletion can leave orphan ciphertext until Library erasure. Large streaming files and changing the root key are separate work.

## Device acceptance checklist

Use synthetic drafts. Enable storage, lock and cancel authentication. Verify denied access, successful biometric unlock, passcode fallback, backgrounding during unlock, device lock, relaunch, favorites, deletion, passcode changes and re-enrollment. Inspect the app switcher, file protection, backup contents, logs and temporary files. Exercise low storage and interrupted writes. Test passcode removal only on a dedicated test phone. Verify key and file cleanup after erase and reinstall.

Automated file tests exercise round trips, changed ciphertext, rejected wrong keys, corruption and truncation. These tests do not establish hardware behavior. Provider credentials are separate Keychain items. Explicitly saved transcript copies follow Library storage rules. See [chat](CHAT.md).

### Local editing

Image adjustments run in memory. Native audio and movie codecs use a protected, backup-excluded working directory in the app temporary container. These transient copies are readable by the unlocked app and rely on iOS file protection. They are removed after processing with another cleanup on launch. Saved copies use a new encrypted attachment and preserve the original. No editor uploads or automatic exports. Verify cleanup after termination and device lock on hardware.

### OmniCode working copies

A selected folder is read under a temporary security scope. A fresh read checks supported source files again before approval. Unsaved changes stay in memory until close, lock or background. Save explicitly to persist files, source snapshot, one undo checkpoint and local Git history in the encrypted Library. Saved projects reopen independently of their original folder. Save again after new edits or commits. The vault holds up to eight projects with a combined 6 MiB encoded limit and up to 20 commits per project. The encrypted Library file limit is 14 MiB. Removing a project removes its saved history. Clear everything includes projects. Git bundles contain unencrypted history. No persistent folder permission is saved. Individual exports leave this boundary. Files providers can use their own network connection, so use On My iPhone for offline work.

Native A accepts up to 32 UTF-8 files of 32 KiB and 1,000 lines each, 256 KiB total, five nested directories and 512 visited entries. Paths use ASCII letters, digits, spaces, underscores, dots and hyphens. Hidden entries, common build directories and unsupported extensions are skipped. Link traversal, ambiguous file names, nonregular files and bidirectional controls are rejected.
