#!/usr/bin/env bash
# Checks the release APK on a running emulator: does Foorier hear what another
# app plays? Goes through the first start and Android's questions, then plays a
# low and a high tone in the test player and looks where the bars stand.
#
#   tool/e2e_android.sh emulator-5580 [app.apk]
#
# It clears Foorier's settings, so it refuses anything but an emulator.
# Android 10 and later hear the other app; Android 9 has to say it cannot.
set -euo pipefail
cd "$(dirname "$0")/.."
serial=${1:?usage: tool/e2e_android.sh SERIAL [APK]}
apk=${2:-build/app/outputs/flutter-apk/app-release.apk}
[[ $serial == emulator-* ]] || { echo "Only for emulators: this clears the app's settings."; exit 1; }
adb=${ANDROID_HOME:-$HOME/Android/Sdk}/platform-tools/adb
app=org.snonux.foorier
out=build/e2e-android/$serial
mkdir -p "$out"
a() { "$adb" -s "$serial" "$@"; }
fail() { echo "FAILED ($serial): $1"; a exec-out screencap -p >"$out/failed.png"; exit 1; }

# Taps the first item on the screen whose text or description matches $1,
# waiting up to ten seconds for it.
tap() {
  local at
  for _ in $(seq 10); do
    a shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1 || true
    at=$(a exec-out cat /sdcard/ui.xml | python3 -c '
import re, sys
for node in re.findall(r"<node [^>]*>", sys.stdin.read()):
    get = lambda name: re.search(" " + name + "=\"([^\"]*)\"", node)[1]
    if re.search(sys.argv[1], get("text") + "|" + get("content-desc"), re.I):
        x = [int(n) for n in re.findall(r"\d+", get("bounds"))]
        print((x[0] + x[2]) // 2, (x[1] + x[3]) // 2)
        break' "$1")
    # shellcheck disable=SC2086  # Two numbers.
    if [ -n "$at" ]; then a shell input tap $at; return 0; fi
    sleep 0.5
  done
  return 1
}

play() { a shell am start -n $app.testplayer/.Player --ei hz "$1" >/dev/null; sleep 3; }

# Brightness above the resting bars, left and right half, in ten-thousandths.
# shellcheck disable=SC2120
halves() {
  a exec-out screencap -p >"$out/$1.png"
  for side in West East; do
    magick "$out/$1.png" -gravity North -crop 100%x65%+0+0 +repage -gravity $side -crop 50%x100%+0+0 +repage \
      -alpha off -colorspace Gray -format '%[fx:int(10000*mean)] ' info:
  done
}

a install -r "$apk" >/dev/null
a install -r build/testplayer/testplayer.apk >/dev/null
a shell pm clear $app >/dev/null
sdk=$(a shell getprop ro.build.version.sdk | tr -d '\r')
a logcat -c || true
a shell am start -n $app/.MainActivity >/dev/null
tap 'music on this device' || fail "no welcome"
if [ "$sdk" -ge 29 ]; then
  tap 'while using|^allow\|' || fail "no microphone question"
  tap 'start now|^start\|' || fail "no capture question"
fi
tap 'got it' || true
sleep 2
if [ "$sdk" -lt 29 ]; then
  a exec-out screencap -p >"$out/unsupported.png"
  a shell pidof $app >/dev/null || fail "the app died"
  echo "PASSED ($serial, API $sdk): runs; see $out/unsupported.png for the explanation"
  exit 0
fi

play 80; read -r low_left low_right <<<"$(halves low)"
play 6000; read -r high_left high_right <<<"$(halves high)"
echo "80 Hz: left $low_left right $low_right; 6 kHz: left $high_left right $high_right"
[ "$low_left" -gt $((low_right + 12)) ] || fail "a low tone should raise the bars on the left"
[ "$high_right" -gt $((high_left + 12)) ] || fail "a high tone should raise the bars on the right"

# Away and back, a few times as the crash this once had was a matter of timing:
# must be the same process, not asking for consent again.
pid=$(a shell pidof $app)
for pause in 0.3 1 0.1 2; do
  a shell input keyevent HOME; sleep $pause
  a shell am start -n $app/.MainActivity >/dev/null; sleep 1.5
done
sleep 2
[ "$(a shell pidof $app)" = "$pid" ] || fail "the app died in the background"
a shell dumpsys window | grep mCurrentFocus | grep -q MainActivity || fail "asks for consent again"
read -r _ back_right <<<"$(halves back)"
[ "$back_right" -gt $((high_left + 12)) ] || fail "nothing heard after coming back"
play 0
a logcat -d | grep -E "FATAL EXCEPTION|Unhandled Exception|Fatal signal.*foorier" && fail "errors in the log"
echo "PASSED ($serial, API $sdk)"
