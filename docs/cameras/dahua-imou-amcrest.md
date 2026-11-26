# Dahua, Imou, Amcrest and Lorex cameras

These brands share Dahua's firmware and stream addresses. Pick **Dahua / Imou / Amcrest / Lorex**
when you add the camera.

## What you need

- The camera's **IP address** (from your router, the brand's app or *Find cameras on my network*).
- The **login**:
  - **Dahua, Amcrest, Lorex:** user `admin` and the password you set when you installed the camera.
  - **Imou:** user `admin` and the **device password**. On most models this is the *safety
    code* printed on the camera's label, unless you changed it in the Imou Life app.

RTSP is normally on (port 554).

## Add the camera

1. **Add a camera → Dahua / Imou / Amcrest / Lorex**, or pick it in *Find cameras*.
2. Type the IP address, user name and password.
3. **Test connection**, then **Save**.

Stream addresses used by the preset:

```
rtsp://admin:PASSWORD@CAMERA-IP:554/cam/realmonitor?channel=1&subtype=0    (main stream, HD)
rtsp://admin:PASSWORD@CAMERA-IP:554/cam/realmonitor?channel=1&subtype=1    (sub stream, for the grid)
```

For a camera behind a Dahua/Amcrest/Lorex **NVR**, use the NVR's IP and change `channel=1` to the
camera's channel in **Advanced**.

## Imou notes

- Some Imou models need **RTSP** or **ONVIF** switched on first. In the Imou Life app, check the
  camera's **Settings → More** (or **Advanced Settings**) for an RTSP/ONVIF option.
- If the device password doesn't work, check whether *Device Password* was changed in the app.
- Battery-powered Imou cameras (Cell series) don't offer RTSP.

## Lorex notes

Lorex sells several camera families. IP cameras built on Dahua firmware work with this preset.
Cameras that only connect to a Lorex recorder over its own cable (or Lorex's Wi-Fi-only cloud
models) may not offer RTSP directly; try the recorder's address and channel instead.

## Good to know

- Dahua firmware may also lock an account after several failed logins. Home Cams stops retrying
  as soon as the password is wrong.
- H.264 and H.265 both play.

See also: [troubleshooting](../troubleshooting.md).
