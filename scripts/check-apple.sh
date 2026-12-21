#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
xcodebuild -version
swift --version
logs=$(mktemp -d)
if [[ "${PHONE:-}" == compact && "${GITHUB_EVENT_NAME:-}" == push ]]; then
  export OMNIAI_PUBLIC_CATALOG=1
fi
swift test 2>&1 | tee "$logs/core"
grep -Eq 'Test run with (2[5-9]|[3-9][0-9]|[1-9][0-9]{2,}) tests.*passed' "$logs/core"
for name in encryptedLibraryLifecycle migrateEncryptedLibrary scopedAttachmentStorage uncertainEraseClearsVisibleLibrary lockingRejectsLateAuthentication failedSavePreservesCommittedDraft streamUnicodeAndTermination chatCredentialAndModelBoundaries chatHTTPFailures modelDiscoveryAndManualEntry savedChatIdentity studioBoundaries jobRecovery offlineEffects voiceFrames mediaRequests offlineVoiceGate editBoundaries effectRequestPolicy projectScope nativeReview nativeTools projectArchive atomicReview syntaxRanges gitInteroperability terminalScope terminalCommands terminalPython offlinePackages terminalNavigationAndFilters linuxReportLimits linuxDiskLifecycle linuxConsolePolicy linuxConsoleFormatting; do
  grep -Fq "$name() passed" "$logs/core"
done
if [[ "${OMNIAI_PUBLIC_CATALOG:-}" == 1 ]]; then
  grep -Fq "livePublicCatalog() passed" "$logs/core"
fi
args=(-project OmniAI.xcodeproj -scheme OmniAI)
xcodebuild "${args[@]}" -configuration Release -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
if [[ -z "${PHONE:-}" ]]; then exit 0; fi
bash scripts/build-b.sh
bash scripts/build-c.sh iphonesimulator
report_flag=
if [[ -n "${LINUX_REPORT:-}" ]]; then
  [[ "$LINUX_REPORT" =~ ^[0-9]+(,[0-9]+){4}$ && ! -e App/LinuxRun.json ]] || exit 1
  report_flag=-DOMNI_C_REPORT
fi
args+=("ARCHS=arm64" "ONLY_ACTIVE_ARCH=YES" "SWIFT_INCLUDE_PATHS=$PWD/RuntimeB $PWD/RuntimeC" "OTHER_SWIFT_FLAGS=\$(inherited) -DOMNI_B -DOMNI_C $report_flag" "OTHER_LDFLAGS=\$(inherited) $PWD/.build/omni-b/libOmniWASI.a $PWD/.build/omni-c-iphonesimulator/libOmniLinux.a")
runtime=$(xcrun simctl list runtimes available -j | python3 -c 'import json,sys;print(next(r["identifier"] for r in json.load(sys.stdin)["runtimes"] if r["identifier"].endswith("iOS-18-5")))')
model="iPhone 16 Pro Max"
if [[ "$PHONE" == compact ]]; then model="iPhone SE (3rd generation)"; fi
device=$(xcrun simctl create "OmniAI-$PHONE" "$model" "$runtime")
trap 'if [[ -n "$report_flag" ]]; then rm -f App/LinuxRun.json; fi; xcrun simctl shutdown "$device" || true; xcrun simctl delete "$device"' EXIT
if [[ -n "$report_flag" ]]; then printf '[%s]\n' "$LINUX_REPORT" > App/LinuxRun.json; fi
echo "Testing $model on $runtime"
xcodebuild "${args[@]}" -destination "platform=iOS Simulator,id=$device,arch=arm64" build-for-testing
xcrun simctl bootstatus "$device" -b
if [[ "$PHONE" == max ]]; then xcrun simctl ui "$device" appearance dark; fi
xcodebuild "${args[@]}" -destination "platform=iOS Simulator,id=$device,arch=arm64" \
  -parallel-testing-enabled NO -resultBundlePath Results.xcresult test-without-building | tee "$logs/ui"
grep -Eq 'Executed [1-9][0-9]* tests?, with 0 failures' "$logs/ui"
grep -Eq 'Test Case .*testProtectedLibraryAndAttachments.* passed' "$logs/ui"
grep -Eq 'Test Case .*testFirstLaunch.* passed' "$logs/ui"
grep -Eq 'Test Case .*testChatLifecycle.* passed' "$logs/ui"
grep -Eq 'Test Case .*testMediaEdits.* passed' "$logs/ui"
grep -Eq 'Test Case .*testMovieEdit.* passed' "$logs/ui"
grep -Eq 'Test Case .*testScopedImport.* passed' "$logs/ui"
grep -Eq 'Test Case .*testOfflinePython.* passed' "$logs/ui"
grep -Eq 'Test Case .*testWASICommands.* passed' "$logs/ui"
grep -Eq 'Test Case .*testEncryptedLinuxReboot.* passed' "$logs/ui"
