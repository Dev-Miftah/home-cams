# Motion detection

Home Cams can watch parts of a camera's picture and save a picture when something moves there.
It runs on your own computer or phone, so it works with any camera and nothing is sent anywhere.

![Drawing zones: an Area box over the porches and a Crossing strip along the sidewalk](../images/motion-zones.jpg)

## Turn it on

1. **Settings →** the camera **→ Motion detection** → on.
2. Open the camera in full view and press `Z` (or click the dashed-square button) to draw zones.
   Without zones, the whole picture is watched.

When something is detected:

- the camera's tile shows a **MOTION** badge, or **PERSON** if a person was seen
- a picture is saved with an orange box around what moved (see
  [events and snapshots](events-and-snapshots.md))

## Zones: Area and Crossing

In zone mode, choose a kind in the bar at the bottom and drag on the picture. Draw as many zones
as you like. The **×** on a zone deletes it, and **Clear all** deletes them all. Click **Done**
(or press `Esc`) when you're finished.

| | **Area** (orange) | **Crossing** (cyan) |
|---|---|---|
| Fires when | anything moves inside the box | something travels **across** the strip, from one side to the other |
| Good for | a door, a gate, a car, the steps | a path, a pavement, a road, a fence line |
| Ignores | small or brief flickers | anything that moves around without crossing: swaying branches, rain, insects |

A Crossing strip follows movement along its **long side**. Draw a wide, flat strip for movement
from left to right, and a tall, narrow strip for movement towards or away from the camera. The
arrow inside the strip shows the direction it watches.

**Tip for roads and pavements:** use a Crossing strip that covers the part people walk through,
for example a strip along the road where only heads are visible over a wall. Area zones on a
busy street or under trees fire too often.

## The red boxes

While you draw zones, **red boxes** show what the detector sees moving right now. Use them to
place zones where people actually move, and to choose a sensitivity: if the red boxes jump around
on leaves, move the zone away from the trees or lower the sensitivity.

## Options

All in **Settings →** camera **→ Motion detection**:

| Option | |
|---|---|
| **Sensitivity** | **Low** ignores small things and catches only clear movement. **Medium** (default) suits most scenes. **High** catches small, far-away movement but also more leaves and bugs. |
| **Only save when a person is seen** | Checks each detection with a person detector that runs on the device: Apple's Vision on a Mac, iPhone and iPad, and a small built-in model (EfficientDet-Lite0) on Windows and Android. Pictures and badges appear only when it finds a person; other movement is ignored. |
| **High detail (watch the HD stream)** | Watches the HD stream instead of the small one, so small or distant people are easier to catch. Uses more CPU and network. |

Under **Settings → App**:

| Option | |
|---|---|
| **Save a picture when motion is detected** | Off: you still see the badge, but nothing is saved. |
| **Keep for** | 3, 7 (default), 14 or 30 days. Older pictures are deleted. |
| **Up to** | 512 MB, 1 GB (default), 2 GB or 5 GB. The oldest pictures go first when the folder is full. |

## How it decides

Several steps keep false alarms down:

- It looks at the picture 4 times a second, in a small black & white copy (about 256 pixels wide).
- It learns what normal looks like for **each pixel**, including how much that pixel usually
  flickers. Pixels on swaying leaves learn to ignore their own flicker, while a wall or a path
  stays sensitive.
- Moving pixels are grouped into objects. Tiny specks are dropped, and pieces of one person are
  joined.
- A gust that moves half the zone at once, or a flash that changes the whole picture (headlights,
  the camera switching to night mode), is ignored.
- An **Area** zone needs movement in two looks in a row.
- A **Crossing** strip follows one object and fires only when it travels a clear, mostly
  straight distance across the strip.
- After a picture is saved, that camera waits 5 seconds before saving the next one.

## Zones seem to have moved

Zones are fixed to the picture. If they no longer cover the right spot, the camera itself turned.
Pan/tilt cameras (such as the EZVIZ H6c) can do that by themselves: **smart tracking** follows
movement, and at night insects near the infrared lights count as movement. A privacy mode or a
patrol schedule can also move the lens. Turn smart tracking off in the camera's app (and set a
home position if it has one), then redraw the zones once.

## Limits

- It works only while Home Cams is open (with the computer awake, or the app on screen on a phone).
- It isn't a recorder: it saves pictures, not video. Keep your camera's SD card or NVR for that.
- At night, insects close to the lens can look like large moving objects. Crossing strips and
  **Only save when a person is seen** help.
- The person detector looks for a person's upper body. It's good with people walking by, less so
  with someone very small in the picture. Use **High detail** for those.
