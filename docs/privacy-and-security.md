# Privacy and security

Home Cams is built to keep your cameras and pictures on your own network and your own Mac.

## What stays on your Mac

| Data | Where |
|---|---|
| Camera list, addresses, logins, zones, preferences, EZVIZ cloud keys | The app's settings file in its sandbox: `~/Library/Containers/io.github.devmiftah.homecams/` |
| Snapshots and motion pictures | `~/Pictures/Home Cams/` |

There is no account, no analytics, no crash reporting and no update check. Home Cams has no
server of its own.

## Who Home Cams talks to

| Connection | When |
|---|---|
| Your cameras (RTSP, usually port 554) | Whenever their video plays |
| Your cameras, audio only (RTSP) | While you listen in full view, and for each camera with sound detection on while it plays over your network (through the cloud, sound detection uses the stream that's already open) |
| Your local network: ONVIF discovery (UDP multicast `239.255.255.250:3702`) and a check of ports 554 and 9010 on each address | When you click **Find cameras**, and when an EZVIZ camera needs to be found again after its address changed |
| Your cameras' ONVIF service (HTTP) | When you add a camera from **Find cameras** |
| EZVIZ Open Platform (`*.ezvizlife.com`) | Only if you entered EZVIZ cloud keys, and only for EZVIZ cameras that aren't on your network |
| GitHub | Only when you click a setup-guide link; it opens in your browser |

## Passwords

Camera passwords and the EZVIZ AppSecret are stored in the app's settings file inside its
sandbox. Your macOS account protects that file, but **it isn't encrypted**: anyone with access to
your user account, or to an unencrypted backup of it, can read it.

Moving secrets to the macOS **Keychain** is planned. It was left out of version 1 on purpose:
builds without a paid Apple Developer ID get a new code signature with every update, and the
Keychain would then ask for your Mac password after each update. FileVault (on by default on
recent Macs) encrypts the whole disk, including this file.

## Sound

Sound detection measures loudness only, ten times a second, in memory. The sound itself is never
recorded, saved or sent anywhere. When you listen in full view, the sound goes straight to your
speakers.

## Pictures

Snapshots and motion pictures are normal JPEG files in your Pictures folder. They're never
uploaded. Old motion pictures are deleted by the limits you set in **Settings → App**.

## The video itself

- **Over your network (LAN):** video goes straight from the camera to the Mac. Most cameras
  send RTSP unencrypted, as in every other RTSP app, so keep cameras on a network you trust.
- **Through EZVIZ cloud:** video passes through EZVIZ's servers, exactly as it does in the EZVIZ
  app. Your AppKey and AppSecret are sent only to EZVIZ.

## Keeping your cameras safe

- Give every camera a strong, unique password.
- **Never forward RTSP (port 554) or the camera's web port to the internet.** Use a VPN for
  remote viewing ([how](features/remote-access.md)).
- Keep camera firmware up to date.
- For extra safety, put cameras on their own network or VLAN with no internet access (if you
  don't need their cloud).

## The app

- Home Cams runs in the macOS **App Sandbox** with only these permissions: outgoing and incoming
  network connections (incoming is needed to receive ONVIF discovery replies), and read/write
  access to your Pictures folder.
- The source code is public, and release builds are made by GitHub Actions from the tagged
  source. Each release lists the SHA-256 checksum of the zip.
- Release builds are signed ad-hoc, not with an Apple Developer ID, and aren't notarized.
  [Build from source](development.md) if you prefer.

## Reporting a security problem

Please report vulnerabilities privately as described in [SECURITY.md](../SECURITY.md).
