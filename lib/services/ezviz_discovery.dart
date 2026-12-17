import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'platform.dart';

class DiscoveredCamera {
  const DiscoveredCamera({required this.ip, required this.serial, this.model = ''});
  final String ip;
  final String serial; // the device's full serial string; the 9-character EZVIZ serial is inside it
  final String model;

  bool hasSerial(String s) => s.isNotEmpty && serial.toUpperCase().contains(s.toUpperCase());
}

// EZVIZ and Hikvision cameras answer this local multicast probe (Hikvision's
// "SADP") with their serial number, without any login. That tells cameras apart
// safely: a code is then only ever sent to the camera it belongs to.
abstract final class EzvizDiscovery {
  static final _group = InternetAddress('239.255.255.250');
  static const _port = 37020;

  static Future<List<DiscoveredCamera>> probe({Duration timeout = const Duration(seconds: 3)}) async {
    if (!PlatformInfo.supportsMulticast) return const [];
    return PlatformInfo.withMulticast(() => _probe(timeout));
  }

  static Future<List<DiscoveredCamera>> _probe(Duration timeout) async {
    final RawDatagramSocket socket;
    try {
      socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    } on SocketException {
      return const [];
    }
    socket.multicastHops = 2;
    final found = <String, DiscoveredCamera>{};
    socket.listen((event) {
      if (event != RawSocketEvent.read) return;
      final dg = socket.receive();
      if (dg == null) return;
      final cam = parse(utf8.decode(dg.data, allowMalformed: true), dg.address.address);
      if (cam != null) found[cam.ip] = cam;
    });
    final message = utf8.encode(probeMessage(_uuid()));
    try {
      // UDP is lossy: say it twice.
      socket.send(message, _group, _port);
      Timer(const Duration(milliseconds: 400), () => socket.send(message, _group, _port));
    } on SocketException {
      socket.close();
      return const [];
    }
    await Future<void>.delayed(timeout);
    socket.close();
    return found.values.toList();
  }

  static String probeMessage(String uuid) =>
      '<?xml version="1.0" encoding="utf-8"?><Probe><Uuid>${uuid.toUpperCase()}</Uuid><Types>inquiry</Types></Probe>';

  static DiscoveredCamera? parse(String xml, String fromIp) {
    String tag(String name) => RegExp('<$name>(.*?)</$name>', dotAll: true).firstMatch(xml)?.group(1)?.trim() ?? '';
    final serial = tag('DeviceSN');
    if (serial.isEmpty) return null;
    final ip = tag('IPv4Address');
    return DiscoveredCamera(ip: ip.isNotEmpty ? ip : fromIp, serial: serial, model: tag('DeviceDescription'));
  }

  static String _uuid() {
    final r = math.Random.secure();
    String hex(int n) => List.generate(n, (_) => r.nextInt(16).toRadixString(16)).join();
    return '${hex(8)}-${hex(4)}-4${hex(3)}-a${hex(3)}-${hex(12)}';
  }
}
