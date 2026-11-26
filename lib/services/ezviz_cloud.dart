import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

class CloudException implements Exception {
  const CloudException(this.code, this.message, {this.fatal = false});

  final String code;
  final String message;
  // A setup problem (wrong keys, camera not on the account): retrying soon won't help.
  final bool fatal;

  @override
  String toString() => message;
}

class CloudDevice {
  const CloudDevice({required this.serial, required this.name, required this.online, required this.encrypted});
  final String serial;
  final String name;
  final bool online;
  final bool encrypted;
}

typedef CloudPost = Future<Map<String, dynamic>> Function(Uri url, Map<String, String> form);
typedef CloudGet = Future<String> Function(Uri url);

// EZVIZ Open Platform HTTP API (/api/lapp/**): form POSTs answered with a
// {code, msg, data} envelope where "200" means success. The token response
// names the regional host (areaDomain) every later call must go to.
class EzvizCloud {
  EzvizCloud({required this.appKey, required this.appSecret, String? host, CloudPost? post, CloudGet? get})
    : host = (host == null || host.trim().isEmpty) ? defaultHost : host.trim(),
      _post = post ?? _httpPost,
      _get = get ?? _httpGet;

  static const defaultHost = 'https://isgpopen.ezvizlife.com';

  final String appKey;
  final String appSecret;
  final String host;
  final CloudPost _post;
  final CloudGet _get;

  bool get configured => appKey.isNotEmpty && appSecret.isNotEmpty;

  String? _token;
  DateTime _tokenExpiry = DateTime.fromMillisecondsSinceEpoch(0);
  String? _areaDomain;
  Future<String>? _tokenRequest;
  final _urls = <String, ({String url, DateTime expiry})>{};

  // Links are requested for a day and reused until close to expiry, so a
  // reconnect after EZVIZ's relay timeout doesn't need a new API call.
  static const _urlLifetime = Duration(hours: 24);

  String get _base => _areaDomain ?? host;

  // ── Public API ──

  Future<String> liveUrl(String serial, {required bool hd, String? code}) async {
    final key = '$serial|$hd';
    final cached = _urls[key];
    if (cached != null && cached.expiry.isAfter(DateTime.now().add(const Duration(minutes: 10)))) {
      return cached.url;
    }

    final form = {
      'deviceSerial': serial,
      'channelNo': '1',
      // HLS + supportH265 on the v2 endpoint: EZVIZ then passes an H.265 camera's
      // native video through (standard HEVC in MPEG-TS, which mpv decodes). Its FLV uses
      // a non-standard HEVC codec id (12) no player reads, and the v1 endpoint
      // only serves a "not H264" notice clip for H.265 cameras.
      'protocol': '2',
      'supportH265': '1',
      'quality': hd ? '1' : '2',
      'type': '1',
      'expireTime': '${_urlLifetime.inSeconds}',
    };
    Map<String, dynamic> data;
    try {
      data = await _call(_livePath, form);
    } on CloudException catch (e) {
      // Encrypted camera: some regions accept the verification code; if it is
      // refused again the user has to switch Video Encryption off.
      if (e.code != encryptedCode || code == null || code.isEmpty) rethrow;
      data = await _call(_livePath, {...form, 'code': code});
    }
    final url = data['url'] as String?;
    if (url == null || url.isEmpty) throw const CloudException('-', 'EZVIZ cloud returned no stream link');
    await _ensureLive(url);
    _urls[key] = (url: url, expiry: DateTime.now().add(_urlLifetime));
    return url;
  }

  // When EZVIZ can't stream a camera it may still hand out a link whose playlist
  // is a finished notice clip (e.g. "video encoding is not H264") instead of live
  // video. A live playlist never carries ENDLIST.
  Future<void> _ensureLive(String url) async {
    if (!url.contains('.m3u8')) return;
    final String playlist;
    try {
      playlist = await _get(Uri.parse(url));
    } catch (_) {
      return; // can't tell from here; let the player try
    }
    if (playlist.contains('#EXT-X-ENDLIST')) {
      throw const CloudException(notLiveCode, notLiveMessage, fatal: true);
    }
  }

  // International ("overseas") play-address API, per EZVIZ doc "Obtain Play Address".
  static const _livePath = '/api/lapp/v2/live/address/get';

  static const notLiveCode = 'not-live';
  static const notLiveMessage =
      'EZVIZ cloud sent a notice instead of live video. It retries every minute; '
      'if this keeps happening, set the camera\'s video encoding to H.264.';

  // The link may have been revoked or expired early; next liveUrl asks again.
  void forget(String serial, {required bool hd}) => _urls.remove('$serial|$hd');

  Future<List<CloudDevice>> devices() async {
    final out = <CloudDevice>[];
    final raw = await _callRaw('/api/lapp/device/list', {'pageStart': '0', 'pageSize': '50'});
    for (final d in (raw['data'] as List? ?? const [])) {
      final m = d as Map<String, dynamic>;
      out.add(
        CloudDevice(
          serial: '${m['deviceSerial'] ?? ''}',
          name: '${m['deviceName'] ?? ''}',
          online: '${m['status']}' == '1',
          encrypted: '${m['isEncrypt']}' == '1',
        ),
      );
    }
    return out;
  }

  // ── Plumbing ──

  Future<Map<String, dynamic>> _call(String path, Map<String, String> form) async {
    final raw = await _callRaw(path, form);
    final data = raw['data'];
    return data is Map<String, dynamic> ? data : const {};
  }

  Future<Map<String, dynamic>> _callRaw(String path, Map<String, String> form) async {
    // Token first: logging in is what tells us the regional host (areaDomain).
    var token = await _accessToken();
    var res = await _post(Uri.parse('$_base$path'), {...form, 'accessToken': token});
    if (_code(res) == '10002') {
      _token = null; // expired or issued for another region: mint a new one once
      token = await _accessToken();
      res = await _post(Uri.parse('$_base$path'), {...form, 'accessToken': token});
    }
    _check(res);
    return res;
  }

  Future<String> _accessToken() {
    if (_token != null && _tokenExpiry.isAfter(DateTime.now().add(const Duration(hours: 1)))) {
      return Future.value(_token);
    }
    return _tokenRequest ??= _fetchToken().whenComplete(() => _tokenRequest = null);
  }

  Future<String> _fetchToken() async {
    if (!configured) throw const CloudException('-', 'Add your EZVIZ AppKey and AppSecret in Settings', fatal: true);
    final res = await _post(Uri.parse('$host/api/lapp/token/get'), {'appKey': appKey, 'appSecret': appSecret});
    _check(res);
    final data = res['data'] as Map<String, dynamic>? ?? const {};
    final token = data['accessToken'] as String?;
    if (token == null || token.isEmpty) throw const CloudException('-', 'EZVIZ cloud did not return a login token');
    final area = data['areaDomain'] as String?;
    if (area != null && area.isNotEmpty) _areaDomain = area;
    final expiry = int.tryParse('${data['expireTime']}');
    _tokenExpiry = expiry != null
        ? DateTime.fromMillisecondsSinceEpoch(expiry)
        : DateTime.now().add(const Duration(days: 6));
    return _token = token;
  }

  static String _code(Map<String, dynamic> res) => '${res['code'] ?? ''}';

  static void _check(Map<String, dynamic> res) {
    final code = _code(res);
    if (code == '200') return;
    throw describe(code, '${res['msg'] ?? ''}');
  }

  static const encryptedCode = '60019';

  @visibleForTesting
  static CloudException describe(String code, String msg) {
    return switch (code) {
      '10005' || '10017' || '10030' => CloudException(code, 'EZVIZ cloud: AppKey or AppSecret is wrong', fatal: true),
      '20002' => CloudException(code, 'EZVIZ cloud: camera not found on your account', fatal: true),
      '20018' => CloudException(code, 'EZVIZ cloud: this camera isn\'t on your EZVIZ account', fatal: true),
      '20007' => CloudException(code, 'Camera is offline (EZVIZ cloud)'),
      encryptedCode => CloudException(
        code,
        'Video Encryption is on. Turn it off for this camera in the EZVIZ app (camera Settings), then press Try again.',
        fatal: true,
      ),
      '10029' || '10007' => CloudException(code, 'EZVIZ cloud is busy, retrying shortly'),
      _ => CloudException(code, 'EZVIZ cloud: ${msg.isEmpty ? 'request failed' : msg} ($code)'),
    };
  }

  static Future<String> _httpGet(Uri url) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final res = await (await client.getUrl(url)).close().timeout(const Duration(seconds: 15));
      return await res.transform(utf8.decoder).join().timeout(const Duration(seconds: 15));
    } finally {
      client.close(force: true);
    }
  }

  static Future<Map<String, dynamic>> _httpPost(Uri url, Map<String, String> form) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await client.postUrl(url);
      req.headers.contentType = ContentType('application', 'x-www-form-urlencoded', charset: 'utf-8');
      final payload = utf8.encode(
        form.entries.map((e) => '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}').join('&'),
      );
      req.contentLength = payload.length;
      req.add(payload);
      final res = await req.close().timeout(const Duration(seconds: 15));
      final body = await res.transform(utf8.decoder).join();
      final json = jsonDecode(body);
      if (json is! Map<String, dynamic>) throw const CloudException('-', 'EZVIZ cloud sent an unexpected reply');
      return json;
    } on SocketException {
      throw const CloudException('net', 'No internet connection to EZVIZ cloud');
    } on TimeoutException {
      throw const CloudException('net', 'EZVIZ cloud did not answer');
    } on HandshakeException {
      throw const CloudException('net', 'Secure connection to EZVIZ cloud failed');
    } on FormatException {
      throw const CloudException('-', 'EZVIZ cloud sent an unexpected reply');
    } finally {
      client.close(force: true);
    }
  }
}
