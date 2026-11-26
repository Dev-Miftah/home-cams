# Getting started

This guide takes you from download to your cameras playing live. It takes about five minutes per
camera, most of it in the camera's own app.

## What you need

- A Mac with **macOS 12 Monterey or later**.
- Cameras on the **same network** as the Mac (the same Wi-Fi or router). For cameras at another
  place, see [EZVIZ cloud fallback](features/cloud-fallback.md) or [cameras at another place](features/remote-access.md).
- Each camera's **login**: usually the user name `admin` and the password you set when you
  installed it. EZVIZ cameras use the 6-letter **verification code** printed on the sticker.

## 1. Install Home Cams

Download **Home-Cams-macOS.zip** from the
[latest release](https://github.com/Dev-Miftah/home-cams/releases/latest), unzip it and drag
**Home Cams** into **Applications**.

The app isn't signed with a paid Apple Developer ID, so macOS asks you to allow it once:

- **macOS 15 and later:** open Home Cams, click **Done**, then go to **System Settings → Privacy &
  Security** and click **Open Anyway** next to the message about Home Cams.
- **macOS 12 to 14:** right-click Home Cams, choose **Open**, then **Open** again.

If you prefer, [build it from source](development.md) instead.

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

Home Cams looks for cameras on your network in two ways at once:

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

The first time Home Cams connects, macOS asks:

> "Home Cams" would like to find and connect to devices on your local network.

Click **Allow**. If you clicked *Don't Allow* by mistake, turn it back on in **System Settings →
Privacy & Security → Local Network → Home Cams**.

## 5. Watch

- The main window shows every camera. The pill on each tile says **LIVE** and how it's connected:
  **LAN** (directly over your network) or **CLOUD** (through EZVIZ cloud).
- Click a camera, or press its number `1`–`9`, for full view in HD. Press `Esc` to go back and
  `←` / `→` to step through cameras.
- Press `F` for full screen and `T` to keep the window on top of other windows.

## Next steps

- [Night filter](features/night-filter.md): make black & white night vision clearer.
- [Motion detection](features/motion-detection.md): draw zones and get pictures of what moved.
- [Keyboard shortcuts](features/keyboard-shortcuts.md)
- [Troubleshooting](troubleshooting.md)
