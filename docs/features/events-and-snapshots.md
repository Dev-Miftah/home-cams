# Events and snapshots

## Snapshots

In full view, press `S` (or click the camera button) to save a snapshot. It saves exactly what you
see, including the night filter, at the camera's full HD resolution.

Snapshots go to:

```
~/Pictures/Home Cams/<camera name> <yyyy-MM-dd> at <HH.mm.ss>.jpg
```

## Motion pictures

When [motion detection](motion-detection.md) fires, Home Cams saves a picture with an orange box
around what moved. They're sorted by camera and day:

```
~/Pictures/Home Cams/Motion/<camera name>/<yyyy-MM-dd>/<HH.mm.ss> <Motion, Person or Sound>.jpg
```

Old pictures are deleted automatically by the limits in **Settings → App** (7 days and 1 GB by
default).

## The events screen

Press `E` (or click the gallery button in the toolbar) to browse motion pictures:

- pictures grouped by day, newest first
- a filter by camera at the top
- click a picture to view it large, and use `←` `→` to step through
- delete a single picture, or **Delete all**
- **Show in Finder** opens the folder

## Folders

**Settings → App** shows the exact folders for motion pictures and snapshots, with a
**Show in Finder** button for each. Pictures stay in your Pictures folder when you remove a camera
or delete the app.
