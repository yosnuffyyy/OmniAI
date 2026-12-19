# Running the foundation

Use Windows x64, PowerShell 7.4 or later, Git and Python 3.12 with pip. This machine has the Codex-bundled Python interpreter. The WindowsApps alias may not be a working interpreter.

1. Confirm Visual Studio C++ x64 build tools and Windows SDK 10.0.26100 are installed.
2. Install Swift with `winget install -e --id Swift.Toolchain -v 6.4.4 -s winget`. Open a fresh shell so the Swift runtime and compiler paths are active.
3. From the project root run `./scripts/install-scanners.ps1 -Python <path-to-python.exe>`. This fetches pinned archives and the public PyPI advisory database. Rerun to refresh the database.
4. Run `./scripts/check.ps1`. For formatting use `swift-format format -i -r Core Tests`. The optional nicklockwood SwiftFormat was built with `swift build -c release --product swiftformat` at the recorded revision.

On a Mac with Xcode 16 or later run `bash scripts/check-apple.sh`. This runs the portable tests and compiles the iPhone target for a generic simulator without signing. Run the app separately to test the Keychain, accessibility and layout. The provisional iOS 17 minimum is independent of marketplace availability.

Windows Swift 6.4.4 can discover zero Release tests with the default build system. The Windows check script uses the deprecated native build system for Release and rejects runs with fewer than eight tests. Recheck this workaround on upgrades.
