#!/usr/bin/env bash
# Builds Kotlin Multiplatform shared module -> Frameworks/BitChordShared.xcframework
# Deployment target: iOS 15.0 (supports iPhone 7 on iOS 15.8.x and newer devices).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT/SharedKMP"

export IPHONEOS_DEPLOYMENT_TARGET="${IPHONEOS_DEPLOYMENT_TARGET:-15.0}"
export IPHONESIMULATOR_DEPLOYMENT_TARGET="${IPHONESIMULATOR_DEPLOYMENT_TARGET:-15.0}"

CFG="${CONFIG:-release}"
VARIANT="$(printf '%s' "${CFG:0:1}" | tr '[:lower:]' '[:upper:]')${CFG:1}"
./gradlew ":shared:assembleBitChordShared${VARIANT}XCFramework"

SRC="shared/build/XCFrameworks/$CFG/BitChordShared.xcframework"
DEST="$ROOT/Frameworks/BitChordShared.xcframework"
mkdir -p "$ROOT/Frameworks"
rm -rf "$DEST"
cp -R "$SRC" "$DEST"
echo "OK: $DEST ($CFG, iOS 15.0+)"
