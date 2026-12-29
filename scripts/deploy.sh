#!/usr/bin/env bash
# Copy the script to an MPC over SSH (a modded unit; MPC OS 3.10.1 and later need no hack for SSH).
#   scripts/deploy.sh <device-ip> <drive-root>     the internal drive, e.g. /storage on a Key 37
# MPC keeps running. To load the new copy, switch Preferences > Enhancements > Unverified Controller Scripts off and on.
set -euo pipefail
cd "$(dirname "$0")/.."
HOST="root@${1:?usage: scripts/deploy.sh <device-ip> <drive-root>}"
DRIVE="${2:?usage: scripts/deploy.sh <device-ip> <drive-root>}"; DRIVE="${DRIVE%/}"
DEST="$DRIVE/MPC Documents/Devices/LaunchkeyMk2"
ssh "$HOST" "test -d '$DRIVE/MPC Documents' && mkdir -p '$DEST'"
scp -q LaunchkeyMk2/launchkeyMk2.ini LaunchkeyMk2/launchkeyMk2.lua "$HOST:'$DEST/'"
echo "copied to $DEST; now switch Unverified Controller Scripts off and on"
