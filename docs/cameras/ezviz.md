# EZVIZ cameras

Tested with the EZVIZ H6c. Other EZVIZ Wi-Fi cameras (C1C, C3, C6, C8, H8 and similar) share
the same firmware family and should work the same way. Please [report](https://github.com/Dev-Miftah/home-cams/issues/new/choose)
which models you've tried.

Home Cams plays an EZVIZ camera in one of two ways, and picks by itself:

- **Directly over your network (LAN).** Fast, full quality, no time limit. Needs RTSP switched on.
- **Through EZVIZ cloud.** For a camera at another place. Needs free developer keys from EZVIZ
  and Video Encryption switched off. See [EZVIZ cloud](#watch-from-anywhere-ezviz-cloud) below.

## What you need

| | Where to find it |
|---|---|
| **Verification code** | 6 capital letters on the sticker on the camera (under the base or on the back), next to the QR code. It's the camera's password. |
| **Serial number** | 9 characters on the same sticker, or in the EZVIZ app under the camera's **Settings → Device Info**. Only needed for the cloud. |
| **User name** | Always `admin`. |

## Turn on RTSP (once per camera)

EZVIZ cameras ship with RTSP switched off. Do this for **every** EZVIZ camera, each on its own
Wi-Fi: *LAN Live View* only lists cameras on the same network as your phone. A camera at another
place needs it too, the next time you're there.

1. Put your phone on the **same Wi-Fi** as the camera and open the **EZVIZ app**.
2. Tap your **profile** icon, then **Settings → LAN Live View**, then **Start Scanning**.
3. Pick the camera and enter its **verification code**.
4. Tap the **gear** icon, then **Local Server Settings**, and switch **RTSP** on.

The menu names move a little between app versions. If you can't find *LAN Live View*, look for
*Local Live View* or *LAN Device Preview* in the app's settings.

## Add the camera to Home Cams

1. **Add a camera → EZVIZ** (or use **Find cameras on my network**).
2. Type a name and the **verification code**. Leave the IP address empty.
3. Click **Save**. Home Cams searches your network and finds the camera by its code, even after
   the router gives it a new address. You'll see "*Name* found at 192.168.x.x".

**Search again** in Settings repeats the search at any time.

Stream addresses, if you need them for another app:

```
rtsp://admin:VERIFICATIONCODE@CAMERA-IP:554/h264/ch1/main/av_stream    (HD)
rtsp://admin:VERIFICATIONCODE@CAMERA-IP:554/h264/ch1/sub/av_stream     (small stream for the grid)
```

The path says `h264` even on cameras that send H.265; Home Cams plays both.

## Watch from anywhere (EZVIZ cloud)

If a camera isn't on the same network as your Mac (for example it's at another house), Home Cams
can play it through EZVIZ's cloud, the same way the EZVIZ app does. You need free developer keys
from the EZVIZ Open Platform.

### 1. Get your AppKey and AppSecret

1. Go to the EZVIZ Open Platform at [open.ezvizlife.com](https://open.ezvizlife.com) and sign in
   with **the same account you use in the EZVIZ app**. Choose the same region your app account
   uses.
2. Create an application (look for **My Application** or **App Key** in the console).
3. Copy its **AppKey** and **AppSecret**.

The keys belong to your account and let anyone who has them watch your cameras. Keep them private.

### 2. Switch off Video Encryption

EZVIZ cloud only hands out playable video for cameras with encryption off:
EZVIZ app → the camera → **Settings** → **Video Encryption** (or *Image Encryption*) → off.

### 3. Add the keys and serial numbers

1. In Home Cams, open **Settings → EZVIZ cloud** and paste the **AppKey** and **AppSecret**.
2. Click **Test**. It signs in and lists the cameras on your account with their serial numbers.
3. Click **Save**.
4. On each EZVIZ camera card, open **Advanced** and type its **Serial number**. Make sure
   **Watch through EZVIZ cloud when not on this Wi-Fi** is on.

Now a camera that isn't reachable on your network plays through the cloud, and its pill says
**LIVE · CLOUD**. When the Mac is back on the camera's network, Home Cams switches to the direct
stream within a minute. See [EZVIZ cloud fallback](../features/cloud-fallback.md) for how it decides.

### API server (region)

Home Cams signs in at EZVIZ's Singapore server, `https://isgpopen.ezvizlife.com`. After sign-in,
EZVIZ tells the app which regional server holds your cameras, so most people never change
anything. If **Test** says *AppKey or AppSecret is wrong* although you copied them correctly, your
developer account may live in another region. Set **Settings → EZVIZ cloud → Advanced → API
server** to your region's address, for example:

| Region | API server |
|---|---|
| Asia (default) | `https://isgpopen.ezvizlife.com` |
| Europe | `https://ieuopen.ezvizlife.com` |
| Americas | `https://iusopen.ezvizlife.com` |

The developer console shows the right address for your account.

### What to expect from the cloud

- The first picture takes about 10 seconds.
- EZVIZ ends relayed streams every few minutes. Home Cams reconnects by itself, so you see at
  most a short pause.
- H.264 and H.265 cameras both work.
- The video passes through EZVIZ's servers, just as it does in the EZVIZ app.

## Good to know

- **Too many wrong codes lock the camera** for a while. When the code is wrong, Home Cams stops
  trying and tells you, instead of retrying.
- **H.265:** fine on the network and in the cloud. If the cloud ever shows a notice about the
  video encoding instead of live video, set the camera's encoding to H.264 in the EZVIZ app.
- **Two-way audio, pan/tilt and SD-card playback** aren't supported. Use the EZVIZ app for those.
- **ONVIF** is usually off on EZVIZ cameras, so *Find cameras* often shows them as "EZVIZ /
  Hikvision camera" from their open ports. When it does list one by its model name (CS-…), click
  **Add**, keep the brand **EZVIZ** and type the verification code: Home Cams checks the code with
  the camera's video login, not ONVIF.

## Troubleshooting

| Message | What to do |
|---|---|
| *Camera found, but RTSP is turned off* | Switch on RTSP as described above. |
| *Wrong verification code, or RTSP is off for this camera* | First check that RTSP is on (above): with RTSP off, EZVIZ cameras can still answer and refuse even the correct code. Then check the 6 letters on the sticker (the EZVIZ app shows the same code under the camera's **Settings → Device Information**). If it still refuses the correct code after a restart, factory-reset the camera and add it to the EZVIZ app again. |
| *not found on 192.168.x.x* | The camera isn't on this network. Check the Mac and camera use the same router, or add cloud keys. |
| *Video Encryption is on…* | Switch off Video Encryption for that camera in the EZVIZ app, then click **Try again**. |
| *EZVIZ cloud: AppKey or AppSecret is wrong* | Copy both keys again; check the [API server](#api-server-region). |
| *this camera isn't on your EZVIZ account* | The keys belong to a different EZVIZ account than the camera, or the serial number has a typo. |
| *Camera is offline (EZVIZ cloud)* | The camera has no internet connection at its place. It also shows offline in the EZVIZ app. |

More in the general [troubleshooting guide](../troubleshooting.md).
