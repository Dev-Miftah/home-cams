# Any RTSP camera ("Other")

If your camera isn't in the brand list, or its preset doesn't work, choose **Other (any RTSP
camera)** and give Home Cams the camera's full RTSP address.

## Find the RTSP address

In order of ease:

1. **Find cameras on my network** in Home Cams. If the camera supports ONVIF, Home Cams asks it
   for its addresses and fills them in. See [ONVIF](onvif.md).
2. The camera's **manual** or **web page**. Look for *RTSP*, *stream URL* or *streaming*.
3. The camera's **ONVIF** info, using a tool such as ONVIF Device Manager (Windows) or
   `ffprobe` from FFmpeg.
4. Community lists of RTSP paths by brand (search for "*your camera model* RTSP URL").

An RTSP address looks like this:

```
rtsp://192.168.1.50:554/stream1
rtsp://192.168.1.50/live/ch00_0
```

## Add the camera

1. **Add a camera → Other (any RTSP camera)**.
2. **HD stream address:** the camera's main stream.
3. **Grid stream address (optional):** a smaller stream if the camera has one. The grid then
   uses less network and CPU. Leave it empty to use the HD stream everywhere.
4. **Username** and **Password:** Home Cams adds them to the address for you, with any special
   characters encoded correctly. If the address already contains `user:password@`, that login is
   used and these fields are ignored for it.
5. **Test connection**, then **Save**.

## Test the address elsewhere first

If Home Cams can't play an address, check it in another player. In **VLC**: *File → Open
Network…*, paste the address with the login, for example
`rtsp://admin:password@192.168.1.50:554/stream1`. If VLC can't play it either, the address or the
login is wrong, or RTSP is off on the camera.

## Common paths

These are typical defaults. Firmware varies, so check your model.

| Brand | Main stream | Sub stream |
|---|---|---|
| Uniview (UNV) | `/media/video1` | `/media/video2` |
| Axis | `/axis-media/media.amp` | `/axis-media/media.amp?resolution=640x360` |
| Foscam | `/videoMain` | `/videoSub` |
| Ubiquiti UniFi Protect | Turn on RTSP in Protect → camera → Settings → Advanced. Use the plain `rtsp://…:7447/…` form of the link | |
| Generic Chinese ONVIF cameras | `/live/ch00_0`, `/11`, `/onvif1` | `/live/ch00_1`, `/12`, `/onvif2` |
| Hikvision, Dahua, Reolink, Tapo, EZVIZ | Use their presets | |

## What works

- H.264 and H.265 video, with or without audio.
- RTSP (Home Cams always uses TCP, which copes best with Wi-Fi).
- Basic and Digest login.

Not supported: plain HTTP/MJPEG cameras and cloud-only cameras. RTSPS (RTSP over TLS) addresses
aren't tested, and **Test connection** can't check them.

## If you know it works

Tell us the brand, model and paths in an
[issue](https://github.com/Dev-Miftah/home-cams/issues/new/choose) ("Add my camera brand") so it
can become a preset. Leave out your IP addresses and passwords.
