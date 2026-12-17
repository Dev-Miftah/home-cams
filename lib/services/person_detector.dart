import 'dart:async';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../core/people.dart';
import 'platform.dart';
import 'tflite.dart';

export '../core/people.dart' show NormRect;

// Finds people near where motion was, best first, in frame coordinates.
abstract class PersonDetector {
  factory PersonDetector() => PlatformInfo.hasVision ? _VisionDetector() : _ModelDetector();

  Future<List<NormRect>> findPeople(Uint8List bgra, int width, int height, int stride, NormRect near);

  void dispose();
}

// ── Apple Vision (macOS, iOS) ──

// VNDetectHumanRectanglesRequest (upper body), implemented natively in the runner.
class _VisionDetector implements PersonDetector {
  static const _channel = MethodChannel('home_cams/vision');

  @override
  Future<List<NormRect>> findPeople(Uint8List bgra, int width, int height, int stride, NormRect near) async {
    final crop = cropAround(near, width, height);
    final (x0, y0, x1, y1) = crop;
    final res = await _channel.invokeListMethod<Map<dynamic, dynamic>>('detectHumans', {
      'bgra': cropBgra(bgra, stride, crop),
      'width': x1 - x0,
      'height': y1 - y0,
      'stride': (x1 - x0) * 4,
    });
    return [
      for (final m in res ?? const <Map<dynamic, dynamic>>[])
        if ((m['c'] as num? ?? 0) >= 0.3)
          fromCrop(
            (
              (m['x'] as num).toDouble(),
              (m['y'] as num).toDouble(),
              ((m['x'] as num) + (m['w'] as num)).toDouble(),
              ((m['y'] as num) + (m['h'] as num)).toDouble(),
            ),
            crop,
            width,
            height,
          ),
    ];
  }

  @override
  void dispose() {}
}

// ── Bundled model (Android, Windows) ──

// EfficientDet-Lite0 through TensorFlow Lite, in its own long-lived isolate so the
// ~15–60 ms inference never touches the UI thread.
class _ModelDetector implements PersonDetector {
  SendPort? _send;
  Isolate? _isolate;
  ReceivePort? _receive;
  Future<bool>? _ready;
  final _pending = <int, Completer<List<NormRect>>>{};
  int _seq = 0;

  Future<bool> _start() => _ready ??= () async {
    final ready = Completer<bool>();
    final rp = _receive = ReceivePort();
    rp.listen((msg) {
      if (msg is SendPort) {
        _send = msg;
        ready.complete(true);
      } else if (msg is String) {
        debugPrint('person model: $msg');
        if (!ready.isCompleted) ready.complete(false);
      } else if (msg is List) {
        _pending.remove(msg[0] as int)?.complete([
          for (final b in msg[1] as List) (b[0] as double, b[1] as double, b[2] as double, b[3] as double),
        ]);
      }
    });
    try {
      final model = (await rootBundle.load(PersonModel.asset)).buffer.asUint8List();
      _isolate = await Isolate.spawn(_main, (
        rp.sendPort,
        TransferableTypedData.fromList([model]),
      ), debugName: 'people');
    } catch (e) {
      debugPrint('person model: $e');
      return false;
    }
    return ready.future;
  }();

  @override
  Future<List<NormRect>> findPeople(Uint8List bgra, int width, int height, int stride, NormRect near) async {
    if (!await _start()) throw StateError('person model unavailable');
    final crop = cropAround(near, width, height);
    final (x0, y0, x1, y1) = crop;
    final id = ++_seq;
    final done = _pending[id] = Completer<List<NormRect>>();
    _send!.send([
      id,
      TransferableTypedData.fromList([cropBgra(bgra, stride, crop)]),
      x1 - x0,
      y1 - y0,
    ]);
    final found = await done.future;
    return [for (final b in found) fromCrop(b, crop, width, height)];
  }

  @override
  void dispose() {
    _isolate?.kill(priority: Isolate.immediate);
    _receive?.close();
    for (final p in _pending.values) {
      p.complete(const []);
    }
    _pending.clear();
  }

  static void _main((SendPort, TransferableTypedData) args) {
    final (out, data) = args;
    final TfLiteModel? model;
    try {
      model = TfLiteModel.load(data.materialize().asUint8List());
    } catch (e) {
      out.send('$e');
      return;
    }
    if (model == null) {
      out.send('could not load the model');
      return;
    }
    final inbox = ReceivePort();
    out.send(inbox.sendPort);
    inbox.listen((msg) {
      final m = msg as List;
      final w = m[2] as int, h = m[3] as int;
      var found = const <NormRect>[];
      try {
        model!.setInput(
          PersonModel.input((m[1] as TransferableTypedData).materialize().asUint8List(), w * 4, (0, 0, w, h)),
        );
        // Outputs, as the model's metadata lists them: boxes, classes, scores, count.
        if (model.invoke()) {
          found = PersonModel.people(
            boxes: model.output(0),
            classes: model.output(1),
            scores: model.output(2),
            count: model.output(3)[0].round(),
          );
        }
      } catch (_) {
        // A failed frame counts as nobody found.
      }
      out.send([
        m[0],
        [
          for (final (l, t, r, b) in found) [l, t, r, b],
        ],
      ]);
    });
  }
}
