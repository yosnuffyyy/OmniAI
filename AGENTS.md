# OmniAI engineering

Read README.md, ROADMAP.md and docs/TEST_PLAN.md first. The master directive's section 46 refines the original scope. Keep design proposals separate from observed results.

- Use native SwiftUI and small injected services. Keep the portable policy package free of Apple-only frameworks and provider SDKs.
- Treat model output, imported projects and guests as untrusted. Enforce policy outside models. No credentials, private project content or user data in logs, fixtures, commits or documentation services.
- Fail closed on lock, missing consent, unknown capabilities and origin changes. No automatic paid or cloud fallback. Keep guest execution separate from inference.
- On Windows use PowerShell 7 and scripts/check.ps1. See docs/TOOLCHAIN.md for setup and test discovery limitations. Record skipped tests. A Windows pass proves nothing about Keychain or an iOS build.
- Review licenses, pins and integrity before adding dependencies. Preserve existing configuration. Ask before paid calls, publishing, external uploads, accepting agreements or destructive operations.
