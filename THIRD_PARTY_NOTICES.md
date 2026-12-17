# Third-party notices

Home Cams is released under the [MIT licence](LICENSE). It uses the following third-party
software. Each component remains under its own licence.

## Dart and Flutter packages

Compiled into the app.

| Package | Licence |
|---|---|
| [Flutter](https://github.com/flutter/flutter) (framework and engine) | BSD-3-Clause |
| [media_kit](https://pub.dev/packages/media_kit), [media_kit_video](https://pub.dev/packages/media_kit_video), [media_kit_libs_video](https://pub.dev/packages/media_kit_libs_video) | MIT |
| [shared_preferences](https://pub.dev/packages/shared_preferences) | BSD-3-Clause |
| [wakelock_plus](https://pub.dev/packages/wakelock_plus) | BSD-3-Clause |
| [window_manager](https://pub.dev/packages/window_manager) | MIT |
| [crypto](https://pub.dev/packages/crypto) | BSD-3-Clause |
| [image](https://pub.dev/packages/image) | MIT |
| [xml](https://pub.dev/packages/xml) | MIT |
| [cupertino_icons](https://pub.dev/packages/cupertino_icons) | MIT |
| [ffi](https://pub.dev/packages/ffi) | BSD-3-Clause |
| [path_provider](https://pub.dev/packages/path_provider) | BSD-3-Clause |
| [url_launcher](https://pub.dev/packages/url_launcher) | BSD-3-Clause |
| [share_plus](https://pub.dev/packages/share_plus) | BSD-3-Clause |
| [gal](https://pub.dev/packages/gal) | BSD-3-Clause |
| [screen_retriever](https://pub.dev/packages/screen_retriever) | MIT |

Their transitive dependencies are listed in `pubspec.lock`. They're under permissive licences
(MIT, BSD or Apache-2.0), except [dbus](https://pub.dev/packages/dbus) (MPL-2.0), which
wakelock_plus uses only on Linux. Run `flutter pub deps` to see the tree.

## Native libraries (libmpv)

media_kit ships prebuilt libmpv libraries, bundled as separate, dynamically linked libraries:

| Platform | Source | Where in the app |
|---|---|---|
| macOS, iOS | [media-kit/libmpv-darwin-build](https://github.com/media-kit/libmpv-darwin-build) v0.6.0, "video-default" flavour | `Home Cams.app/Contents/Frameworks` (macOS), `Runner.app/Frameworks` (iOS) |
| Android | [media-kit/libmpv-android-video-build](https://github.com/media-kit/libmpv-android-video-build) v1.1.7, "default" flavour | `lib/<abi>/libmpv.so` and its libraries in the APK |
| Windows | [media-kit/libmpv-win32-video-build](https://github.com/media-kit/libmpv-win32-video-build) 2023-09-24, and [ANGLE](https://github.com/alexmercerind/flutter-windows-ANGLE-OpenGL-ES) v1.0.1 (BSD-3-Clause) | `libmpv-2.dll` and the ANGLE DLLs next to `HomeCams.exe` |

The macOS and iOS builds contain:

| Library | Licence |
|---|---|
| [mpv](https://mpv.io) (built with `-Dgpl=false`) | LGPL-2.1-or-later |
| [FFmpeg](https://ffmpeg.org) (built without `--enable-gpl` and `--enable-nonfree`) | LGPL-2.1-or-later |
| [libass](https://github.com/libass/libass) | ISC |
| [FreeType](https://freetype.org) | FreeType License (FTL) |
| [HarfBuzz](https://harfbuzz.github.io) | MIT ("Old MIT") |
| [FriBidi](https://github.com/fribidi/fribidi) | LGPL-2.1-or-later |
| [libpng](http://www.libpng.org) | libpng/zlib licence |
| [Mbed TLS](https://www.trustedfirmware.org/projects/mbed-tls/) | Apache-2.0 |
| [uchardet](https://www.freedesktop.org/wiki/Software/uchardet/) | MPL-1.1 / GPL-2.0 / LGPL-2.1 (used under LGPL-2.1 or MPL-1.1) |
| [libxml2](https://gitlab.gnome.org/GNOME/libxml2) | MIT |
| [dav1d](https://code.videolan.org/videolan/dav1d) | BSD-2-Clause |

### LGPL

The Android and Windows builds contain mpv and FFmpeg (LGPL-2.1-or-later) and a similar set of
libraries; each build project lists its components and their licences.

mpv, FFmpeg and FriBidi are licensed under the GNU Lesser General Public License, version 2.1 or
later. They're dynamically linked: you can replace the libraries inside the app with your own
builds. Their source code, and the exact build scripts used to make these libraries, are
available from the projects above and from the media-kit build repositories linked in the table.
Home Cams' own source code is available in this repository under the MIT licence.

The Windows release zip also contains Microsoft's Visual C++ runtime (`msvcp140.dll`,
`vcruntime140.dll`, `vcruntime140_1.dll`), redistributed under the Visual Studio redistribution
terms.

## Person detection

| Component | Used on | Licence |
|---|---|---|
| Apple's Vision framework | macOS, iOS (part of the system) | Apple |
| EfficientDet-Lite0 object detection model by the TensorFlow team, `assets/models/efficientdet_lite0.tflite`, unchanged from [Google's TensorFlow Lite model storage](https://storage.googleapis.com/download.tensorflow.org/models/tflite/task_library/object_detection/android/lite-model_efficientdet_lite0_detection_metadata_1.tflite) (the licence is also embedded in the file) | Android, Windows | Apache-2.0 |
| [LiteRT](https://github.com/google-ai-edge/LiteRT) (TensorFlow Lite) runtime, `com.google.ai.edge.litert:litert:1.4.0` | Android | Apache-2.0 |
| TensorFlow Lite C library, `tensorflowlite_c.dll`, prebuilt by [flutter_litert](https://github.com/hugocornellier/flutter_litert) v4.5.0 | Windows | Apache-2.0 |

## Demo photos

The demo footage used for screenshots is listed in [docs/CREDITS.md](docs/CREDITS.md). It is CC0
(public domain) and isn't part of the app.
