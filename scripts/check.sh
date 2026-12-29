#!/usr/bin/env bash
# Every offline check: the script compiles, the tests pass and, with Akai's SDK at hand, its own checker accepts the
# .ini and .lua. CI runs this (.github/workflows/ci.yml).
#   scripts/check.sh                 LUA=lua5.4 picks the interpreter (default: lua5.4, else lua)
#   MPC_SDK=<a checkout of inmusic-software/mpc-sdk> scripts/check.sh
set -euo pipefail
cd "$(dirname "$0")/.."
LUA=${LUA:-$(command -v lua5.4 || command -v lua)}
LUAC=${LUAC:-$(command -v luac5.4 || command -v luac)}
"$LUAC" -p LaunchkeyMk2/launchkeyMk2.lua
"$LUA" tests/run.lua
version=$(cat VERSION)
grep -q "\"version\": \"$version\"" tested.json || echo "note: tested.json has no entry for $version"
if [ -n "${MPC_SDK:-}" ]; then
  python3 "$MPC_SDK/features/code/midi-controller-scripts/skills/write-mpc-controller-script/check_controller_script.py" \
    --strict LaunchkeyMk2/launchkeyMk2.ini
else
  echo "Akai's checker: skipped (set MPC_SDK to a checkout of inmusic-software/mpc-sdk)"
fi
