# Architecture

Home Cams is a Flutter app for macOS, Windows, Android and iOS. Video plays through
[media_kit](https://github.com/media-kit/media-kit) (libmpv + FFmpeg): direct RTSP when a camera
is reachable, otherwise EZVIZ Open Platform HLS for EZVIZ cameras. A GPU night filter runs as an
mpv user shader. Motion detection runs in a Dart isolate; person checks use Apple Vision on macOS
and iOS, and a bundled EfficientDet-Lite0 model through the TensorFlow Lite C API on Windows and
Android.

## Layout

```
lib/
  main.dart                   init MediaKit, folders, window (desktop only), load AppController,
                              runApp; quitting (⌘Q or the close button) waits for
                              AppController.shutdown(); phones pause/resume on hide/show
  app.dart                    MaterialApp + native macOS menu bar (PlatformMenuBar, macOS only)
  core/                       pure logic, no Flutter widgets
    camera_brand.dart         CameraBrand presets: default user, RTSP paths, labels, guide link,
                              cloud support; guess() from ONVIF names
    camera_config.dart        CameraConfig: brand, host/port/login or full URLs ("Other"), paths,
                              night prefs, motion; JSON (missing brand → EZVIZ); streamUrl()
    night_filter.dart         NightMode (auto/on/off), NightPreset (soft/clear/strong) + tuning
    night_shader.dart         generates the mpv GLSL user shader per preset into the app's tmp
    ir_detector.dart          greyscale (infrared) frame detection + IrSignal with hysteresis
    motion.dart               MotionZone (normalised rect, area/crossing), MotionSettings
    motion_engine.dart        motion detection: GrayFrame (~256 px luma), per-pixel mean +
                              variance background, blobs (4-connected, pieces joined),
                              gust/flash rejection, area streak, crossing tracker; preview blobs
    event_picture.dart        JPEG for motion events: Dart port of the night shader + orange box
    picture_check.dart        spots the decoder's flat-grey stand-in for damaged video
    people.dart               person-check crops (cropAround, cropBgra) and the EfficientDet-Lite0
                              input/output handling (PersonModel)
    sound.dart                SoundSettings (on/off, sensitivity, save pictures)
    sound_detector.dart       loudness per block + SoundDetector (learned background, margin, cooldown)
  services/
    platform.dart             PlatformInfo: capability flags (hasWindow, hasMenuBar, isMobile,
                              supportsMulticast, hasVision…), per-platform words (Finder/File
                              Explorer, ⌘/Ctrl), Android multicast lock (withMulticast)
    camera_stream.dart        one Player + VideoController per stream: mpv properties, LAN/cloud
                              source choice, watchdog, backoff reconnect, early login diagnosis,
                              night shader, IR sampling, sound tap (cloud audio as PCM), volume
    rtsp_probe.dart           raw-socket RTSP DESCRIBE with Digest/Basic auth → ProbeStatus
    camera_audio.dart         audio-only mpv player per camera: to the speakers, or as 8 kHz PCM
                              through a named pipe for loudness (EZVIZ audio timestamps don't match
                              the video, so the video player never starts the sound)
    pcm_pipe.dart             pipe that mpv's ao=pcm writes 8 kHz PCM into, read in 100 ms blocks
                              of loudness so nothing is written to disk: a FIFO (FFI mkfifo) on
                              macOS, iOS and Android, a Windows named pipe served in an isolate
    sound_service.dart        a SoundDetector per camera with sound detection on: over LAN a
                              CameraAudio listener (only while the grid stream plays), through
                              the cloud the grid stream's own sound (CameraStream.setSoundTap)
    ezviz_discovery.dart      Hikvision/EZVIZ SADP probe (UDP 37020): serial numbers without a login
    camera_finder.dart        /24 scan (ports 554, 9010); finds EZVIZ cameras by their unique code
    onvif.dart                WS-Discovery + GetCapabilities/GetProfiles/GetStreamUri with
                              WS-Security UsernameToken digest
    ezviz_cloud.dart          EZVIZ Open Platform client: token (+areaDomain), v2 live HLS links
                              with H.265 passthrough (cached), notice-clip check, encrypted
                              retry, device list, error mapping
    settings_store.dart       SharedPreferencesAsync: cameras.v1 JSON, AppPrefs (incl. cloud keys)
    motion_worker.dart        long-lived isolate running one MotionEngine per camera
    motion_service.dart       per-camera 4 fps frame loop → worker → person check → save
                              (5 s gap) → MotionEvent; cleanup by age/size
    motion_store.dart         Pictures/Home Cams/Motion/<camera>/<yyyy-MM-dd>/<HH.mm.ss> <Label>.jpg
    person_detector.dart      PersonDetector: Apple Vision over `home_cams/vision` (macOS, iOS), or
                              the bundled model in a long-lived isolate (Windows, Android)
    tflite.dart               minimal FFI binding to the TensorFlow Lite C API
    app_folders.dart          picture folders per platform, real (non-container) paths on macOS,
                              Show in Finder / File Explorer, opening links
    snapshot_service.dart     captures the on-screen video (RepaintBoundary at native width) → JPEG
                              in Pictures (desktop) or the photo library (phones, via gal)
    window_frame.dart         Windows: saves and restores the window frame
  state/
    app_controller.dart       ChangeNotifier: cameras (add/remove/reorder/update, stop/start),
                              grid streams, focus HD stream, HD detection streams, HD fallback,
                              full-view sound, sound detection, prefs, camera search, shutdown
  ui/
    theme.dart                dark theme + AppColors
    home_screen.dart          toolbar, N-camera 16:9 grid (gridLayout) or a phone list under
                              600 dp, welcome screen, keyboard shortcuts, full-screen state,
                              Android Back, immersive system bars
    camera_setup.dart         brand picker, add-camera flow, Find cameras dialog (ONVIF + scan),
                              ONVIF login → cameraFromOnvif()
    camera_tile.dart          grid tile (hover actions, or a ⋮ sheet on touch) + shared CameraVideo
    focus_view.dart           full view: SD underlay → HD fade-in, auto-hiding controls, stats,
                              zone overlay + edit bar; on narrow touch screens a compact bar with
                              a ⋮ menu, tap/swipe gestures and the settings panel as a sheet
    zone_layer.dart           draws/edits zones over the picture (outside the snapshot boundary)
    events_screen.dart        motion pictures by day, camera filter, viewer, delete; share and
                              save to the photo library on phones
    settings_screen.dart      cameras card (find/add), EZVIZ cloud card, app card (storage), guides,
                              shortcuts
    camera_settings.dart      one camera's settings card (brand, stop/start, login, night, HD,
                              motion, sound), shared by Settings and the full-view panel
    widgets/                  StatusPill, NightChip, StreamOverlay, MotionBadge
macos/Runner/
  MainFlutterWindow.swift     window frame autosave; PersonDetector (Vision) and SystemActions
                              (reveal folder, open https link) method channels
ios/Runner/AppDelegate.swift  PersonDetector (Vision) method channel
android/app/src/main/kotlin/…/MainActivity.kt
                              `home_cams/system`: Wi-Fi multicast lock, send to background
windows/CMakeLists.txt        downloads and checks the TensorFlow Lite C DLL, bundles it
assets/models/                efficientdet_lite0.tflite (Android and Windows builds only)
test/                         unit tests (no network, no camera)
integration_test/             end-to-end tests on any platform against tools/fake-camera
tools/fake-camera/            fake RTSP/ONVIF camera, stream maker, test and screenshot runners
```

## Key decisions

### Streams

- **One player per stream.** The grid plays each camera's sub stream; full view opens the main
  stream on top and fades it in when live. With *High detail* motion, a hidden HD stream is kept
  and reused by full view.
- **Source per stream:** if the camera has a local address, a 1.2 s TCP knock on its RTSP port
  decides between LAN and cloud. On cloud, the camera is re-checked every 60 s and the stream
  switches back to LAN as soon as it answers. A LAN failure diagnosed as "unreachable" hops to
  the cloud after 1 s.
- **Early diagnosis:** when a LAN stream fails, an RTSP DESCRIBE probe tells wrong login, wrong
  path, RTSP off and unreachable apart. Wrong login and wrong path stop the stream instead of
  retrying, because cameras lock out after repeated failed logins.
- **Camera search by login (EZVIZ only):** an EZVIZ verification code is unique per camera, so a
  successful login identifies the camera at a new address. Other brands often share one password,
  so they're never searched for, and blind attempts go only to devices with port 9010 open.
  Background searches (at most every 5 minutes) run while an EZVIZ camera plays through the cloud
  or can't be reached at its saved address. A code an address refused is remembered
  (`CameraFinder.loginKey`) and not sent there again for 30 minutes; a search the user starts
  clears that list. *Find cameras* also reads the serials, so a camera already saved isn't added twice.
- **mpv properties:** `cache=no`, `cache-on-disk=no`, `rtsp-transport=tcp`, `fflags=+nobuffer`
  (low latency, no disk writes in long sessions).
- **Decoding:** `hwdec=no` on every platform; camera streams are light, and every hardware path
  failed somewhere. macOS and iOS: in this mpv build VideoToolbox fails the first frames of each
  session (VT -12909) before mpv falls back anyway. Android: a MediaCodec call that never returns
  holds mpv's core lock, and media_kit calls `mpv_set_property` synchronously on the Dart thread,
  so one stuck decoder froze the whole app (seen on the emulator). Windows: on a PC without a
  usable decoder (a VM, a remote session, GitHub's runners) mpv logs the failed probe as an error,
  which the app read as a dropped stream and reconnected forever. Software decoding also keeps
  frames in memory, which motion and IR detection read with `screenshot-raw`.
- **media_kit details:** VideoController finishes setup in a post-frame callback, so CameraStream
  schedules a frame on creation (otherwise `open()` can wait forever). Streams are disposed
  600 ms after removal so fading widgets never touch a disposed player.

### EZVIZ cloud

- POST form to `{host}/api/lapp/token/get` (appKey, appSecret); later calls go to the returned
  `areaDomain`. Envelope `{code: "200", msg, data}`.
- Live links come from `/api/lapp/v2/live/address/get` with `protocol=2` (HLS) and
  `supportH265=1`. EZVIZ then passes H.265 through as standard HEVC in MPEG-TS.
  Not used:
  - the v1 endpoint: for H.265 cameras it serves a finished notice clip (`#EXT-X-ENDLIST`),
    which the app detects
  - FLV: v1 returns 9053, and v2 uses a non-standard HEVC codec id
- Links are cached and reused across EZVIZ's ~5 minute relay cut-offs; they're only re-minted
  after repeated failures.
- EZVIZ's docs are readable without a browser through their JSON API:
  `GET https://open.ys7.com/help/api/help_doc/doc/list?pageStart=1&pageSize=20&tag=1&searchText=%25<text>%25`
  (add `platformType=doc_open_en` for English).

### Night filter

- An mpv GLSL user shader (`glsl-shaders`), generated per preset: levels → tone curve → clarity
  (wide local contrast) → sharpening → edge-aware denoise. The bundled FFmpeg has no lavfi
  filters, so the shader is the only GPU path.
- mpv screenshots are taken before the shader, so snapshots capture the Flutter texture instead,
  and motion pictures get the filter re-applied in Dart (`event_picture.dart`).
- IR detection uses mpv's `screenshot-raw`, since it only needs colour vs. greyscale: 4 quick
  readings (every 2 s after a 1.5 s settle), then every 20 s. Each camera has one IrSignal shared
  by its grid and HD streams.

### Motion detection

- Frames come from mpv `screenshot-raw` (BGRA) at 4 fps, shrunk to ~256 px of luma, and go to one
  long-lived worker isolate.
- Per-pixel threshold = max(diff, 3·√variance), with the variance learned everywhere, so
  sunlit leaves in wind learn to ignore their own flicker.
- Area zones need a two-frame streak. Crossing strips follow a single dominant object: steps
  ≤ 0.25 of the strip, no gap > 0.6 s, size ratio ≤ 3×, at least 4 points, net travel ≥ 35% at
  straightness ≥ 0.6, plus a 2 s warm-up per zone.
- Measured on synthetic heavy flicker (15% of pixels ±45 every frame): Low/Medium/High give
  0/1/7 false crossings per 6400 frames, and a 5 px head is caught 40/40.
- The person check runs on a crop around the motion (at least 22% of the frame):
  - macOS and iOS: Apple Vision (`VNDetectHumanRectanglesRequest`, upper body).
  - Windows and Android: EfficientDet-Lite0 (COCO, uint8 320×320, 4.6 MB, Apache-2.0) through
    the TensorFlow Lite C API over FFI, in its own isolate. A person is COCO class 0 with a score
    of at least 0.3. Android loads `libtensorflowlite_jni.so` from Google's LiteRT AAR (it exports
    the C API); Windows bundles `tensorflowlite_c.dll`, downloaded by CMake with a fixed SHA-256.
    The model asset is declared for those two platforms only, so the Apple builds don't carry it.
    The flutter_litert plugin was not used because it would add about 40 MB of libraries to the
    Apple builds, which don't need them.
- While editing zones, full view shows the detector's own stream so the red preview boxes line up.

### Sound

- EZVIZ RTSP audio carries timestamps about 30 hours away from the video, so a player that syncs
  the two never starts the sound. Over LAN, full-view sound and sound detection use a separate
  audio-only mpv player (`vid=no`, `allowed_media_types=audio`, `initial-audio-sync=no`).
- EZVIZ cloud HLS has matching timestamps, so the tile's own player decodes the sound (no second
  cloud stream). Turning detection on or off restarts that stream once to change its audio output.
- Detection takes mpv's audio as `ao=pcm` (s16, mono, 8 kHz) through a named pipe: loudness only,
  nothing on disk. A path that isn't a pipe is refused, since `ao=pcm` would fill the disk.
- SoundDetector: RMS dBFS per 100 ms block. The background follows quiet blocks (down at 0.1, up at
  0.02 per block) and never goes below −60 dBFS, so gaps in the audio can't make normal noise look
  loud. A trigger needs +24/+18/+12 dB (Low/Medium/High) for 2 blocks, then a 10 s cooldown; a
  noise that stays loud for 9 s becomes the new background.
- The cloud's HLS servers close the connection between chunks every minute or two; mpv reports an
  error and carries on. A cloud stream that is live is only restarted if its picture stops
  within 2.5 s of such an error.

### Quitting

- Flutter doesn't dispose anything on exit, and an mpv player still running when the Dart VM shuts
  down crashes (its core thread calls a `NativeCallable` whose isolate is gone). Quitting goes
  through `AppLifecycleListener.onExitRequested`, which disposes every player first; the window's
  close button is routed to the same path with `setPreventClose`.

### Platforms

- `PlatformInfo` (`services/platform.dart`) holds every platform difference the UI cares about;
  widgets ask it for capabilities (`hasWindow`, `isMobile`…) instead of checking `Platform.isX`.
- **Phones** pause every stream when the app is hidden (`AppLifecycleListener.onHide`) and reopen
  them on `onShow`: the OS freezes background apps, and an mpv player frozen mid-stream comes
  back stale. Tiles show *Paused*.
- **Multicast:** Android drops multicast on Wi-Fi unless the app holds a `MulticastLock`, taken
  only around ONVIF and SADP discovery. iOS needs a paid entitlement for multicast, so discovery
  there uses the port scan only.
- **Folders:** macOS and Windows use `Pictures/Home Cams`. Phones keep motion pictures in app
  storage (iOS Documents, visible in Files) and save snapshots to the photo library.
- **Windows:** the window frame is saved in preferences (`window_frame.dart`) and restored only if
  it still overlaps a display. Sound pipes are named pipes, since Windows has no FIFOs. The
  binary is `HomeCams.exe`; release zips also carry the Visual C++ runtime DLLs.

### macOS

- App Sandbox with `network.client`, `network.server` (ONVIF discovery replies) and
  `assets.pictures.read-write`. `NSLocalNetworkUsageDescription` in Info.plist.
- `window_manager` is pinned to ^0.5 (0.6+ is a rewrite with a different API).
- The window frame is autosaved natively in `MainFlutterWindow.swift`.
- Passwords stay in the preferences file for now: with ad-hoc signed builds the Keychain would
  prompt after every update (see [privacy](privacy-and-security.md)).
