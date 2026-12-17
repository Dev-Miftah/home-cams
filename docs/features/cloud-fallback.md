# EZVIZ cloud fallback

For **EZVIZ cameras** only. A camera that isn't on the same network as your device, for example at
another house, plays through EZVIZ's cloud. When the device and camera are on the same network again,
it switches back to the direct stream.

Setup takes about five minutes: see [EZVIZ cloud setup](../cameras/ezviz.md#watch-from-anywhere-ezviz-cloud).

## How it decides

For each camera, every time a stream starts:

1. If the camera has a local address, Home Cams knocks on its RTSP port for 1.2 seconds.
2. **Answer:** play directly over the network. The pill says **LIVE · LAN**.
3. **No answer:** play through EZVIZ cloud, if the camera has a serial number, the cloud keys are
   set and **Watch through EZVIZ cloud when not on this Wi-Fi** is on. The pill says
   **LIVE · CLOUD**.
4. While on the cloud, the camera is checked again every 60 seconds. As soon as it answers on the
   network, the stream moves back to LAN.
5. If the camera isn't at its saved address, or has never been found on your network (it has
   always played through the cloud), Home Cams searches the network for it by its verification
   code, at most every 5 minutes. When it's found, it switches to LAN. A code that a device has
   refused isn't sent to it again for 30 minutes, so a typo can't lock the camera out; fixing the
   code in Settings, or clicking **Search again**, tries at once.

If a direct stream drops because the camera became unreachable (you took the laptop or phone out of
the house, say), Home Cams hops to the cloud after a second.

## What the cloud is like

| | Direct (LAN) | EZVIZ cloud |
|---|---|---|
| First picture | 1–2 s | about 10 s |
| Quality | camera's full quality | HD in full view, a smaller stream in the grid |
| Time limit | none | EZVIZ ends each relayed stream after a few minutes; Home Cams reconnects by itself |
| Video passes through | your network only | EZVIZ's servers |
| Needs | RTSP on | free EZVIZ developer keys, Video Encryption off |

Home Cams asks EZVIZ for an HLS stream with H.265 passthrough, so H.264 and H.265 cameras both
play. Stream links are reused while they're valid, which keeps reconnects quick.

## Other brands

Other brands don't have a cloud API that Home Cams can use. To watch them away from home, connect
to the other place with a VPN: see [cameras at another place](remote-access.md).
