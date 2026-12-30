[![Issues](https://img.shields.io/github/issues/jacob-sabella/mpc-controller-launchkey-mk2.svg?style=for-the-badge)](https://github.com/jacob-sabella/mpc-controller-launchkey-mk2/issues)
[![MIT License](https://img.shields.io/github/license/jacob-sabella/mpc-controller-launchkey-mk2.svg?style=for-the-badge)](LICENSE)
[![CI](https://github.com/jacob-sabella/mpc-controller-launchkey-mk2/actions/workflows/ci.yml/badge.svg)](https://github.com/jacob-sabella/mpc-controller-launchkey-mk2/actions/workflows/ci.yml)
[![Secret Scan](https://github.com/jacob-sabella/mpc-controller-launchkey-mk2/actions/workflows/secrets.yml/badge.svg)](https://github.com/jacob-sabella/mpc-controller-launchkey-mk2/actions/workflows/secrets.yml)

# Launchkey MK2 (MPC controller script)

A controller script for Akai MPC standalones (MPC OS 3.11 and later) that puts a Novation Launchkey MK2's knobs,
faders, buttons and pads to work when the keyboard is plugged into the MPC's USB port. The keys and wheels already play
tracks without it; this adds the rest.

**Status: 1.1.0, tested on one setup.** A Launchkey MK2 49 on an MPC Key 37 (MPC OS 3.11.0.12). The layer for tracks
9 to 16 was checked by its messages only, in a project with fewer tracks. The 25 and 61 are listed in the `.ini` from
Novation's documentation and have not been plugged in.

## What the controls do

| On the Launchkey | On the MPC |
|---|---|
| 8 knobs | Q-Links 1 to 8, whatever they are assigned to on the current screen |
| 8 faders | Volume of tracks 1 to 8. The volume jumps to the fader as soon as it moves |
| InControl button by the faders | While it is lit, the faders and the buttons under them work tracks 9 to 16 |
| Master fader | Main output volume |
| 8 buttons under the faders | Mute of tracks 1 to 8 (they have no lights) |
| Button under the master fader | Mute of the main output, lit red while it is muted |
| Track left / right | Previous / next track |
| Upper / lower round button | Pad bank up / down, A to H. Lit in the colour of the bank, dark when there is no further bank |
| Rewind / fast forward | Back / forward one bar |
| Stop, play, record | Stop, play, record |
| Loop | Loop on and off |
| 16 pads | Pads 1 to 16 of the current bank: the left 2x4 block is pads 1 to 8, the right one 9 to 16 |
| Pad lights | The MPC's own pad colours, as near as the keyboard's palette gets |
| Keys, pitch and mod wheels | Unchanged: they play the current track |

The Launchkey 25 has no faders or buttons under them; the rest is the same. The InControl buttons for the knobs and the
pads have no second layer: the script switches them straight back off.

## Requirements

- An MPC standalone on **MPC OS 3.11 or later** (controller scripts arrived in 3.11).
- A **Launchkey MK2** (25, 49 or 61) on the MPC's USB host port. It is not the Launchkey MK3 or MK4, the Launchkey Mini or the FLkey.
- A way to copy two files to the MPC's **internal** drive, into `MPC Documents/Devices/`. MPC only reads controller
  scripts from there.

## Install

1. Unzip the release. Copy the `LaunchkeyMk2` folder (with `launchkeyMk2.ini` and `launchkeyMk2.lua` in it) to
   `MPC Documents/Devices/` on the MPC's internal drive.
2. On the MPC, turn on **Preferences > Enhancements > Unverified Controller Scripts**. MPC loads the script when the
   keyboard is connected. After changing the files, switch that setting off and on to load them again.
3. In **Preferences > MIDI / Sync**, for the input `Launchkey MK2 49 Launchkey MIDI`, leave **Track** on (the keys) and
   turn **Control** on. For `Launchkey MK2 49 Launchkey InControl`, turn **Track** off, so its messages play nothing.

With SSH on the MPC, `scripts/deploy.sh <device-ip> <drive-root>` does step 1 (`/storage` is the internal drive on a
Key 37).

To remove it, delete the folder and switch the setting off and on.

## Known limitations

- **Pad lights show MPC's colours, not another program's.** A plugin or addin that paints the hardware pads itself
  (Takes with the MPC Pads addin, for one) is not visible to a script, so the keyboard keeps MPC's own colours then.
- The lights are read ten times a second, because MPC does not tell a script when a pad colour changes.
- The keyboard has a fixed palette of colours, so a light is the nearest one, not the exact colour.
- The faders have no pickup: a fader that is not where the track's volume is makes it jump.
- Only tracks 1 to 16 are reached.
- The knobs jump too. On the mixer screen the first Q-Link can be the current track's volume, so knob 1 moves it.

## How it works

`launchkeyMk2.ini` names the keyboard's ports as MPC lists them, so MPC knows which device the script belongs to.
`launchkeyMk2.lua` maps the knobs to the Q-Links and the pads to MPC's pads with MPC's own mappings, and handles the
faders, buttons and transport itself. On loading it turns on the keyboard's extended
mode, which Novation's guide gives as the mode the InControl buttons work in, and turns it off again when it is
unloaded. Pad lights go out on the keyboard's InControl port as notes on MIDI channel 16,
with the palette number as the velocity (Novation's *Launchkey MK2 Programmer's Reference Guide*).

It is written against Akai's controller-script documentation in
[inmusic-software/mpc-sdk](https://github.com/inmusic-software/mpc-sdk), with the community notes in
[open-mpc/mpc-controllers](https://github.com/open-mpc/mpc-controllers).

## Checks

`scripts/check.sh` compiles the script, runs `tests/run.lua` (the script against a stand-in for MPC's API: the
mappings it makes, what each control does and which lights it sends) and, with `MPC_SDK` pointing at a checkout of
Akai's SDK, runs Akai's own checker on it. It needs Lua 5.4 and Python 3. CI runs the same on every push.

## Releases

Run **Release** from the Actions tab (or `gh workflow run release.yml -f version=1.1.0`) with the version in the
`VERSION` file. It runs the checks, zips the folder with `scripts/package.sh` and attaches the zip to a **draft**
release tagged `v<version>`. The zip holds the one `LaunchkeyMk2` folder, which is the layout the
[Open MPC catalog](https://github.com/open-mpc/mpc-vst-plugins) lists controller scripts in; publish it after trying the zip on an MPC. 0.x versions are prereleases. `tested.json`
lists what each version was tried on.

### Repository settings

`scripts/repo-settings.sh` applies the settings that keep `main` and releases owner-controlled (run it as a repo
admin; it is idempotent):

- workflows get a read-only token and can't approve PRs; only GitHub-owned and verified-creator actions run; fork PRs
  from outside contributors wait for approval before their workflows run
- `main`: changes go through a squash-merged PR approved by a code owner (`.github/CODEOWNERS`) with passing
  `Linux (host)` and `TruffleHog` checks; no force-push or deletion; admins can bypass
- `v*` tags: only admins can create, move or delete them, so only admins can publish a release

## Vibe Coded

This project was built with [Claude Code](https://claude.ai/code).

## License

Distributed under the MIT License. See [LICENSE](LICENSE).

Third-party, unsupported project. Not affiliated with or endorsed by Akai, inMusic or Novation.
