#!/usr/bin/env bash
# Builds Rust NativeCore -> Frameworks/NativeCoreFFI.xcframework + Generated/NativeCore.swift
# Deployment target: iOS 15.0 (supports iPhone 7 on iOS 15.8.x and newer devices).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT/NativeCore"
unset CARGO_TARGET_DIR

export IPHONEOS_DEPLOYMENT_TARGET="${IPHONEOS_DEPLOYMENT_TARGET:-15.0}"
export IPHONESIMULATOR_DEPLOYMENT_TARGET="${IPHONESIMULATOR_DEPLOYMENT_TARGET:-15.0}"

read -r -a TARGETS <<< "${NATIVE_TARGETS:-aarch64-apple-ios aarch64-apple-ios-sim}"
FRAMEWORKS="$ROOT/Frameworks"

for t in "${TARGETS[@]}"; do
  cargo build --release --target "$t"
done

BINDGEN=(cargo run --release --quiet --features uniffi/cli --bin uniffi-bindgen --)
BINDINGS="$ROOT/NativeCore/bindings"
rm -rf "$BINDINGS/swift"
mkdir -p "$BINDINGS/swift"

HOST_LIB="target/${TARGETS[0]}/release/libnative_core.a"
"${BINDGEN[@]}" generate --library "$HOST_LIB" --language swift --out-dir "$BINDINGS/swift"

SWIFT_SRC="$(ls "$BINDINGS/swift/"*.swift | head -1)"
HEADER_SRC="$(ls "$BINDINGS/swift/"*.h | head -1)"
FFI_MODULE="$(basename "$HEADER_SRC" .h)"
mv "$SWIFT_SRC" "$BINDINGS/swift/NativeCore.swift"
mv "$HEADER_SRC" "$BINDINGS/swift/NativeCoreFFI.h"
sed -i '' "s/$FFI_MODULE/NativeCoreFFI/g" "$BINDINGS/swift/NativeCore.swift"

MODULE_MAP='framework module NativeCoreFFI {
    umbrella header "NativeCoreFFI.h"
    export *
    module * { export * }
}'

STAGE="$ROOT/NativeCore/build-xcframework"
rm -rf "$STAGE"
CREATE_ARGS=()

for t in "${TARGETS[@]}"; do
  if [[ "$t" == "aarch64-apple-ios" ]]; then
    DIR="ios"
    PNAME="iPhoneOS"
  else
    DIR="ios-simulator"
    PNAME="iPhoneSimulator"
  fi
  FW="$STAGE/$DIR/NativeCoreFFI.framework"
  mkdir -p "$FW/Headers" "$FW/Modules"
  cp "target/$t/release/libnative_core.a" "$FW/NativeCoreFFI"
  cp "$BINDINGS/swift/NativeCoreFFI.h" "$FW/Headers/NativeCoreFFI.h"
  printf '%s\n' "$MODULE_MAP" > "$FW/Modules/module.modulemap"
  PLIST="$FW/Info.plist"
  /usr/libexec/PlistBuddy \
    -c "Add :CFBundleDevelopmentRegion string en" \
    -c "Add :CFBundleExecutable string NativeCoreFFI" \
    -c "Add :CFBundleIdentifier string app.xiamusic.XiaMusic.native-core-ffi" \
    -c "Add :CFBundleInfoDictionaryVersion string 6.0" \
    -c "Add :CFBundleName string NativeCoreFFI" \
    -c "Add :CFBundlePackageType string FMWK" \
    -c "Add :CFBundleShortVersionString string 1.4.6" \
    -c "Add :CFBundleVersion string 122" \
    -c "Add :CFBundleSupportedPlatforms array" \
    -c "Add :CFBundleSupportedPlatforms:0 string $PNAME" \
    -c "Add :MinimumOSVersion string 15.0" \
    "$PLIST"
  CREATE_ARGS+=(-framework "$FW")
done

mkdir -p "$FRAMEWORKS"
rm -rf "$FRAMEWORKS/NativeCoreFFI.xcframework"
xcodebuild -create-xcframework "${CREATE_ARGS[@]}" -output "$FRAMEWORKS/NativeCoreFFI.xcframework"

mkdir -p "$ROOT/Generated"
cp "$BINDINGS/swift/NativeCore.swift" "$ROOT/Generated/NativeCore.swift"
echo "OK: Frameworks/NativeCoreFFI.xcframework + Generated/NativeCore.swift (iOS 15.0+)"
