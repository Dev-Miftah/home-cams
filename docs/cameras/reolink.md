# Reolink cameras

Pick **Reolink** when you add the camera.

## What you need

- The camera's **IP address** (Reolink app → camera → **Settings → Network Information**, your
  router, or *Find cameras on my network*).
- The **admin password** you set in the Reolink app. The user name is `admin`.
- A wired or Wi-Fi Reolink camera. Battery-powered models (Argus, Go and similar) don't offer
  RTSP on their own; some do through a Reolink Home Hub.

## Turn on RTSP

Newer Reolink firmware ships with RTSP off:

1. In the **Reolink app** (or Reolink Client on a computer), open the camera's **Settings**.
2. Go to **Network → Advanced → Server Settings** (called *Port Settings* on some versions).
3. Switch on **RTSP**, and **ONVIF** too if you want *Find cameras* to see it.
4. Save.

## Add the camera

1. **Add a camera → Reolink**, or pick it in *Find cameras*.
2. Type the IP address and password.
3. **Test connection**, then **Save**.

Stream addresses used by the preset:

```
rtsp://admin:PASSWORD@CAMERA-IP:554/h264Preview_01_main    (main stream, HD)
rtsp://admin:PASSWORD@CAMERA-IP:554/h264Preview_01_sub     (sub stream, for the grid)
```

### 4K and other H.265 models

Reolink cameras that record in H.265 (most 4K/8MP models) serve the main stream under an `h265`
path. If the grid plays but full view doesn't, open **Advanced** on the camera card and set the
HD path to:

```
/h265Preview_01_main
```

## Good to know

- On a Reolink NVR, the channel number goes into the path: `h264Preview_02_main` is channel 2.
- Reolink cameras accept only a few RTSP viewers at once. If the camera is also open in another
  RTSP app, close that app first.

See also: [troubleshooting](../troubleshooting.md).
