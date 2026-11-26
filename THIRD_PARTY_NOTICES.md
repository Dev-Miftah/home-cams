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

Their transitive dependencies are listed in `pubspec.lock`. They're under permissive licences
(MIT, BSD or Apache-2.0), except [dbus](https://pub.dev/packages/dbus) (MPL-2.0), which
wakelock_plus uses only on Linux. Run `flutter pub deps` to see the tree.

## Native libraries (libmpv)

media_kit ships prebuilt libmpv frameworks for macOS from
[media-kit/libmpv-darwin-build](https://github.com/media-kit/libmpv-darwin-build) (release v0.6.0,
"video-default" flavour). They're bundled as separate, dynamically linked frameworks in
`Home Cams.app/Contents/Frameworks`.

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

mpv, FFmpeg and FriBidi are licensed under the GNU Lesser General Public License, version 2.1 or
later. They're dynamically linked: you can replace the frameworks inside `Home Cams.app` with your
own builds. Their source code, and the exact build scripts used to make these frameworks, are
available from the projects above and from
[media-kit/libmpv-darwin-build](https://github.com/media-kit/libmpv-darwin-build). Home Cams'
own source code is available in this repository under the MIT licence.

## Apple frameworks

Person detection uses Apple's Vision framework, which is part of macOS.

## Demo photos

The demo footage used for screenshots is listed in [docs/CREDITS.md](docs/CREDITS.md). It is CC0
(public domain) and isn't part of the app.
