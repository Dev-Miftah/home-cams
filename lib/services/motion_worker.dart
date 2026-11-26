import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import '../core/motion.dart';
import '../core/motion_engine.dart';

// One background isolate runs the motion engines for every camera, so frame
// analysis (up to ~12 MB HD frames) never touches the UI thread.
typedef MotionResult = ({List<MotionHit> hits, List<(double, double, double, double)> blobs});

class MotionWorker {
  SendPort? _send;
  Isolate? _isolate;
  ReceivePort? _receive;
  Completer<void>? _ready;
  final _pending = <int, Completer<MotionResult>>{};
  int _seq = 0;

  Future<void> start() {
    if (_ready != null) return _ready!.future;
    final ready = _ready = Completer<void>();
    final rp = _receive = ReceivePort();
    rp.listen((msg) {
      if (msg is SendPort) {
        _send = msg;
        ready.complete();
      } else if (msg is List) {
        final hits = [
          for (final h in msg[1] as List)
            MotionHit(
              h[0] as String,
              ZoneKind.values[h[1] as int],
              h[2] as double,
              h[3] as double,
              h[4] as double,
              h[5] as double,
            ),
        ];
        final blobs = [
          for (final b in msg[2] as List) (b[0] as double, b[1] as double, b[2] as double, b[3] as double),
        ];
        _pending.remove(msg[0] as int)?.complete((hits: hits, blobs: blobs));
      }
    });
    Isolate.spawn(_main, rp.sendPort, debugName: 'motion').then((i) => _isolate = i);
    return ready.future;
  }

  Future<MotionResult> process({
    required String camera,
    required Uint8List bgra,
    required int width,
    required int height,
    required int stride,
    required List<MotionZone> zones,
    required MotionSensitivity sensitivity,
    required double time,
  }) async {
    await start();
    final id = ++_seq;
    final done = Completer<MotionResult>();
    _pending[id] = done;
    _send!.send([
      id,
      camera,
      TransferableTypedData.fromList([bgra]),
      width,
      height,
      stride,
      [for (final z in zones) z.toJson()],
      sensitivity.index,
      time,
    ]);
    return done.future;
  }

  void forget(String camera) => _send?.send(['forget', camera]);

  void dispose() {
    _isolate?.kill(priority: Isolate.immediate);
    _receive?.close();
    for (final p in _pending.values) {
      p.complete((hits: const <MotionHit>[], blobs: const <(double, double, double, double)>[]));
    }
    _pending.clear();
  }

  static void _main(SendPort out) {
    final inbox = ReceivePort();
    out.send(inbox.sendPort);
    final engines = <String, MotionEngine>{};
    inbox.listen((msg) {
      final m = msg as List;
      if (m[0] == 'forget') {
        engines.remove(m[1]);
        return;
      }
      final bytes = (m[2] as TransferableTypedData).materialize().asUint8List();
      final frame = GrayFrame.fromBgra(bytes, m[3] as int, m[4] as int, m[5] as int);
      final zones = [for (final z in m[6] as List) MotionZone.fromJson((z as Map).cast<String, dynamic>())];
      final engine = engines.putIfAbsent(m[1] as String, MotionEngine.new);
      final hits = engine.process(frame, zones, MotionSensitivity.values[m[7] as int], m[8] as double);
      out.send([
        m[0],
        [
          for (final h in hits) [h.zoneId, h.kind.index, h.left, h.top, h.right, h.bottom],
        ],
        [
          for (final (l, t, r, b) in engine.lastBlobs) [l, t, r, b],
        ],
      ]);
    });
  }
}
