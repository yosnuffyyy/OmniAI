# Engineering status

## Foundation

OmniCore has no third-party runtime dependencies. Public history excludes local audit files, credentials and development tools. The [threat model](THREAT_MODEL.md), [distribution review](COMPLIANCE_MATRIX.md), [dependency audit](DEPENDENCY_AUDIT.md) and [test plan](TEST_PLAN.md) govern future additions.

The first Apple [build and eight tests](https://github.com/yosnuffyyy/OmniAI/actions/runs/50539942893) established the macOS build path. Xcode 16.4 uses Swift 6.1.2 on the macOS 15 runner. Windows uses Swift 6.4.4 and Windows SDK 10.0.26100. The Windows Release test workaround is tracked in [toolchain notes](TOOLCHAIN.md).

The two hosted documentation and design connections, Context7 and Figma, still require account sign-in for authenticated use. Neither is used by the app or required to build it. XcodeBuildMCP, Instruments and device provisioning remain separate interactive Mac tasks. The hosted runner uses xcodebuild and simctl directly.

## Current data inventory

| Data | Where it goes | Lifetime |
|---|---|---|
| Offline Only | One device-only generic password item, no synchronization | Read on launch. Access is restricted to an unlocked device. Keychain items can survive reinstall. |
| Appearance, reduced app motion and haptics | Standard preferences | Across launches. No draft data. |
| Library drafts and favorites | Temporary by default, opt-in [encrypted file](STORAGE.md) with device-only Keychain key | Up to 32 entries, each limited to 32 KiB. No cloud recovery. |
| Editor text and Library search | In-process state | Lost on app lock or process exit. |
| Model directory | Bundled provider names | Editable IDs, example choices and optional provider-specific catalog lookup. A successful stream verifies a selection. |
| Provider keys | Memory or optional device-only Keychain by endpoint | Disconnect clears memory. Remove saved keys separately. |
| Messages | Confirmed provider over HTTPS | Temporary client session. Explicitly saved structured chats follow Library policy and can resume with the original model and provider. Provider retention varies. |
| Source and license links | Explicit external navigation in Settings when Offline Only is off | No prompts or app data included in the URL. |
| Test evidence | GitHub Actions artifacts | Synthetic simulator data. Attachments expire after seven days. Never run this workflow with private inputs. |

## Remaining work

A green build covers the tested preview only. VoiceOver, reduced motion on hardware, background snapshots, network isolation, Keychain behavior across lock and reinstall, battery and thermal measurements remain open. Use synthetic text only. Screen keyboards, selection, screenshots and system memory are outside the preview’s guarantees.

Phase 2 has begun with optional Library storage and device authentication. Physical verification, key rotation and large attachments remain open. Phase 3 includes [BYOK streaming chat](CHAT.md). Live account validation, voice, generation and agent execution remain open.
