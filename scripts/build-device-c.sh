#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
bash scripts/build-c.sh iphoneos
xcodebuild -project OmniAI.xcodeproj -scheme OmniAI -configuration Debug \
  -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO ARCHS=arm64 \
  "SWIFT_INCLUDE_PATHS=$PWD/RuntimeC" 'OTHER_SWIFT_FLAGS=$(inherited) -DOMNI_C' \
  "OTHER_LDFLAGS=\$(inherited) $PWD/.build/omni-c-iphoneos/libOmniLinux.a" build
