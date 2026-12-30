#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

./Build/build-shared-framework.sh
./Build/build-native-core.sh
xcodegen generate --spec project.yml
echo "Generated XiaMusic.xcodeproj (iOS 15.0+ Universal)."
