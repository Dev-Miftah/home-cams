# Cameras at another place

Home Cams plays cameras over your local network. To watch cameras at another place (a second
house, a shop, a parent's home), you have two options.

## EZVIZ cameras: the cloud

EZVIZ cameras can play through EZVIZ's cloud with free developer keys. See
[EZVIZ cloud fallback](cloud-fallback.md).

## Any camera: a VPN

A VPN makes the cameras at the other place reachable from your computer or phone as if they were on your own
network. Home Cams then plays them directly, with full quality and no time limits, and the pill
shows **LAN**.

**Don't forward port 554 (RTSP) on the router to the internet.** Many cameras have weak logins and
old firmware, and open RTSP ports are scanned constantly.

### With Tailscale (free for personal use)

You need one always-on device at the other place that can run Tailscale: a Raspberry Pi, an old
computer, a NAS, or a router that supports it.

1. Install [Tailscale](https://tailscale.com/download) on that device and on the computer or phone you watch on, and sign
   in to the same account on both.
2. On the device, share the other place's network as a **subnet route**, for example:

   ```bash
   sudo tailscale up --advertise-routes=192.168.50.0/24
   ```

   Use the other place's network range (the camera's IP with `0/24` at the end).
3. In the Tailscale admin console, open the device's menu, choose **Edit route settings** and
   approve the route.
4. On your computer or phone, make sure Tailscale is connected. You can now reach the cameras by their local IP.
5. Add the cameras in Home Cams with those IP addresses.

**The two networks must use different address ranges.** If both houses use `192.168.1.x`, change
the range on one of the routers (for example to `192.168.50.x`).

### With WireGuard on a router

Many routers (GL.iNet, ASUS, FRITZ!Box, UniFi, OpenWrt and others) have a built-in WireGuard or
OpenVPN server. Turn it on at the other place, install the WireGuard app on your computer or phone, and import
the configuration from the router. The same rule applies: the two networks need different address
ranges.

## Bandwidth

A camera's HD stream uses roughly 1–4 Mbit/s, and the grid's small stream about 0.2–0.5 Mbit/s.
The other place's upload speed limits how many cameras you can watch at once. Keep
*Use HD in the grid* off for remote cameras.
