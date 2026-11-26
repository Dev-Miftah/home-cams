import 'dart:typed_data';

import 'package:home_cams/core/camera_config.dart';
import 'package:home_cams/core/ir_detector.dart';
import 'package:home_cams/core/night_filter.dart';
import 'package:home_cams/core/night_shader.dart';
import 'package:home_cams/services/rtsp_probe.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List _frame(int Function(int i) b, int Function(int i) g, int Function(int i) r, {int pixels = 10000}) {
  final out = Uint8List(pixels * 4);
  for (var i = 0; i < pixels; i++) {
    out[i * 4] = b(i);
    out[i * 4 + 1] = g(i);
    out[i * 4 + 2] = r(i);
    out[i * 4 + 3] = 255;
  }
  return out;
}

void main() {
  group('CameraConfig', () {
    test('builds RTSP urls for HD and grid streams', () {
      const c = CameraConfig(id: 'x', name: 'Gate', host: '192.168.1.50', code: 'ABCDEF');
      expect(c.streamUrl(hd: true), 'rtsp://admin:ABCDEF@192.168.1.50:554/h264/ch1/main/av_stream');
      expect(c.streamUrl(hd: false), 'rtsp://admin:ABCDEF@192.168.1.50:554/h264/ch1/sub/av_stream');
    });

    test('percent-encodes credentials', () {
      const c = CameraConfig(id: 'x', name: 'n', host: 'h', code: 'a@b:c');
      expect(c.streamUrl(hd: true), startsWith('rtsp://admin:a%40b%3Ac@h:554/'));
    });

    test('json round-trip keeps every field', () {
      const c = CameraConfig(
        id: 'BE1',
        name: 'Side',
        serial: 'BE1',
        host: '10.0.0.5',
        port: 8554,
        code: 'QWERTY',
        hdInGrid: true,
        nightMode: NightMode.on,
        nightPreset: NightPreset.soft,
      );
      final back = CameraConfig.fromJson(c.toJson());
      expect(back.toJson(), c.toJson());
    });

    test('night settings do not count as a stream change', () {
      const c = CameraConfig(id: 'x', name: 'n', host: 'h', code: 'c');
      expect(c.sameStreamAs(c.copyWith(nightMode: NightMode.off, name: 'other')), isTrue);
      expect(c.sameStreamAs(c.copyWith(host: 'h2')), isFalse);
    });
  });

  group('NightPreset', () {
    test('every preset builds a well-formed mpv user shader', () {
      for (final p in NightPreset.values) {
        final src = NightShader.source(p);
        expect(src, startsWith('//!HOOK MAIN'));
        expect(src, contains('//!BIND HOOKED'));
        expect(src, contains('vec4 hook()'));
        expect('{'.allMatches(src).length, '}'.allMatches(src).length, reason: 'balanced braces');
        expect(src.contains('NaN') || src.contains('Infinity'), isFalse);
      }
    });

    test('tone curve ends exactly where the preset says', () {
      expect(NightShader.source(NightPreset.soft), contains('return 0.9600;'));
      expect(NightShader.source(NightPreset.strong), contains('return 1.0000;'));
    });

    test('Strong is the default preset', () {
      expect(NightPreset.parse(null), NightPreset.strong);
      expect(NightMode.parse('bogus'), NightMode.auto);
    });
  });

  group('IrDetector', () {
    test('greyscale frame reads as IR night view', () {
      final grey = _frame((i) => i % 256, (i) => i % 256, (i) => i % 256);
      expect(IrDetector.isIr(grey), isTrue);
    });

    test('colour frame reads as daylight', () {
      final colour = _frame((i) => 40, (i) => 120, (i) => 200);
      expect(IrDetector.isIr(colour), isFalse);
    });

    test('signal applies first reading, then needs two agreeing readings', () {
      final s = IrSignal();
      s.report(true);
      expect(s.value, isTrue);
      s.report(false);
      expect(s.value, isTrue);
      s.report(false);
      expect(s.value, isFalse);
      s.report(true);
      s.report(false);
      s.report(true);
      expect(s.value, isFalse, reason: 'alternating readings must not flip it');
      s.dispose();
    });
  });

  group('RTSP digest auth', () {
    // Test vector from RFC 2617 §3.5.
    test('matches the RFC 2617 example with qop=auth', () {
      final header = RtspProbe.authorization(
        challenges: [
          'Digest realm="testrealm@host.com", qop="auth,auth-int", '
              'nonce="dcd98b7102dd2f0e8b11d0f600bfb0c093", opaque="5ccc069c403ebaf9f0171e9517f40e41"',
        ],
        method: 'GET',
        uri: '/dir/index.html',
        username: 'Mufasa',
        password: 'Circle Of Life',
        cnonce: '0a4f113b',
      );
      expect(header, contains('response="6629fae49393a05397450978507c4ef1"'));
      expect(header, contains('opaque="5ccc069c403ebaf9f0171e9517f40e41"'));
    });

    test('falls back to Basic when the camera asks for it', () {
      final header = RtspProbe.authorization(
        challenges: ['Basic realm="cam"'],
        method: 'DESCRIBE',
        uri: 'rtsp://h/x',
        username: 'admin',
        password: 'ABCDEF',
      );
      expect(header, 'Basic YWRtaW46QUJDREVG');
    });
  });
}
