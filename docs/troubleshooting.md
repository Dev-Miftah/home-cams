# Troubleshooting

Start with **Settings → camera → Test connection**. It checks the address, the login and the
stream path without starting the video, and tells you which one is wrong.

## Messages on a camera

### "Camera not reachable" / stuck on *Connecting…*

Your device can't reach the camera's address.

- Check the **IP address**. Your router's device list, or the brand's app, shows the camera's
  current address. Addresses can change after a power cut; give the camera a fixed address in
  the router (*DHCP reservation*).
- Is the device on the **same network** as the camera? Guest Wi-Fi, a separate VLAN, or "client
  isolation" on a mesh system keep devices apart.
- Did you allow **local network** access? On a Mac: **System Settings → Privacy & Security →
  Local Network → Home Cams** must be on. On iPhone and iPad: **Settings → Privacy & Security →
  Local Network → Home Cams**.
- On a phone, is it on **Wi-Fi**? With Wi-Fi off it can only reach cameras through EZVIZ cloud
  or a VPN.
- A **VPN** on the device can route local addresses away. Try with the VPN off, or allow LAN access
  in its settings.
- For a camera at another place, see [cameras at another place](features/remote-access.md).

### "Camera found, but RTSP is turned off"

The camera answers on its other ports but not on RTSP (port 554). Turn RTSP on in the camera's
app: see your [brand's guide](getting-started.md#2-turn-on-rtsp-in-the-camera).

### "Wrong verification code" / "Wrong user name or password"

- **EZVIZ:** first make sure RTSP is on for that camera ([how](cameras/ezviz.md#turn-on-rtsp-once-per-camera)).
  With RTSP off, EZVIZ cameras can refuse even the correct code. The code is the 6 capital letters on
  the sticker, also shown in the EZVIZ app under the camera's **Settings → Device Information**.
  If RTSP is on and the camera still refuses the code from its own sticker (even after a restart),
  its local password no longer matches the code. A factory reset (hold the reset button for about
  10 seconds, then add it to the EZVIZ app again) brings the sticker code back.
- **Tapo:** use the *camera account* from the Tapo app, not your TP-Link ID.
- **Hikvision, Dahua, Reolink:** the camera's own admin password, not your cloud account.

Cameras lock logins for a while after several wrong attempts. Home Cams stops trying as soon as
the login is wrong. If the camera is locked, wait about 30 minutes (or restart the camera), fix
the password, then click **Try again**.

### "Stream path not found"

The camera is reachable and the login is right, but it has no stream at that path.

- Check the paths under **Advanced** on the camera card against your [brand's guide](getting-started.md#2-turn-on-rtsp-in-the-camera).
- Use **Find cameras on my network**: ONVIF cameras report their exact addresses.
- Or switch the camera to **Other** and paste the RTSP address from the camera's manual.

### The video freezes or reconnects often

- **Weak Wi-Fi** is the usual cause. Check the camera's signal in its app, or move the router or
  camera.
- Keep **Use HD in the grid** off: the small stream is far easier on Wi-Fi.
- Close other RTSP apps that watch the same camera. Cameras allow only a few viewers at once.
- Lower the camera's bitrate or resolution in its own app.

Home Cams reopens a frozen stream after 8 seconds by itself; frequent *Reconnecting…* means the
network is dropping data.

### "Reconnecting… Stream ended" again and again with *Use HD in the grid*

The camera itself is cutting its HD stream. It usually can't send HD fast enough over its Wi-Fi,
or too many apps watch it in HD at once (Home Cams, the brand's app, another computer). Home Cams
switches that tile to the smaller stream after two drops. To keep HD in the grid, improve the
camera's Wi-Fi (move the router or add an extender), lower the camera's HD quality in its own
app, or close other HD viewers.

### The picture turns flat grey with blocky smears

The camera sent damaged video data, usually HD over a weak Wi-Fi link, or with too many HD viewers
at once. Home Cams restarts the stream by itself within about 10 seconds. If it keeps happening on
one camera, turn off *Use HD in the grid* for it and improve its Wi-Fi.

### Grey or smeared picture for a moment

Packet loss on Wi-Fi damages a few frames until the next full frame arrives (about every 1–2
seconds). This comes from the network, not the app.

### The grid works but full view (HD) doesn't

The HD stream path is wrong or the HD stream uses a codec setting the camera can't serve over
RTSP. Check the HD path under **Advanced**. On Reolink 4K models, use `/h265Preview_01_main`
([guide](cameras/reolink.md)).

## EZVIZ cloud

| Message | What to do |
|---|---|
| *Add your EZVIZ AppKey and AppSecret in Settings* | The camera isn't on this network and no cloud keys are set. See [EZVIZ cloud](cameras/ezviz.md#watch-from-anywhere-ezviz-cloud). |
| *EZVIZ cloud: AppKey or AppSecret is wrong* | Copy both again from the developer console. Check the [API server](cameras/ezviz.md#api-server-region) for your region. |
| *EZVIZ cloud: this camera isn't on your EZVIZ account* / *camera not found on your account* | The serial number has a typo, or the keys belong to another EZVIZ account. **Test** lists the serials on your account. |
| *Video Encryption is on…* | Turn off Video Encryption for the camera in the EZVIZ app, then **Try again**. |
| *Camera is offline (EZVIZ cloud)* | The camera has no internet at its place. Check it in the EZVIZ app. |
| *EZVIZ cloud sent a notice instead of live video…* | EZVIZ couldn't relay this camera's video. If it keeps happening, set the camera's video encoding to H.264 in the EZVIZ app. |
| *No internet connection to EZVIZ cloud* | The device is offline, or a firewall blocks EZVIZ's servers. |

A pause every few minutes on the cloud is normal: EZVIZ ends relayed streams, and Home Cams
reconnects.

## Finding cameras

*Find cameras on my network* lists nothing, or not your camera:

- Turn **ONVIF** on in the camera (many ship with it off), or add the camera by hand.
- Check the device and camera are on the same network (see *Camera not reachable* above).
- Check the **Local Network** permission (Mac, iPhone, iPad).
- **Windows:** allow Home Cams through Windows Firewall on private networks (**Windows Security →
  Firewall & network protection → Allow an app through firewall**), and make sure the Wi-Fi is
  set to a **Private** network. The firewall blocks the cameras' ONVIF replies otherwise.
- **iPhone and iPad** only list cameras found by their open ports, not by ONVIF (see
  [phones and tablets](features/touch.md#finding-cameras)).
- **Android:** some routers and mesh systems drop the multicast ONVIF uses on Wi-Fi. Add the
  camera by hand if it doesn't appear.

See [ONVIF discovery](cameras/onvif.md) for login errors when adding.

## Motion detection

**Too many pictures (false alarms):**

- Move zones away from trees, bushes, flags and the sky.
- Use **Crossing** strips for paths and roads instead of Area zones.
- Lower the **sensitivity**.
- Turn on **Only save when a person is seen**.
- At night, insects near the infrared lights cause most false alarms: use Crossing strips and
  *only people*.

**Missed movement:**

- Make the zone larger, or raise the sensitivity.
- Turn on **High detail** for small or distant people.
- Watch the **red boxes** while drawing zones (`Z`): if no red box appears when someone walks by,
  the movement is too small for the current settings.

More in [motion detection](features/motion-detection.md).

## Sound

**No sound in full view:**

- Full view always opens muted: press `M` or click the speaker button, and check the volume
  slider next to it.
- The camera's microphone may be switched off in its own app, or the camera may not have one.
- Over your network the sound uses a small separate connection to the camera. If the video plays
  but the sound never starts, reopen full view.

**Too many SOUND detections:**

- Lower the **sensitivity**. *High* also catches people talking, and on a busy road every car
  that passes. *Medium* or *Low* suits a camera near a road.
- Switch off *Save a picture when sound is detected* if you only want the badge.

**Never detects anything:** check that *Sound detection* is on for that camera and that Settings
says *Listening now*. Detection only listens while the camera plays.

**The cloud picture restarts when I switch sound detection on or off:** that's expected, once.
Through EZVIZ cloud the sound is measured from the tile's own stream, which has to restart to
start or stop the sound.

More in [sound](features/sound.md).

## Installing and opening

**"Apple could not verify Home Cams…"** or **"Home Cams can't be opened"**: the app isn't signed
with a paid Apple Developer ID. See [installing on a Mac](getting-started.md#mac).

**"Home Cams is damaged"**: clear the download quarantine flag:

```bash
xattr -dr com.apple.quarantine "/Applications/Home Cams.app"
```

**Windows: "Windows protected your PC"**: SmartScreen warns about apps without a paid code-signing
certificate. Click **More info → Run anyway**.

**Windows: "VCRUNTIME140.dll was not found"**: a file was left behind when the zip was unpacked.
Unzip the whole folder again. If it still happens, install the
[Microsoft Visual C++ Redistributable (x64)](https://aka.ms/vs/17/release/vc_redist.x64.exe).

**Android: "App not installed"**: an older Home Cams signed by someone else (for example your own
build) is installed. Uninstall it first; that also removes its settings.

**iPhone: Home Cams stopped opening after a week**: apps installed with a free Apple ID expire
after 7 days. Run it from Xcode again.

## Start over

To reset all settings (cameras, zones, cloud keys), quit Home Cams and delete its settings:

- **Mac:** in Terminal, `rm -rf ~/Library/Containers/io.github.devmiftah.homecams`
- **Windows:** delete the folder `%APPDATA%\Dev-Miftah\Home Cams`
- **Android:** **Settings → Apps → Home Cams → Storage → Clear storage** (this also deletes the
  motion pictures)
- **iPhone, iPad:** delete the app and install it again

Snapshots and motion pictures in your Pictures folder or photo library are kept.

## Still stuck?

Open an [issue](https://github.com/Dev-Miftah/home-cams/issues/new/choose) with your camera
brand and model, your device and system version (for example macOS 15, Windows 11 or
Android 14) and the exact message. Please leave out passwords,
verification codes, serial numbers, cloud keys and pictures of your home.
