# Troubleshooting

Start with **Settings → camera → Test connection**. It checks the address, the login and the
stream path without starting the video, and tells you which one is wrong.

## Messages on a camera

### "Camera not reachable" / stuck on *Connecting…*

The Mac can't reach the camera's address.

- Check the **IP address**. Your router's device list, or the brand's app, shows the camera's
  current address. Addresses can change after a power cut; give the camera a fixed address in
  the router (*DHCP reservation*).
- Is the Mac on the **same network** as the camera? Guest Wi-Fi, a separate VLAN, or "client
  isolation" on a mesh system keep devices apart.
- Did you allow **local network** access? **System Settings → Privacy & Security → Local
  Network → Home Cams** must be on.
- A **VPN** on the Mac can route local addresses away. Try with the VPN off, or allow LAN access
  in its settings.
- For a camera at another place, see [cameras at another place](features/remote-access.md).

### "Camera found, but RTSP is turned off"

The camera answers on its other ports but not on RTSP (port 554). Turn RTSP on in the camera's
app: see your [brand's guide](getting-started.md#2-turn-on-rtsp-in-the-camera).

### "Wrong verification code" / "Wrong user name or password"

- **EZVIZ:** the verification code is the 6 capital letters on the camera's sticker, unless you
  changed it in the EZVIZ app.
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
| *No internet connection to EZVIZ cloud* | The Mac is offline, or a firewall blocks EZVIZ's servers. |

A pause every few minutes on the cloud is normal: EZVIZ ends relayed streams, and Home Cams
reconnects.

## Finding cameras

*Find cameras on my network* lists nothing, or not your camera:

- Turn **ONVIF** on in the camera (many ship with it off), or add the camera by hand.
- Check the Mac and camera are on the same network (see *Camera not reachable* above).
- Check the **Local Network** permission.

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

## Installing and opening

**"Apple could not verify Home Cams…"** or **"Home Cams can't be opened"**: the app isn't signed
with a paid Apple Developer ID. See [opening the app](../README.md#opening-an-app-from-outside-the-app-store).

**"Home Cams is damaged"**: clear the download quarantine flag:

```bash
xattr -dr com.apple.quarantine "/Applications/Home Cams.app"
```

## Start over

To reset all settings (cameras, zones, cloud keys), quit Home Cams and delete its settings folder:

```bash
rm -rf ~/Library/Containers/io.github.devmiftah.homecams
```

Your snapshots and motion pictures in `~/Pictures/Home Cams` are kept.

## Still stuck?

Open an [issue](https://github.com/Dev-Miftah/home-cams/issues/new/choose) with your camera
brand and model, your macOS version and the exact message. Please leave out passwords,
verification codes, serial numbers, cloud keys and pictures of your home.
