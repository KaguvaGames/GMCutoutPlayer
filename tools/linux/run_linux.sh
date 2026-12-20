#!/bin/bash
# Runs the demo's unattended autotest on Linux and prints its log.
#   bash tools/linux/run_linux.sh <folder with the Linux build: the program GMCutoutPlayer and assets/> [seconds=300] [autotest|speed|shots]
# Build it in GameMaker (Create Executable, as a zip) or with Igor, and unpack it. It needs a desktop: the game opens a window.
# The log and the pictures are left in ~/.config/GMCutoutPlayer.
D="${1:?folder of the build}"; SAVE="$HOME/.config/GMCutoutPlayer"
rm -f "$SAVE"/cutoutplayer_*
cd "$D" || exit 2
export DISPLAY="${DISPLAY:-:0}"
CUTOUTPLAYER_RUN="${3:-autotest}" LD_LIBRARY_PATH="$PWD/assets:/opt/gmrunner-libs:$LD_LIBRARY_PATH" timeout -k 5 "${2:-300}" ./GMCutoutPlayer > "$SAVE.runner.log" 2>&1 </dev/null
echo "exit code: $?"
cat "$SAVE/cutoutplayer_log.txt"
grep -q "RESULT=PASS" "$SAVE/cutoutplayer_log.txt"
