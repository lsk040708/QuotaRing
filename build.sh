#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")"
app="$PWD/余量环.app"
mkdir -p "$app/Contents/"{MacOS,Resources} .build
cp Info.plist "$app/Contents/"
export MACOSX_DEPLOYMENT_TARGET=14.0
cp Tests.swift .build/main.swift
swiftc -swift-version 5 -module-cache-path "$PWD/.build/modules" Readings.swift Providers.swift Monitor.swift .build/main.swift -o .build/test
.build/test
archs=($(uname -m))
if [[ "${1:-}" == "--universal" ]]; then archs=(arm64 x86_64); fi
slices=()
for cpu in "${archs[@]}"; do
  swiftc -swift-version 5 -O -target "$cpu-apple-macosx14.0" -module-cache-path "$PWD/.build/modules" -debug-prefix-map "$PWD=." main.swift Panel.swift Monitor.swift Readings.swift Providers.swift -o ".build/QuotaRing-$cpu"
  slices+=(".build/QuotaRing-$cpu")
done
lipo -create "${slices[@]}" -output "$app/Contents/MacOS/QuotaRing"
swift -module-cache-path "$PWD/.build/modules" Icon.swift
cp .build/QuotaRing.icns "$app/Contents/Resources/QuotaRing.icns"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
lipo -archs "$app/Contents/MacOS/QuotaRing"
