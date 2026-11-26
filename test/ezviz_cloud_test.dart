import 'package:home_cams/core/camera_config.dart';
import 'package:home_cams/services/ezviz_cloud.dart';
import 'package:flutter_test/flutter_test.dart';

// Scripted stand-in for the EZVIZ Open Platform: records every request and
// answers from a queue of replies per API path.
class _FakeApi {
  final calls = <(Uri, Map<String, String>)>[];
  final replies = <String, List<Map<String, dynamic>>>{};

  void on(String path, Map<String, dynamic> reply) => replies.putIfAbsent(path, () => []).add(reply);

  Future<Map<String, dynamic>> post(Uri url, Map<String, String> form) async {
    calls.add((url, form));
    final queue = replies[url.path];
    if (queue == null || queue.isEmpty) throw StateError('unexpected call ${url.path}');
    return queue.length == 1 ? queue.first : queue.removeAt(0);
  }

  List<(Uri, Map<String, String>)> callsTo(String path) => calls.where((c) => c.$1.path == path).toList();
}

Map<String, dynamic> _token(String token, {String area = 'https://iusopen.ezvizlife.com'}) => {
  'code': '200',
  'data': {
    'accessToken': token,
    'expireTime': DateTime.now().add(const Duration(days: 7)).millisecondsSinceEpoch,
    'areaDomain': area,
  },
};

Map<String, dynamic> _live(String url) => {
  'code': '200',
  'data': {'id': 'x', 'url': url, 'expireTime': '2026-11-27 00:00:00'},
};

const _tokenPath = '/api/lapp/token/get';
const _livePath = '/api/lapp/v2/live/address/get';

void main() {
  late _FakeApi api;
  late EzvizCloud cloud;

  var playlist = '#EXTM3U\n#EXT-X-MEDIA-SEQUENCE:42\n#EXTINF:4.0,\nseg42.ts\n';

  setUp(() {
    api = _FakeApi();
    playlist = '#EXTM3U\n#EXT-X-MEDIA-SEQUENCE:42\n#EXTINF:4.0,\nseg42.ts\n';
    cloud = EzvizCloud(appKey: 'key', appSecret: 'secret', post: api.post, get: (_) async => playlist);
  });

  test('logs in on the default host, then follows the regional areaDomain', () async {
    api.on(_tokenPath, _token('T1'));
    api.on(_livePath, _live('https://flv.example/cam.flv'));

    final url = await cloud.liveUrl('AB1234567', hd: false);

    expect(url, 'https://flv.example/cam.flv');
    expect(api.calls.first.$1.toString(), '${EzvizCloud.defaultHost}$_tokenPath');
    expect(api.calls.first.$2, {'appKey': 'key', 'appSecret': 'secret'});
    final live = api.callsTo(_livePath).single;
    expect(live.$1.host, 'iusopen.ezvizlife.com');
    expect(live.$2, containsPair('accessToken', 'T1'));
    expect(live.$2, containsPair('deviceSerial', 'AB1234567'));
    expect(live.$2, containsPair('protocol', '2'), reason: 'HLS: the only format EZVIZ converts H.265 for');
    expect(live.$2, containsPair('supportH265', '1'));
    expect(live.$2, containsPair('quality', '2'));
    expect(live.$2.containsKey('code'), isFalse);
  });

  test('reuses a stream link until forgotten, and HD/SD are separate links', () async {
    api.on(_tokenPath, _token('T1'));
    api.on(_livePath, _live('https://flv.example/sd.flv'));

    await cloud.liveUrl('S1', hd: false);
    await cloud.liveUrl('S1', hd: false);
    expect(api.callsTo(_livePath), hasLength(1));

    api.replies[_livePath] = [_live('https://flv.example/hd.flv')];
    expect(await cloud.liveUrl('S1', hd: true), 'https://flv.example/hd.flv');
    expect(api.callsTo(_livePath).last.$2, containsPair('quality', '1'));

    cloud.forget('S1', hd: false);
    await cloud.liveUrl('S1', hd: false);
    expect(api.callsTo(_livePath), hasLength(3));
    expect(api.callsTo(_tokenPath), hasLength(1), reason: 'token is cached');
  });

  test('expired token (10002) is renewed once and the call replayed', () async {
    api.on(_tokenPath, _token('OLD'));
    api.on(_tokenPath, _token('NEW'));
    api.on(_livePath, {'code': '10002', 'msg': 'accessToken expired'});
    api.on(_livePath, _live('https://flv.example/ok.flv'));

    expect(await cloud.liveUrl('S1', hd: false), 'https://flv.example/ok.flv');
    expect(api.callsTo(_tokenPath), hasLength(2));
    expect(api.callsTo(_livePath).last.$2, containsPair('accessToken', 'NEW'));
  });

  test('encrypted camera: retries with the verification code', () async {
    api.on(_tokenPath, _token('T1'));
    api.on(_livePath, {'code': '60019', 'msg': 'device is encrypted'});
    api.on(_livePath, _live('https://flv.example/enc.flv'));

    expect(await cloud.liveUrl('S1', hd: false, code: 'ABCDEF'), 'https://flv.example/enc.flv');
    expect(api.callsTo(_livePath).last.$2, containsPair('code', 'ABCDEF'));
  });

  test('still encrypted after sending the code: tells the user what to switch off', () async {
    api.on(_tokenPath, _token('T1'));
    api.on(_livePath, {'code': '60019', 'msg': 'Encryption is enabled'});

    await expectLater(
      cloud.liveUrl('S1', hd: false, code: 'ABCDEF'),
      throwsA(
        isA<CloudException>()
            .having((e) => e.fatal, 'fatal', isTrue)
            .having((e) => e.message, 'message', contains('Video Encryption')),
      ),
    );
    expect(api.callsTo(_livePath), hasLength(2), reason: 'one plain try, one with the code');
  });

  test('a finished notice clip instead of live video is reported, not played', () async {
    api.on(_tokenPath, _token('T1'));
    api.on(_livePath, _live('https://hls.example/AB1234567_1_2.m3u8?t=x'));
    playlist = '#EXTM3U\n#EXT-X-MEDIA-SEQUENCE:0\n#EXTINF:4.000,\nnotice.ts\n#EXT-X-ENDLIST\n';

    await expectLater(
      cloud.liveUrl('AB1234567', hd: false),
      throwsA(
        isA<CloudException>()
            .having((e) => e.code, 'code', EzvizCloud.notLiveCode)
            .having((e) => e.fatal, 'fatal', isTrue)
            .having((e) => e.message, 'message', contains('notice')),
      ),
    );

    // Not cached: the next try asks EZVIZ again.
    playlist = '#EXTM3U\n#EXT-X-MEDIA-SEQUENCE:7\n#EXTINF:4.0,\nlive7.ts\n';
    expect(await cloud.liveUrl('AB1234567', hd: false), contains('.m3u8'));
    expect(api.callsTo(_livePath), hasLength(2));
  });

  test('offline camera is reported plainly and not retried with the code', () async {
    api.on(_tokenPath, _token('T1'));
    api.on(_livePath, {'code': '20007', 'msg': 'device offline'});

    await expectLater(
      cloud.liveUrl('S1', hd: false, code: 'ABCDEF'),
      throwsA(
        isA<CloudException>()
            .having((e) => e.message, 'message', 'Camera is offline (EZVIZ cloud)')
            .having((e) => e.fatal, 'fatal', isFalse),
      ),
    );
    expect(api.callsTo(_livePath), hasLength(1));
  });

  test('wrong keys are a setup problem (fatal)', () async {
    api.on(_tokenPath, {'code': '10030', 'msg': 'appKey and appSecret mismatch'});
    await expectLater(
      cloud.liveUrl('S1', hd: false),
      throwsA(isA<CloudException>().having((e) => e.fatal, 'fatal', isTrue)),
    );
  });

  test('missing keys never hit the network', () async {
    final empty = EzvizCloud(appKey: '', appSecret: '', post: api.post);
    expect(empty.configured, isFalse);
    await expectLater(empty.liveUrl('S1', hd: false), throwsA(isA<CloudException>()));
    expect(api.calls, isEmpty);
  });

  test('device list maps status and encryption', () async {
    api.on(_tokenPath, _token('T1'));
    api.on('/api/lapp/device/list', {
      'code': 200, // some regions send a bare number
      'data': [
        {'deviceSerial': 'AB1234567', 'deviceName': 'Gate', 'status': 1, 'isEncrypt': 0},
        {'deviceSerial': 'CD7654321', 'deviceName': 'Side', 'status': 0, 'isEncrypt': 1},
      ],
    });
    final devices = await cloud.devices();
    expect(devices.map((d) => (d.serial, d.online, d.encrypted)), [
      ('AB1234567', true, false),
      ('CD7654321', false, true),
    ]);
  });

  group('CameraConfig source rules', () {
    const remote = CameraConfig(id: 'a', name: 'Other house', serial: 'AB1234567', code: 'ABCDEF');
    const home = CameraConfig(id: 'b', name: 'Home', serial: 'CD7654321', host: '192.168.1.50', code: 'QWERTY');

    test('a camera without a local address needs the cloud', () {
      expect(remote.hasLocal, isFalse);
      expect(remote.canPlay(cloudReady: false), isFalse);
      expect(remote.canPlay(cloudReady: true), isTrue);
      expect(remote.copyWith(cloudFallback: false).canPlay(cloudReady: true), isFalse);
    });

    test('a camera on this Wi-Fi plays with or without cloud keys', () {
      expect(home.canPlay(cloudReady: false), isTrue);
      expect(home.canUseCloud(cloudReady: true), isTrue);
    });

    test('cloud settings survive a save and count as a stream change', () {
      final back = CameraConfig.fromJson(home.copyWith(cloudFallback: false).toJson());
      expect(back.cloudFallback, isFalse);
      expect(home.sameStreamAs(home.copyWith(cloudFallback: false)), isFalse);
      expect(home.sameStreamAs(home.copyWith(serial: 'X')), isFalse);
    });
  });
}
