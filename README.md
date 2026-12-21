# OmniAI

**An open-source AI workspace for iPhone, built with SwiftUI.** [MIT license](LICENSE)

OmniAI is an early development preview. Use the native workspace to draft questions and creative prompts, check JSON locally and browse your Library. Cloud text chat is available for testing with your own API key. Phase 4 adds experimental media and cloud voice. Local text chat and coding agents remain in development.

### Try Create and Live voice

- Open Create → Sound Effects for a local synthesizer. Choose a sound and duration. Draft text is only a title. Export a WAV or enable the encrypted Library to keep it. Select [ElevenLabs AI](https://elevenlabs.io/docs/api-reference/text-to-sound-effects/convert) to generate 1–30 seconds of MP3 from text. This requires an ElevenLabs key entered for that request, cloud access, encrypted storage and approval. The provider may retain the prompt and audio.
- From a preview or Library, choose Edit media to adjust an image, trim and fade audio, or trim and retime video. Compare before saving a separate encrypted copy or exporting outside the Library. Audio edits use WAV and video edits use MP4 up to 720p. The 16 MiB output limit applies.
- For cloud generation, enable the encrypted Library and turn off Offline Only. Enter the matching key in the studio or use a saved provider key. Review the destination and possible charges before submitting. Gemini handles [images](https://ai.google.dev/gemini-api/docs/image-generation), [speech](https://ai.google.dev/gemini-api/docs/speech-generation) and [music clips](https://ai.google.dev/gemini-api/docs/music-generation).
- [OpenRouter video](https://openrouter.ai/blog/video-generation-api/) uses Seedance. Open the Library entry to check status and download a completed clip. If an ID never arrives, check provider usage before retrying. Remote work can outlive the app. The app never automatically submits again.
- Chat → Live voice → Gemini Live uses [Gemini Live](https://ai.google.dev/gemini-api/docs/live-api/ephemeral-tokens). Your own Gemini key requests a single-use session token. Audio goes to Google. No local transcript or automatic reconnection. Session time is capped at five minutes. For On device mode, use an iOS 26 SDK build on an Apple Intelligence iPhone with [Apple’s on-device model](https://developer.apple.com/documentation/foundationmodels) downloaded and US English speech resources installed. Microphone and speech permissions are required. Recognition requires on-device processing. Listening pauses for inference and playback. Use Interrupt and listen to speak again early. No cloud fallback.

These integrations need eligible accounts. CI uses synthetic inputs and does not verify paid provider output. Providers can read sent content. Exports leave Library protection.

## Try the preview

Open `OmniAI.xcodeproj` in Xcode 16 or later and choose an iPhone simulator running iOS 17 or later. Select **Get Started**, choose a privacy mode and appearance, then save and open the workspace. No API key or OmniAI account is needed.

1. Draft a question in **Chat** or a brief in one of the five **Create** studios.
2. Select **Add to Library**. Search by text, filter by type, star a favorite or change the sort order. Swipe left and confirm to remove a draft.
3. Open **OmniCode → Try sample project**. Choose config.json, tap Format and review the diff. Apply to the working copy, then undo. For the standalone formatter, tap JSON in OmniCode. Use sample data. Review the formatted result before reuse because numeric values or duplicate keys may change during parsing.
4. Open **Settings → Privacy Center** to review Offline Only. You can also clear the session from Settings.

**Temporary by default.** On a passcode-protected iPhone, choose **Settings → Enable encrypted Library** to keep current and future Library entries. Unsaved editor text disappears on lock. Once enabled, the app locks in the background or via **Lock now**. Removing your passcode can make the Library unrecoverable. Read [storage and recovery](docs/STORAGE.md) before enabling. Use synthetic content during testing.

The green encryption check refers only to the saved setting. The app requests device-only, unlocked Keychain storage and reads the value back. Chat is temporary unless you explicitly add a transcript to the Library. The optional source link opens GitHub outside the app.

To use [cloud chat](docs/CHAT.md), turn off Offline Only in Privacy Center and save. Open Chat → Models → Cloud. Choose a provider and enter a regular API key. Use **Find models with this key** or type a custom model ID. Confirm the potentially billable verification prompt. Return to Chat after verification. Choose **Save chat to Library** from chat options and **Resume chat** from the saved item. Update the saved chat before leaving to retain new turns.

Run `swift test` for portable tests or `bash scripts/check-apple.sh` for a Mac build. See the [Windows toolchain](docs/TOOLCHAIN.md), [dependency decisions](docs/DEPENDENCY_AUDIT.md) and [contributing guide](CONTRIBUTING.md).

## Planned chat demonstration

On a clean phone, choose a provider, paste an eligible key and tap **Connect**. See the selected model, where the message will go and whether it may cost money. Ask one question, stop the reply midway, lock the app, then reopen the partial conversation after authentication. Repeat in Temporary Chat and find no saved conversation. Turn on Offline Only and confirm that a cloud request cannot leave the phone.

This small journey exercises most of the foundations for Chat, Create and OmniCode. It forces the first build to handle money, privacy, interruption and recovery together. A separate **No API key needed** path leads to local model setup. Prove local chat and voice on the target phone early, before committing to a model size or simultaneous workloads.

## Product roadmap

| Destination | Main interaction | Trust signal |
|---|---|---|
| Chat | Model picker above the conversation, composer with a dedicated live voice action | On-device or named cloud destination, Stop, temporary mode |
| Create | Image, Video, Speech, Sound Effects and Music studios with separate controls and histories | Eligible models, input preview, possible cost and real job state |
| OmniCode | Pick project, model and runtime separately. Review staged edits in a full-screen diff | Authorized files, outgoing excerpts, tool permissions and rollback |
| Library | Return to chats, media and projects without losing the current task | Local retention, deletion and explicit export boundary |
| Settings | Providers, local models and Privacy Center | Lock, Offline Only, credentials, destinations and storage |

Use native navigation and typography. Use the violet theme with adaptive graphite and off-white surfaces. Use motion to show state changes, preserve reading position during streaming and provide reduced-motion alternatives. Never fill an unfinished destination with pretend content.

## Design review

- [Current features and data handling](docs/DEVELOPMENT_STATUS.md)
- [Native design system](docs/DESIGN_SYSTEM.md) and [motion rules](docs/ANIMATION_GUIDELINES.md)
- [Simulator review](docs/UI_REVIEW.md), [accessibility](docs/ACCESSIBILITY_REPORT.md), [performance](docs/PERFORMANCE_UI.md) and [privacy wording](docs/PRIVACY_COPY.md)
- [Build order and first engineering task](ROADMAP.md)
- [Architecture and message lifecycle](docs/ARCHITECTURE.md)
- [Quality gates and acceptance scenarios](docs/TEST_PLAN.md)
- [Threat model and data inventory](docs/THREAT_MODEL.md)
- [Provider access and billing](docs/PROVIDER_MATRIX.md)
- [AltStore PAL and runtime decisions](docs/COMPLIANCE_MATRIX.md)
- [Development environment](docs/TOOLCHAIN.md)

### Phase 5 · Native projects

Import a small folder from On My iPhone. Search names and file contents, edit or format JSON, and stage new files and renames. Review each change before applying to an in-memory copy. One undo checkpoint is available. Reopen the source folder if external changes block approval. With encrypted Library enabled, choose Save after applying changes or committing. Reopen saved copies from OmniCode. Unsaved edits disappear on close or background. The original folder is never written by the project tools.

- The source editor colors common keywords, comments, numbers and strings. This is lexical highlighting. Only JSON has syntax validation.
- Multi-file edits supports exact replacement and Apple Intelligence on eligible iOS 26 devices. Select 2–4 files with up to 3 KiB of combined text. Review the whole change set before applying. One undo restores the batch. No project data goes to a chat provider.
- Git shows changes against the last local commit. Commit all supported files to a new main branch history and save the project. Export a [Git bundle](https://git-scm.com/docs/git-bundle) and open it with `git clone OmniCode.bundle`. The bundle includes all committed versions in plaintext. It excludes uncommitted work. Original .git metadata, remotes and credentials are never imported.
- Native A does not execute project code or require the Unix or Linux runtimes.

### Phase 6 · Experimental OmniCode B

In the experimental simulator build, open OmniCode → Try sample project → Terminal and grant read access. Try `find . | grep swift`, `cat README.md | wc -w` or `ls | wc -l`. The terminal operates on the current working copy. Run `python -c 'print(sum(range(6)))'` or review a project script with `python demo.py`. Packages offers three offline modules for PocketPy, a Python subset. Use `pkg list` or `pkg install omnistats`, then save the project in the encrypted Library to retain selections. History is temporary. Normal builds retain native A without the guest. See [runtime comparison and build instructions](docs/RUNTIME_B.md).

### Phase 7 · Linux Lab

In the experimental iOS build, open **OmniCode → Linux console** and boot a temporary session or choose one of two encrypted Library disks. Try `uname -sm`, `write note hello`, then `cat note`. Use Save & shut down before leaving, then resume the disk to recover your file. A fresh boot restores files only. The simulator also includes a separate CI reference report. Normal Release builds omit the interpreter and images. See [build and safety limits](docs/RUNTIME_C.md).

### Phase 8 · Local models

Open **Chat → Models → Local** or **Settings → Models and providers**. Apple Intelligence supports independent chat prompts on eligible iOS 26 devices. TinyStories 260K continues short English story openings on the CPU. Select **Download 1.06 MB** with Offline Only off, or import both [stories260K.bin](https://huggingface.co/karpathy/tinyllamas/resolve/0bd21da7698eaf29a0d7de3992de8a46ef624add/stories260K/stories260K.bin) and [tok512.bin](https://huggingface.co/karpathy/tinyllamas/resolve/0bd21da7698eaf29a0d7de3992de8a46ef624add/stories260K/tok512.bin) from On My iPhone. Enable Offline Only, select **Use in Chat**, then try “Once upon”. No API key required.

Choose **GGUF** or **MLX** for SmolLM2 135M Instruct. Both formats run on the CPU. Pause and resume downloads from the same tab. Enable the encrypted Library and choose **Save chat** to keep a conversation across launches. Unsaved turns are temporary. Switching models starts a new chat. OmniCode AI edits and offline voice use the Apple model independently, subject to device eligibility. [Installation, limits and verification](docs/LOCAL_AI.md).
