#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
[[ "$(uname -m)" == arm64 ]] || { echo 'CrossZip requires a native Apple Silicon shell.' >&2; exit 1; }
export COPYFILE_DISABLE=1
mkdir -p Vendor .build-local/logs
fetch() {
  local folder="$1" repo="$2" revision="$3"
  if [[ -f "Vendor/$folder/.crosszip-revision" && ! -d "Vendor/$folder/.git" ]]; then
    [[ "$(cat "Vendor/$folder/.crosszip-revision")" == "$revision" ]] || exit 1
    return
  fi
  if [[ ! -f "Vendor/$folder/.git/HEAD" ]]; then
    git init "Vendor/$folder"
    git -C "Vendor/$folder" remote add origin "$repo"
    git -C "Vendor/$folder" fetch --depth 1 origin "$revision"
    git -C "Vendor/$folder" checkout --detach FETCH_HEAD
  fi
  local actual
  actual=$(git -C "Vendor/$folder" rev-parse HEAD)
  [[ "$actual" == "$revision" ]] || { echo "Wrong revision for $folder: $actual" >&2; exit 1; }
}
fetch XADMaster https://github.com/MacPaw/XADMaster.git 7cb9ee0abbb163f261e4cb74501e15067032319c
fetch UniversalDetector https://github.com/MacPaw/universal-detector.git 4eb832d999628edcd3d134e46bd35357c8c99a85
fetch libzip https://github.com/nih-at/libzip.git 6f8a0cdd24a0dc6cce9dac4a7679da784ab124ea
if command -v cmake >/dev/null; then
  task_cmake=$(command -v cmake)
else
  if [[ ! -x .tools/cmake/data/bin/cmake ]]; then /usr/bin/python3 -m pip install --target .tools cmake==3.31.6; fi
  task_cmake="$PWD/.tools/cmake/data/bin/cmake"
fi
# exFAT creates AppleDouble sidecars which break CMake/Git filename globbing.
/usr/bin/python3 - <<'PY'
from pathlib import Path
for root in ['Vendor','.tools']:
 for p in Path(root).rglob('._*'):
  if p.is_file(): p.unlink()
PY
arch=arm64
xcodebuild -project Vendor/XADMaster/XADMaster.xcodeproj -target XADMaster -configuration Release \
  ARCHS="$arch" ONLY_ACTIVE_ARCH=NO MACOSX_DEPLOYMENT_TARGET=14.0 CODE_SIGNING_ALLOWED=NO \
  SYMROOT="$PWD/.build-local/xad-products" OBJROOT="$PWD/.build-local/xad-objects" build > .build-local/logs/xad-build.log 2>&1
"$task_cmake" -S Vendor/libzip -B .build-local/libzip -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_INSTALL_PREFIX="$PWD/.build-local/deps" -DCMAKE_OSX_DEPLOYMENT_TARGET=14.0 -DCMAKE_OSX_ARCHITECTURES="$arch" \
  -DBUILD_SHARED_LIBS=OFF -DBUILD_TOOLS=OFF -DBUILD_REGRESS=OFF -DBUILD_EXAMPLES=OFF -DBUILD_DOC=OFF \
  -DENABLE_COMMONCRYPTO=OFF -DENABLE_GNUTLS=OFF -DENABLE_MBEDTLS=OFF -DENABLE_OPENSSL=OFF \
  -DENABLE_BZIP2=OFF -DENABLE_LZMA=OFF -DENABLE_ZSTD=OFF > .build-local/logs/libzip-build.log 2>&1
"$task_cmake" --build .build-local/libzip -j "$(sysctl -n hw.ncpu)" >> .build-local/logs/libzip-build.log 2>&1
"$task_cmake" --install .build-local/libzip >> .build-local/logs/libzip-build.log 2>&1
echo "Dependencies built for $arch. Logs: .build-local/logs"
