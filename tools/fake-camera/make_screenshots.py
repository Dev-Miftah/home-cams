#!/usr/bin/env python3
"""Makes the screenshots in docs/images from demo cameras, never real ones.

    python3 tools/fake-camera/make_screenshots.py [--work DIR] [--out docs/images]
    python3 tools/fake-camera/make_screenshots.py --device android --device-id emulator-5554
    python3 tools/fake-camera/make_screenshots.py --device windows --only grid,full-view

1. Downloads four CC0 photos from Wikimedia Commons (credited in docs/CREDITS.md).
2. Turns each into a looping "camera" stream with ffmpeg; the backyard becomes
   a black & white night-vision picture so the night filter shows.
3. Starts fake_camera.py, runs integration_test/screenshots_test.dart and saves
   the pictures as JPEGs in --out (night-filter.jpg is a before/after split).
   On another --device the pictures get its name (windows-grid.jpg,
   android-list.jpg, iphone-list.jpg); phones get the phone layout, and their
   pictures are copied off the device as they're taken.

Needs ffmpeg (brew install ffmpeg). Run it from the project root. Like
run_integration.py, it builds the app under a separate bundle id while it runs.
"""
import argparse, os, shutil, subprocess, sys, tempfile, time, urllib.parse, urllib.request

from run_integration import ROOT, XCCONFIG, use_test_bundle_id

HERE = os.path.dirname(os.path.abspath(__file__))
PORT = '18555'
UA = 'HomeCamsScreenshots/1.0 (https://github.com/Dev-Miftah/home-cams)'
COMMONS = 'https://thumb.wikimedia.org/wikipedia/commons/thumb/'

# stream name → Commons thumbnail (1920 px). All CC0; see docs/CREDITS.md.
PHOTOS = {
    'driveway': 'f/f5/Aigantighe_Art_Gallery_-_06_-_House_and_driveway.jpg',
    'porch': '5/55/Porch_-_Arlington%2C_MA_-_20201025_105117.jpg',
    'backyard': 'a/ae/Beautiful_Trees_In_A_Backyard.jpg',
    'street': 'c/c7/Sidewalk_of_North_Avenue%2C_Mexican_War_Streets%2C_2025-02-01-1.jpg',
}
NIGHT = {'backyard'}
# Keep the bottom of the street photo: the sidewalk is what the zone screenshot needs.
BOTTOM = {'street'}

# Pictures from another device get its name, so they sit beside the Mac ones.
PREFIX = {'macos': '', 'windows': 'windows-', 'android': 'android-', 'ios': 'iphone-'}

ENC = ['-c:v', 'libx264', '-profile:v', 'baseline', '-preset', 'veryfast', '-tune', 'zerolatency', '-g', '15',
       '-r', '15', '-x264-params', 'aud=1:repeat-headers=1', '-bsf:v', 'h264_mp4toannexb', '-f', 'h264']


def download(work):
    for name, path in PHOTOS.items():
        dest = os.path.join(work, f'{name}.jpg')
        if os.path.exists(dest):
            continue
        file = urllib.parse.unquote(path.rsplit('/', 1)[1])
        url = f'{COMMONS}{path}/1920px-{urllib.parse.quote(file)}'
        req = urllib.request.Request(url, headers={'User-Agent': UA})
        with urllib.request.urlopen(req, timeout=60) as r, open(dest, 'wb') as f:
            f.write(r.read())
        print(f'downloaded {name}')


def streams(work):
    for name in PHOTOS:
        look = 'noise=c0s=3:allf=t'
        if name in NIGHT:
            # Infrared look: no colour, flat and hazy, grainy, dark corners.
            look = 'format=gray,eq=brightness=-0.04:contrast=0.55:gamma=1.25,noise=c0s=9:allf=t,vignette=PI/4.5'
        for suffix, size in (('main', '1280:720'), ('sub', '640:360')):
            out = os.path.join(work, f'{name}_{suffix}.h264')
            if os.path.exists(out):
                continue
            y = 'ih-oh' if name in BOTTOM else '(ih-oh)/2'
            vf = f'scale={size}:force_original_aspect_ratio=increase,crop={size}:(iw-ow)/2:{y},{look},format=yuv420p'
            subprocess.run(['ffmpeg', '-hide_banner', '-loglevel', 'error', '-y', '-loop', '1', '-i',
                            os.path.join(work, f'{name}.jpg'), '-t', '6', '-vf', vf, *ENC, out], check=True)
    print('streams ready')


def adb():
    sdk = os.environ.get('ANDROID_HOME') or os.path.expanduser('~/Library/Android/sdk')
    return shutil.which('adb') or os.path.join(sdk, 'platform-tools', 'adb')


def to_jpeg(src, dest):
    if shutil.which('sips'):
        cmd = ['sips', '-s', 'format', 'jpeg', '-s', 'formatOptions', '88', src, '--out', dest]
    else:
        cmd = ['ffmpeg', '-hide_banner', '-loglevel', 'error', '-y', '-i', src, '-q:v', '3', dest]
    subprocess.run(cmd, check=True, stdout=subprocess.DEVNULL)


def main():
    # Flutter prints UTF-8 (…, ›, ✓); a Windows console would choke on it.
    sys.stdout.reconfigure(encoding='utf-8', errors='replace')
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('--work', help='folder for photos and streams (default: a temporary folder)')
    ap.add_argument('--out', default=os.path.join(ROOT, 'docs', 'images'))
    ap.add_argument('--device', choices=sorted(PREFIX), default='macos')
    ap.add_argument('--device-id', help='flutter device id (default: the --device name)')
    ap.add_argument('--only', help='comma-separated pictures to keep, e.g. grid,full-view')
    args = ap.parse_args()
    phone = args.device in ('android', 'ios')
    only = set(args.only.split(',')) if args.only else None
    if not shutil.which('ffmpeg'):
        sys.exit('ffmpeg not found: brew install ffmpeg')

    work = os.path.abspath(args.work) if args.work else tempfile.mkdtemp(prefix='hc_demo_')
    os.makedirs(work, exist_ok=True)
    os.makedirs(args.out, exist_ok=True)
    download(work)
    streams(work)

    camera = subprocess.Popen([sys.executable, os.path.join(HERE, 'fake_camera.py'), work, '--port', PORT],
                              stdout=subprocess.DEVNULL, stderr=subprocess.STDOUT)
    time.sleep(1.5)
    original = use_test_bundle_id() if args.device == 'macos' else None
    shots = {}
    try:
        # The Android emulator reaches this computer at 10.0.2.2.
        host = '10.0.2.2' if args.device == 'android' else '127.0.0.1'
        flutter = 'flutter.bat' if os.name == 'nt' else 'flutter'
        # Expanded, so each picture's marker arrives while the run goes on (see run_integration.py).
        cmd = [flutter, 'test', 'integration_test/screenshots_test.dart', '-d', args.device_id or args.device, '-r', 'expanded',
               '--dart-define=SHOTS=true', f'--dart-define=DEMO_URL=rtsp://{host}:{PORT}',
               f'--dart-define=PHONE={str(phone).lower()}']
        proc = subprocess.Popen(cmd, cwd=ROOT, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, bufsize=1,
                            encoding='utf-8', errors='replace')
        for line in proc.stdout:
            print(line, end='', flush=True)
            if line.startswith('@@ shot '):
                _, _, name, path = line.strip().split(' ', 3)
                name = name.removeprefix('phone-')
                if only is not None and name not in only:
                    continue
                if phone:
                    # flutter test uninstalls the app when it ends, so copy each picture now.
                    local = os.path.join(work, f'shot_{name}.png')
                    if args.device == 'ios':
                        shutil.copy(path, local)  # the simulator's files are on this Mac
                    else:
                        with open(local, 'wb') as f:
                            subprocess.run([adb(), *(['-s', args.device_id] if args.device_id else []), 'exec-out',
                                            'run-as', 'io.github.devmiftah.homecams', 'cat', path], stdout=f, check=True)
                    path = local
                shots[name] = path
        code = proc.wait()
    finally:
        if original is not None:
            open(XCCONFIG, 'w').write(original)
        camera.terminate()
    if code != 0:
        sys.exit(code)

    for name, path in shots.items():
        if not name.startswith('night-'):
            to_jpeg(path, os.path.join(args.out, f'{PREFIX[args.device]}{name}.jpg'))
    if {'night-off', 'night-on'} <= shots.keys():
        split = os.path.join(work, 'night-filter.png')
        subprocess.run(['ffmpeg', '-hide_banner', '-loglevel', 'error', '-y', '-i', shots['night-off'], '-i',
                        shots['night-on'], '-filter_complex',
                        '[0]crop=iw/2:ih:0:0[l];[1]crop=iw/2:ih:iw/2:0,drawbox=x=0:y=0:w=3:h=ih:color=white@0.9:t=fill[r];'
                        '[l][r]hstack', split], check=True)
        to_jpeg(split, os.path.join(args.out, f'{PREFIX[args.device]}night-filter.jpg'))
    for path in shots.values():
        os.remove(path)
    if not args.work:
        shutil.rmtree(work, ignore_errors=True)
    print(f'Screenshots written to {args.out}: {", ".join(sorted(os.listdir(args.out)))}')


if __name__ == '__main__':
    main()
