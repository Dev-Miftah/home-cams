# Finding cameras with ONVIF

ONVIF is a standard that most IP cameras support. Home Cams uses it to find cameras on your
network and to ask each camera for its stream addresses, so you don't have to look them up.

## How to use it

1. Click **Find cameras on my network** (on the welcome screen or in **Settings → Cameras**).
2. Wait a few seconds while Home Cams searches. The list shows each camera it found, with its
   IP address and how it was found:
   - **ONVIF**: the camera answered ONVIF discovery and can fill itself in.
   - **RTSP**: the camera's RTSP port is open.
3. Click **Add** next to a camera.
   - For an **ONVIF** camera, check the brand, enter the camera's user name and password, and
     click **Add camera**. Home Cams reads the camera's stream addresses and creates the camera.
   - For a camera found only by its ports, pick its brand and type the password in Settings.

Cameras you've already added show **Added**.

If the stream address matches the brand's usual one, the camera gets that brand's preset (with
its setup guide and options). Otherwise it's added as **Other** with the exact addresses the
camera reported.

- **EZVIZ** cameras skip ONVIF: their verification code is checked with the camera's video
  (RTSP) login, because EZVIZ's ONVIF is usually off or uses another login.
- For other brands, if the ONVIF login fails, Home Cams tries the brand's usual video login with
  the same user name and password before giving up. This helps cameras such as Hikvision, whose
  ONVIF user is separate from `admin`.

## How it works

- **Discovery:** Home Cams sends a WS-Discovery message to the multicast address
  `239.255.255.250`, port `3702`, and listens for 3 seconds. ONVIF cameras answer with their
  address, name and maker.
- **Port scan:** at the same time, it checks your local network (/24) for open camera ports
  (554 for RTSP and 9010, which EZVIZ and Hikvision cameras keep open). This catches cameras with
  ONVIF switched off.
- **Stream addresses:** for the camera you pick, it asks the ONVIF *Media* service for the
  profiles and their RTSP addresses (the first profile is HD, the second is the grid stream). The
  login is sent as a WS-Security digest, so your password isn't sent in plain text.

Nothing leaves your local network.

## If your camera doesn't show up

- **ONVIF is off.** Many cameras ship with it off. Turn it on in the camera's app or web page
  (see your [brand's guide](../getting-started.md#2-turn-on-rtsp-in-the-camera)). Or add the
  camera by hand.
- **Different network.** Discovery only reaches cameras on the same network segment as the Mac.
  Guest Wi-Fi, a separate VLAN, or a mesh system with "client isolation" will hide cameras.
- **Local Network permission.** If you clicked *Don't Allow*, turn it on in **System Settings →
  Privacy & Security → Local Network → Home Cams**.

## If adding fails

| Message | What to do |
|---|---|
| *Wrong user name or password (or the camera clock is far off)* | Check the login. Some brands (for example Hikvision) need a separate ONVIF user. ONVIF logins also fail when the camera's clock is more than a few minutes off from the Mac's: set the camera to get its time automatically (NTP). |
| *Could not reach the camera* / *The camera did not answer* | The camera's ONVIF service is off or blocked. Add the camera by hand. |
| *The camera reported no video profiles* | The camera's ONVIF support is incomplete. Add it by hand as **Other** with its RTSP address. |
