# Development

## Requirements

- [Flutter](https://docs.flutter.dev/get-started/install) stable (CI uses 3.47.6)
- **macOS and iOS builds:** a Mac with [Xcode](https://apps.apple.com/app/xcode/id497799835), its
  command-line tools, and CocoaPods (`brew install cocoapods`)
- **Windows builds:** Windows 10 or 11 with Visual Studio 2022 and its *Desktop development with
  C++* workload
- **Android builds:** Android Studio (or the command-line tools) with an Android SDK and JDK 17
- For end-to-end tests: Python 3 and FFmpeg (`brew install ffmpeg`, `choco install ffmpeg`)

## Build and run

```bash
git clone https://github.com/Dev-Miftah/home-cams.git
cd home-cams
flutter pub get
flutter run -d macos                  # or windows, an Android device id, an iPhone id
```

| Platform | Release build | Output |
|---|---|---|
| macOS | `flutter build macos --release` | `build/macos/Build/Products/Release/Home Cams.app` |
| Windows | `flutter build windows --release` | the folder `build\windows\x64\runner\Release` (`HomeCams.exe` and its DLLs) |
| Android | `flutter build apk --release` | `build/app/outputs/flutter-apk/app-release.apk` |
| iOS | from Xcode, see [iPhone and iPad](getting-started.md#iphone-and-ipad) | |

The first build downloads the libmpv libraries that media_kit uses; the first Windows build also
downloads the TensorFlow Lite DLL for the person check (its SHA-256 is checked).

A locally built Mac app is signed ad-hoc ("Sign to Run Locally"). To install it, copy
`Home Cams.app` into `/Applications`.

### Android signing

Release APKs are signed with the debug key of the machine that builds them
(`~/.android/debug.keystore`). Android only installs an update signed with the same key as the
installed app, so the official APKs are always built on the same machine. **Back up that
keystore**: if it's lost, every user has to uninstall Home Cams (losing their settings) before
installing the next version. An APK you build yourself is signed with your own key, so it can't
update the official one, and the other way round.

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
parsing and the WS-Security digest, the grid layout, the motion engine on synthetic scenes, the
picture store, the sound pipe, and the person model's input and output handling.

To also run the person model itself, point `TFLITE_LIB` at a TensorFlow Lite C library for your
computer (for example `libtensorflowlite_c-mac.dylib` from the
[flutter_litert](https://github.com/hugocornellier/flutter_litert) releases):

```bash
TFLITE_LIB=/path/to/libtensorflowlite_c-mac.dylib flutter test test/people_test.dart
```

### End-to-end tests with the fake camera

`tools/fake-camera` contains a small RTSP + ONVIF camera written in Python (standard library
only). The integration tests run the real app against it, on macOS by default:

```bash
tools/fake-camera/make_streams.sh /tmp/hc_streams            # once: makes test streams with FFmpeg
python3 tools/fake-camera/run_integration.py /tmp/hc_streams
```

Pick another platform with `--device`:

| | Command | The device reaches the camera at |
|---|---|---|
| Windows | `python tools/fake-camera/run_integration.py <streams> --device windows` | `127.0.0.1` |
| Android emulator | `… --device android --device-id emulator-5554` | `10.0.2.2` |
| iOS simulator | `… --device ios --device-id <simulator id>` | `127.0.0.1` |

ONVIF discovery is skipped on Android and iOS: multicast doesn't cross the emulator's network, and
iOS only allows it with a paid entitlement. media_kit's mpv build for the iOS simulator has no OpenGL and no
audio output, so the night filter and listening in full view only work on a real iPhone or iPad
(sound detection works everywhere). CI
runs the Windows suite on every push.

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

The other platforms' pictures get the device's name (`windows-grid.jpg`, `android-list.jpg`,
`iphone-settings.jpg`):

| | How |
|---|---|
| Windows | The *Screenshots* workflow takes them on GitHub's Windows machines; download its artifact |
| Android | `… --device android --device-id emulator-5554` on an emulator with a window and `-gpu host` |
| iPhone | `… --device ios --device-id <simulator id>` |

The Android emulator's own OpenGL translator turns down mpv's request for a GL context, so run the
app on ANGLE there first (a real phone doesn't need this):

```bash
adb shell settings put global angle_gl_driver_selection_pkgs io.github.devmiftah.homecams
adb shell settings put global angle_gl_driver_selection_values angle
```

The iOS simulator has no OpenGL in mpv, so its pictures show night vision without the filter.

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
   git tag v2.1.0
   git push origin v2.1.0
   ```

3. The **Release** workflow builds the macOS and Windows apps on GitHub Actions, zips them as
   `Home-Cams-macOS.zip` and `Home-Cams-Windows.zip`, and publishes a GitHub release with the
   notes from `CHANGELOG.md` and each zip's SHA-256.
4. On the machine with the release keystore, build the APK and attach it:

   ```bash
   flutter build apk --release
   cp build/app/outputs/flutter-apk/app-release.apk Home-Cams-Android.apk
   shasum -a 256 Home-Cams-Android.apk > Home-Cams-Android.apk.sha256
   gh release upload v2.1.0 Home-Cams-Android.apk Home-Cams-Android.apk.sha256
   ```
