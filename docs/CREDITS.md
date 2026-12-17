# Credits

## Demo footage

The screenshots in this repository show demo cameras, made from these photos from Wikimedia
Commons. All are dedicated to the public domain under
[CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). Thank you to the photographers.

| Demo camera | Photo | Author |
|---|---|---|
| Driveway | [Aigantighe Art Gallery – 06 – House and driveway](https://commons.wikimedia.org/wiki/File:Aigantighe_Art_Gallery_-_06_-_House_and_driveway.jpg) | David Nind |
| Front Porch | [Porch – Arlington, MA – 20201025 105117](https://commons.wikimedia.org/wiki/File:Porch_-_Arlington,_MA_-_20201025_105117.jpg) | Daderot |
| Backyard (made black & white for the night-vision demo) | [Beautiful Trees In A Backyard](https://commons.wikimedia.org/wiki/File:Beautiful_Trees_In_A_Backyard.jpg) | Chase Bohannon |
| Street | [Sidewalk of North Avenue, Mexican War Streets, 2025-02-01](https://commons.wikimedia.org/wiki/File:Sidewalk_of_North_Avenue,_Mexican_War_Streets,_2025-02-01-1.jpg) | Cbaile19 |

`tools/fake-camera/make_screenshots.py` downloads them and turns them into camera streams.

## Software

Home Cams stands on the work of many open-source projects, most of all:

- [Flutter](https://flutter.dev) and [Dart](https://dart.dev)
- [media_kit](https://github.com/media-kit/media-kit) by Hitesh Kumar Saini and contributors
- [mpv](https://mpv.io) and [FFmpeg](https://ffmpeg.org), which do the actual video decoding
- [window_manager](https://github.com/leanflutter/window_manager), [screen_retriever](https://github.com/leanflutter/screen_retriever),
  [wakelock_plus](https://github.com/fluttercommunity/wakelock_plus),
  [image](https://github.com/brendan-duncan/image), [xml](https://github.com/renggli/dart-xml),
  [crypto](https://github.com/dart-lang/core/tree/main/pkgs/crypto),
  [shared_preferences](https://github.com/flutter/packages/tree/main/packages/shared_preferences),
  [url_launcher, path_provider](https://github.com/flutter/packages),
  [share_plus](https://github.com/fluttercommunity/plus_plugins) and [gal](https://github.com/natsuk4ze/gal)
- Apple's Vision framework for person detection on macOS and iOS
- EfficientDet-Lite0 by the TensorFlow team and
  [LiteRT](https://github.com/google-ai-edge/LiteRT) for person detection on Android and Windows, with
  the Windows TensorFlow Lite library from [flutter_litert](https://github.com/hugocornellier/flutter_litert)

Licences are listed in [THIRD_PARTY_NOTICES.md](../THIRD_PARTY_NOTICES.md).

## Reference material

- The [EZVIZ Open Platform](https://open.ezvizlife.com) documentation
- The [ONVIF](https://www.onvif.org) specifications and the WS-Discovery and WS-Security standards
- The community's collective knowledge of camera RTSP paths
