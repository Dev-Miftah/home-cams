import 'dart:async';
import 'dart:io';

import '../core/camera_config.dart';
import 'ezviz_discovery.dart';
import 'rtsp_probe.dart';

class FoundDevice {
  const FoundDevice(this.ip, {required this.rtspOpen, this.ezvizPort = false});
  final String ip;
  final bool rtspOpen;
  final bool ezvizPort; // 9010, kept open by EZVIZ (and some Hikvision) cameras
}

class FindReport {
  const FindReport({
    required this.matched,
    required this.rtspOff,
    required this.missing,
    required this.subnets,
    this.refusedBy = const {},
    this.elsewhere = const [],
    this.serials = const {},
    this.seen = const {},
  });

  final Map<String, String> matched; // camera id → ip
  final List<String> rtspOff; // camera-like hosts with port 554 closed
  final List<String> missing; // camera ids not found
  final List<String> subnets;
  final Map<String, List<String>> refusedBy; // camera id → EZVIZ cameras that rejected its code
  final List<String> elsewhere; // camera ids whose serial isn't announced on this network
  final Map<String, String> serials; // camera id → serial learned for a camera saved without one
  final Map<String, String> seen; // ip → serial of the EZVIZ cameras that answered discovery
}

// Which addresses each camera's code may be tried on.
class LoginPlan {
  const LoginPlan(this.targets, this.elsewhere);
  final Map<String, List<String>> targets; // camera id → addresses, in order
  final List<String> elsewhere;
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
  // A code an address refused isn't sent there again for a while: repeated failed
  // logins lock EZVIZ cameras out. The key includes the code, so fixing it retries at
  // once; the wait lets the same code work again after the camera was reset.
  static String loginKey(CameraConfig cam, String ip) => '${cam.id}|${cam.code}|$ip';
  static const refusedRetry = Duration(minutes: 30);

  // With discovery answers, a camera with a serial number is only ever tried at the
  // address announcing that serial; if none does, it isn't on this network and no
  // code is sent anywhere. Cameras without a serial (or no answers at all) fall back
  // to trying EZVIZ-looking devices, minus those known to be another saved camera.
  static LoginPlan planLogins(
    List<CameraConfig> candidates,
    List<DiscoveredCamera> discovered, {
    required List<String> withRtsp,
    required List<String> ezvizLike,
  }) {
    final targets = <String, List<String>>{};
    final elsewhere = <String>[];
    bool isOtherCamera(String ip, CameraConfig cam) => candidates.any(
      (o) => o.id != cam.id && o.serial.isNotEmpty && discovered.any((d) => d.ip == ip && d.hasSerial(o.serial)),
    );
    for (final cam in candidates) {
      if (discovered.isNotEmpty && cam.serial.isNotEmpty) {
        final here = discovered.where((d) => d.hasSerial(cam.serial)).map((d) => d.ip);
        if (here.isEmpty) {
          elsewhere.add(cam.id);
        } else {
          targets[cam.id] = [...here.where(withRtsp.contains)];
        }
        continue;
      }
      targets[cam.id] = [
        if (withRtsp.contains(cam.host) && !isOtherCamera(cam.host, cam)) cam.host,
        for (final ip in ezvizLike)
          if (ip != cam.host && !isOtherCamera(ip, cam)) ip,
      ];
    }
    return LoginPlan(targets, elsewhere);
  }

  // The 9-character EZVIZ serial at the end of a discovered device serial.
  static String? shortSerial(String deviceSerial) {
    final s = deviceSerial.trim().toUpperCase();
    if (s.length < 9) return null;
    final tail = s.substring(s.length - 9);
    return RegExp(r'^[A-Z]{1,2}[0-9]{7,8}$').hasMatch(tail) ? tail : null;
  }

  static Future<FindReport> locate(
    List<CameraConfig> cameras, {
    void Function(double progress)? onProgress,
    Map<String, DateTime>? refused,
    String? only, // try logins for this camera only; the others still tell addresses apart
    Set<String> playing = const {}, // camera ids already playing from their saved address: no login
  }) async {
    final skip = refused ?? <String, DateTime>{};
    final refusedBy = <String, List<String>>{};
    Future<bool> loginOk(CameraConfig cam, String ip) async {
      final key = loginKey(cam, ip);
      final last = skip[key];
      if (last == null || DateTime.now().difference(last) >= refusedRetry) {
        final status = await RtspProbe.check(cam.copyWith(host: ip));
        if (status == ProbeStatus.ok) {
          skip.remove(key);
          return true;
        }
        if (status != ProbeStatus.wrongCode) return false;
        skip[key] = DateTime.now();
      }
      (refusedBy[cam.id] ??= []).add(ip);
      return false;
    }

    final subnets = await localSubnets();
    final results = await Future.wait([scan(onProgress: onProgress), EzvizDiscovery.probe()]);
    final devices = results[0] as List<FoundDevice>;
    final discovered = results[1] as List<DiscoveredCamera>;
    final withRtsp = devices.where((d) => d.rtspOpen).map((d) => d.ip).toList();
    final ezvizLike = devices.where((d) => d.rtspOpen && d.ezvizPort).map((d) => d.ip).toList();
    for (final d in discovered) {
      if (!withRtsp.contains(d.ip)) continue;
      if (!ezvizLike.contains(d.ip)) ezvizLike.add(d.ip);
    }

    final candidates = cameras.where((c) => c.locatable).toList();
    final plan = planLogins(candidates, discovered, withRtsp: withRtsp, ezvizLike: ezvizLike);
    final matched = <String, String>{};
    final claimed = <String>{};
    // Cameras pinned to an address by their serial go first, so blind attempts never take that address.
    final order = [...candidates]..sort((a, b) => (b.serial.isNotEmpty ? 1 : 0) - (a.serial.isNotEmpty ? 1 : 0));
    for (final cam in order.where((c) => playing.contains(c.id))) {
      matched[cam.id] = cam.host;
      claimed.add(cam.host);
    }
    for (final cam in order) {
      if (only != null && cam.id != only) continue;
      if (matched.containsKey(cam.id)) continue;
      for (final ip in plan.targets[cam.id] ?? const <String>[]) {
        if (claimed.contains(ip)) continue;
        if (await loginOk(cam.copyWith(port: 554), ip)) {
          matched[cam.id] = ip;
          claimed.add(ip);
          break;
        }
      }
    }

    final serials = <String, String>{};
    for (final e in matched.entries) {
      final cam = candidates.firstWhere((c) => c.id == e.key);
      if (cam.serial.isNotEmpty) continue;
      final d = discovered.where((d) => d.ip == e.value).firstOrNull;
      final short = d == null ? null : shortSerial(d.serial);
      if (short != null) serials[cam.id] = short;
    }

    return FindReport(
      matched: matched,
      rtspOff: devices.where((d) => !d.rtspOpen).map((d) => d.ip).toList(),
      missing: [
        for (final c in candidates)
          if (!matched.containsKey(c.id) && (only == null || c.id == only)) c.id,
      ],
      subnets: subnets,
      refusedBy: {
        for (final e in refusedBy.entries)
          if (!matched.containsKey(e.key)) e.key: e.value,
      },
      elsewhere: plan.elsewhere,
      serials: serials,
      seen: {for (final d in discovered) d.ip: shortSerial(d.serial) ?? d.serial},
    );
  }

  static bool _isPrivate(String ip) {
    final p = ip.split('.').map(int.tryParse).toList();
    if (p.length != 4 || p.contains(null)) return false;
    return p[0] == 10 || (p[0] == 172 && p[1]! >= 16 && p[1]! <= 31) || (p[0] == 192 && p[1] == 168);
  }

  static int _lastOctet(String ip) => int.parse(ip.substring(ip.lastIndexOf('.') + 1));
}
