#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ "${1:-}" != "--skip-build" ]]; then
  bash Scripts/build.sh
fi
app="build/ProfileDeck.app"
codesign --verify --strict "$app"
version=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Resources/Info.plist)
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
[[ "$("$app/Contents/MacOS/ProfileDeck" --version)" == "$version" ]]
mkdir -p dist
stage=$(mktemp -d "$PWD/build/package.XXXXXX")
trap 'rm -rf "$stage"' EXIT
release="ProfileDeck-$version"
repo="$stage/$release"
mkdir -p "$repo"/{Sources,Scripts,Docs,Tests,Resources,.github/workflows}
cp .gitignore Build.command README.md README.ru.md "$repo/"
cp Sources/*.swift "$repo/Sources/"
cp Scripts/*.swift Scripts/*.sh "$repo/Scripts/"
cp Resources/Info.plist "$repo/Resources/"
cp Tests/*.swift "$repo/Tests/"
cp Docs/*.md Docs/*.png Docs/*.txt "$repo/Docs/"
cp .github/workflows/build.yml "$repo/.github/workflows/"
if [[ -f LICENSE ]]; then cp LICENSE "$repo/"; fi
if find "$repo" -type l | grep -q .; then echo "Unexpected symlink"; exit 1; fi
(cd "$stage" && /usr/bin/zip -Xqr "$release-source.zip" "$release")
(cd build && /usr/bin/zip -Xqr "$stage/$release-macOS.zip" ProfileDeck.app -x '*/.DS_Store' '*/._*')
for archive in "$stage"/*.zip; do
  unzip -tq "$archive"
  mv "$archive" dist/
done
(cd dist && shasum -a 256 "$release-macOS.zip" "$release-source.zip")
