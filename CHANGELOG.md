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

[Unreleased]: https://github.com/Dev-Miftah/home-cams/compare/v1.0.1...HEAD
[1.0.1]: https://github.com/Dev-Miftah/home-cams/compare/v1.0.0...v1.0.1
[1.0.0]: https://github.com/Dev-Miftah/home-cams/releases/tag/v1.0.0
