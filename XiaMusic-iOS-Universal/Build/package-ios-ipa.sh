#!/usr/bin/env bash
# Builds an unsigned Release IPA for Xia Music iOS Universal (iPhone & iPad, iOS 15.0+).
# Must be executed on macOS with Xcode, xcodegen, Rust (aarch64-apple-ios), and JDK 21 installed.
set -euo pipefail

usage() {
  cat <<'USAGE'
Build an unsigned Release IPA for Xia Music iOS Universal (sideloading or team re-signing).

Usage:
  Build/package-ios-ipa.sh [version] [--output-dir DIR] [--overwrite] [--skip-deps] [--rebuild-deps]

Options:
  version          Optional semantic version (defaults to MARKETING_VERSION in project.yml, e.g. 1.4.6)
  --output-dir DIR Output folder for the .ipa (default: XiaMusic-iOS-Universal/Build/output)
  --overwrite      Replace an existing .ipa with the same filename
  --skip-deps      Skip building SharedKMP/NativeCore/xcodegen when already generated
  --rebuild-deps   Force rebuilding SharedKMP, NativeCore (aarch64-apple-ios), and XiaMusic.xcodeproj
  -h, --help       Show this help message
USAGE
}

fail() { printf 'Error: %s\n' "$*" >&2; exit 1; }

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
project_root="$(cd "$script_dir/.." && pwd)"
repo_root="$(cd "$project_root/.." && pwd)"

default_version="$(sed -nE 's/^[[:space:]]*MARKETING_VERSION:[[:space:]]*"([^"]+)".*/\1/p' "$project_root/project.yml" | head -1)"
default_version="${default_version:-1.4.6}"

version=""
output_dir="$project_root/Build/output"
overwrite=0
skip_deps=0
rebuild_deps=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --output-dir)
      [[ $# -ge 2 ]] || fail '--output-dir needs a path'
      output_dir="$2"
      shift 2
      ;;
    --overwrite)
      overwrite=1
      shift
      ;;
    --skip-deps)
      skip_deps=1
      shift
      ;;
    --rebuild-deps)
      rebuild_deps=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    -*)
      fail "Unknown option: $1"
      ;;
    *)
      if [[ -z "$version" ]]; then
        version="$1"
        shift
      else
        fail "Unexpected argument: $1"
      fi
      ;;
  esac
done

version="${version:-$default_version}"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "version must look like 1.4.6 (got '$version')"

[[ "$(uname -s)" == "Darwin" ]] || fail 'Building an iOS .ipa requires macOS with Xcode.'
command -v xcodebuild >/dev/null 2>&1 || fail 'xcodebuild is required'
command -v ditto >/dev/null 2>&1 || fail 'ditto is required'
command -v zipinfo >/dev/null 2>&1 || fail 'zipinfo is required'
command -v codesign >/dev/null 2>&1 || fail 'codesign is required'

cd "$project_root"

if [[ "$skip_deps" -eq 0 ]]; then
  chmod +x "$project_root/Build/"*.sh "$project_root/SharedKMP/gradlew" 2>/dev/null || true

  if [[ "$rebuild_deps" -eq 1 || ! -d "$project_root/Frameworks/BitChordShared.xcframework" ]]; then
    echo "==> Building SharedKMP BitChordShared.xcframework (iOS 15.0+)..."
    "$project_root/Build/build-shared-framework.sh"
  fi

  if [[ "$rebuild_deps" -eq 1 || ! -d "$project_root/Frameworks/NativeCoreFFI.xcframework" || ! -f "$project_root/Generated/NativeCore.swift" ]]; then
    echo "==> Building Rust NativeCoreFFI.xcframework (aarch64-apple-ios, iOS 15.0+)..."
    NATIVE_TARGETS="${NATIVE_TARGETS:-aarch64-apple-ios}" "$project_root/Build/build-native-core.sh"
  fi

  if [[ "$rebuild_deps" -eq 1 || ! -f "$project_root/XiaMusic.xcodeproj/project.pbxproj" || "$project_root/project.yml" -nt "$project_root/XiaMusic.xcodeproj/project.pbxproj" ]]; then
    command -v xcodegen >/dev/null 2>&1 || fail 'xcodegen is required (brew install xcodegen)'
    echo "==> Generating XiaMusic.xcodeproj from project.yml..."
    xcodegen generate --spec "$project_root/project.yml"
  fi
fi

[[ -d "$project_root/XiaMusic.xcodeproj" ]] || fail "Missing $project_root/XiaMusic.xcodeproj (run xcodegen generate --spec project.yml)"

mkdir -p "$output_dir"
output_dir="$(cd "$output_dir" && pwd)"

stage="$(mktemp -d "${TMPDIR:-/tmp}/xiamusic-universal-ipa.XXXXXX")"
trap 'rm -rf "$stage"' EXIT

archive="$stage/XiaMusic.xcarchive"
app="$archive/Products/Applications/XiaMusic.app"
staged_app="$stage/package/Payload/XiaMusic.app"

build_revision="${XIAMUSIC_BUILD_REVISION:-}"
if [[ -z "$build_revision" ]]; then
  if git -C "$repo_root" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    build_revision="$(git -C "$repo_root" rev-parse --short=12 HEAD)"
    if ! git -C "$repo_root" diff --quiet HEAD -- || [[ -n "$(git -C "$repo_root" ls-files --others --exclude-standard)" ]]; then
      build_revision="$build_revision-dirty"
    fi
  else
    build_revision="universal"
  fi
fi

echo "==> Archiving XiaMusic (Release, iphoneos, IPHONEOS_DEPLOYMENT_TARGET=15.0)..."
xcodebuild \
  -project "$project_root/XiaMusic.xcodeproj" \
  -scheme XiaMusic \
  -configuration Release \
  -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -archivePath "$archive" \
  -derivedDataPath "$stage/DerivedData" \
  archive \
  IPHONEOS_DEPLOYMENT_TARGET=15.0 \
  XIAMUSIC_BUILD_REVISION="$build_revision" \
  XIAMUSIC_UPDATE_CHANNEL="${XIAMUSIC_UPDATE_CHANNEL:-stable}" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY=

[[ -d "$app" ]] || fail "Archive did not contain XiaMusic.app: $app"

plist="$app/Info.plist"
short_version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$plist")"
[[ "$short_version" == "$version" ]] || fail "Archive version is $short_version, not requested version $version"
build_version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$plist")"
[[ "$build_version" =~ ^[0-9]+$ ]] || fail 'Archive has no numeric CFBundleVersion'

ipa="$output_dir/XiaMusic-$version-build$build_version-ios-unsigned.ipa"
[[ ! -e "$ipa" || "$overwrite" -eq 1 ]] || fail "IPA already exists: $ipa (pass --overwrite to replace it)"

mkdir -p "$stage/package/Payload"
ditto "$app" "$staged_app"

find "$staged_app" -name embedded.mobileprovision -type f -delete
find "$staged_app" -name embedded.provisionprofile -type f -delete

# Ad-hoc sign with the shared App Group entitlement so sideloading tools (SideStore,
# AltStore, Feather, ESign, Sideloadly) preserve the widget/main-app App Group request.
request="$stage/request.plist"
/usr/libexec/PlistBuddy -c 'Add :com.apple.security.application-groups array' \
  -c 'Add :com.apple.security.application-groups:0 string group.app.xiamusic.XiaMusic' "$request" >/dev/null

if [[ -d "$staged_app/Frameworks" ]]; then
  while IFS= read -r -d '' framework; do
    codesign --force --sign - --timestamp=none "$framework"
  done < <(find "$staged_app/Frameworks" -maxdepth 1 \( -name '*.framework' -o -name '*.dylib' \) -print0)
fi

if [[ -d "$staged_app/PlugIns/XiaMusicWidget.appex" ]]; then
  codesign --force --sign - --timestamp=none --entitlements "$request" "$staged_app/PlugIns/XiaMusicWidget.appex"
  codesign -d --entitlements :- "$staged_app/PlugIns/XiaMusicWidget.appex" 2>/dev/null | grep -Fq group.app.xiamusic.XiaMusic \
    || fail "XiaMusicWidget.appex does not carry group.app.xiamusic.XiaMusic entitlement"
fi

codesign --force --sign - --timestamp=none --entitlements "$request" "$staged_app"
codesign -d --entitlements :- "$staged_app" 2>/dev/null | grep -Fq group.app.xiamusic.XiaMusic \
  || fail "XiaMusic.app does not carry group.app.xiamusic.XiaMusic entitlement"

codesign --verify --deep --strict "$staged_app"

rm -f "$ipa"
(cd "$stage/package" && /usr/bin/zip -qry "$ipa" Payload)

zipinfo -1 "$ipa" > "$stage/ipa-list.txt"
grep -Fxq 'Payload/XiaMusic.app/Info.plist' "$stage/ipa-list.txt" || fail 'IPA archive is missing Payload/XiaMusic.app/Info.plist'
grep -Fxq 'Payload/XiaMusic.app/XiaMusic' "$stage/ipa-list.txt" || fail 'IPA archive is missing Payload/XiaMusic.app/XiaMusic'
if [[ -d "$app/PlugIns/XiaMusicWidget.appex" ]]; then
  grep -E '^Payload/XiaMusic\.app/PlugIns/XiaMusicWidget\.appex(/|$)' "$stage/ipa-list.txt" >/dev/null \
    || fail 'IPA archive is missing XiaMusicWidget.appex'
fi
if grep -E '(^|/)embedded\.(mobileprovision|provisionprofile)$' "$stage/ipa-list.txt" >/dev/null; then
  fail 'IPA archive unexpectedly contains an embedded provisioning profile'
fi

signature_info="$stage/codesign-info.txt"
if codesign -dv --verbose=4 "$staged_app" >"$signature_info" 2>&1; then
  grep -Fq 'Signature=adhoc' "$signature_info" || fail 'Staged app has a non-ad-hoc signature'
  if grep -q '^Authority=' "$signature_info"; then
    fail 'Staged app unexpectedly has a signing authority'
  fi
else
  grep -Fq 'code object is not signed at all' "$signature_info" || fail 'Could not confirm ad-hoc/unsigned signature state'
fi

echo "OK: Created unsigned Universal IPA (iOS 15.0+, iPhone & iPad): $ipa"
