# Native UI review

## Scope

The [initial violet build](https://github.com/yosnuffyyy/OmniAI/actions/runs/50550370934) ran on macOS 15 with Xcode 16.4 and fresh iOS 18.5 simulators. Both tests passed. Reviewed 23 PNGs from each simulator. The SE (3rd generation) ran in light mode and the 16 Pro Max ran in dark mode.

| Area | Captures per phone in the initial build |
|---|---|
| First run | Welcome at accessibility XL, Welcome, privacy details, choice, local models, cloud guide, preferences, save confirmation |
| Workspace | Chat and keyboard composer, Create, Image, Video, Speech, Sound Effects, Music |
| Tools | OmniCode, JSON error, empty Library, Library with synthetic draft |
| Settings | Settings and Privacy Center, then Privacy Center at accessibility XL after relaunch |

## Changes for the second pass

- Replace the sideways prompt list with suggestions that fit the width and stack when needed. Reduce the SE audio row padding.
- Improve disabled control legibility in both themes. Check the asset palette with a portable test.
- Pin portrait welcome actions clear of the home indicator at large text sizes. Balance the space around the Chat prompt.
- Capture the scrolled large-text welcome and a successful JSON preview using synthetic input. Verify saved preferences after a cold launch.

Inspect the two screenshot artifacts from the [Apple workflow](https://github.com/yosnuffyyy/OmniAI/actions/workflows/apple.yml) within seven days. The test script uses a fresh simulator for each run. Screenshots stay outside version control.

## Boundaries

No credentials, private inputs or paid calls are used. The directory shows planned integrations. There are no live provider connections, chat responses, voice sessions, media results, local model downloads or guest runtimes to review. Physical testing and future scenarios remain in the [test plan](TEST_PLAN.md). See [accessibility](ACCESSIBILITY_REPORT.md), [performance](PERFORMANCE_UI.md) and [privacy wording](PRIVACY_COPY.md).
