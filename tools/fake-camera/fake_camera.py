#!/usr/bin/env python3
"""Fake IP camera for testing Home Cams without real hardware.

Serves looping H.264 files over RTSP (TCP interleaved, Digest login) and,
optionally, answers ONVIF discovery and stream-address requests.

    python3 fake_camera.py STREAMS_DIR [--port 18555] [--onvif] [--user admin] [--password TESTCD]

STREAMS_DIR holds Annex-B .h264 files (see make_streams.sh). Each file
<name>.h264 is served at rtsp://127.0.0.1:PORT/<name>, and the EZVIZ-style
paths /h264/ch1/main/av_stream and /h264/ch1/sub/av_stream map to main.h264
and sub.h264.

A <name>.aac file (ADTS) next to <name>.h264 adds an AAC audio track to that
stream, sent like cameras do (RTP mpeg4-generic, AAC-hbr).

Type "pause" (a line on stdin) or send SIGUSR1 to freeze/unfreeze the picture
(the connection stays open), to test the app's "video froze" recovery.
"""
import argparse, asyncio, base64, hashlib, os, random, re, signal, socket, struct, sys, threading, time, uuid

FPS = 15
REALM = 'IP Camera(FAKE)'
PAUSED = False


def md5(s):
    return hashlib.md5(s.encode()).hexdigest()


def load(path):
    data = open(path, 'rb').read()
    nals = [n for n in (p.rstrip(b'\x00') for p in data.split(b'\x00\x00\x01')) if n]
    aus, cur = [], []
    for n in nals:
        if n[0] & 0x1F == 9:  # access unit delimiter starts a new frame
            if cur:
                aus.append(cur)
            cur = []
            continue
        cur.append(n)
    if cur:
        aus.append(cur)
    sps = next(n for n in nals if n[0] & 0x1F == 7)
    pps = next(n for n in nals if n[0] & 0x1F == 8)
    return aus, sps, pps


def rtp_packets(au, seq, ts, ssrc):
    chunks = []
    for i, nal in enumerate(au):
        last = i == len(au) - 1
        if len(nal) <= 1400:
            chunks.append((nal, last))
            continue
        nri, typ, payload, off = nal[0] & 0x60, nal[0] & 0x1F, nal[1:], 0
        while off < len(payload):  # FU-A fragmentation
            part = payload[off:off + 1398]
            start = off == 0
            off += len(part)
            end = off >= len(payload)
            chunks.append((bytes([nri | 28, (0x80 if start else 0) | (0x40 if end else 0) | typ]) + part, last and end))
    out = []
    for payload, marker in chunks:
        out.append(struct.pack('!BBHII', 0x80, (0x80 if marker else 0) | 96, seq & 0xFFFF, ts & 0xFFFFFFFF, ssrc) + payload)
        seq += 1
    return out, seq


def load_adts(path):
    """ADTS file → (raw AAC frames, AudioSpecificConfig hex, sample rate)."""
    data = open(path, 'rb').read()
    rates = [96000, 88200, 64000, 48000, 44100, 32000, 24000, 22050, 16000, 12000, 11025, 8000, 7350]
    frames, i, cfg, rate = [], 0, None, 8000
    while i + 7 <= len(data):
        if data[i] != 0xFF or (data[i + 1] & 0xF0) != 0xF0:
            i += 1
            continue
        protection_absent = data[i + 1] & 1
        aot = (data[i + 2] >> 6) + 1
        sfi = (data[i + 2] >> 2) & 0x0F
        ch = ((data[i + 2] & 1) << 2) | (data[i + 3] >> 6)
        length = ((data[i + 3] & 3) << 11) | (data[i + 4] << 3) | (data[i + 5] >> 5)
        header = 7 if protection_absent else 9
        frames.append(data[i + header:i + length])
        if cfg is None:
            cfg, rate = '%04x' % ((aot << 11) | (sfi << 7) | (ch << 3)), rates[sfi]
        i += length
    return frames, cfg, rate


class Camera:
    def __init__(self, args):
        self.args = args
        self.streams = {}
        self.audio = {}
        for f in sorted(os.listdir(args.streams)):
            if f.endswith('.h264'):
                self.streams['/' + f[:-5]] = load(os.path.join(args.streams, f))
            elif f.endswith('.aac'):
                self.audio['/' + f[:-4]] = load_adts(os.path.join(args.streams, f))
        if '/main' in self.streams:
            self.streams['/h264/ch1/main/av_stream'] = self.streams['/main']
        if '/sub' in self.streams:
            self.streams['/h264/ch1/sub/av_stream'] = self.streams['/sub']
        if not self.streams:
            raise SystemExit(f'No .h264 files in {args.streams} (run make_streams.sh first)')

    # ── RTSP ──

    def authorized(self, headers, method, nonce):
        a = headers.get('authorization', '')
        if not a.lower().startswith('digest '):
            return False
        p = {m[0].lower(): m[1] or m[2] for m in re.findall(r'(\w+)=(?:"([^"]*)"|([^,\s]*))', a[7:])}
        if p.get('username') != self.args.user or p.get('nonce') != nonce:
            return False
        ha1 = md5(f'{self.args.user}:{REALM}:{self.args.password}')
        ha2 = md5(f'{method}:{p.get("uri", "")}')
        if 'qop' in p:
            expected = md5(f'{ha1}:{nonce}:{p["nc"]}:{p["cnonce"]}:{p["qop"]}:{ha2}')
        else:
            expected = md5(f'{ha1}:{nonce}:{ha2}')
        return p.get('response') == expected

    async def read_request(self, reader):
        while True:
            first = await reader.read(1)
            if not first:
                return None
            if first == b'$':  # interleaved RTCP from the client
                hdr = await reader.readexactly(3)
                await reader.readexactly(struct.unpack('!H', hdr[1:])[0])
                continue
            lines = (first + await reader.readuntil(b'\r\n\r\n')).decode('latin1').split('\r\n')
            method, url, _ = lines[0].split(' ', 2)
            headers = {l.split(':', 1)[0].strip().lower(): l.split(':', 1)[1].strip() for l in lines[1:] if ':' in l}
            length = int(headers.get('content-length', 0))
            if length:
                await reader.readexactly(length)
            return method, url, headers

    @staticmethod
    def path_of(url):
        m = re.match(r'rtsp://[^/]+(/[^?]*)', url)
        return m.group(1).rstrip('/') if m else ''

    async def stream_audio(self, writer, path, channel):
        frames, _, rate = self.audio[path]
        seq, ts, ssrc = random.randint(0, 65535), random.randint(0, 2**31), random.getrandbits(32)
        start, i = time.monotonic(), 0
        while True:
            frame = frames[i % len(frames)]
            au = struct.pack('!HH', 16, len(frame) << 3)  # AU-headers-length, then size/index
            p = struct.pack('!BBHII', 0x80, 0x80 | 97, seq & 0xFFFF, ts & 0xFFFFFFFF, ssrc) + au + frame
            writer.write(b'$' + bytes([channel]) + struct.pack('!H', len(p)) + p)
            await writer.drain()
            seq, ts, i = seq + 1, ts + 1024, i + 1
            delay = start + i * 1024 / rate - time.monotonic()
            if delay > 0:
                await asyncio.sleep(delay)

    async def stream(self, writer, path, channel=0):
        aus, _, _ = self.streams[path]
        seq, ts, ssrc = random.randint(0, 65535), random.randint(0, 2**31), random.getrandbits(32)
        start, i = time.monotonic(), 0
        while True:
            while PAUSED:
                await asyncio.sleep(0.1)
                start, i = time.monotonic(), 0
            pkts, seq = rtp_packets(aus[i % len(aus)], seq, ts, ssrc)
            for p in pkts:
                writer.write(b'$' + bytes([channel]) + struct.pack('!H', len(p)) + p)
            await writer.drain()
            i += 1
            ts += 90000 // FPS
            delay = start + i / FPS - time.monotonic()
            if delay > 0:
                await asyncio.sleep(delay)

    async def handle_rtsp(self, reader, writer):
        nonce, session, path = os.urandom(16).hex(), str(random.randint(10**7, 10**8)), None
        tasks, tracks = [], {}  # track id → interleaved channel
        try:
            while True:
                req = await self.read_request(reader)
                if req is None:
                    break
                method, url, headers = req
                cseq = headers.get('cseq', '0')

                def reply(code, reason, extra=None, body=b''):
                    lines = [f'RTSP/1.0 {code} {reason}', f'CSeq: {cseq}', 'Server: FakeCam']
                    lines += [f'{k}: {v}' for k, v in (extra or {}).items()]
                    if body:
                        lines.append(f'Content-Length: {len(body)}')
                    writer.write(('\r\n'.join(lines) + '\r\n\r\n').encode() + body)

                if method == 'OPTIONS':
                    reply(200, 'OK', {'Public': 'OPTIONS, DESCRIBE, SETUP, PLAY, TEARDOWN, GET_PARAMETER'})
                elif not self.authorized(headers, method, nonce):
                    reply(401, 'Unauthorized', {'WWW-Authenticate': f'Digest realm="{REALM}", nonce="{nonce}", stale="FALSE"'})
                elif method == 'DESCRIBE':
                    path = self.path_of(url)
                    if path not in self.streams:
                        reply(404, 'Not Found')
                    else:
                        _, sps, pps = self.streams[path]
                        b64 = lambda b: base64.b64encode(b).decode()
                        sdp = (f'v=0\r\no=- {session} 1 IN IP4 127.0.0.1\r\ns=FakeCam\r\nc=IN IP4 0.0.0.0\r\nt=0 0\r\n'
                               f'a=control:*\r\nm=video 0 RTP/AVP 96\r\na=rtpmap:96 H264/90000\r\n'
                               f'a=fmtp:96 packetization-mode=1;profile-level-id={sps[1:4].hex()};'
                               f'sprop-parameter-sets={b64(sps)},{b64(pps)}\r\na=control:trackID=1\r\n')
                        if path in self.audio:
                            _, cfg, rate = self.audio[path]
                            sdp += (f'm=audio 0 RTP/AVP 97\r\na=rtpmap:97 mpeg4-generic/{rate}/1\r\n'
                                    f'a=fmtp:97 streamtype=5;profile-level-id=15;mode=AAC-hbr;config={cfg};'
                                    f'sizelength=13;indexlength=3;indexdeltalength=3\r\na=control:trackID=2\r\n')
                        sdp = sdp.encode()
                        reply(200, 'OK', {'Content-Type': 'application/sdp', 'Content-Base': url.rstrip('/') + '/'}, sdp)
                elif method == 'SETUP':
                    if 'TCP' not in headers.get('transport', '').upper():
                        reply(461, 'Unsupported Transport')
                    else:
                        m = re.search(r'interleaved=(\d+)', headers.get('transport', ''))
                        channel = int(m.group(1)) if m else 2 * len(tracks)
                        track = 2 if url.rstrip('/').endswith('trackID=2') else 1
                        tracks[track] = channel
                        reply(200, 'OK', {'Transport': f'RTP/AVP/TCP;unicast;interleaved={channel}-{channel + 1}',
                                          'Session': f'{session};timeout=60'})
                elif method == 'PLAY':
                    reply(200, 'OK', {'Session': session, 'Range': 'npt=0.000-'})
                    await writer.drain()
                    if 1 in tracks or not tracks:
                        tasks.append(asyncio.create_task(self.stream(writer, path, tracks.get(1, 0))))
                    if 2 in tracks and path in self.audio:
                        tasks.append(asyncio.create_task(self.stream_audio(writer, path, tracks[2])))
                elif method == 'GET_PARAMETER':
                    reply(200, 'OK', {'Session': session})
                elif method == 'TEARDOWN':
                    reply(200, 'OK', {'Session': session})
                    break
                else:
                    reply(501, 'Not Implemented')
                await writer.drain()
        except (ConnectionError, asyncio.IncompleteReadError):
            pass
        finally:
            for t in tasks:
                t.cancel()
            writer.close()

    # ── ONVIF (discovery + Media service) ──

    def onvif_ok(self, body):
        """Checks the WS-Security UsernameToken digest like a real camera."""
        user = re.search(r'<[^>]*Username>([^<]*)<', body)
        pw = re.search(r'<[^>]*Password[^>]*>([^<]*)<', body)
        nonce = re.search(r'<[^>]*Nonce[^>]*>([^<]*)<', body)
        created = re.search(r'<[^>]*Created>([^<]*)<', body)
        if not (user and pw and nonce and created) or user.group(1) != self.args.user:
            return False
        raw = base64.b64decode(nonce.group(1)) + created.group(1).encode() + self.args.password.encode()
        return base64.b64encode(hashlib.sha1(raw).digest()).decode() == pw.group(1)

    def soap(self, inner):
        return ('<?xml version="1.0" encoding="UTF-8"?><s:Envelope xmlns:s="http://www.w3.org/2003/05/soap-envelope" '
                'xmlns:tt="http://www.onvif.org/ver10/schema" xmlns:tds="http://www.onvif.org/ver10/device/wsdl" '
                f'xmlns:trt="http://www.onvif.org/ver10/media/wsdl"><s:Body>{inner}</s:Body></s:Envelope>')

    async def handle_http(self, reader, writer):
        try:
            head = (await reader.readuntil(b'\r\n\r\n')).decode('latin1')
            length = int(re.search(r'content-length:\s*(\d+)', head, re.I).group(1))
            body = (await reader.readexactly(length)).decode()
            base = f'http://127.0.0.1:{self.args.onvif_port}'
            rtsp = f'rtsp://127.0.0.1:{self.args.port}'
            if not self.onvif_ok(body):
                status, xml = '400 Bad Request', self.soap('<s:Fault><s:Code><s:Value>s:Sender</s:Value><s:Subcode>'
                                                           '<s:Value>ter:NotAuthorized</s:Value></s:Subcode></s:Code></s:Fault>')
            elif 'GetCapabilities' in body:
                status, xml = '200 OK', self.soap(f'<tds:GetCapabilitiesResponse><tds:Capabilities><tt:Media>'
                                                  f'<tt:XAddr>{base}/onvif/media</tt:XAddr></tt:Media>'
                                                  '</tds:Capabilities></tds:GetCapabilitiesResponse>')
            elif 'GetProfiles' in body:
                status, xml = '200 OK', self.soap('<trt:GetProfilesResponse><trt:Profiles token="main"/>'
                                                  '<trt:Profiles token="sub"/></trt:GetProfilesResponse>')
            elif 'GetStreamUri' in body:
                token = 'sub' if '>sub<' in body else 'main'
                status, xml = '200 OK', self.soap(f'<trt:GetStreamUriResponse><trt:MediaUri><tt:Uri>{rtsp}/{token}</tt:Uri>'
                                                  '</trt:MediaUri></trt:GetStreamUriResponse>')
            else:
                status, xml = '400 Bad Request', self.soap('<s:Fault/>')
            data = xml.encode()
            writer.write(f'HTTP/1.1 {status}\r\nContent-Type: application/soap+xml\r\nContent-Length: {len(data)}\r\n'
                         'Connection: close\r\n\r\n'.encode() + data)
            await writer.drain()
        except (ConnectionError, asyncio.IncompleteReadError, AttributeError):
            pass
        finally:
            writer.close()

    def discovery_responder(self):
        sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM, socket.IPPROTO_UDP)
        sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        if hasattr(socket, 'SO_REUSEPORT'):
            sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEPORT, 1)
        sock.bind(('', 3702))
        group = socket.inet_aton('239.255.255.250')
        sock.setsockopt(socket.IPPROTO_IP, socket.IP_ADD_MEMBERSHIP, group + socket.inet_aton('0.0.0.0'))

        # A plain thread: Windows' asyncio loop can't watch UDP sockets with add_reader.
        def serve():
            while True:
                try:
                    data, addr = sock.recvfrom(65535)
                except OSError:
                    return
                answer(data, addr)

        def answer(data, addr):
            text = data.decode(errors='ignore')
            if 'Probe' not in text or 'ProbeMatches' in text:
                return
            msg_id = re.search(r'MessageID>([^<]+)<', text)
            reply = ('<?xml version="1.0" encoding="UTF-8"?><e:Envelope xmlns:e="http://www.w3.org/2003/05/soap-envelope" '
                     'xmlns:w="http://schemas.xmlsoap.org/ws/2004/08/addressing" xmlns:d="http://schemas.xmlsoap.org/ws/2005/04/discovery">'
                     f'<e:Header><w:MessageID>uuid:{uuid.uuid4()}</w:MessageID>'
                     f'<w:RelatesTo>{msg_id.group(1) if msg_id else ""}</w:RelatesTo></e:Header>'
                     '<e:Body><d:ProbeMatches><d:ProbeMatch>'
                     '<d:Scopes>onvif://www.onvif.org/name/Fake%20Camera onvif://www.onvif.org/hardware/FC-1 '
                     'onvif://www.onvif.org/mfr/HomeCamsTest</d:Scopes>'
                     f'<d:XAddrs>http://127.0.0.1:{self.args.onvif_port}/onvif/device_service</d:XAddrs>'
                     '</d:ProbeMatch></d:ProbeMatches></e:Body></e:Envelope>')
            sock.sendto(reply.encode(), addr)

        threading.Thread(target=serve, daemon=True).start()
        return sock


def toggle_pause(*_):
    global PAUSED
    PAUSED = not PAUSED
    print('picture frozen' if PAUSED else 'picture running', flush=True)


async def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('streams', help='folder with .h264 files')
    ap.add_argument('--port', type=int, default=18555, help='RTSP port (default 18555)')
    ap.add_argument('--user', default='admin')
    ap.add_argument('--password', default='TESTCD')
    ap.add_argument('--onvif', action='store_true', help='also answer ONVIF discovery and Media requests')
    ap.add_argument('--onvif-port', type=int, default=18580)
    args = ap.parse_args()

    cam = Camera(args)
    loop = asyncio.get_running_loop()
    if hasattr(signal, 'SIGUSR1'):
        loop.add_signal_handler(signal.SIGUSR1, toggle_pause)

    # Windows has no SIGUSR1: the test runner writes "pause" lines instead.
    def read_commands():
        for line in sys.stdin:
            if line.strip() == 'pause':
                loop.call_soon_threadsafe(toggle_pause)

    threading.Thread(target=read_commands, daemon=True).start()
    rtsp = await asyncio.start_server(cam.handle_rtsp, '127.0.0.1', args.port)
    servers = [rtsp]
    print(f'RTSP  rtsp://{args.user}:{args.password}@127.0.0.1:{args.port}' + ' paths: ' + ', '.join(sorted(cam.streams)), flush=True)
    if args.onvif:
        servers.append(await asyncio.start_server(cam.handle_http, '127.0.0.1', args.onvif_port))
        cam.discovery_responder()
        print(f'ONVIF http://127.0.0.1:{args.onvif_port}/onvif/device_service (discovery on UDP 3702)', flush=True)
    await asyncio.gather(*(s.serve_forever() for s in servers))


if __name__ == '__main__':
    try:
        asyncio.run(main())
    except KeyboardInterrupt:
        pass
