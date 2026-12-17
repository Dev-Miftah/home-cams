#!/usr/bin/env python3
"""Runs Home Cams' end-to-end tests against the fake camera.

    python3 tools/fake-camera/run_integration.py STREAMS_DIR [--device macos|android|ios|windows]
        [--device-id ID] [--expect-person] [--name TEST] [--define KEY=VALUE ...]

STREAMS_DIR comes from make_streams.sh. The script starts fake_camera.py (RTSP +
ONVIF), runs `flutter test integration_test` on the device, and plays the camera
trouble the tests ask for: freezing the picture, dropping the connection, and a
second camera appearing/disappearing on "this Wi-Fi" (LAN ⇄ cloud switching).

Run it from the project root. --expect-person: your motion.h264 shows real
people, so Apple Vision must label them PERSON.

On macOS the app is built under a separate bundle id (<your id>.tests) while
the tests run, so a Home Cams you use day to day keeps its own settings and
window position. The id is restored when the script ends. --device android runs
on an emulator, which reaches this computer at 10.0.2.2.
"""
import argparse, os, re, subprocess, sys, threading, time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
XCCONFIG = os.path.join(ROOT, 'macos', 'Runner', 'Configs', 'AppInfo.xcconfig')
PORT, LAN_PORT = '18555', '18556'
# The address of this computer as the device sees it.
HOSTS = {'macos': '127.0.0.1', 'ios': '127.0.0.1', 'windows': '127.0.0.1', 'android': '10.0.2.2'}


def use_test_bundle_id():
    original = open(XCCONFIG).read()
    test = re.sub(r'^(PRODUCT_BUNDLE_IDENTIFIER = \S+?)(\.tests)?$', r'\1.tests', original, flags=re.M)
    open(XCCONFIG, 'w').write(test)
    # Undo a ".tests" left behind by an interrupted earlier run, too.
    return re.sub(r'^(PRODUCT_BUNDLE_IDENTIFIER = \S+?)\.tests$', r'\1', original, flags=re.M)


def main():
    # Flutter prints UTF-8 (…, ›, ✓); a Windows console would choke on it.
    sys.stdout.reconfigure(encoding='utf-8', errors='replace')
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('streams')
    ap.add_argument('--expect-person', action='store_true')
    ap.add_argument('--name', help='only run tests whose name contains this text')
    ap.add_argument('--device', choices=sorted(HOSTS), default='macos')
    ap.add_argument('--device-id', help='flutter device id (default: the --device name)')
    ap.add_argument('--define', action='append', default=[], help='extra --dart-define KEY=VALUE')
    args = ap.parse_args()
    streams = os.path.abspath(args.streams)

    def start(port, onvif=False):
        cmd = [sys.executable, os.path.join(HERE, 'fake_camera.py'), streams, '--port', port]
        if onvif:
            cmd.append('--onvif')
        return subprocess.Popen(cmd, stdin=subprocess.PIPE, stdout=subprocess.DEVNULL, stderr=subprocess.STDOUT, text=True)

    camera = {'main': start(PORT, onvif=True), 'lan': None}
    time.sleep(1.5)
    defines = {
        'CAM_HOST': HOSTS[args.device], 'CAM_PORT': PORT, 'CAM_CODE': 'TESTCD',
        'NIGHT_MAIN': '/night_main', 'NIGHT_SUB': '/night_sub',
        'CAM_DAY_MAIN': '/main', 'CAM_DAY_SUB': '/sub',
        'RECONNECT_TEST': 'true', 'LAN_PORT': LAN_PORT, 'MOTION_PATH': '/motion', 'SOUND_PATH': '/sound',
        # Multicast doesn't cross the Android emulator's NAT, and iOS needs a paid entitlement for it.
        'ONVIF': 'false' if args.device in ('android', 'ios') else 'true',
        'EXPECT_PERSON': 'true' if args.expect_person else 'false',
    }
    defines.update(d.split('=', 1) for d in args.define)
    flutter = 'flutter.bat' if os.name == 'nt' else 'flutter'
    # The test drives the fake camera through printed markers, so they must arrive as they
    # happen; the github reporter (the default in Actions) holds each test's output until it ends.
    cmd = [flutter, 'test', 'integration_test/stream_test.dart', '-d', args.device_id or args.device, '-r', 'expanded']
    cmd += [f'--dart-define={k}={v}' for k, v in defines.items()]
    if args.name:
        cmd += ['--plain-name', args.name]
    if args.device == 'ios' and args.device_id:
        # The snapshot test saves to Photos; answer the permission prompt in advance.
        subprocess.run(['xcrun', 'simctl', 'privacy', args.device_id, 'grant', 'photos-add',
                        'io.github.devmiftah.homecams'], check=False)
    original_xcconfig = use_test_bundle_id() if args.device == 'macos' else None
    try:
        code = run_tests(cmd, camera, start)
    finally:
        if original_xcconfig is not None:
            open(XCCONFIG, 'w').write(original_xcconfig)
        for p in camera.values():
            if p:
                p.terminate()
    sys.exit(code)


def run_tests(cmd, camera, start):
    proc = subprocess.Popen(cmd, cwd=ROOT, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, bufsize=1,
                            encoding='utf-8', errors='replace')

    def later(delay, fn):
        threading.Timer(delay, fn).start()

    def restart_main():
        camera['main'] = start(PORT, onvif=True)

    # Freezes or unfreezes the picture (a line on its stdin works on every OS).
    def toggle_freeze():
        p = camera['main']
        p.stdin.write('pause\n')
        p.stdin.flush()

    for line in proc.stdout:
        print(line, end='', flush=True)
        if '@@ READY_FOR_FREEZE' in line:
            toggle_freeze()
        elif '@@ SAW_RECONNECTING' in line:
            later(3, toggle_freeze)
        elif '@@ READY_FOR_CUT' in line:
            # A camera that drops the session and is back at once (like an overloaded one).
            camera['main'].terminate()
            later(1.0, restart_main)
        elif '@@ READY_FOR_KILL' in line:
            camera['main'].terminate()
            later(6, restart_main)
        elif '@@ READY_FOR_LAN_DOWN' in line and camera['lan']:
            camera['lan'].terminate()
        elif '@@ READY_FOR_LAN' in line:
            camera['lan'] = start(LAN_PORT)
    return proc.wait()


if __name__ == '__main__':
    main()
