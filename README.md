# OmniAI

**An open-source AI workspace for iPhone, built with SwiftUI.** [MIT license](LICENSE)

OmniAI is an early development preview. The iPhone target contains a Get Started screen and an Offline Only preference. The portable OmniCore package checks request permissions and keeps streaming replies separate. Chat, model inference, encrypted content storage and OmniCode are roadmap items.

## Try the preview

Open `OmniAI.xcodeproj` in Xcode 16 or later and choose an iPhone simulator running iOS 17 or later. Select **Get Started**, review Offline Only and save the setting. Relaunch to check that the choice persisted. No API key or OmniAI account is needed.

The green encryption check refers only to the saved setting. The app requests device-only, unlocked Keychain storage and reads the value back. This preview has no cloud inference, analytics or chat history. The optional source link opens GitHub outside the app.

Run `swift test` for portable tests or `bash scripts/check-apple.sh` for a Mac build. See the [Windows toolchain](docs/TOOLCHAIN.md), [dependency decisions](docs/DEPENDENCY_AUDIT.md) and [contributing guide](CONTRIBUTING.md).

## Planned chat demonstration

On a clean phone, choose a provider, paste an eligible key and tap **Connect**. See the selected model, where the message will go and whether it may cost money. Ask one question, stop the reply midway, lock the app, then reopen the partial conversation after authentication. Repeat in Temporary Chat and find no saved conversation. Turn on Offline Only and confirm that a cloud request cannot leave the phone.

This small journey exercises most of the foundations for Chat, Create and OmniCode. It forces the first build to handle money, privacy, interruption and recovery together. A separate **No API key needed** path leads to local model setup. Prove local chat and voice on the target phone early, before committing to a model size or simultaneous workloads.

## What the user sees

| Destination | Main interaction | Trust signal |
|---|---|---|
| Chat | Model picker above the conversation, composer with a dedicated live voice action | On-device or named cloud destination, Stop, temporary mode |
| Create | Image, Video, Speech, Sound Effects and Music studios with separate controls and histories | Eligible models, input preview, possible cost and real job state |
| OmniCode | Pick project, model and runtime separately. Review staged edits in a full-screen diff | Authorized files, outgoing excerpts, tool permissions and rollback |
| Library | Return to chats, media and projects without losing the current task | Local retention, deletion and explicit export boundary |
| Settings | Providers, local models and Privacy Center | Lock, Offline Only, credentials, destinations and storage |

Use native navigation and typography. Start with graphite surfaces and a restrained blue accent, with light and dark semantic equivalents. Use motion to show state changes, preserve reading position during streaming and provide reduced-motion alternatives. Never fill an unfinished destination with pretend content.

## Design review

- [Build order and first engineering task](ROADMAP.md)
- [Architecture and message lifecycle](docs/ARCHITECTURE.md)
- [Quality gates and acceptance scenarios](docs/TEST_PLAN.md)
- [Threat model and data inventory](docs/THREAT_MODEL.md)
- [Provider access and billing](docs/PROVIDER_MATRIX.md)
- [AltStore PAL and runtime decisions](docs/COMPLIANCE_MATRIX.md)
- [Development environment](docs/TOOLCHAIN.md)
