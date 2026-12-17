# Changelog

All notable changes to Home Cams are listed here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow
[Semantic Versioning](https://semver.org).

## [Unreleased]

## [2.0.0] - 2026-12-18

Home Cams now runs on **Windows, Android, iPhone and iPad** as well as the Mac, with every
feature on every platform.

### Added

- **Windows** app (Windows 10 and 11, 64-bit): the same window, keyboard shortcuts (`Ctrl` where
  the Mac uses `⌘`), sound, motion and night filter. The window reopens where you left it, and
  pictures go to `Pictures\Home Cams`. Download `Home-Cams-Windows.zip`.
- **Android** app (Android 7.0 and later), as `Home-Cams-Android.apk`.
- **iPhone and iPad** app, built from source with Xcode and a free Apple ID.
- **Touch layout** for phones and tablets ([guide](docs/features/touch.md)):
  - On a phone the cameras scroll in a list; touch and hold to reorder, ⋮ for a camera's actions.
  - Full view: tap for the controls, swipe for the next camera, a compact top bar with a ⋮ menu,
    the camera's settings as a bottom sheet, and full screen when the phone is turned sideways.
  - Larger handles for removing motion zones.
  - Android's Back gesture closes the sheet, then zone drawing, then full view.
- **Person labels on Windows and Android** from a small bundled model (EfficientDet-Lite0, run with
  TensorFlow Lite on the device). Macs, iPhones and iPads keep using Apple's Vision.
- On phones, **snapshots go to the photo library** (on Android in the album *Home Cams*), and the events viewer can
  **share** a picture or **save** it to the library.
- On phones, **every camera pauses in the background** and plays again when you come back.
- Docs: new [phones and tablets](docs/features/touch.md) guide; install steps for every
  platform in [getting started](docs/getting-started.md); updated troubleshooting, privacy,
  architecture and development pages.

### Changed

- Motion tracking adapts to slower devices: when fewer frames a second get through, a person
  crossing a strip is still followed from frame to frame.
- The camera settings card and the top bars rearrange themselves on narrow screens instead of
  overflowing.
- The end-to-end tests run on macOS, Windows (in CI), the Android emulator and the iOS simulator.
- Screenshots of the Windows, Android and iPhone apps in the README, made from the same demo
  cameras as the Mac ones.

## [1.0.3] - 2026-12-07

### Added

- **Sound in full view:** the speaker button (or `M`) plays the camera's sound, with a volume
  slider that's remembered per camera. Full view still opens muted. Over your network this uses a
  small audio-only connection, because EZVIZ audio timestamps don't match the video and the video
  player never started the sound.
- **Sound detection:** a **SOUND** badge, and an optional picture in Motion events, when something
  is clearly louder than the camera's usual background. Low/Medium/High sensitivity, per camera.
  Works over your network (a small audio-only connection) and through EZVIZ cloud (from the tile's
  own stream, with no extra data). Only loudness is measured; nothing is recorded.
- **Camera settings in full view:** a panel beside the picture with that camera's settings.
- **Stop and start a camera:** no connection at all while stopped, remembered across restarts.
  From the tile, the camera's settings, or `P` in full view.
- **Tile buttons on hover:** snapshot, stop/start, camera settings, reconnect, full view.
- **Drag tiles to reorder them** in the grid.
- An **SD** chip on a tile while the HD fallback is active; the fallback now lasts 24 hours,
  also across restarts.
- Docs: a new [Sound](docs/features/sound.md) guide, a Sound section in
  [troubleshooting](docs/troubleshooting.md), and updated live view, keyboard shortcuts, privacy
  and architecture pages. The fake camera can serve an audio track for the sound tests.

### Fixed

- Keyboard shortcuts kept working only while the main window had keyboard focus; after clicking a
  button that then disappeared (such as *Start* or *Try again*) they could stop. They're now read
  at app level, and ignored while typing in a field or while Settings or a dialog is open.
- The night filter row in camera settings wraps when space is tight instead of overflowing.
- Cloud cameras no longer go black for a moment every minute or two. EZVIZ's servers close the
  connection between video chunks and the player carries on by itself, but the app also
  restarted the stream. It now restarts only if the video really stops.
- Home Cams could crash while quitting ("quit unexpectedly"), because video players were still
  running as the app shut down. Quitting now stops every player first.

## [1.0.2] - 2026-12-06

### Fixed

- A direct (LAN) stream that freezes or drops while playing reconnects within a second, without
  a test login first. The test login is still used when a stream can't start at all.
- The HD fallback now counts every drop of a playing HD grid stream, freezes included, and
  switches the tile to the camera's smaller stream after two drops within 3 minutes.
- Background camera searches no longer log in to cameras that are already playing on the
  network, so they don't add sessions to a camera that's busy streaming.
- Grid tiles ask the camera for audio again, as in 1.0.0 (the "video only" change in 1.0.1 didn't
  help).
- Full view keeps a black band above and below the picture, so the control bar never covers it,
  whatever the window's shape.
- A tile no longer turns black (while still saying LIVE) after it switches to another stream,
  for example after the HD fallback or after changing *Use HD in the grid*.
- When damaged camera data leaves the picture flat grey while it keeps "playing", Home Cams
  notices and restarts the stream. It only does so after the decoder reported damage, so a plain
  grey wall never triggers it.

## [1.0.1] - 2026-11-29

### Fixed

- An EZVIZ camera that had only ever played through the cloud is now found on your Wi-Fi when
  you're on the same network as the camera, without restarting the app or clicking *Search again*.
  The app looks every few minutes and switches the camera to the direct (LAN) stream.
- Background camera searches wait 30 minutes before sending a code to an address that refused
  it, so a wrong code can't lock a camera out, and a camera that was reset is picked up again.
  Fixing the code, or clicking *Search again*, tries at once.
- *Find cameras* recognises EZVIZ models ("CS-…") as EZVIZ, and checks an EZVIZ camera's
  verification code with its video login instead of ONVIF, which EZVIZ cameras often don't
  accept. For other brands, when the ONVIF login fails, the brand's usual video login is tried
  before giving up (for example Hikvision cameras whose ONVIF user is separate).
- When an EZVIZ camera is found but rejects the verification code, Settings now says so, with the
  camera's address, instead of "not found". *Test connection* on an EZVIZ camera without an IP
  address searches the network for it and fills in the address it finds.
- EZVIZ cameras are told apart by the serial number they announce on the network (no login
  needed), so a camera's code is only ever sent to that camera. A camera that isn't on the current
  Wi-Fi gets no login attempts, and Settings says it isn't here instead of reporting a wrong code.
  A camera saved without a serial number gets it filled in when it's found.
- A refused EZVIZ login now mentions RTSP. The EZVIZ guide and troubleshooting explain what to
  check when a camera refuses its correct code: RTSP switched off, or a camera whose local
  password no longer matches its code (a factory reset fixes that).
- *Find cameras* recognises a camera you already have by its serial number ("Added · Camera 1")
  instead of adding it a second time, fills in the serial number of a newly added EZVIZ camera so
  the cloud works too, and has a show/hide button on the password field.

- When a camera keeps cutting its HD stream (three times within 3 minutes), the grid tile
  switches to the camera's smaller stream instead of showing *Reconnecting… Stream ended* again
  and again. The saved setting stays; HD is tried again after the setting changes or the app
  restarts, and Settings explains what happened.
- Grid tiles and the hidden motion-detection stream ask the camera for video only, since they're
  silent anyway.

## [1.0.0] - 2026-11-26

First public release.

### Added

- Live view of any number of IP cameras in a grid that fits the window, and full view in HD with
  the small stream underneath until HD is ready.
- Camera presets for EZVIZ, Hikvision/Annke, Dahua/Imou/Amcrest/Lorex, Reolink and TP-Link
  Tapo/VIGI, and "Other" for any RTSP address.
- *Find cameras on my network*: ONVIF discovery fills in stream addresses; a port scan finds
  cameras with ONVIF off.
- EZVIZ cameras are found by their verification code, even after their IP address changes.
- EZVIZ cloud fallback for cameras that aren't on the Mac's network (HLS with H.265
  passthrough), switching back to the direct stream when possible.
- Automatic recovery from frozen video and dropped connections, with clear messages for a wrong
  login, a wrong stream path or RTSP switched off.
- Night filter for black & white night vision (GPU shader) with Auto/On/Off and Soft/Clear/Strong.
- Motion detection with Area zones and Crossing strips, live red preview boxes, sensitivity,
  Apple Vision person labels, "only save when a person is seen" and "high detail".
- Motion events screen and full-resolution snapshots in `~/Pictures/Home Cams`, with automatic
  cleanup by age and size.
- Keep window on top, keep Mac awake, full screen, keyboard shortcuts and a native menu bar.
- Documentation for every supported brand, features, troubleshooting and privacy.
- A fake RTSP/ONVIF camera and end-to-end tests that run without real cameras.

[Unreleased]: https://github.com/Dev-Miftah/home-cams/compare/v2.0.0...HEAD
[2.0.0]: https://github.com/Dev-Miftah/home-cams/compare/v1.0.3...v2.0.0
[1.0.3]: https://github.com/Dev-Miftah/home-cams/compare/v1.0.2...v1.0.3
[1.0.2]: https://github.com/Dev-Miftah/home-cams/compare/v1.0.1...v1.0.2
[1.0.1]: https://github.com/Dev-Miftah/home-cams/compare/v1.0.0...v1.0.1
[1.0.0]: https://github.com/Dev-Miftah/home-cams/releases/tag/v1.0.0
