#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
[[ "$(uname -m)" == arm64 ]] || { echo 'CrossZip requires a native Apple Silicon shell.' >&2; exit 1; }
export COPYFILE_DISABLE=1
export CLANG_MODULE_CACHE_PATH=/private/tmp/crosszip-clang-cache
export SWIFTPM_MODULECACHE_OVERRIDE=/private/tmp/crosszip-swift-cache
scratch="${CROSSZIP_SCRATCH:-/private/tmp/crosszip-swift-build}"
[[ -f .build-local/deps/lib/libzip.a ]] || { echo 'Run bash Scripts/bootstrap.sh first'; exit 1; }
mkdir -p .build-local/logs Dist
/usr/bin/python3 Scripts/clean-build-sidecars.py
swift build --disable-sandbox --scratch-path "$scratch" -c release > .build-local/logs/app-release.log 2>&1
bin=$(swift build --disable-sandbox --scratch-path "$scratch" -c release --show-bin-path)
stage=$(mktemp -d /private/tmp/crosszip-package.XXXXXX)
trap 'rm -rf "$stage"' EXIT
app="$stage/CrossZip.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Frameworks" "$app/Contents/Resources/Licenses"
cp "$bin/CrossZip" "$app/Contents/MacOS/CrossZip"
cp Resources/Info.plist "$app/Contents/Info.plist"
version=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$app/Contents/Info.plist")
archive="CrossZip-${version}-local-arm64.zip"
for framework in XADMaster UniversalDetector; do
  ditto --norsrc --noextattr .build-local/xad-products/Release/"$framework.framework" "$app/Contents/Frameworks/$framework.framework"
done
cp Vendor/XADMaster/LICENSE "$app/Contents/Resources/Licenses/XADMaster-LGPL-2.1.txt"
cp Vendor/UniversalDetector/LICENSE "$app/Contents/Resources/Licenses/UniversalDetector.txt"
cp Vendor/libzip/LICENSE "$app/Contents/Resources/Licenses/libzip-BSD.txt"
cp LICENSE "$app/Contents/Resources/Licenses/CrossZip-MIT.txt"
cp docs/THIRD_PARTY.md "$app/Contents/Resources/Licenses/THIRD_PARTY.md"
for lang in en zh-Hans; do
  mkdir -p "$app/Contents/Resources/$lang.lproj"
  cp Resources/"$lang.lproj"/ServicesMenu.strings "$app/Contents/Resources/$lang.lproj/ServicesMenu.strings"
done
swift Scripts/make-icon.swift "$stage/AppIcon.iconset"
iconutil -c icns "$stage/AppIcon.iconset" -o "$app/Contents/Resources/AppIcon.icns"
/usr/bin/python3 - "$app/Contents/MacOS/CrossZip" <<'PY'
import subprocess,sys
binary=sys.argv[1]
s=subprocess.check_output(['otool','-l',binary],text=True).splitlines()
paths=[]
for i,l in enumerate(s):
 if 'cmd LC_RPATH' in l:
  paths.append(s[i+2].strip().split(' (offset')[0].replace('path ','',1))
for p in paths:
 if '/.build-local/' in p or p.startswith('/private/tmp/'):
  subprocess.check_call(['install_name_tool','-delete_rpath',p,binary])
subprocess.check_call(['install_name_tool','-add_rpath','@executable_path/../Frameworks',binary])
PY
/usr/bin/python3 - "$app" <<'PRUNE'
from pathlib import Path
import sys
for p in Path(sys.argv[1]).rglob('._*'):
 if p.is_file(): p.unlink()
PRUNE
for framework in UniversalDetector XADMaster; do
  codesign --force --sign - --timestamp=none "$app/Contents/Frameworks/$framework.framework"
done
codesign --force --sign - --timestamp=none "$app"
codesign --verify --deep --strict "$app"
for binary in "$app/Contents/MacOS/CrossZip"   "$app/Contents/Frameworks/XADMaster.framework/XADMaster"   "$app/Contents/Frameworks/UniversalDetector.framework/UniversalDetector"; do
  [[ "$(lipo -archs "$binary")" == arm64 ]] || { echo "Unexpected architecture: $binary" >&2; exit 1; }
done
# Sign on APFS, then preserve a clean app in a ZIP for installation on the Mac.
ditto -c -k --norsrc --keepParent "$app" "Dist/$archive"
if [[ -d Dist/CrossZip.app ]]; then rm -rf Dist/CrossZip.app; fi
ditto --norsrc --noextattr "$app" Dist/CrossZip.app
/usr/bin/python3 - <<'PRUNE_DIST'
from pathlib import Path
for p in Path('Dist/CrossZip.app').rglob('._*'):
 if p.is_file(): p.unlink()
PRUNE_DIST
cp docs/LOCAL_TESTING.md Dist/本地安装与测试指南.md
(cd Dist; shasum -a 256 "$archive" > SHA256SUMS.txt)
echo "Built: $PWD/Dist/$archive"
