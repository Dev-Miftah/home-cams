# Live view

![Four cameras in the grid](../images/grid.jpg)

## The grid

The main window shows every camera at once. Home Cams picks the arrangement that gives the
largest 16:9 tiles for your window: side by side in a wide window, stacked in a tall one, 2 × 2
for four cameras, 3 × 3 for nine, and so on. Resize the window and the grid follows. The window
remembers its size and position.

Each tile shows:

- the camera's **number** (its shortcut key) and **name**
- a status pill: **LIVE · LAN** when playing directly over your network, **LIVE · CLOUD** when
  playing through EZVIZ cloud, or *Connecting…* / *Reconnecting…* with the reason
- the night filter state, for example **Night Auto** or **Night · Strong** while it's working
- a **MOTION**, **PERSON** or **SOUND** badge for a few seconds after a detection
- an **SD** chip when the HD fallback is active (see *HD keeps dropping* below)

Hover over a tile for quick buttons: **Snapshot**, **Stop / Start**, **Camera settings** (opens
Settings at that camera), **Reconnect** and **Full view**.

To save network and CPU, the grid plays each camera's **small stream** (often 640 × 360). To use
the HD stream in the grid instead, turn on **Settings → camera → Use HD in the grid**.

**Change the order** by dragging a tile onto another tile's place, or with **↑ ↓** on each
camera card in Settings. The order is saved, and the `1`–`9` keys follow it.

### Stopping a camera

Stop a camera you don't need for a while (from the tile's hover buttons, the camera's settings,
or `P` in full view). A stopped camera has **no connection at all**: no video, no motion or sound
detection and no network use. Its tile shows *Stopped* with a **Start** button, and it stays
stopped after restarting the app until you start it again.

## Full view

![Full view of one camera with the controls](../images/full-view.jpg)

Click a tile, or press `1`–`9`, to open that camera full size. The small stream keeps playing
underneath while the **HD** stream connects, then HD fades in, so the picture never goes black.

Move the mouse to show the controls; they hide again after 3 seconds. A black band above and
below the picture keeps the controls from covering it.

| Control | |
|---|---|
| **All cameras** (or `Esc`) | Back to the grid |
| **‹ ›** at the sides (or `←` `→`) | Previous / next camera |
| **Auto / On / Off**, **Strong ▾** | [Night filter](night-filter.md) mode and strength for this camera |
| Speaker (`M`) | Sound on or off, with a volume slider while on. Full view always opens muted. See [sound](sound.md) |
| Dashed square (`Z`) | Draw [motion zones](motion-detection.md) |
| Camera (`S`) | Save a [snapshot](events-and-snapshots.md) |
| ⓘ (`I`) | Stream info: source, resolution, frame rate, bitrate, decoder, night filter |
| Sliders (⚙) | This camera's settings in a panel beside the picture; changes apply while you watch. `Esc` closes it |
| Full screen (`F`) | Full screen on or off |

## Staying live

Home Cams watches every stream and fixes problems by itself:

- **Frozen picture:** if no new frame arrives for 8 seconds (15 seconds on the cloud), the
  stream is reopened.
- **Grey picture:** if damaged data from the camera leaves the picture flat grey, the stream is
  started afresh within about 10 seconds.
- **HD keeps dropping:** with *Use HD in the grid* on, if the HD stream freezes or the camera
  cuts it twice within 3 minutes, the tile switches to the camera's smaller stream and shows
  **SD** for 24 hours (also after a restart). Switch *Use HD in the grid* off and on to try HD
  again sooner.
- **Dropped connection:** a direct stream that was playing reconnects within a second. If that
  fails, it retries after 1, 2, 4, 8, then every 15 seconds.
- **Wrong password or wrong stream path:** it stops and tells you, because cameras lock you out
  after repeated failed logins. Fix it in Settings, then click **Try again**.
- **RTSP switched off:** it says so, with a link to the setup guide.
- **New IP address (EZVIZ):** the camera is found again by its verification code.
- **Away from home (EZVIZ):** the camera moves to EZVIZ cloud, and back to the direct
  stream once it's reachable again. See [cloud fallback](cloud-fallback.md).
- **Cloud connection hiccups:** EZVIZ's servers close the connection between video chunks every
  minute or two. The player picks up the next chunk by itself, so Home Cams only restarts a cloud
  stream if its picture really stops.

Press `R` to reconnect by hand.

## Window and screen

- **Keep window on top** (`T`, or the pin button; Mac and Windows): handy as a small monitor in a
  corner. On Windows the window also reopens where you left it.
- **Keep Mac awake while open** (Settings → App; *Keep the screen on while open* on phones): stops
  the display from sleeping while Home Cams is open.
- **Full screen** (`F`, or `⌃⌘F` on a Mac).
- On a Mac the **View** menu lists every camera with `⌘1`…`⌘9`, plus **All Cameras** (`⌘0`).

On phones and tablets, see [phones and tablets](touch.md) for taps, swipes and what happens in
the background.

See all [keyboard shortcuts](keyboard-shortcuts.md).
