# Development

## Requirements

- macOS 12 or later, on Apple Silicon or Intel
- [Xcode](https://apps.apple.com/app/xcode/id497799835) with its command-line tools, and CocoaPods
  (`brew install cocoapods`)
- [Flutter](https://docs.flutter.dev/get-started/install/macos) stable (CI uses 3.47.6)
- For end-to-end tests: Python 3 and FFmpeg (`brew install ffmpeg`)

## Build and run

```bash
git clone https://github.com/Dev-Miftah/home-cams.git
cd home-cams
flutter pub get
flutter run -d macos                  # debug build with hot reload
flutter build macos --release         # build/macos/Build/Products/Release/Home Cams.app
```

The first build downloads the libmpv frameworks that media_kit uses.

A locally built app is signed ad-hoc ("Sign to Run Locally"). To install it, copy
`Home Cams.app` into `/Applications`.

## Project layout

See [architecture](architecture.md) for a file-by-file map and the main design decisions.

## Tests

### Unit tests

```bash
flutter analyze
dart format --output=none --set-exit-if-changed lib test integration_test
flutter test
```

Unit tests need no network and no camera. They cover camera presets and URL building, settings
migration, the RTSP digest login, the EZVIZ cloud client (against a scripted fake API), ONVIF
parsing and the WS-Security digest, the grid layout, the motion engine on synthetic scenes, and
the picture store.

### End-to-end tests with the fake camera

`tools/fake-camera` contains a small RTSP + ONVIF camera written in Python (standard library
only). The integration tests run the real app on macOS against it:

```bash
tools/fake-camera/make_streams.sh /tmp/hc_streams            # once: makes test streams with FFmpeg
python3 tools/fake-camera/run_integration.py /tmp/hc_streams
```

This covers login checks, playback, night detection and the filter, HD, recovery from a frozen
picture and a dropped connection, the HD fallback, LAN ⇄ cloud switching, motion zones, sound
detection (the `sound` stream has an audio track with a beep), stopping and starting a camera, the
full-view settings panel and sound, the first-run flow and ONVIF discovery. Run one test with `--name "motion zone"`.

While the tests run, the app is built under the bundle id `io.github.devmiftah.homecams.tests`,
so your everyday Home Cams keeps its settings. The id is restored when the script ends. The test
app's data stays in `~/Library/Containers/io.github.devmiftah.homecams.tests`; delete it when you
no longer need it.

See [tools/fake-camera/README.md](../tools/fake-camera/README.md) for the camera's options.

### Against a real camera

```bash
flutter test integration_test/stream_test.dart -d macos \
  --dart-define=CAM_HOST=192.168.1.50 --dart-define=CAM_CODE=ABCDEF
```

Only the tests that need nothing more than a camera run; the rest skip themselves. The login
check sends **one wrong login on purpose**, and cameras count it, so don't run this over and over
against a camera that locks out quickly.

### Screenshots

The pictures in `docs/images` are made from demo cameras, never real ones:

```bash
python3 tools/fake-camera/make_screenshots.py
```

It downloads four CC0 photos from Wikimedia Commons, turns them into camera streams, runs
`integration_test/screenshots_test.dart` and writes the JPEGs to `docs/images`. Check every
picture before committing it.

## Code style

- `dart format` with a line width of 120 (set in `analysis_options.yaml`). CI checks it.
- `flutter analyze` must be clean.
- Comments explain *why* (a camera quirk, a constraint), not *what*.
- Keep `core/` free of Flutter widgets so it stays easy to test.
- UI text is plain and short. Write for someone who has never heard of RTSP.

## Adding a camera brand

1. Add a value to `CameraBrand` in `lib/core/camera_brand.dart` with its default user, main and
   sub paths, password label and guide name. Add its name to `guess()` if ONVIF reports it.
2. Add a guide at `docs/cameras/<guide>.md` (copy an existing one), and add it to the tables in
   `README.md` and `docs/getting-started.md`.
3. Add a test in `test/brands_onvif_test.dart` for its stream address.

## Releasing

1. Update `version:` in `pubspec.yaml` and add the release to `CHANGELOG.md`.
2. Commit, then tag and push:

   ```bash
   git tag v1.1.0
   git push origin v1.1.0
   ```

3. The **Release** workflow builds the app on GitHub Actions, zips it as `Home-Cams-macOS.zip`,
   and publishes a GitHub release with the notes from `CHANGELOG.md` and the zip's SHA-256.
