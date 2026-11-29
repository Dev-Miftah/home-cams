import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../core/camera_brand.dart';
import '../core/camera_config.dart';

enum ProbeStatus {
  ok('Connected'),
  wrongCode('Wrong verification code'),
  rtspOff('Camera found, but RTSP is turned off'),
  pathNotFound('Stream path not found'),
  unreachable('Camera not reachable'),
  error('Camera did not answer');

  const ProbeStatus(this.message);
  final String message;

  // Only EZVIZ calls the camera password a verification code. EZVIZ cameras with
  // RTSP switched off can still answer, and refuse even the right code.
  String messageFor(CameraBrand brand) => switch ((this, brand)) {
    (wrongCode, CameraBrand.ezviz) => 'Wrong verification code, or RTSP is off for this camera',
    (wrongCode, _) => 'Wrong user name or password',
    _ => message,
  };
}

// Talks just enough RTSP to verify address + code without starting a video stream.
abstract final class RtspProbe {
  static const _timeout = Duration(seconds: 3);

  // Ports EZVIZ/Hikvision cameras keep open even when RTSP (554) is disabled.
  static const cameraPorts = [9010, 8000, 80];

  // Works from the camera's real stream address, so preset brands and typed
  // "Other" addresses (with or without a login inside) are checked the same way.
  static Future<ProbeStatus> check(CameraConfig camera, {bool hd = false}) async {
    final full = Uri.tryParse(camera.streamUrl(hd: hd));
    if (full == null || full.host.isEmpty) return ProbeStatus.unreachable;
    final host = full.host;
    final port = full.port > 0 ? full.port : 554;
    var user = camera.username, pass = camera.code;
    if (full.userInfo.isNotEmpty) {
      final parts = full.userInfo.split(':');
      user = Uri.decodeComponent(parts.first);
      pass = parts.length > 1 ? Uri.decodeComponent(parts.sublist(1).join(':')) : '';
    }

    final Socket socket;
    try {
      socket = await Socket.connect(host, port, timeout: _timeout);
    } on SocketException {
      return await isCameraHost(host) ? ProbeStatus.rtspOff : ProbeStatus.unreachable;
    }

    final reader = _RtspReader(socket);
    try {
      final uri = 'rtsp://$host:$port${full.path.isEmpty ? '/' : full.path}${full.hasQuery ? '?${full.query}' : ''}';
      socket.write(_request(uri, 1, null));
      var response = await reader.next().timeout(_timeout);
      if (response.status == 401) {
        final auth = authorization(
          challenges: response.headers['www-authenticate'] ?? const [],
          method: 'DESCRIBE',
          uri: uri,
          username: user,
          password: pass,
        );
        if (auth == null) return ProbeStatus.error;
        socket.write(_request(uri, 2, auth));
        response = await reader.next().timeout(_timeout);
      }
      return switch (response.status) {
        200 => ProbeStatus.ok,
        401 || 403 => ProbeStatus.wrongCode,
        404 => ProbeStatus.pathNotFound,
        _ => ProbeStatus.error,
      };
    } on TimeoutException {
      return ProbeStatus.error;
    } on SocketException {
      return ProbeStatus.error;
    } finally {
      reader.cancel();
      socket.destroy();
    }
  }

  static Future<bool> isCameraHost(String host) async {
    final results = await Future.wait(cameraPorts.map((p) => isPortOpen(host, p)));
    return results.any((open) => open);
  }

  static Future<bool> isPortOpen(String host, int port, {Duration timeout = const Duration(milliseconds: 800)}) async {
    try {
      final socket = await Socket.connect(host, port, timeout: timeout);
      socket.destroy();
      return true;
    } on SocketException {
      return false;
    }
  }

  static String _request(String uri, int cseq, String? auth) {
    final b = StringBuffer()
      ..write('DESCRIBE $uri RTSP/1.0\r\n')
      ..write('CSeq: $cseq\r\n')
      ..write('Accept: application/sdp\r\n')
      ..write('User-Agent: HomeCams\r\n');
    if (auth != null) b.write('Authorization: $auth\r\n');
    b.write('\r\n');
    return b.toString();
  }

  static String? authorization({
    required List<String> challenges,
    required String method,
    required String uri,
    required String username,
    required String password,
    String? cnonce,
  }) {
    final digest = challenges.where((c) => c.toLowerCase().startsWith('digest')).firstOrNull;
    if (digest != null) {
      final p = _params(digest);
      final realm = p['realm'] ?? '';
      final nonce = p['nonce'] ?? '';
      final qop = p['qop'];
      final ha1 = _md5('$username:$realm:$password');
      final ha2 = _md5('$method:$uri');
      final b = StringBuffer('Digest username="$username", realm="$realm", nonce="$nonce", uri="$uri"');
      if (qop != null && qop.split(',').map((s) => s.trim()).contains('auth')) {
        const nc = '00000001';
        final cn = cnonce ?? _randomHex(8);
        b.write(', qop=auth, nc=$nc, cnonce="$cn", response="${_md5('$ha1:$nonce:$nc:$cn:auth:$ha2')}"');
      } else {
        b.write(', response="${_md5('$ha1:$nonce:$ha2')}"');
      }
      if (p['opaque'] != null) b.write(', opaque="${p['opaque']}"');
      if (p['algorithm'] != null) b.write(', algorithm=${p['algorithm']}');
      return b.toString();
    }
    if (challenges.any((c) => c.toLowerCase().startsWith('basic'))) {
      return 'Basic ${base64.encode(utf8.encode('$username:$password'))}';
    }
    return null;
  }

  static Map<String, String> _params(String header) {
    final out = <String, String>{};
    final re = RegExp(r'(\w+)=(?:"([^"]*)"|([^,\s]*))');
    for (final m in re.allMatches(header.substring(header.indexOf(' ') + 1))) {
      out[m.group(1)!.toLowerCase()] = m.group(2) ?? m.group(3) ?? '';
    }
    return out;
  }

  static String _md5(String s) => md5.convert(utf8.encode(s)).toString();

  static String _randomHex(int bytes) {
    final r = math.Random.secure();
    return List.generate(bytes, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  }
}

class _RtspResponse {
  const _RtspResponse(this.status, this.headers);
  final int status;
  final Map<String, List<String>> headers;
}

class _RtspReader {
  _RtspReader(Socket socket) {
    _sub = socket.listen(_onData, onError: (_) => _close(), onDone: _close, cancelOnError: true);
  }

  late final StreamSubscription<Uint8List> _sub;
  final _buf = <int>[];
  Completer<void>? _waiter;
  bool _closed = false;

  void _onData(Uint8List data) {
    _buf.addAll(data);
    _wake();
  }

  void _close() {
    _closed = true;
    _wake();
  }

  void _wake() {
    _waiter?.complete();
    _waiter = null;
  }

  void cancel() => _sub.cancel();

  Future<_RtspResponse> next() async {
    while (true) {
      final r = _tryParse();
      if (r != null) return r;
      if (_closed) throw const SocketException('Connection closed by camera');
      _waiter = Completer<void>();
      await _waiter!.future;
    }
  }

  _RtspResponse? _tryParse() {
    final end = _headerEnd();
    if (end < 0) return null;
    final lines = latin1.decode(_buf.sublist(0, end)).split('\r\n');
    final parts = lines.first.split(' ');
    final status = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
    final headers = <String, List<String>>{};
    for (final line in lines.skip(1)) {
      final i = line.indexOf(':');
      if (i <= 0) continue;
      headers.putIfAbsent(line.substring(0, i).trim().toLowerCase(), () => []).add(line.substring(i + 1).trim());
    }
    final length = int.tryParse(headers['content-length']?.first ?? '') ?? 0;
    if (_buf.length < end + 4 + length) return null;
    _buf.removeRange(0, end + 4 + length);
    return _RtspResponse(status, headers);
  }

  int _headerEnd() {
    for (var i = 0; i + 3 < _buf.length; i++) {
      if (_buf[i] == 13 && _buf[i + 1] == 10 && _buf[i + 2] == 13 && _buf[i + 3] == 10) return i;
    }
    return -1;
  }
}
