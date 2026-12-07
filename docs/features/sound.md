# Sound

## Listening in full view

Full view always opens **muted**. Press `M`, or click the speaker button in the top bar, to hear
the camera. While sound is on, a **volume slider** appears next to the button; the level you
choose is remembered for that camera. Press `M` again to mute. Only the camera in full view can
play sound; the grid is always silent.

Over your own network, Home Cams opens a small separate **audio-only** connection to the camera
for this (about 16 KB/s). Many cameras, EZVIZ ones included, stamp their audio with times that
don't match the video, and a player that keeps the two in step never starts the sound. Through
EZVIZ cloud, the sound comes with the video instead.

If you hear nothing, the camera may have its microphone switched off in its own app, or may not
have one.

## Sound detection

Home Cams can tell you when something is clearly louder than a camera's usual background: a
shout, a bang, glass breaking, a dog barking.

**Turn it on:** Settings (or the ⚙ panel in full view) → the camera → **Sound detection**.

When it hears something:

- the camera's tile shows a **SOUND** badge for a few seconds
- a picture of that moment is saved and appears in **Motion events** labelled **SOUND** (switch
  this off with *Save a picture when sound is detected*)

### Sensitivity

| | Triggers when a sound is louder than the background by |
|---|---|
| **Low** | 24 dB: only very loud sounds (a bang, a shout close by) |
| **Medium** (default) | 18 dB |
| **High** | 12 dB: also quieter sounds, such as people talking nearby |

### How it decides

- Home Cams listens to the camera's sound as loudness values, ten per second. It never records,
  saves or sends the sound itself.
- It learns each camera's background noise (wind, traffic, a fan), quickly when things get
  quieter and slowly when they get louder, so rain or traffic becomes the new normal.
- A sound counts when it rises above that background by the sensitivity margin for at least
  0.2 seconds.
- The background never counts as quieter than −60 dBFS, so a sound must reach at least −36, −42 or
  −48 dBFS (Low, Medium, High). Short gaps in the audio, such as a dropped cloud chunk, can't make
  ordinary noise look loud.
- A new noise that stays loud for about 9 seconds (a generator, heavy rain) is accepted as the
  new background instead of triggering again and again.
- After a detection it waits 10 seconds before the next one.

### When it listens

Sound detection listens whenever the camera plays, over your own network or through EZVIZ
cloud. It starts a few seconds after the camera's tile is live and stops when the camera is
stopped or detection is switched off. Settings shows *Listening now* while it's active.

- **Over your network (LAN):** one small audio-only connection per camera with detection on
  (about 16 KB/s), because the camera's own audio timestamps don't match its video.
- **Through EZVIZ cloud:** no extra connection and no extra data. The tile's own cloud stream
  already carries the sound (EZVIZ's servers fix the timestamps), so it's measured from there.
  Switching detection on or off restarts that camera's cloud stream once, for a few seconds.
