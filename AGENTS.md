# Working on Foorier

A Flutter app (Linux and Android) that draws whatever music is playing. Read
`README.md` for what it does; `make help` for the commands.

## Layout

| Where | What |
|---|---|
| `packages/audio_analysis/` | Pure Dart: samples in, `AudioFrame` out (bands, levels, notes, beat). Also `SyntheticSong`, the made-up tune for tests and the demo |
| `packages/audio_capture/` | Native capture: PipeWire in C++ (`linux/`), playback capture and microphone in Kotlin (`android/`) |
| `shaders/` | One fragment shader per scene, sharing `common.glsl` |
| `lib/src/visuals/` | Scene list, shader inputs, renderer, resolution control, what is drawn on a canvas (`overlays/`) |
| `lib/src/state/`, `input/`, `ui/`, `audio/` | Settings and commands, keys, panels, running the capture |
| `linux/runner/` | Window: full screen, keeping the display awake |

Sound goes capture → `AudioEngine` → `AudioAnalyzer` → `VisualInputs` (textures
and numbers) → `SceneRenderer` → `VisualizerView`.

## Rules

- The mouse does nothing; every command has a key and can be reached by touch.
- Comments say why, and stay true when the code changes. Split functions at
  about 50 lines.
- No network permission, nothing recorded.
- **Never flash.** Let brightness follow `pulse`, which comes at most 2.5 times a
  second, or something smooth. `test/flash_test.dart` measures every scene.
- Draw scenes only while `AppWindow.canDraw`: without a surface Flutter's OpenGL
  renderer crashes on Android.
- The shader compiler drops unused samplers and renumbers the rest, so they are
  found by name (`scene_renderer.dart`). Floats keep their declared order.

## Adding a scene

1. Write `shaders/<name>.frag`, starting from one like it.
2. Add it to `shaders:` in `pubspec.yaml` and to `scenes` in
   `lib/src/visuals/scene.dart`.
3. `SCENES=<id> make previews` draws its gallery picture; look at it.
4. `make test`, then `make speed`: 60 frames a second, without `scale` at its
   lowest value.

## Testing

- `make test`: analysis, format, unit and widget tests, flash safety.
- `make e2e`: Linux. Plays tones into a PipeWire output of its own, so it neither
  makes a sound nor touches the real outputs.
- `make e2e-android SERIAL=emulator-5554`: needs a built APK
  (`flutter build apk --release --target-platform android-x64`) and a running
  emulator, whose Foorier settings it clears. Installs a small test player
  (`tool/android_player/`) and checks that Foorier hears it. Android 10 and later;
  on Android 9 it checks that the app explains itself.
- `foorier --demo` needs no music; `--scene ID` starts with one scene; `--probe`
  prints measurements each second.

## Releases

Published through [snonux/fdroid](https://github.com/snonux/fdroid); its
[releasing-apps.md](https://github.com/snonux/fdroid/blob/main/docs/releasing-apps.md)
has the common part.

1. Set `version: X.Y.Z+N` in `pubspec.yaml` (N must grow) and `appVersion` in
   `lib/src/version.dart`.
2. Write `CHANGELOG.md` and
   `fastlane/metadata/android/en-US/changelogs/default.txt` (at most 500
   characters).
3. `make test` must pass; the Release workflow runs it too, before it signs.
4. Commit and push to `main`, then push the tag `vX.Y.Z` or start the Release
   workflow with that tag. It attaches `foorier-vX.Y.Z-<abi>.apk` to the release.

Secrets of the workflow: `ANDROID_KEYSTORE`, `ANDROID_KEY_ALIAS`,
`ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_PASSWORD`, and optionally
`FDROID_DISPATCH_TOKEN`. The key is made once with `make keystore`. Never commit,
print or replace it, and make one only when Paul says so.
