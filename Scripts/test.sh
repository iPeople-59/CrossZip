#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
[[ -f .build-local/deps/lib/libzip.a ]] || { echo 'Run bash Scripts/bootstrap.sh first'; exit 1; }
/usr/bin/python3 Scripts/generate-fixtures.py
if [[ ! -d .build-local/rarfile-tests/test/files ]]; then
  git init .build-local/rarfile-tests
  git -C .build-local/rarfile-tests remote add origin https://github.com/markokr/rarfile.git
  git -C .build-local/rarfile-tests fetch --depth 1 origin d2f7df6fc843dae356fd6b0a85971dc36fd6e757
  git -C .build-local/rarfile-tests checkout --detach FETCH_HEAD
fi
export CLANG_MODULE_CACHE_PATH=/private/tmp/crosszip-clang-cache
export SWIFTPM_MODULECACHE_OVERRIDE=/private/tmp/crosszip-swift-cache
/usr/bin/python3 Scripts/clean-build-sidecars.py
swift test --disable-sandbox --scratch-path "${CROSSZIP_SCRATCH:-/private/tmp/crosszip-swift-build}" "$@"
