#!/usr/bin/env bash
# Builds the test player into build/testplayer/testplayer.apk with the SDK's own
# tools, signed with Android's public debug key.
set -euo pipefail
cd "$(dirname "$0")"
sdk=${ANDROID_HOME:-$HOME/Android/Sdk}
tools=$(ls -d "$sdk"/build-tools/* | sort -V | tail -1)
platform=$(ls -d "$sdk"/platforms/android-* | sort -V | tail -1)/android.jar
out=$PWD/../../build/testplayer
rm -rf "$out" && mkdir -p "$out/classes"
javac --release 11 -cp "$platform" -d "$out/classes" Player.java
"$tools/d8" --min-api 24 --lib "$platform" --output "$out" "$out"/classes/org/snonux/foorier/testplayer/*.class
"$tools/aapt2" link -I "$platform" --manifest AndroidManifest.xml -o "$out/unsigned.apk"
(cd "$out" && zip -q unsigned.apk classes.dex)
"$tools/zipalign" -f 4 "$out/unsigned.apk" "$out/aligned.apk"
"$tools/apksigner" sign --ks "$HOME/.android/debug.keystore" --ks-pass pass:android \
  --out "$out/testplayer.apk" "$out/aligned.apk"
echo "Built build/testplayer/testplayer.apk"
