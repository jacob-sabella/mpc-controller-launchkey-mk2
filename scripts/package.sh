#!/usr/bin/env bash
# dist/LaunchkeyMk2-<version>.zip: the folder to copy to the MPC, with the README and the licence.
#   scripts/package.sh [version]      (default: the VERSION file)
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION=${1:-$(cat VERSION)}
OUT="dist/LaunchkeyMk2-$VERSION"
rm -rf "$OUT" "$OUT.zip"
mkdir -p "$OUT"
cp -r LaunchkeyMk2 README.md LICENSE "$OUT/"
(cd dist && python3 -m zipfile -c "LaunchkeyMk2-$VERSION.zip" "LaunchkeyMk2-$VERSION" >/dev/null)
(cd dist && sha256sum "LaunchkeyMk2-$VERSION.zip" > "LaunchkeyMk2-$VERSION.zip.sha256")
ls -l "$OUT.zip"
