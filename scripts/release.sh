#!/bin/bash
# Builds a downloadable release: dist/DevOwl-<version>.zip plus its SHA-256.
# Upload both to a GitHub Release. Usage: VERSION=0.1.0 ./scripts/release.sh
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${VERSION:?set VERSION, e.g. VERSION=0.1.0 ./scripts/release.sh}"
export VERSION

./scripts/test.sh
./scripts/bundle.sh

ZIP="dist/DevOwl-${VERSION}.zip"
rm -f "$ZIP"
# ditto keeps the app bundle's metadata and signature intact (plain zip can break them).
ditto -c -k --keepParent dist/DevOwl.app "$ZIP"
shasum -a 256 "$ZIP" | tee "$ZIP.sha256"

echo
echo "Release ready: $ZIP"
echo "Next: create a GitHub Release tagged v${VERSION} and attach $ZIP and $ZIP.sha256."
