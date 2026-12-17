# Night filter

At night most cameras switch to infrared and send a black & white picture that looks grey, hazy
and soft. The night filter cleans that picture up on your device's GPU, without switching on the
camera's lights.

![Night vision picture: left half without the filter, right half with Strong](../images/night-filter.jpg)

## What it does

The filter runs on every frame while the video is drawn:

1. **Levels:** maps the grey infrared haze to real black, so the picture gets its contrast back.
2. **Tone curve:** lifts the shadows so dark corners show more detail.
3. **Clarity:** wide-radius local contrast that brings out shapes such as people and cars.
4. **Sharpening:** fine edge sharpening.
5. **Noise reduction:** an edge-aware smoothing that removes infrared grain without blurring edges.

It can't add light: what the camera didn't capture stays dark. It works best on scenes the
camera's infrared reaches.

## Modes

Set per camera in **Settings → camera → Night filter**, or in full view:

| Mode | |
|---|---|
| **Auto** (default) | On while the camera sends a black & white night-vision picture, off in daylight and for colour night vision. |
| **On** | Always on. |
| **Off** | Never on. |

Press `N` to step through Auto → On → Off for the camera in full view. In the grid, `N` (or the
moon button in the toolbar) changes all cameras at once.

**Auto** checks the picture's colour a few times in the first seconds of a stream, then every
20 seconds, so it follows the camera when it switches at dusk and dawn.

## Strength

| Strength | Best for |
|---|---|
| **Soft** | Gentle clean-up with the most natural look. |
| **Clear** | Balanced; a little more contrast and sharpening. |
| **Strong** (default) | The most contrast and detail, for far-away areas such as a street. |

Pick it in **Settings → camera → Strength**, or from the **Strong ▾** menu in full view.

## Pictures

- **Snapshots** (`S`) save exactly what you see, filter included.
- **Motion pictures** get the same filter applied when they're saved, so they match what you
  saw on screen.

## Performance

The filter is a small GPU shader, so it adds almost no CPU load and works with any number of
cameras.
