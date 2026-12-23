<p align="center">
  <img src="linux/packaging/org.snonux.foorier.svg" alt="Foorier icon" width="128">
</p>

<h1 align="center">Foorier</h1>

A full-screen music visualizer for a Linux desktop and Android phones and
tablets. It is not a player: it moves with whatever music is already playing.
Nothing is recorded, and nothing leaves the device; the Android app does not
even have the permission to use the network.

| | |
|---|---|
| ![Flying through a mine tunnel](docs/screenshots/mine.jpg) | ![Low-poly people dancing under a mirror ball](docs/screenshots/disco.jpg) |
| **Mine**: a flight through tunnels | **Disco**: the crowd dances to your music |
| ![A drive through a city at night](docs/screenshots/city.jpg) | ![Spectrum history as a mountain range](docs/screenshots/waterfall.jpg) |
| **City**: the houses are the spectrum | **Waterfall**: one of the classics |

## What it does

- **19 classics**: bars, mirrored bars, curve, ring, LED matrix, oscilloscopes,
  stereo scope, spectrogram, waterfall, VU meters, levels, note wheel,
  kaleidoscope, plasma and more.
- **7 sceneries** to glide through: mountains, city, mine, space, planet,
  fractal and disco.
- Finds the **beat and the tempo**, and changes scenes on a beat.
- A **gallery** with a picture of each scene and a live preview.
- `r` picks a random scene, colours and look; `u` takes it back.
- Eight sets of colours, and detail, glow and variant for each scene.
- **Keyboard or touch only**, with keys like those of vi. The mouse does nothing.
- **Limits flashing**: a test holds every scene to at most three flashes a second
  over a quarter of the picture. That lowers the risk for people with
  photosensitive epilepsy but is no guarantee. *Reduced motion* calms it further.
- Lowers its resolution when the device is too slow, to stay smooth, and stops
  listening and drawing when it is out of sight.

## Keys and touch

| Key | Does | Touch |
|---|---|---|
| `h` `l` | previous, next scene | swipe right, left |
| `j` `k` | less, more sensitive | swipe down, up |
| `o` | scene gallery | menu |
| `gg` `G` | first, last scene | |
| `Tab` | classics or sceneries | |
| `c` | next colours | menu |
| `r` | surprise me | menu |
| `u` | undo the surprise | menu |
| `R` | keep shuffling | menu |
| `a` | change scenes in order | menu |
| `s` | next sound source | menu |
| `Space` | freeze | |
| `f` `F11` | full screen | double tap |
| `m` | menu | tap, then ☰ |
| `?` | all keys | menu |
| `Esc` `q` | back, quit | |

Arrow keys work too. In the menu, `j` and `k` move and `h` and `l` change a value.

## Install on Linux

Needs [Flutter](https://docs.flutter.dev/get-started/install/linux) 3.47 or
later and PipeWire, which Fedora and most current distributions use for sound.
Tested only on Fedora. In fish or any other shell:

```fish
sudo dnf install gtk3-devel pipewire-devel clang cmake ninja-build
make
make install    # into ~/.local; make uninstall takes it out again
```

It listens to the default output. `foorier --target NODE` listens to one
PipeWire node instead (`wpctl status` lists them).

## Install on Android

From [snonux's F-Droid repository](https://github.com/snonux/fdroid), once the
first version is released. Android 7 or later.

- **The music on this device** needs Android 10 or later. Android asks for the
  microphone and for permission to record the screen, since it has no permission
  for sound alone. Foorier takes only the sound. Some music apps do not let other
  apps hear them; then nothing moves.
- **The microphone** works with every app, and with music in the room.

## Develop

[AGENTS.md](AGENTS.md) says how the code is laid out, how to add a scene, how to
test and how to release. `make help` lists the commands.

## License

[Apache License 2.0](LICENSE)
