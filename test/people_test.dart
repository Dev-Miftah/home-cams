import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:home_cams/core/people.dart';
import 'package:home_cams/services/pcm_pipe.dart';
import 'package:home_cams/services/tflite.dart';

void main() {
  group('crop around motion', () {
    test('a small box gets a square crop of at least 22% of the width', () {
      final (x0, y0, x1, y1) = cropAround((0.5, 0.5, 0.52, 0.54), 1920, 1080);
      expect(x1 - x0, closeTo(0.22 * 1920, 2));
      expect(y1 - y0, closeTo(x1 - x0, 2));
    });

    test('stays inside the frame at the edges', () {
      final (x0, y0, x1, y1) = cropAround((0.95, 0.9, 1.0, 1.0), 1280, 720);
      expect(x0, greaterThanOrEqualTo(0));
      expect(y0, greaterThanOrEqualTo(0));
      expect(x1, lessThanOrEqualTo(1280));
      expect(y1, lessThanOrEqualTo(720));
    });

    test('a box in the crop maps back to the frame', () {
      const crop = (100, 50, 300, 250);
      final (l, t, r, b) = fromCrop((0.5, 0.5, 1.0, 1.0), crop, 1000, 500);
      expect([l, t, r, b], [0.2, 0.3, 0.3, 0.5]);
    });
  });

  group('person model', () {
    test('input is the crop as RGB at the model size', () {
      // 4×4 BGRA frame: left half blue, right half red.
      final bgra = Uint8List(4 * 4 * 4);
      for (var y = 0; y < 4; y++) {
        for (var x = 0; x < 4; x++) {
          final o = (y * 4 + x) * 4;
          bgra[o + (x < 2 ? 0 : 2)] = 255;
          bgra[o + 3] = 255;
        }
      }
      final input = PersonModel.input(bgra, 16, (0, 0, 4, 4));
      expect(input.length, PersonModel.size * PersonModel.size * 3);
      expect(input.sublist(0, 3), [0, 0, 255]); // top-left: blue
      final last = input.length - 3;
      expect(input.sublist(last), [255, 0, 0]); // bottom-right: red
    });

    test('keeps confident people only, best first', () {
      final found = PersonModel.people(
        boxes: Float32List.fromList([
          0.1, 0.1, 0.5, 0.3, // person 0.4
          0.2, 0.6, 0.9, 0.8, // person 0.8
          0.0, 0.0, 1.0, 1.0, // car 0.9
          0.3, 0.3, 0.4, 0.4, // person 0.2: too unsure
        ]),
        classes: Float32List.fromList([0, 0, 2, 0]),
        scores: Float32List.fromList([0.4, 0.8, 0.9, 0.2]),
        count: 4,
      );
      expect(found.length, 2);
      final (l, t, r, b) = found.first;
      expect([l, t, r, b].map((v) => (v * 10).round()), [6, 2, 8, 9]);
    });

    // Runs the bundled model where a TensorFlow Lite C library is at hand, e.g.
    // TFLITE_LIB=/path/to/libtensorflowlite_c.dylib flutter test test/people_test.dart
    test('the bundled model loads and runs', () {
      final lib = Platform.environment['TFLITE_LIB'];
      final model = TfLiteModel.load(File(PersonModel.asset).readAsBytesSync(), library: lib)!;
      model.setInput(Uint8List(PersonModel.size * PersonModel.size * 3));
      expect(model.invoke(), isTrue);
      expect(model.outputCount, 4);
      expect(model.output(0).length, model.output(2).length * 4);
      model.close();
    }, skip: Platform.environment['TFLITE_LIB'] == null ? 'set TFLITE_LIB to run' : false);
  });

  test('sound pipe is a real pipe and is removed on close', () async {
    final pipe = await PcmPipe.create('hc_test_${DateTime.now().microsecondsSinceEpoch}', (_) {});
    expect(pipe, isNotNull);
    expect(FileStat.statSync(pipe!.path).type, FileSystemEntityType.pipe);
    await pipe.close();
    expect(File(pipe.path).existsSync(), isFalse);
  }, skip: Platform.isWindows ? 'named pipes are tested end to end' : false);
}
