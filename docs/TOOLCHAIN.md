# Running the foundation

Use Windows x64, PowerShell 7.4 or later, Git and Python 3.12 with pip. This machine has the Codex-bundled Python interpreter. The WindowsApps alias may not be a working interpreter.

1. Confirm Visual Studio C++ x64 build tools and Windows SDK 10.0.26100 are installed.
2. Install Swift with `winget install -e --id Swift.Toolchain -v 6.4.4 -s winget`. Open a fresh shell so the Swift runtime and compiler paths are active.
3. From the project root run `./scripts/install-scanners.ps1 -Python <path-to-python.exe>`. This fetches pinned archives and the public PyPI advisory database. Rerun to refresh the database.
4. Run `./scripts/check.ps1`. For formatting use `swift-format format -i -r Core Tests`. The optional nicklockwood SwiftFormat was built with `swift build -c release --product swiftformat` at the recorded revision.

On a Mac run `bash scripts/check-apple.sh`. This runs portable tests and compiles a Release build for a generic iOS simulator. The app targets iOS 17 and later. Marketplace availability is a separate decision.

Use `PHONE=compact bash scripts/check-apple.sh` or `PHONE=max bash scripts/check-apple.sh` with Xcode 16.4 and the iOS 18.5 runtime. Each creates a temporary simulator, runs XCUITest and removes that simulator. Move any prior Results.xcresult out of the repository root before rerunning. A fresh simulator is important because the test verifies first launch and persisted settings. Keep screenshots and result bundles out of version control.

GitHub Actions runs both profiles on macOS 15. The compact profile uses iPhone SE (3rd generation) and the dark profile uses iPhone 16 Pro Max. The Windows Source checks job restores pinned scanners on a clean machine. It uses public downloads and local comparison against the OSV database. Application source is never submitted to a scanner service.

Windows Swift 6.4.4 can discover zero Release tests with the default build system. The Windows check script uses the deprecated native build system for Release and rejects runs with fewer than twenty-two tests. The Mac script also requires the CryptoKit lifecycle, migration and attachment tests, bringing the minimum to twenty-five. The compact push job additionally requires live public catalog retrieval. Recheck this workaround on upgrades.
