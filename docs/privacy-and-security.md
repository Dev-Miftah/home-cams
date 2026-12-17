# Privacy and security

Home Cams is built to keep your cameras and pictures on your own network and your own device.

## What stays on your device

| Data | Mac | Windows | Android | iPhone, iPad |
|---|---|---|---|---|
| Camera list, addresses, logins, zones, preferences, EZVIZ cloud keys | The app's sandbox: `~/Library/Containers/io.github.devmiftah.homecams/` | `%APPDATA%\Dev-Miftah\Home Cams\` | The app's private storage | The app's private storage |
| Motion pictures | `~/Pictures/Home Cams/Motion/` | `Pictures\Home Cams\Motion\` | The app's private storage | The app's Documents (visible in the Files app) |
| Snapshots | `~/Pictures/Home Cams/` | `Pictures\Home Cams\` | Photo library, album *Home Cams* | Photo library, album *Home Cams* |

There is no account, no analytics, no crash reporting and no update check. Home Cams has no
server of its own.

## Who Home Cams talks to

| Connection | When |
|---|---|
| Your cameras (RTSP, usually port 554) | Whenever their video plays |
| Your cameras, audio only (RTSP) | While you listen in full view, and for each camera with sound detection on while it plays over your network (through the cloud, sound detection uses the stream that's already open) |
| Your local network: ONVIF discovery (UDP multicast `239.255.255.250:3702`; not on iPhone and iPad) and a check of ports 554 and 9010 on each address | When you click **Find cameras**, and when an EZVIZ camera needs to be found again after its address changed |
| Your cameras' ONVIF service (HTTP) | When you add a camera from **Find cameras** |
| EZVIZ Open Platform (`*.ezvizlife.com`) | Only if you entered EZVIZ cloud keys, and only for EZVIZ cameras that aren't on your network |
| GitHub | Only when you click a setup-guide link; it opens in your browser |

## Passwords

Camera passwords and the EZVIZ AppSecret are stored in the app's settings file. Your user
account protects that file (on phones, the app's private storage), but **it isn't encrypted**:
anyone with access to your user account, or to an unencrypted backup of it, can read it. On a
phone, Android's and iOS's device encryption protect it while the phone is locked.

Moving secrets to the macOS **Keychain** (and the other systems' secure stores) is planned. It was left out of version 1 on purpose:
builds without a paid Apple Developer ID get a new code signature with every update, and the
Keychain would then ask for your Mac password after each update. FileVault (on by default on
recent Macs) encrypts the whole disk, including this file.

## Sound

Sound detection measures loudness only, ten times a second, in memory. The sound itself is never
recorded, saved or sent anywhere. When you listen in full view, the sound goes straight to your
speakers.

## Pictures

Snapshots and motion pictures are normal JPEG files in your Pictures folder or photo library.
Home Cams never uploads them. On a phone, if your photo library syncs to a cloud service (Google
Photos, iCloud Photos), snapshots sync with it like any other photo. Old motion pictures are deleted by the limits you set in **Settings → App**.

## The video itself

- **Over your network (LAN):** video goes straight from the camera to your device. Most cameras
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

## The app's permissions

- **macOS:** the **App Sandbox** with only outgoing and incoming network connections (incoming
  is needed to receive ONVIF discovery replies) and read/write access to your Pictures folder.
- **Windows:** a normal desktop app. Windows Firewall asks once whether it may receive
  connections, for the ONVIF discovery replies.
- **Android:** internet, the Wi-Fi state and a Wi-Fi *multicast lock* (held only while
  discovering cameras), and on Android 9 and older storage access to save snapshots. No location,
  camera, microphone or contacts permission.
- **iPhone and iPad:** local network access, and *add* access to your photo library (Home Cams
  can save snapshots there but can't read your photos).

## Builds

- The source code is public. The macOS and Windows builds are made by GitHub Actions from the
  tagged source. The Android APK is built from the same tag and signed with the project's own
  key, so updates install over each other. Each release lists the SHA-256 checksum of every file.
- None of the builds are signed with a paid certificate: macOS builds are signed ad-hoc and
  aren't notarized, and the Windows build isn't code-signed. [Build from source](development.md)
  if you prefer.

## Reporting a security problem

Please report vulnerabilities privately as described in [SECURITY.md](../SECURITY.md).
