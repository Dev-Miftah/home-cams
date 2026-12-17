import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:xml/xml.dart';

import 'platform.dart';

class OnvifDevice {
  const OnvifDevice({
    required this.ip,
    required this.xaddrs,
    this.name = '',
    this.hardware = '',
    this.manufacturer = '',
  });
  final String ip;
  final List<String> xaddrs; // device service URLs
  final String name;
  final String hardware;
  final String manufacturer;

  String get title => [manufacturer, name, hardware].where((s) => s.isNotEmpty).toSet().join(' ');
}

class OnvifStreams {
  const OnvifStreams(this.main, this.sub);
  final String main;
  final String? sub;
}

class OnvifException implements Exception {
  const OnvifException(this.message);
  final String message;
  @override
  String toString() => message;
}

// ONVIF is the cross-brand camera standard: WS-Discovery finds cameras on the
// local network, then the Media service hands out their RTSP addresses.
abstract final class Onvif {
  static final _multicast = InternetAddress('239.255.255.250');
  static const _port = 3702;

  // ── Discovery ──

  static Future<List<OnvifDevice>> discover({Duration timeout = const Duration(seconds: 3)}) async {
    if (!PlatformInfo.supportsMulticast) return const [];
    return PlatformInfo.withMulticast(() => _discover(timeout));
  }

  static Future<List<OnvifDevice>> _discover(Duration timeout) async {
    final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    final found = <String, OnvifDevice>{};
    final done = Completer<void>();
    socket.listen((event) {
      if (event != RawSocketEvent.read) return;
      final dg = socket.receive();
      if (dg == null) return;
      final device = parseProbeMatch(utf8.decode(dg.data, allowMalformed: true), dg.address.address);
      if (device != null) found[device.ip] = device;
    });
    final probe = utf8.encode(probeMessage(_uuid()));
    // UDP is lossy: say it twice.
    socket.send(probe, _multicast, _port);
    Timer(const Duration(milliseconds: 400), () => socket.send(probe, _multicast, _port));
    Timer(timeout, () {
      socket.close();
      done.complete();
    });
    await done.future;
    return found.values.toList()..sort((a, b) => a.ip.compareTo(b.ip));
  }

  static String probeMessage(String messageId) =>
      '<?xml version="1.0" encoding="UTF-8"?>'
      '<e:Envelope xmlns:e="http://www.w3.org/2003/05/soap-envelope" '
      'xmlns:w="http://schemas.xmlsoap.org/ws/2004/08/addressing" '
      'xmlns:d="http://schemas.xmlsoap.org/ws/2005/04/discovery" '
      'xmlns:dn="http://www.onvif.org/ver10/network/wsdl">'
      '<e:Header><w:MessageID>uuid:$messageId</w:MessageID>'
      '<w:To e:mustUnderstand="true">urn:schemas-xmlsoap-org:ws:2005:04:discovery</w:To>'
      '<w:Action e:mustUnderstand="true">http://schemas.xmlsoap.org/ws/2005/04/discovery/Probe</w:Action>'
      '</e:Header><e:Body><d:Probe><d:Types>dn:NetworkVideoTransmitter</d:Types></d:Probe></e:Body></e:Envelope>';

  static OnvifDevice? parseProbeMatch(String xml, String fromIp) {
    final XmlDocument doc;
    try {
      doc = XmlDocument.parse(xml);
    } on XmlException {
      return null;
    }
    final xaddrs = _text(doc, 'XAddrs').split(RegExp(r'\s+')).where((s) => s.startsWith('http')).toList();
    if (xaddrs.isEmpty) return null;
    final scopes = _text(doc, 'Scopes').split(RegExp(r'\s+'));
    String scope(String key) {
      for (final s in scopes) {
        final i = s.indexOf('/$key/');
        if (s.startsWith('onvif://') && i >= 0) return Uri.decodeComponent(s.substring(i + key.length + 2));
      }
      return '';
    }

    // Prefer the address from XAddrs (the camera may answer from another interface).
    final ip = Uri.tryParse(xaddrs.first)?.host ?? fromIp;
    return OnvifDevice(
      ip: ip.isEmpty ? fromIp : ip,
      xaddrs: xaddrs,
      name: scope('name'),
      hardware: scope('hardware'),
      manufacturer: scope('mfr').isNotEmpty ? scope('mfr') : scope('manufacturer'),
    );
  }

  // ── Stream addresses ──

  static Future<OnvifStreams> streams(OnvifDevice device, String user, String password) async {
    final deviceUrl = device.xaddrs.first;
    final caps = await _soap(
      deviceUrl,
      '<tds:GetCapabilities xmlns:tds="http://www.onvif.org/ver10/device/wsdl"><tds:Category>Media</tds:Category></tds:GetCapabilities>',
      user,
      password,
    );
    final mediaUrl = parseMediaUrl(caps) ?? deviceUrl;
    final profiles = parseProfileTokens(
      await _soap(mediaUrl, '<trt:GetProfiles xmlns:trt="http://www.onvif.org/ver10/media/wsdl"/>', user, password),
    );
    if (profiles.isEmpty) throw const OnvifException('The camera reported no video profiles');

    Future<String> uriFor(String token) async => parseStreamUri(
      await _soap(
        mediaUrl,
        '<trt:GetStreamUri xmlns:trt="http://www.onvif.org/ver10/media/wsdl" xmlns:tt="http://www.onvif.org/ver10/schema">'
        '<trt:StreamSetup><tt:Stream>RTP-Unicast</tt:Stream><tt:Transport><tt:Protocol>RTSP</tt:Protocol></tt:Transport></trt:StreamSetup>'
        '<trt:ProfileToken>$token</trt:ProfileToken></trt:GetStreamUri>',
        user,
        password,
      ),
    );
    final main = await uriFor(profiles.first);
    final sub = profiles.length > 1 ? await uriFor(profiles[1]) : null;
    return OnvifStreams(main, sub);
  }

  static String? parseMediaUrl(String xml) {
    final doc = XmlDocument.parse(xml);
    for (final media in doc.descendants.whereType<XmlElement>().where((e) => e.name.local == 'Media')) {
      final x = media.descendants.whereType<XmlElement>().where((e) => e.name.local == 'XAddr').firstOrNull;
      if (x != null && x.innerText.trim().isNotEmpty) return x.innerText.trim();
    }
    return null;
  }

  static List<String> parseProfileTokens(String xml) =>
      XmlDocument.parse(xml).descendants
          .whereType<XmlElement>()
          .where((e) => e.name.local == 'Profiles')
          .map((e) => e.getAttribute('token') ?? '')
          .where((t) => t.isNotEmpty)
          .toList();

  static String parseStreamUri(String xml) {
    final uri = _text(XmlDocument.parse(xml), 'Uri');
    if (uri.isEmpty) throw const OnvifException('The camera did not return a stream address');
    return uri;
  }

  // ── SOAP + WS-Security ──

  // PasswordDigest = Base64(SHA1(nonce + created + password)), per WS-Security UsernameToken.
  static String passwordDigest(List<int> nonce, String created, String password) =>
      base64.encode(sha1.convert([...nonce, ...utf8.encode(created), ...utf8.encode(password)]).bytes);

  static String securityHeader(String user, String password, {List<int>? nonce, DateTime? now}) {
    final n = nonce ?? List.generate(16, (_) => math.Random.secure().nextInt(256));
    final created = '${(now ?? DateTime.now()).toUtc().toIso8601String().split('.').first}Z';
    return '<s:Header><wsse:Security s:mustUnderstand="1" '
        'xmlns:wsse="http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-wssecurity-secext-1.0.xsd" '
        'xmlns:wsu="http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-wssecurity-utility-1.0.xsd">'
        '<wsse:UsernameToken><wsse:Username>${_esc(user)}</wsse:Username>'
        '<wsse:Password Type="http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-username-token-profile-1.0#PasswordDigest">'
        '${passwordDigest(n, created, password)}</wsse:Password>'
        '<wsse:Nonce EncodingType="http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-soap-message-security-1.0#Base64Binary">'
        '${base64.encode(n)}</wsse:Nonce><wsu:Created>$created</wsu:Created></wsse:UsernameToken></wsse:Security></s:Header>';
  }

  static Future<String> _soap(String url, String body, String user, String password) async {
    final envelope =
        '<?xml version="1.0" encoding="UTF-8"?>'
        '<s:Envelope xmlns:s="http://www.w3.org/2003/05/soap-envelope">'
        '${user.isEmpty ? '' : securityHeader(user, password)}<s:Body>$body</s:Body></s:Envelope>';
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
    try {
      final req = await client.postUrl(Uri.parse(url));
      req.headers.set(HttpHeaders.contentTypeHeader, 'application/soap+xml; charset=utf-8');
      // An exact length, not chunked: many cameras' tiny web servers can't read chunked bodies.
      final bytes = utf8.encode(envelope);
      req.contentLength = bytes.length;
      req.add(bytes);
      final res = await req.close().timeout(const Duration(seconds: 8));
      final text = await res.transform(utf8.decoder).join();
      if (res.statusCode == 401 || text.contains('NotAuthorized')) {
        throw const OnvifException('Wrong user name or password (or the camera clock is far off)');
      }
      if (res.statusCode >= 400) throw OnvifException('The camera answered with error ${res.statusCode}');
      return text;
    } on SocketException {
      throw const OnvifException('Could not reach the camera');
    } on TimeoutException {
      throw const OnvifException('The camera did not answer');
    } finally {
      client.close(force: true);
    }
  }

  static String _text(XmlDocument doc, String local) =>
      doc.descendants.whereType<XmlElement>().where((e) => e.name.local == local).firstOrNull?.innerText.trim() ?? '';

  static String _esc(String s) =>
      s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');

  static String _uuid() {
    final r = math.Random.secure();
    String hex(int n) => List.generate(n, (_) => r.nextInt(16).toRadixString(16)).join();
    return '${hex(8)}-${hex(4)}-4${hex(3)}-a${hex(3)}-${hex(12)}';
  }
}
