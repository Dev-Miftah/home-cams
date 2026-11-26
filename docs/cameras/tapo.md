# TP-Link Tapo and VIGI cameras

Pick **TP-Link Tapo / VIGI** when you add the camera.

## Create a camera account (Tapo)

Tapo cameras don't accept your TP-Link ID for RTSP. They use a separate **camera account** that
you create once per camera:

1. Open the **Tapo app** and tap the camera.
2. Tap the **gear** icon, then **Advanced Settings → Camera Account**.
3. Create a **user name** and **password**. Write them down; these are what Home Cams uses.

Newer Tapo firmware may also need third-party access switched on: in the Tapo app go to **Me →
Tapo Lab → Third-Party Compatibility** and turn it **on**.

Battery-powered Tapo cameras (the C4xx series and similar) don't offer RTSP.

## VIGI

VIGI cameras use their own admin login (set during setup in the VIGI app or the camera's web
page). Use that user name and password.

## Add the camera

1. **Add a camera → TP-Link Tapo / VIGI**, or pick it in *Find cameras*.
2. Type the IP address, then the camera account's **user name** and **password**.
3. **Test connection**, then **Save**.

Stream addresses used by the preset:

```
rtsp://USER:PASSWORD@CAMERA-IP:554/stream1    (HD)
rtsp://USER:PASSWORD@CAMERA-IP:554/stream2    (small stream, for the grid)
```

## Good to know

- Tapo's ONVIF service runs on port **2020**. *Find cameras* uses whatever address the camera
  reports, so you never type that port. If the camera doesn't show up there, add it by hand.
- Pan/tilt, two-way audio and privacy mode stay in the Tapo app. While privacy mode is on, the
  camera sends no video.

See also: [troubleshooting](../troubleshooting.md).
