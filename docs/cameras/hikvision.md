# Hikvision, Annke and HiWatch cameras

Annke, HiWatch and many other cameras run Hikvision firmware and use the same settings. Pick
**Hikvision / Annke** when you add the camera.

## What you need

- The camera's **IP address**. Hikvision's SADP tool, your router's device list or
  **Find cameras on my network** will show it.
- The **admin password** you set when the camera was activated. The user name is `admin` unless
  you made another user.

RTSP is on by default (port 554), so there's usually nothing to switch on.

## Add the camera

1. **Add a camera → Hikvision / Annke**, or pick the camera in **Find cameras on my network**.
2. Type the **IP address**, user name and **password**.
3. **Test connection**, then **Save**.

Stream addresses used by the preset:

```
rtsp://admin:PASSWORD@CAMERA-IP:554/Streaming/Channels/101    (main stream, HD)
rtsp://admin:PASSWORD@CAMERA-IP:554/Streaming/Channels/102    (sub stream, for the grid)
```

### Cameras on a Hikvision NVR

To play a camera through the recorder instead of directly, use the NVR's IP and channel number
*N* in **Advanced**: HD path `/Streaming/Channels/N01`, grid path `/Streaming/Channels/N02`. For
example, channel 3 is `/Streaming/Channels/301` and `/Streaming/Channels/302`.

## Find cameras (ONVIF) on Hikvision

On many Hikvision firmware versions ONVIF is off by default, and it always uses its own user
list, separate from `admin`. To let *Find cameras* read the stream addresses:

1. Open the camera's web page (`http://CAMERA-IP`) and sign in.
2. Go to **Configuration → Network → Advanced Settings → Integration Protocol**.
3. Tick **Enable Open Network Video Interface** and add a user (for example an *Operator*).
4. Save. In Home Cams' *Find cameras*, log in with that ONVIF user.

You don't need ONVIF if you add the camera by hand with its IP address.

## Good to know

- **Lockout:** Hikvision locks an IP address out for about 30 minutes after several failed logins
  (*illegal login lock*). Home Cams stops retrying as soon as the password is wrong, so it won't
  cause this by itself.
- **H.265 / H.265+** play fine. If a 4K camera is heavy on your Mac, keep the grid on the sub
  stream (the default) and turn *Use HD in the grid* off.
- If the sub stream is disabled in the camera, the grid stays dark. Turn the sub stream on under
  **Configuration → Video/Audio → Video**, or set the grid path to `/Streaming/Channels/101`.

See also: [troubleshooting](../troubleshooting.md).
