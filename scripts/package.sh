#!/usr/bin/env bash
# dist/LaunchkeyMk2-<version>.zip: one folder, LaunchkeyMk2/, holding the .ini and the .lua. That is the layout the
# Open MPC catalog and its Plugin Manager take (open-mpc/mpc-vst-plugins, docs/ADDING_TO_THE_CATALOG.md), and it is
# the folder to copy to the MPC by hand. Fixed times and order, as the catalog's tools/package_controller.py writes it.
#   scripts/package.sh [version]      (default: the VERSION file)
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION=${1:-$(cat VERSION)}
ZIP="dist/LaunchkeyMk2-$VERSION.zip"
mkdir -p dist
rm -f "$ZIP" "$ZIP.sha256"
python3 - "$ZIP" <<'EOF'
import os, sys, zipfile
name = "LaunchkeyMk2"
with zipfile.ZipFile(sys.argv[1], "w", zipfile.ZIP_DEFLATED) as z:
    for f in sorted(os.listdir(name)):
        if f.startswith("."):
            continue
        zi = zipfile.ZipInfo("%s/%s" % (name, f), (2026, 1, 1, 0, 0, 0))
        zi.external_attr = 0o644 << 16
        zi.compress_type = zipfile.ZIP_DEFLATED
        z.writestr(zi, open(os.path.join(name, f), "rb").read())
EOF
(cd dist && sha256sum "LaunchkeyMk2-$VERSION.zip" > "LaunchkeyMk2-$VERSION.zip.sha256")
python3 -m zipfile -l "$ZIP"
cat "$ZIP.sha256"
