import 'dart:async';
import 'dart:io';

import '../core/camera_config.dart';
import 'rtsp_probe.dart';

class FoundDevice {
  const FoundDevice(this.ip, {required this.rtspOpen, this.ezvizPort = false});
  final String ip;
  final bool rtspOpen;
  final bool ezvizPort; // 9010, kept open by EZVIZ (and some Hikvision) cameras
}

class FindReport {
  const FindReport({required this.matched, required this.rtspOff, required this.missing, required this.subnets});

  final Map<String, String> matched; // camera id → ip
  final List<String> rtspOff; // camera-like hosts with port 554 closed
  final List<String> missing; // camera ids not found
  final List<String> subnets;
}

abstract final class CameraFinder {
  static const _timeout = Duration(milliseconds: 600);

  // Kept well under macOS's default 256 open-file limit for GUI apps.
  static const _parallel = 48;

  static Future<List<String>> localSubnets() async {
    final interfaces = await NetworkInterface.list(type: InternetAddressType.IPv4);
    final subnets = <String>{};
    for (final iface in interfaces) {
      for (final addr in iface.addresses) {
        if (_isPrivate(addr.address)) subnets.add(addr.address.substring(0, addr.address.lastIndexOf('.') + 1));
      }
    }
    return subnets.toList();
  }

  static Future<List<FoundDevice>> scan({void Function(double progress)? onProgress}) async {
    final own = <String>{
      for (final i in await NetworkInterface.list(type: InternetAddressType.IPv4))
        for (final a in i.addresses) a.address,
    };
    final targets = [
      for (final subnet in await localSubnets())
        for (var i = 1; i < 255; i++)
          if (!own.contains('$subnet$i')) '$subnet$i',
    ];

    final found = <FoundDevice>[];
    var done = 0;
    var next = 0;

    Future<void> worker() async {
      while (next < targets.length) {
        final ip = targets[next++];
        final checks = await Future.wait([
          RtspProbe.isPortOpen(ip, 554, timeout: _timeout),
          RtspProbe.isPortOpen(ip, RtspProbe.cameraPorts.first, timeout: _timeout),
        ]);
        if (checks[0] || checks[1]) found.add(FoundDevice(ip, rtspOpen: checks[0], ezvizPort: checks[1]));
        onProgress?.call(++done / targets.length);
      }
    }

    await Future.wait(List.generate(_parallel, (_) => worker()));
    found.sort((a, b) => _lastOctet(a.ip).compareTo(_lastOctet(b.ip)));
    return found;
  }

  // Each camera has its own verification code, so a successful login tells us
  // which physical camera sits at which address.
  // A code an address already refused is never sent there again: repeated failed
  // logins lock EZVIZ cameras out. The key includes the code, so fixing it retries.
  static String loginKey(CameraConfig cam, String ip) => '${cam.id}|${cam.code}|$ip';

  static Future<FindReport> locate(
    List<CameraConfig> cameras, {
    void Function(double progress)? onProgress,
    Set<String>? refused,
  }) async {
    final skip = refused ?? <String>{};
    Future<bool> loginOk(CameraConfig cam, String ip) async {
      final key = loginKey(cam, ip);
      if (skip.contains(key)) return false;
      final status = await RtspProbe.check(cam.copyWith(host: ip));
      if (status == ProbeStatus.wrongCode) skip.add(key);
      return status == ProbeStatus.ok;
    }

    final subnets = await localSubnets();
    final devices = await scan(onProgress: onProgress);
    final withRtsp = devices.where((d) => d.rtspOpen).map((d) => d.ip).toList();
    // Blind login attempts go only to EZVIZ-looking devices, so other cameras on the
    // network never see a stranger's code (and never count it as a failed login).
    final ezvizLike = devices.where((d) => d.rtspOpen && d.ezvizPort).map((d) => d.ip).toList();
    final matched = <String, String>{};
    final claimed = <String>{};

    final candidates = cameras.where((c) => c.locatable).toList();

    // Try each camera's last known address first to avoid needless failed logins.
    for (final cam in candidates) {
      if (withRtsp.contains(cam.host) && await loginOk(cam, cam.host)) {
        matched[cam.id] = cam.host;
        claimed.add(cam.host);
      }
    }
    for (final cam in candidates.where((c) => !matched.containsKey(c.id))) {
      for (final ip in ezvizLike.where((ip) => !claimed.contains(ip))) {
        if (await loginOk(cam.copyWith(port: 554), ip)) {
          matched[cam.id] = ip;
          claimed.add(ip);
          break;
        }
      }
    }

    return FindReport(
      matched: matched,
      rtspOff: devices.where((d) => !d.rtspOpen).map((d) => d.ip).toList(),
      missing: candidates.where((c) => !matched.containsKey(c.id)).map((c) => c.id).toList(),
      subnets: subnets,
    );
  }

  static bool _isPrivate(String ip) {
    final p = ip.split('.').map(int.tryParse).toList();
    if (p.length != 4 || p.contains(null)) return false;
    return p[0] == 10 || (p[0] == 172 && p[1]! >= 16 && p[1]! <= 31) || (p[0] == 192 && p[1] == 168);
  }

  static int _lastOctet(String ip) => int.parse(ip.substring(ip.lastIndexOf('.') + 1));
}
