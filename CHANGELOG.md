# Changelog

All notable changes to Home Cams are listed here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow
[Semantic Versioning](https://semver.org).

## [Unreleased]

## [1.0.1] - 2026-11-29

### Fixed

- An EZVIZ camera that had only ever played through the cloud is now found on your Wi-Fi when
  you're on the same network as the camera, without restarting the app or clicking *Search again*.
  The app looks every few minutes and switches the camera to the direct (LAN) stream.
- Background camera searches never send a verification code to an address that already refused
  it, so a wrong code can't lock a camera out. Fixing the code, or clicking *Search again*,
  tries again.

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

[Unreleased]: https://github.com/Dev-Miftah/home-cams/compare/v1.0.1...HEAD
[1.0.1]: https://github.com/Dev-Miftah/home-cams/compare/v1.0.0...v1.0.1
[1.0.0]: https://github.com/Dev-Miftah/home-cams/releases/tag/v1.0.0
