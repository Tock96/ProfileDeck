#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/cache
export CLANG_MODULE_CACHE_PATH="$PWD/build/cache"
app="build/ProfileDeck.app"
sdk="$(xcrun --sdk macosx --show-sdk-path)"
common=(-swift-version 5 -sdk "$sdk" -file-prefix-map "$PWD"=. -debug-prefix-map "$HOME"=/home)
xcrun swiftc "${common[@]}" Scripts/Icon.swift -o build/icon
build/icon build/AppIcon.icns
xcrun swiftc "${common[@]}" Sources/Profiles.swift Sources/Launcher.swift Tests/main.swift -o build/tests
build/tests
if [[ "${1:-}" == "test" ]]; then exit 0; fi
for arch in arm64 x86_64; do
  xcrun swiftc "${common[@]}" -O -whole-module-optimization -target "$arch-apple-macosx14.0" \
    -module-name ProfileDeck Sources/*.swift -o "build/ProfileDeck-$arch"
done
stage="$(mktemp -d "$PWD/build/stage.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
contents="$stage/ProfileDeck.app/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources"
cp Resources/Info.plist "$contents/Info.plist"
cp build/AppIcon.icns "$contents/Resources/"
xcrun lipo -create build/ProfileDeck-arm64 build/ProfileDeck-x86_64 -output "$contents/MacOS/ProfileDeck"
plutil -lint "$contents/Info.plist"
if [[ -n "${SIGN_IDENTITY:-}" ]]; then
  codesign --force --timestamp --options runtime --sign "$SIGN_IDENTITY" "$stage/ProfileDeck.app"
else
  codesign --force --sign - "$stage/ProfileDeck.app"
fi
codesign --verify --strict --verbose=1 "$stage/ProfileDeck.app"
if [[ -e "$app" ]]; then mv "$app" "$stage/old.app"; fi
mv "$stage/ProfileDeck.app" "$app"
xcrun lipo -archs "$app/Contents/MacOS/ProfileDeck"
"$app/Contents/MacOS/ProfileDeck" --version
echo "$PWD/$app"
