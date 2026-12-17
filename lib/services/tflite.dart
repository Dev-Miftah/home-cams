import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

// The few TensorFlow Lite C API calls the person model needs. The library comes
// from the LiteRT package on Android (android/app/build.gradle.kts) and is
// downloaded next to the app on Windows (windows/CMakeLists.txt).
final class TfLiteModel {
  TfLiteModel._(this._api, this._data, this._model, this._options, this._interp);

  final _Api _api;
  final Pointer<Uint8> _data; // the model reads from this memory for its whole life
  final Pointer<Void> _model, _options, _interp;

  // [library] overrides the platform's library, for tests on a desktop.
  static TfLiteModel? load(Uint8List bytes, {int threads = 2, String? library}) {
    final api = _Api.open(library);
    final data = malloc<Uint8>(bytes.length);
    data.asTypedList(bytes.length).setAll(0, bytes);
    final model = api.modelCreate(data.cast(), bytes.length);
    if (model == nullptr) {
      malloc.free(data);
      return null;
    }
    final options = api.optionsCreate();
    api.optionsSetNumThreads(options, threads);
    final interp = api.interpreterCreate(model, options);
    if (interp == nullptr || api.allocateTensors(interp) != 0) {
      if (interp != nullptr) api.interpreterDelete(interp);
      api.optionsDelete(options);
      api.modelDelete(model);
      malloc.free(data);
      return null;
    }
    return TfLiteModel._(api, data, model, options, interp);
  }

  void setInput(Uint8List input) {
    final t = _api.getInputTensor(_interp, 0);
    final buf = malloc<Uint8>(input.length);
    buf.asTypedList(input.length).setAll(0, input);
    final r = _api.copyFromBuffer(t, buf.cast(), input.length);
    malloc.free(buf);
    if (r != 0) throw StateError('model input rejected ($r)');
  }

  bool invoke() => _api.invoke(_interp) == 0;

  int get outputCount => _api.getOutputTensorCount(_interp);

  String outputName(int i) => _api.tensorName(_api.getOutputTensor(_interp, i)).toDartString();

  Float32List output(int i) {
    final t = _api.getOutputTensor(_interp, i);
    final n = _api.tensorByteSize(t);
    final buf = malloc<Uint8>(n);
    _api.copyToBuffer(t, buf.cast(), n);
    final out = Float32List.fromList(buf.cast<Float>().asTypedList(n ~/ 4));
    malloc.free(buf);
    return out;
  }

  void close() {
    _api.interpreterDelete(_interp);
    _api.optionsDelete(_options);
    _api.modelDelete(_model);
    malloc.free(_data);
  }
}

final class _Api {
  _Api(this._lib);

  static _Api open(String? library) => _Api(
    DynamicLibrary.open(
      library ??
          (Platform.isAndroid
              ? 'libtensorflowlite_jni.so'
              : Platform.isWindows
              ? 'tensorflowlite_c.dll'
              : throw UnsupportedError('no TensorFlow Lite library on ${Platform.operatingSystem}')),
    ),
  );

  final DynamicLibrary _lib;

  late final modelCreate = _lib
      .lookupFunction<Pointer<Void> Function(Pointer<Void>, Size), Pointer<Void> Function(Pointer<Void>, int)>(
        'TfLiteModelCreate',
      );
  late final modelDelete = _lib.lookupFunction<Void Function(Pointer<Void>), void Function(Pointer<Void>)>(
    'TfLiteModelDelete',
  );
  late final optionsCreate = _lib.lookupFunction<Pointer<Void> Function(), Pointer<Void> Function()>(
    'TfLiteInterpreterOptionsCreate',
  );
  late final optionsSetNumThreads = _lib
      .lookupFunction<Void Function(Pointer<Void>, Int32), void Function(Pointer<Void>, int)>(
        'TfLiteInterpreterOptionsSetNumThreads',
      );
  late final optionsDelete = _lib.lookupFunction<Void Function(Pointer<Void>), void Function(Pointer<Void>)>(
    'TfLiteInterpreterOptionsDelete',
  );
  late final interpreterCreate = _lib
      .lookupFunction<
        Pointer<Void> Function(Pointer<Void>, Pointer<Void>),
        Pointer<Void> Function(Pointer<Void>, Pointer<Void>)
      >('TfLiteInterpreterCreate');
  late final interpreterDelete = _lib.lookupFunction<Void Function(Pointer<Void>), void Function(Pointer<Void>)>(
    'TfLiteInterpreterDelete',
  );
  late final allocateTensors = _lib.lookupFunction<Int32 Function(Pointer<Void>), int Function(Pointer<Void>)>(
    'TfLiteInterpreterAllocateTensors',
  );
  late final invoke = _lib.lookupFunction<Int32 Function(Pointer<Void>), int Function(Pointer<Void>)>(
    'TfLiteInterpreterInvoke',
  );
  late final getInputTensor = _lib
      .lookupFunction<Pointer<Void> Function(Pointer<Void>, Int32), Pointer<Void> Function(Pointer<Void>, int)>(
        'TfLiteInterpreterGetInputTensor',
      );
  late final getOutputTensorCount = _lib.lookupFunction<Int32 Function(Pointer<Void>), int Function(Pointer<Void>)>(
    'TfLiteInterpreterGetOutputTensorCount',
  );
  late final getOutputTensor = _lib
      .lookupFunction<Pointer<Void> Function(Pointer<Void>, Int32), Pointer<Void> Function(Pointer<Void>, int)>(
        'TfLiteInterpreterGetOutputTensor',
      );
  late final tensorName = _lib
      .lookupFunction<Pointer<Utf8> Function(Pointer<Void>), Pointer<Utf8> Function(Pointer<Void>)>('TfLiteTensorName');
  late final tensorByteSize = _lib.lookupFunction<Size Function(Pointer<Void>), int Function(Pointer<Void>)>(
    'TfLiteTensorByteSize',
  );
  late final copyFromBuffer = _lib
      .lookupFunction<
        Int32 Function(Pointer<Void>, Pointer<Void>, Size),
        int Function(Pointer<Void>, Pointer<Void>, int)
      >('TfLiteTensorCopyFromBuffer');
  late final copyToBuffer = _lib
      .lookupFunction<
        Int32 Function(Pointer<Void>, Pointer<Void>, Size),
        int Function(Pointer<Void>, Pointer<Void>, int)
      >('TfLiteTensorCopyToBuffer');
}
