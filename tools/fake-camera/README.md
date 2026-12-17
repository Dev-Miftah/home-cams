# Fake camera

A tiny IP camera in Python (standard library only) for testing Home Cams without real hardware.
It serves looping H.264 files over RTSP with a Digest login and can answer ONVIF discovery and
stream-address requests.

| File | |
|---|---|
| `fake_camera.py` | The camera: RTSP (TCP interleaved, Digest auth) and optional ONVIF |
| `make_streams.sh` | Makes test streams with FFmpeg |
| `run_integration.py` | Runs the app's end-to-end tests against the camera and plays "camera trouble" on cue |
| `make_screenshots.py` | Makes the screenshots in `docs/images` from CC0 demo photos |

Requirements: Python 3, FFmpeg (`brew install ffmpeg`), and Flutter for the test runners.

## Make test streams

```bash
tools/fake-camera/make_streams.sh /tmp/hc_streams [picture.jpg]
```

| Stream | |
|---|---|
| `main`, `sub` | Colour test pattern, HD and small |
| `night_main`, `night_sub` | Grainy black & white "night vision" scene |
| `motion` | A bright block crossing a dark, grainy street |
| `sound` (+ `sound.aac`) | The small test pattern with an AAC audio track: quiet hiss and a loud beep 4 s into each 8 s loop |
| `view_main`, `view_sub` | Only with a picture: the picture as a slowly zooming camera view. Use a photo you own or one with a free licence. |

## Run the camera

```bash
python3 tools/fake-camera/fake_camera.py /tmp/hc_streams [--port 18555] [--onvif] [--user admin] [--password TESTCD]
```

- Each `<name>.h264` is served at `rtsp://127.0.0.1:PORT/<name>`.
- The EZVIZ paths `/h264/ch1/main/av_stream` and `/h264/ch1/sub/av_stream` map to `main` and `sub`.
- A `<name>.aac` (ADTS) next to `<name>.h264` adds an audio track to that stream, sent like cameras
  do (RTP mpeg4-generic, AAC-hbr). Clients can set up the tracks separately, audio-only included.
- `--onvif` also answers WS-Discovery on UDP 3702 and ONVIF Device/Media requests on HTTP port
  18580 (`--onvif-port`), with WS-Security login.
- Send `SIGUSR1` to freeze or unfreeze the picture while the connection stays open:
  `kill -USR1 <pid>`.

Add it to Home Cams as **Other** with `rtsp://127.0.0.1:18555/main`, user `admin`, password
`TESTCD`. Or choose **EZVIZ** with IP `127.0.0.1`, port `18555` and code `TESTCD`.

## End-to-end tests

```bash
python3 tools/fake-camera/run_integration.py /tmp/hc_streams [--name "motion zone"] [--expect-person]
```

Starts the camera, runs `integration_test/stream_test.dart` on macOS, and reacts to markers the
tests print: it freezes the picture, kills and restarts the camera, and starts or stops a second
camera to play a camera that joins or leaves "this Wi-Fi".

`--expect-person`: your `motion.h264` shows real people (make it from your own footage), so Apple
Vision must label them PERSON.

The app is built under the bundle id `<id>.tests` while the tests run, so an everyday Home Cams
on the same Mac keeps its settings. The id is restored at the end, even if the run fails.

## Screenshots

```bash
python3 tools/fake-camera/make_screenshots.py [--work DIR] [--out docs/images] [--device macos|windows|android|ios] [--only grid,full-view]
```

See [development](../../docs/development.md#screenshots).
