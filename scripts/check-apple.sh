#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
xcodebuild -version
swift --version
logs=$(mktemp -d)
if [[ "${PHONE:-}" == compact && "${GITHUB_EVENT_NAME:-}" == push ]]; then
  export OMNIAI_PUBLIC_CATALOG=1
fi
fixture_flag=
if [[ "${GITHUB_ACTIONS:-}" == true ]]; then
  export OMNI_STORY_FIXTURE="$logs"
  base=https://huggingface.co/karpathy/tinyllamas/resolve/0bd21da7698eaf29a0d7de3992de8a46ef624add/stories260K
  for file in stories260K.bin tok512.bin; do
    curl --proto '=https' --proto-redir '=https' --max-redirs 3 --retry 2 --max-time 60 -fsSL "$base/$file" -o "$logs/$file"
  done
  echo "b0a507e7ad0f626624f17112325e66691f9076d622e1d3274d103d00299f2696  $logs/stories260K.bin" | shasum -a 256 -c -
  echo "037cb335abb25d1fa9e8ecae30ed2a3a8ace9302862ebcdc05d51a6bbb10c312  $logs/tok512.bin" | shasum -a 256 -c -
  fixture_flag=-DOMNI_MODEL_FIXTURE
fi
swift test -c release 2>&1 | tee "$logs/core"
grep -Eq 'Test run with (2[5-9]|[3-9][0-9]|[1-9][0-9]{2,}) tests.*passed' "$logs/core"
for name in encryptedLibraryLifecycle migrateEncryptedLibrary scopedAttachmentStorage uncertainEraseClearsVisibleLibrary lockingRejectsLateAuthentication failedSavePreservesCommittedDraft streamUnicodeAndTermination chatCredentialAndModelBoundaries chatHTTPFailures modelDiscoveryAndManualEntry savedChatIdentity studioBoundaries jobRecovery offlineEffects voiceFrames mediaRequests offlineVoiceGate editBoundaries effectRequestPolicy projectScope nativeReview nativeTools projectArchive atomicReview syntaxRanges gitInteroperability terminalScope terminalCommands terminalPython offlinePackages terminalNavigationAndFilters linuxReportLimits linuxDiskLifecycle linuxConsolePolicy linuxConsoleFormatting localAdmission localFormatLimits localHistoryRouting resumedModelRanges compactModelBoundaries; do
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
# Only the simulator test build exposes internals to XCTest.
args+=(-configuration Release "SWIFT_OPTIMIZATION_LEVEL=-O" "ENABLE_TESTABILITY=YES" "ARCHS=arm64" "ONLY_ACTIVE_ARCH=YES" "SWIFT_INCLUDE_PATHS=$PWD/RuntimeB $PWD/RuntimeC" "OTHER_SWIFT_FLAGS=\$(inherited) -DOMNI_B -DOMNI_C $report_flag $fixture_flag" "OTHER_LDFLAGS=\$(inherited) $PWD/.build/omni-b/libOmniWASI.a $PWD/.build/omni-c-iphonesimulator/libOmniLinux.a")
runtime=$(xcrun simctl list runtimes available -j | python3 -c 'import json,sys;print(next(r["identifier"] for r in json.load(sys.stdin)["runtimes"] if r["identifier"].endswith("iOS-18-5")))')
model="iPhone 16 Pro Max"
if [[ "$PHONE" == compact ]]; then model="iPhone SE (3rd generation)"; fi
device=$(xcrun simctl create "OmniAI-$PHONE" "$model" "$runtime")
trap 'if [[ -n "$report_flag" ]]; then rm -f App/LinuxRun.json; fi; xcrun simctl shutdown "$device" || true; xcrun simctl delete "$device"' EXIT
if [[ -n "$report_flag" ]]; then printf '[%s]\n' "$LINUX_REPORT" > App/LinuxRun.json; fi
if [[ -n "$fixture_flag" ]]; then
  grep -Fq 'offlineStoryInference() passed' "$logs/core"
  [[ ! -e AppTests/stories260K.bin && ! -e AppTests/tok512.bin ]] || exit 1
  cp "$logs/stories260K.bin" "$logs/tok512.bin" AppTests/
fi
echo "Testing $model on $runtime"
xcodebuild "${args[@]}" -destination "platform=iOS Simulator,id=$device,arch=arm64" build-for-testing
xcrun simctl bootstatus "$device" -b
if [[ "$PHONE" == max ]]; then xcrun simctl ui "$device" appearance dark; fi
xcodebuild "${args[@]}" -destination "platform=iOS Simulator,id=$device,arch=arm64" \
  -parallel-testing-enabled NO -resultBundlePath Results.xcresult test-without-building | tee "$logs/ui"
grep -Eq 'Executed [1-9][0-9]* tests?, with 0 failures' "$logs/ui"
grep -Eq 'Test Case .*testProtectedLibraryAndAttachments.* passed' "$logs/ui"
grep -Eq 'Test Case .*testFirstLaunch.* passed' "$logs/ui"
grep -Eq 'Test Case .*testStreamingObservation.* passed' "$logs/ui"
grep -Eq 'Test Case .*testReleaseWorkloads.* passed' "$logs/ui"
python3 scripts/performance.py "$logs/ui" "$model" "$runtime" > performance.json
cat performance.json
grep -Eq 'Test Case .*testChatLifecycle.* passed' "$logs/ui"
grep -Eq 'Test Case .*testMediaEdits.* passed' "$logs/ui"
grep -Eq 'Test Case .*testMovieEdit.* passed' "$logs/ui"
grep -Eq 'Test Case .*testScopedImport.* passed' "$logs/ui"
grep -Eq 'Test Case .*testOfflinePython.* passed' "$logs/ui"
grep -Eq 'Test Case .*testWASICommands.* passed' "$logs/ui"
grep -Eq 'Test Case .*testEncryptedLinuxReboot.* passed' "$logs/ui"
if [[ -n "$fixture_flag" ]]; then
  grep -Eq 'Test Case .*testOfflineModelLifecycle.* passed' "$logs/ui"
fi
