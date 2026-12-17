# Getting started

This guide takes you from download to your cameras playing live. It takes about five minutes per
camera, most of it in the camera's own app.

## What you need

- One of these:
  - a Mac with **macOS 12 Monterey or later**
  - a PC with **Windows 10 or 11** (64-bit)
  - an **Android 7.0** or later phone or tablet
  - an **iPhone or iPad with iOS 15** or later, plus a Mac with Xcode to install it
- Cameras on the **same network** as that device (the same Wi-Fi or router). For cameras at
  another place, see [EZVIZ cloud fallback](features/cloud-fallback.md) or [cameras at another place](features/remote-access.md).
- Each camera's **login**: usually the user name `admin` and the password you set when you
  installed it. EZVIZ cameras use the 6-letter **verification code** printed on the sticker.

<a id="install"></a>

## 1. Install Home Cams

The downloads are on the [latest release](https://github.com/Dev-Miftah/home-cams/releases/latest).
None of them are signed with a paid certificate, so each system asks you once whether to trust
the app. If you prefer, [build it from source](development.md) instead.

### Mac

Download **Home-Cams-macOS.zip**, unzip it and drag **Home Cams** into **Applications**. Then:

- **macOS 15 and later:** open Home Cams, click **Done**, then go to **System Settings → Privacy &
  Security** and click **Open Anyway** next to the message about Home Cams.
- **macOS 12 to 14:** right-click Home Cams, choose **Open**, then **Open** again.

### Windows

Download **Home-Cams-Windows.zip**, unzip it to a folder you keep (for example
`Documents\Home Cams`) and open **HomeCams.exe**. Keep the files in the folder together; the app
needs them.

- If **Windows protected your PC** (SmartScreen) appears, click **More info → Run anyway**.
- When Windows Firewall asks, allow Home Cams on **private networks**. Without it, *Find cameras
  on my network* can't hear the cameras' replies (live view still works).

### Android

Download **Home-Cams-Android.apk** on the phone and open it. Android asks to allow your browser
or file manager to **install unknown apps**; allow it, go back and tap **Install**. Google Play
Protect may say it doesn't recognise the developer: tap **More details → Install anyway**.

Later versions install over this one and keep your cameras and settings.

### iPhone and iPad

Apple only lets apps from outside the App Store be installed from Xcode, so the iPhone version is
built from source on a Mac. It's free; you need Xcode and an Apple ID:

1. Follow [Development](development.md) to get the code and Flutter.
2. Open `ios/Runner.xcworkspace` in Xcode, select **Runner → Signing & Capabilities**, choose your
   Apple ID as the **Team** and change the bundle identifier to something of your own.
3. Connect the iPhone, select it in Xcode and press **Run**. On the iPhone, trust your Apple ID
   in **Settings → General → VPN & Device Management**.

With a free Apple ID the app stops opening after 7 days; run it from Xcode again to renew it.

## 2. Turn on RTSP in the camera

RTSP is the camera's own live video stream on your network. Some brands have it on already;
others need one switch in their app. Follow the guide for your camera:

| Brand | RTSP |
|---|---|
| [EZVIZ](cameras/ezviz.md) | Off by default: turn it on in the EZVIZ app |
| [Hikvision / Annke](cameras/hikvision.md) | Usually on |
| [Dahua / Imou / Amcrest / Lorex](cameras/dahua-imou-amcrest.md) | Usually on |
| [Reolink](cameras/reolink.md) | Off on newer firmware: turn it on in the Reolink app |
| [TP-Link Tapo / VIGI](cameras/tapo.md) | Needs a camera account made in the Tapo app |
| [Anything else](cameras/generic-rtsp.md) | See the camera's manual for its RTSP address |

**Tip:** give each camera a fixed IP address in your router's settings (often called *DHCP
reservation* or *static lease*). Then its address never changes. EZVIZ cameras are found again
automatically if it does.

## 3. Add your cameras

When Home Cams starts for the first time it shows two buttons:

![Welcome screen with "Add a camera" and "Find cameras on my network"](images/welcome.jpg)

### Find cameras on my network

Home Cams looks for cameras on your network in two ways at once (on iPhone and iPad only the
second, because Apple reserves ONVIF's multicast for apps with a paid entitlement):

- **ONVIF**, the standard most brands support. Pick a camera from the list, enter its login, and
  Home Cams asks the camera for its stream addresses and fills everything in.
- **Open camera ports**, for cameras with ONVIF switched off (EZVIZ often ships that way).
  Pick the camera, choose its brand, then type the password.

See [ONVIF discovery](cameras/onvif.md) if your camera doesn't show up.

### Add a camera by hand

Click **Add a camera** and choose the brand:

![Brand picker listing EZVIZ, Hikvision, Dahua, Reolink, Tapo and Other](images/add-camera.jpg)

Settings opens with a card for the new camera:

![A camera card in Settings with name, IP address, user name and password](images/settings.jpg)

1. Type a **name**, the camera's **IP address** and its **password** (EZVIZ: the verification
   code; the IP is found for you).
2. Click **Test connection**. You should see **Connected**. If not, the message tells you what's
   wrong; see [troubleshooting](troubleshooting.md).
3. Click **Save**.

For a camera without a preset, choose **Other (any RTSP camera)** and paste its RTSP address. See
[any RTSP camera](cameras/generic-rtsp.md).

You can add as many cameras as you like. Use **↑ ↓** on a card to change the order in the grid,
and the bin icon to remove a camera.

## 4. Allow local network access

On a Mac, iPhone or iPad the system asks the first time Home Cams connects:

> "Home Cams" would like to find and connect to devices on your local network.

Choose **Allow**. If you chose *Don't Allow* by mistake, turn it back on in **System Settings →
Privacy & Security → Local Network → Home Cams** (on iPhone: **Settings → Privacy & Security →
Local Network**). Android and Windows don't ask.

## 5. Watch

- The main screen shows every camera. The pill on each tile says **LIVE** and how it's connected:
  **LAN** (directly over your network) or **CLOUD** (through EZVIZ cloud).
- On a computer, click a camera or press its number `1`–`9` for full view in HD. Press `Esc` to
  go back and `←` / `→` to step through cameras. Press `F` for full screen and `T` to keep the
  window on top of other windows.
- On a phone, tap a camera for full view and swipe left or right for the next one. See
  [phones and tablets](features/touch.md).

## Next steps

- [Night filter](features/night-filter.md): make black & white night vision clearer.
- [Motion detection](features/motion-detection.md): draw zones and get pictures of what moved.
- [Keyboard shortcuts](features/keyboard-shortcuts.md)
- [Phones and tablets](features/touch.md)
- [Troubleshooting](troubleshooting.md)
