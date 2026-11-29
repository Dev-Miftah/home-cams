import 'package:flutter_test/flutter_test.dart';
import 'package:home_cams/core/camera_brand.dart';
import 'package:home_cams/core/camera_config.dart';
import 'package:home_cams/services/camera_finder.dart';
import 'package:home_cams/services/ezviz_discovery.dart';
import 'package:home_cams/services/onvif.dart';
import 'package:home_cams/services/rtsp_probe.dart';
import 'package:home_cams/ui/camera_setup.dart';
import 'package:home_cams/ui/home_screen.dart';

void main() {
  group('brand presets', () {
    CameraConfig cam(CameraBrand b) =>
        CameraConfig.create(b, 'Cam').copyWith(host: '192.168.1.50', username: 'admin', code: 'pass');

    test('each brand builds its usual RTSP addresses', () {
      expect(cam(CameraBrand.ezviz).streamUrl(hd: true), 'rtsp://admin:pass@192.168.1.50:554/h264/ch1/main/av_stream');
      expect(
        cam(CameraBrand.hikvision).streamUrl(hd: false),
        'rtsp://admin:pass@192.168.1.50:554/Streaming/Channels/102',
      );
      expect(
        cam(CameraBrand.dahua).streamUrl(hd: true),
        'rtsp://admin:pass@192.168.1.50:554/cam/realmonitor?channel=1&subtype=0',
      );
      expect(cam(CameraBrand.reolink).streamUrl(hd: false), 'rtsp://admin:pass@192.168.1.50:554/h264Preview_01_sub');
      expect(cam(CameraBrand.tapo).streamUrl(hd: true), 'rtsp://admin:pass@192.168.1.50:554/stream1');
    });

    test('"Other" uses the typed address and adds the login only when missing', () {
      final other = CameraConfig.create(
        CameraBrand.other,
        'Cam',
      ).copyWith(mainUrl: 'rtsp://10.0.0.9:8554/live', username: 'me', code: 'p@ss');
      expect(other.streamUrl(hd: true), 'rtsp://me:p%40ss@10.0.0.9:8554/live');
      expect(other.streamUrl(hd: false), 'rtsp://me:p%40ss@10.0.0.9:8554/live', reason: 'no sub address: use main');
      expect(other.lanHost, '10.0.0.9');
      expect(other.lanPort, 8554);
      expect(other.hasLocal, isTrue);

      final withLogin = other.copyWith(mainUrl: 'rtsp://a:b@10.0.0.9/live', subUrl: 'rtsp://10.0.0.9/sub');
      expect(withLogin.streamUrl(hd: true), 'rtsp://a:b@10.0.0.9/live');
      expect(withLogin.streamUrl(hd: false), 'rtsp://me:p%40ss@10.0.0.9/sub');
      expect(withLogin.lanPort, 554);
    });

    test('no login at all means no user info in the address', () {
      final open = CameraConfig.create(CameraBrand.tapo, 'Cam').copyWith(host: '10.0.0.2', username: '', code: '');
      expect(open.streamUrl(hd: true), 'rtsp://10.0.0.2:554/stream1');
    });

    test('settings saved before brands existed load as EZVIZ', () {
      final old = CameraConfig.fromJson({'id': 'BE1', 'name': 'Gate', 'host': '192.168.1.50', 'code': 'ABCDEF'});
      expect(old.brand, CameraBrand.ezviz);
      expect(old.streamUrl(hd: true), endsWith('/h264/ch1/main/av_stream'));
      final reolink = cam(CameraBrand.reolink);
      final back = CameraConfig.fromJson(reolink.toJson());
      expect(back.brand, CameraBrand.reolink);
      expect(back.toJson(), reolink.toJson());
    });

    test('only EZVIZ cameras are searched for by their login', () {
      expect(cam(CameraBrand.ezviz).locatable, isTrue);
      expect(cam(CameraBrand.ezviz).copyWith(code: '').locatable, isFalse);
      for (final b in CameraBrand.values.where((b) => b != CameraBrand.ezviz)) {
        expect(cam(b).locatable, isFalse, reason: '${b.label} cameras may share one password');
      }
    });

    test('a refused code is remembered per camera, code and address', () {
      final c = cam(CameraBrand.ezviz);
      final key = CameraFinder.loginKey(c, '192.168.1.2');
      expect(CameraFinder.loginKey(c, '192.168.1.3'), isNot(key), reason: 'another address');
      expect(
        CameraFinder.loginKey(c.copyWith(code: 'NEWONE'), '192.168.1.2'),
        isNot(key),
        reason: 'a corrected code is tried again',
      );
      expect(CameraFinder.loginKey(c.copyWith(name: 'Renamed'), '192.168.1.2'), key);
    });

    test('only EZVIZ cameras can use the cloud', () {
      final e = cam(CameraBrand.ezviz).copyWith(serial: 'AB1234567');
      final h = cam(CameraBrand.hikvision).copyWith(serial: 'AB1234567');
      expect(e.canUseCloud(cloudReady: true), isTrue);
      expect(h.canUseCloud(cloudReady: true), isFalse);
    });

    test('switching brand takes the new paths but keeps address and password', () {
      final t = cam(CameraBrand.ezviz).withBrand(CameraBrand.tapo);
      expect(t.host, '192.168.1.50');
      expect(t.code, 'pass');
      expect(t.mainPath, '/stream1');
      expect(t.username, '', reason: 'EZVIZ default "admin" replaced by Tapo\'s (none)');
    });

    test('a wrong login is described in the brand\'s own words', () {
      expect(ProbeStatus.wrongCode.messageFor(CameraBrand.ezviz), contains('RTSP is off'));
      expect(ProbeStatus.wrongCode.messageFor(CameraBrand.hikvision), 'Wrong user name or password');
      expect(ProbeStatus.rtspOff.messageFor(CameraBrand.tapo), ProbeStatus.rtspOff.message);
    });

    test('brand is guessed from ONVIF names', () {
      expect(CameraBrand.guess('HIKVISION DS-2CD2143G2'), CameraBrand.hikvision);
      expect(CameraBrand.guess('Dahua IPC-HDW'), CameraBrand.dahua);
      expect(CameraBrand.guess('Amcrest IP4M'), CameraBrand.dahua);
      expect(CameraBrand.guess('Reolink RLC-510A'), CameraBrand.reolink);
      expect(CameraBrand.guess('TP-Link Tapo C200'), CameraBrand.tapo);
      expect(CameraBrand.guess('Acme Cam'), CameraBrand.other);
      expect(CameraBrand.guess('CS-H6c-R105-1L3WF'), CameraBrand.ezviz, reason: 'EZVIZ model names start with CS-');
      expect(CameraBrand.guess('IPCamera CS-C6N-A0-1C2WFR'), CameraBrand.ezviz);
      expect(CameraBrand.guess('Focus-Cam X1'), CameraBrand.other, reason: '"cs-" inside a word is not EZVIZ');
    });
  });

  group('camera search by serial number', () {
    const homeIp = '192.168.1.60';
    final cam1 = CameraConfig.create(CameraBrand.ezviz, 'Camera 1').copyWith(code: 'ABCDEF', serial: 'AB1234567');
    final cam2 = CameraConfig.create(
      CameraBrand.ezviz,
      'Camera 2',
    ).copyWith(code: 'GHIJKL', serial: 'CD7654321', host: homeIp);
    const cam2Here = DiscoveredCamera(ip: homeIp, serial: 'CS-H6c-R105-1L3WF0120241201CCRRCD7654321');

    test('reads the serial and address from a discovery answer', () {
      const xml =
          '<?xml version="1.0" encoding="UTF-8"?><ProbeMatch><Uuid>X</Uuid><Types>inquiry</Types>'
          '<DeviceType>799057</DeviceType><DeviceDescription>CS-H6c-R105-1L3WF</DeviceDescription>'
          '<DeviceSN>CS-H6c-R105-1L3WF0120241201CCRRCD7654321</DeviceSN><IPv4Address>192.168.1.60</IPv4Address>'
          '</ProbeMatch>';
      final d = EzvizDiscovery.parse(xml, '10.0.0.1')!;
      expect(d.ip, homeIp);
      expect(d.hasSerial('CD7654321'), isTrue);
      expect(d.hasSerial('AB1234567'), isFalse);
      expect(EzvizDiscovery.parse('<Other/>', '10.0.0.1'), isNull);
      expect(EzvizDiscovery.probeMessage('abc'), contains('<Types>inquiry</Types>'));
    });

    test('the 9-character EZVIZ serial is taken from the end of the device serial', () {
      expect(CameraFinder.shortSerial(cam2Here.serial), 'CD7654321');
      expect(CameraFinder.shortSerial('short'), isNull);
      expect(CameraFinder.shortSerial('DS-2CD2143G2-I20230101AAWR-not-a-serial'), isNull);
    });

    test('a camera that is not on this network gets no login attempts at all', () {
      final plan = CameraFinder.planLogins([cam1, cam2], [cam2Here], withRtsp: [homeIp], ezvizLike: [homeIp]);
      expect(plan.elsewhere, [cam1.id], reason: "Camera 1's code must never be sent to Camera 2");
      expect(plan.targets[cam1.id], isNull);
      expect(plan.targets[cam2.id], [homeIp]);
    });

    test("a camera without a serial is never tried on another saved camera's address", () {
      final noSerial = cam1.copyWith(serial: '');
      final plan = CameraFinder.planLogins(
        [noSerial, cam2],
        [cam2Here],
        withRtsp: [homeIp, '192.168.1.70'],
        ezvizLike: [homeIp, '192.168.1.70'],
      );
      expect(plan.targets[noSerial.id], ['192.168.1.70']);
    });

    test('without discovery answers the search falls back to EZVIZ-looking devices', () {
      final plan = CameraFinder.planLogins([cam1, cam2], const [], withRtsp: [homeIp], ezvizLike: [homeIp]);
      expect(plan.elsewhere, isEmpty);
      expect(plan.targets[cam2.id], [homeIp], reason: 'its saved address first');
      expect(plan.targets[cam1.id], [homeIp]);
    });
  });

  group('grid layout', () {
    test('picks the arrangement with the biggest 16:9 tiles', () {
      expect(gridLayout(1, 1600, 900, 12).$1, 1);
      expect(gridLayout(2, 1600, 450, 12).$1, 2, reason: 'wide window: side by side');
      expect(gridLayout(2, 800, 1000, 12).$1, 1, reason: 'tall window: stacked');
      expect(gridLayout(4, 1600, 900, 12).$1, 2, reason: '2 x 2');
      expect(gridLayout(9, 1600, 900, 12).$1, 3, reason: '3 x 3');
      final (_, tile) = gridLayout(4, 1600, 900, 12);
      expect(tile.width / tile.height, closeTo(16 / 9, 0.01));
    });
  });

  group('ONVIF', () {
    const probeMatch = '''<?xml version="1.0" encoding="UTF-8"?>
<SOAP-ENV:Envelope xmlns:SOAP-ENV="http://www.w3.org/2003/05/soap-envelope" xmlns:d="http://schemas.xmlsoap.org/ws/2005/04/discovery">
 <SOAP-ENV:Body><d:ProbeMatches><d:ProbeMatch>
  <d:Scopes>onvif://www.onvif.org/type/video_encoder onvif://www.onvif.org/name/Front%20Door onvif://www.onvif.org/hardware/DS-2CD2143G2 onvif://www.onvif.org/mfr/HIKVISION</d:Scopes>
  <d:XAddrs>http://192.168.1.64/onvif/device_service http://[fe80::1]/onvif/device_service</d:XAddrs>
 </d:ProbeMatch></d:ProbeMatches></SOAP-ENV:Body></SOAP-ENV:Envelope>''';

    test('reads address, name, model and maker from a probe answer', () {
      final d = Onvif.parseProbeMatch(probeMatch, '192.168.1.64')!;
      expect(d.ip, '192.168.1.64');
      expect(d.xaddrs.first, 'http://192.168.1.64/onvif/device_service');
      expect(d.name, 'Front Door');
      expect(d.hardware, 'DS-2CD2143G2');
      expect(d.manufacturer, 'HIKVISION');
      expect(Onvif.parseProbeMatch('not xml', '1.2.3.4'), isNull);
    });

    test('probe message asks for video devices', () {
      final m = Onvif.probeMessage('1234');
      expect(m, contains('uuid:1234'));
      expect(m, contains('dn:NetworkVideoTransmitter'));
    });

    test('password digest matches WS-Security (checked independently with Python hashlib)', () {
      final nonce = List.generate(16, (i) => i);
      expect(Onvif.passwordDigest(nonce, '2026-11-26T10:00:00Z', 'secret'), 'XDL+2E0OGJhPYi//LCD83v5VnRY=');
    });

    test('reads the media service, profiles and stream address', () {
      const caps = '''<s:Envelope xmlns:s="http://www.w3.org/2003/05/soap-envelope" xmlns:tt="http://www.onvif.org/ver10/schema"><s:Body>
        <tds:GetCapabilitiesResponse xmlns:tds="http://www.onvif.org/ver10/device/wsdl"><tds:Capabilities>
        <tt:Media><tt:XAddr>http://192.168.1.64/onvif/Media</tt:XAddr></tt:Media>
        </tds:Capabilities></tds:GetCapabilitiesResponse></s:Body></s:Envelope>''';
      const profiles = '''<s:Envelope xmlns:s="http://www.w3.org/2003/05/soap-envelope"><s:Body>
        <trt:GetProfilesResponse xmlns:trt="http://www.onvif.org/ver10/media/wsdl">
        <trt:Profiles token="Profile_1" fixed="true"/><trt:Profiles token="Profile_2" fixed="true"/>
        </trt:GetProfilesResponse></s:Body></s:Envelope>''';
      const uri = '''<s:Envelope xmlns:s="http://www.w3.org/2003/05/soap-envelope" xmlns:tt="http://www.onvif.org/ver10/schema"><s:Body>
        <trt:GetStreamUriResponse xmlns:trt="http://www.onvif.org/ver10/media/wsdl"><trt:MediaUri>
        <tt:Uri>rtsp://192.168.1.64:554/Streaming/Channels/101?transportmode=unicast</tt:Uri>
        </trt:MediaUri></trt:GetStreamUriResponse></s:Body></s:Envelope>''';
      expect(Onvif.parseMediaUrl(caps), 'http://192.168.1.64/onvif/Media');
      expect(Onvif.parseProfileTokens(profiles), ['Profile_1', 'Profile_2']);
      expect(Onvif.parseStreamUri(uri), 'rtsp://192.168.1.64:554/Streaming/Channels/101?transportmode=unicast');
    });

    test('a camera added without ONVIF gets its brand preset at that address', () {
      final cam = presetCamera(
        brand: CameraBrand.ezviz,
        name: 'Gate',
        ip: '192.168.1.2',
        user: 'admin',
        password: 'ABCDEF',
      );
      expect(cam.brand, CameraBrand.ezviz);
      expect(cam.streamUrl(hd: false), 'rtsp://admin:ABCDEF@192.168.1.2:554/h264/ch1/sub/av_stream');
      expect(cam.locatable, isTrue);
    });

    test('a camera whose ONVIF path matches its brand uses the brand preset', () {
      final hik = cameraFromOnvif(
        brand: CameraBrand.hikvision,
        name: 'Front',
        ip: '192.168.1.64',
        streams: const OnvifStreams('rtsp://192.168.1.64:554/Streaming/Channels/101?transportmode=unicast', null),
        user: 'admin',
        password: 'pw',
      );
      expect(hik.brand, CameraBrand.hikvision);
      expect(hik.host, '192.168.1.64');
      expect(hik.streamUrl(hd: false), endsWith('/Streaming/Channels/102'));

      final odd = cameraFromOnvif(
        brand: CameraBrand.hikvision,
        name: 'Odd',
        ip: '192.168.1.70',
        streams: const OnvifStreams('rtsp://192.168.1.70/live/main', 'rtsp://192.168.1.70/live/sub'),
        user: 'admin',
        password: 'pw',
      );
      expect(odd.brand, CameraBrand.other);
      expect(odd.streamUrl(hd: false), 'rtsp://admin:pw@192.168.1.70/live/sub');
    });
  });
}
