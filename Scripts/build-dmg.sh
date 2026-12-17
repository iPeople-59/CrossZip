#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

app=Dist/CrossZip.app
[[ -d "$app" ]] || { echo 'Run bash Scripts/build-local.sh first.' >&2; exit 1; }
[[ "$(lipo -archs "$app/Contents/MacOS/CrossZip")" == arm64 ]]
version=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$app/Contents/Info.plist")
stage=$(mktemp -d /private/tmp/crosszip-dmg.XXXXXX)
trap 'rm -rf "$stage"' EXIT
mkdir "$stage/payload"
ditto --norsrc --noextattr "$app" "$stage/payload/CrossZip.app"
codesign --verify --deep --strict "$stage/payload/CrossZip.app"
ln -s /Applications "$stage/payload/Applications"
cp docs/INSTALL.md "$stage/payload/CrossZip 安装与使用.md"
cp docs/AGENT_INSTALL.txt "$stage/payload/CrossZip Agent 安装提示词.txt"

image="CrossZip-${version}-arm64.dmg"
hdiutil create -srcfolder "$stage/payload" -volname "CrossZip $version" \
  -fs HFS+ -format UDZO "$stage/$image"
hdiutil verify "$stage/$image"
mv -f "$stage/$image" "Dist/$image"
echo "Built: Dist/$image"
