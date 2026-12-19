# Contributing to OmniAI

Start with a small reproducible issue or a focused pull request. Describe the user-visible behavior, data handled, and what happens on cancellation or failure. Include regression tests and list the platforms actually exercised.

Run `swift test` for the portable core. For the iPhone app, build with Xcode and check light and dark appearances, large text, VoiceOver and Reduce Motion. See [toolchain instructions](docs/TOOLCHAIN.md).

Use synthetic inputs. Keep credentials, private prompts, personal device identifiers, local setup reports and signing files out of submissions. Review new dependency licenses before proposing a change.
