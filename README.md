<h1 align="center">
  <img src="macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_128.png" width="96" alt=""><br>
  Home Cams
</h1>

<p align="center">
  Watch your IP cameras live on your Mac, PC or phone, with no time limits, no subscription and no cloud in between.
</p>

<p align="center">
  <a href="https://github.com/Dev-Miftah/home-cams/actions/workflows/ci.yml"><img src="https://github.com/Dev-Miftah/home-cams/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <a href="https://github.com/Dev-Miftah/home-cams/releases/latest"><img src="https://img.shields.io/github/v/release/Dev-Miftah/home-cams" alt="Latest release"></a>
  <img src="https://img.shields.io/badge/platforms-macOS%20%7C%20Windows%20%7C%20Android%20%7C%20iOS-blue" alt="macOS, Windows, Android and iOS">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-green" alt="MIT licence"></a>
</p>

<p align="center">
  <img src="docs/images/grid.jpg" alt="Home Cams showing four live cameras in a grid, one with the night filter on" width="900">
</p>

Camera makers' apps often stop live view after a few minutes, push you towards a cloud plan, or
only run on a phone. Home Cams is a small, free app for macOS, Windows, Android and iOS that plays
your cameras' own video stream (RTSP) straight from the camera over your Wi-Fi. It stays live for
as long as the app is open, and it brings a few smart extras along: a night-vision filter, motion zones that tell
people from swaying leaves, and EZVIZ cloud playback for cameras at another place.

> Screenshots use demo footage made from public-domain photos ([credits](docs/CREDITS.md)).

## Features

- **Live view without limits.** All your cameras in one window, arranged to fit. Click a camera
  (or press `1`–`9`) for full view in HD, press `Esc` to go back.
- **Works with most IP cameras.** Presets for EZVIZ, Hikvision, Dahua, Imou, Amcrest, Lorex,
  Reolink and TP-Link Tapo, plus any camera that gives you an RTSP address.
- **Finds your cameras.** *Find cameras on my network* discovers ONVIF cameras and fills in
  their stream addresses for you.
- **Night filter.** When a camera switches to black & white night vision, a GPU filter removes the
  grey haze, lifts the shadows and sharpens edges. Three strengths: Soft, Clear and Strong.
- **Motion zones.** Draw **Area** boxes (any movement inside) and **Crossing** strips (something
  travelling across, like people on a path). Swaying leaves and flickering light are ignored.
  A person detector that runs on the device labels people, and you can save pictures only when a person is seen.
- **Sound.** Listen to a camera in full view with a volume control, and get a **SOUND** badge
  (and a picture) when something is clearly louder than the camera's usual background. Only
  loudness is measured; nothing is recorded.
- **Events and snapshots.** Each detection saves a picture with a box around what moved. Browse
  them by day with `E`. Press `S` for a full-resolution snapshot of what you see.
- **Quick controls.** Each camera's settings in a panel beside the picture, stop and start any
  camera, and drag tiles to reorder them.
- **Recovers by itself.** Frozen video, dropped Wi-Fi or a camera that got a new address from
  the router: Home Cams reconnects without you doing anything.
- **EZVIZ cloud fallback.** An EZVIZ camera that isn't on your Wi-Fi plays through EZVIZ's cloud
  with your free developer keys, and switches back to the direct stream when it can.
- **Made for touch too.** On phones the cameras scroll in a list; tap for full view, swipe between
  cameras, and the settings slide up from the bottom ([touch guide](docs/features/touch.md)).
- **Private by design.** No account, no telemetry, no servers of ours. Settings and pictures stay
  on your device.

<table>
  <tr>
    <td width="50%"><img src="docs/images/night-filter.jpg" alt="Night vision picture, left half without the filter, right half with the Strong filter"></td>
    <td width="50%"><img src="docs/images/motion-zones.jpg" alt="Drawing motion zones: an orange Area box over the porches and a cyan Crossing strip along the sidewalk"></td>
  </tr>
  <tr>
    <td align="center">Night filter: original (left) and Strong (right)</td>
    <td align="center">Motion zones: an Area box and a Crossing strip</td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/images/full-view.jpg" alt="Full view of one camera in HD with the controls showing"></td>
    <td width="50%"><img src="docs/images/settings.jpg" alt="Settings with a Hikvision camera card"></td>
  </tr>
  <tr>
    <td align="center">Full view in HD</td>
    <td align="center">Adding cameras of different brands</td>
  </tr>
</table>

### On Windows, Android and iPhone

<p align="center">
  <img src="docs/images/windows-grid.jpg" alt="Home Cams on Windows: four live cameras in a grid, the backyard one with the night filter on" width="820">
  <br><em>Windows</em>
</p>

<table>
  <tr>
    <td width="50%" align="center"><img src="docs/images/android-list.jpg" alt="Home Cams on an Android phone: the cameras in a scrolling list, the backyard one with the night filter on" width="270"></td>
    <td width="50%" align="center"><img src="docs/images/iphone-settings.jpg" alt="Home Cams on an iPhone: full view with the camera's settings in a sheet below" width="270"></td>
  </tr>
  <tr>
    <td align="center">Android: cameras in a list, tap one for full view</td>
    <td align="center">iPhone: a camera's settings while you watch it</td>
  </tr>
</table>

## Supported cameras

Any camera that streams RTSP should work. These have presets, so you only type the IP address and password:

| Brand | What you need | Guide |
|---|---|---|
| EZVIZ | RTSP switched on, the 6-letter verification code. Cloud playback from anywhere is optional. | [EZVIZ](docs/cameras/ezviz.md) |
| Hikvision, Annke, HiWatch | The camera's admin password | [Hikvision](docs/cameras/hikvision.md) |
| Dahua, Imou, Amcrest, Lorex | The camera's admin (or device) password | [Dahua / Imou / Amcrest](docs/cameras/dahua-imou-amcrest.md) |
| Reolink | RTSP switched on, the admin password | [Reolink](docs/cameras/reolink.md) |
| TP-Link Tapo, VIGI | A "camera account" made in the Tapo app | [Tapo](docs/cameras/tapo.md) |
| Anything else | The camera's RTSP address | [Any RTSP camera](docs/cameras/generic-rtsp.md) · [ONVIF](docs/cameras/onvif.md) |

Most battery-powered cameras, and cameras that only work through a cloud app (for example Ring,
Arlo, Blink, Nest, Wyze on stock firmware), don't offer RTSP, so Home Cams can't play them.

## Download

| Platform | Download | Needs |
|---|---|---|
| macOS | [Home-Cams-macOS.zip](https://github.com/Dev-Miftah/home-cams/releases/latest/download/Home-Cams-macOS.zip) | macOS 12 Monterey or later |
| Windows | [Home-Cams-Windows.zip](https://github.com/Dev-Miftah/home-cams/releases/latest/download/Home-Cams-Windows.zip) | Windows 10 or 11, 64-bit |
| Android | [Home-Cams-Android.apk](https://github.com/Dev-Miftah/home-cams/releases/latest/download/Home-Cams-Android.apk) | Android 7.0 or later |
| iPhone, iPad | [Build from source](docs/getting-started.md#iphone-and-ipad) with Xcode and a free Apple ID | iOS 15 or later |

None of the builds are signed with a paid certificate, so each system asks you once whether to
trust the app. The [getting started guide](docs/getting-started.md#install) has the steps for each one. In short:

- **macOS:** unzip, drag **Home Cams** into **Applications**, open it. If macOS says it can't
  verify the app, open **System Settings → Privacy & Security** and click **Open Anyway**
  (macOS 12 to 14: right-click the app and choose **Open**). Allow it to find devices on your
  local network when asked.
- **Windows:** unzip anywhere, open **HomeCams.exe**. If SmartScreen appears, click
  **More info → Run anyway**. Allow it through Windows Firewall on private networks so camera
  discovery works.
- **Android:** open the APK and allow your browser or file manager to install unknown apps.
- **iPhone and iPad:** Apple only lets free apps outside the App Store be installed from Xcode.

Would you rather not run a downloaded build? [Build it from source](docs/development.md) in a few minutes.

## Quick start

1. Turn on RTSP in your camera's own app if it needs it (see your [brand's guide](#supported-cameras)).
2. In Home Cams, click **Find cameras on my network** or **Add a camera** and pick your brand.
3. Type the camera's IP address and password, click **Test connection**, then **Save**.

The [getting started guide](docs/getting-started.md) walks through it with pictures.

## Documentation

| | |
|---|---|
| **Start here** | [Getting started](docs/getting-started.md) · [Troubleshooting](docs/troubleshooting.md) |
| **Camera guides** | [EZVIZ](docs/cameras/ezviz.md) · [Hikvision](docs/cameras/hikvision.md) · [Dahua / Imou / Amcrest](docs/cameras/dahua-imou-amcrest.md) · [Reolink](docs/cameras/reolink.md) · [Tapo](docs/cameras/tapo.md) · [Any RTSP camera](docs/cameras/generic-rtsp.md) · [ONVIF discovery](docs/cameras/onvif.md) |
| **Features** | [Live view](docs/features/live-view.md) · [Night filter](docs/features/night-filter.md) · [Motion detection](docs/features/motion-detection.md) · [Sound](docs/features/sound.md) · [Events and snapshots](docs/features/events-and-snapshots.md) · [EZVIZ cloud fallback](docs/features/cloud-fallback.md) · [Cameras at another place](docs/features/remote-access.md) · [Keyboard shortcuts](docs/features/keyboard-shortcuts.md) · [Phones and tablets](docs/features/touch.md) |
| **About** | [Privacy and security](docs/privacy-and-security.md) · [Architecture](docs/architecture.md) · [Development](docs/development.md) · [Credits](docs/CREDITS.md) · [Third-party notices](THIRD_PARTY_NOTICES.md) |

## Roadmap

- Camera passwords in the macOS Keychain
- Notifications for motion events
- Recording clips around a motion event
- Motion alerts on phones while the app is in the background
- More brand presets: tell us what works for your camera in an [issue](https://github.com/Dev-Miftah/home-cams/issues/new/choose)

## FAQ

**Does it record?** Not continuously. It saves a picture for each motion event and snapshots when
you press `S`. Keep using your camera's SD card or an NVR for 24/7 recording.

**Does it work while the app is closed?** No. Live view and motion detection run while Home Cams
is open. On phones every camera pauses when you leave the app and resumes when you come back.
Settings has *Keep Mac awake while open* (*Keep the screen on while open* on phones) for a device
used as a monitor.

**Do I need the EZVIZ cloud keys?** Only to watch an EZVIZ camera that isn't on the same network
as your device. Cameras on your Wi-Fi always play directly.

**Will it slow my computer or phone down?** The grid plays each camera's small stream, and only the camera in
full view plays HD, which keeps CPU use low. Turn on *Use HD in the grid* only if you have CPU to
spare.

**Is RTSP safe?** On your own network, yes. Never forward port 554 to the internet. To watch cameras
somewhere else, use a VPN such as Tailscale ([guide](docs/features/remote-access.md)).

## Contributing

Bug reports, camera reports ("my brand X works with path Y") and pull requests are welcome. See
[CONTRIBUTING.md](CONTRIBUTING.md). You can run the whole app and its end-to-end tests without a
real camera, using the [fake camera](tools/fake-camera/README.md).

Please don't post passwords, verification codes, serial numbers, cloud keys or pictures of your
home in issues.

## License

[MIT](LICENSE) © 2026 Dev-Miftah. Video playback uses [media_kit](https://github.com/media-kit/media-kit)
with libmpv and FFmpeg (LGPL-2.1); see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

Home Cams is an independent project. It is not affiliated with or endorsed by EZVIZ, Hikvision,
Dahua, Imou, Amcrest, Lorex, Reolink, TP-Link or any other camera maker. Brand names are used only
to say which cameras work with it.
