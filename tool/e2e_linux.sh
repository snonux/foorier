#!/usr/bin/env bash
# End-to-end test on Linux: the release build has to hear a tone through
# PipeWire, put it in the right band, name the device, and go quiet with it.
#
# Plays into a virtual output of its own, so nothing is audible and the real
# outputs are left alone. Opens a window for about 20 seconds.
#
#   make e2e        (or tool/e2e_linux.sh [path/to/foorier])
set -euo pipefail
cd "$(dirname "$0")/.."

app=${1:-build/linux/x64/release/bundle/foorier}
sink=foorier_e2e_$$
work=$(mktemp -d)
module='' pid=''
cleanup() {
  [[ -n $pid ]] && kill "$pid" 2>/dev/null || true
  [[ -n $module ]] && pactl unload-module "$module" || true
  rm -rf "$work"
}
trap cleanup EXIT

module=$(pactl load-module module-null-sink sink_name="$sink" sink_properties=device.description=FoorierTest)
ffmpeg -loglevel error -f lavfi -i "sine=frequency=100:duration=7,volume=0.8" -ac 2 -ar 48000 "$work/low.wav"
ffmpeg -loglevel error -f lavfi -i "sine=frequency=5000:duration=7,volume=0.8" -ac 2 -ar 48000 "$work/high.wav"

# Its own settings folder: the test must not change the user's.
XDG_DATA_HOME="$work/data" "$app" --probe --scene bars --target "$sink" >"$work/log" 2>"$work/err" &
pid=$!
sleep 3
paplay --device="$sink" "$work/low.wav"
low=$(grep '^probe' "$work/log" | tail -2 | head -1)
paplay --device="$sink" "$work/high.wav"
high=$(grep '^probe' "$work/log" | tail -2 | head -1)
sleep 3
quiet=$(grep '^probe' "$work/log" | tail -1)

printf 'low:   %s\nhigh:  %s\nquiet: %s\n' "$low" "$high" "$quiet"
field() { sed -E "s/.* $1=\"?([^\" ]*).*/\1/" <<<"$2"; }
fail() { echo "FAILED: $1"; cat "$work/err"; exit 1; }

# 64 bands from 40 Hz to 14 kHz: 100 Hz is band 10, 5 kHz band 52.
b=$(field band "$low");  ((b >= 8 && b <= 12))  || fail "100 Hz came out in band $b"
b=$(field band "$high"); ((b >= 50 && b <= 54)) || fail "5 kHz came out in band $b"
[[ $(field device "$high") == FoorierTest ]]    || fail "wrong device"
awk "BEGIN { exit !($(field silent "$quiet") > 1) }" || fail "silence was not noticed"
echo 'PASSED'
