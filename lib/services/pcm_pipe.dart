import 'dart:async';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import '../core/sound_detector.dart';

// A named pipe an mpv player writes decoded sound into (ao=pcm, 8 kHz mono s16),
// read here as one loudness value per 100 ms. A pipe holds nothing: the sound is
// never written to disk. Only ever point a player at a pipe that [create]
// returned; if it can't be made, the caller must not turn sound output on, or
// mpv would create an ordinary, ever-growing file at that path.
abstract class PcmPipe {
  PcmPipe(this.path, this._onLevel);

  final String path;
  final void Function(double db) _onLevel;

  static const sampleRate = 8000;
  static const _blockBytes = sampleRate ~/ 10 * 2; // 100 ms of 16-bit mono

  // [name] must be unique among the app's open pipes.
  static Future<PcmPipe?> create(String name, void Function(double db) onLevel) =>
      Platform.isWindows ? _WindowsPipe.create(name, onLevel) : _Fifo.create(name, onLevel);

  // The mpv properties that send a player's sound into this pipe.
  Map<String, String> get playerProperties => {
    'ao': 'pcm',
    'ao-pcm-file': path,
    'ao-pcm-waveheader': 'no',
    'audio-format': 's16',
    'audio-channels': 'mono',
    'audio-samplerate': '$sampleRate',
  };

  final _pending = BytesBuilder(copy: false);

  void _onPcm(List<int> chunk) {
    _pending.add(chunk);
    if (_pending.length < _blockBytes) return;
    final data = _pending.takeBytes();
    var offset = 0;
    while (data.length - offset >= _blockBytes) {
      _onLevel(blockLevel(Uint8List.sublistView(data, offset, offset + _blockBytes)));
      offset += _blockBytes;
    }
    if (offset < data.length) _pending.add(Uint8List.sublistView(data, offset));
  }

  Future<void> close();
}

// ── POSIX (macOS, iOS, Android) ──

typedef _MkfifoC = Int32 Function(Pointer<Utf8>, Uint32);
typedef _MkfifoDart = int Function(Pointer<Utf8>, int);
typedef _OpenC = Int32 Function(Pointer<Utf8>, Int32);
typedef _OpenDart = int Function(Pointer<Utf8>, int);
typedef _CloseC = Int32 Function(Int32);
typedef _CloseDart = int Function(int);

class _Fifo extends PcmPipe {
  _Fifo(super.path, super.onLevel);

  StreamSubscription<List<int>>? _reader;
  bool _closed = false;

  // Through FFI: iOS doesn't let apps start a process (no mkfifo command).
  static final _libc = Platform.isAndroid ? DynamicLibrary.open('libc.so') : DynamicLibrary.process();
  static final _mkfifo = _libc.lookupFunction<_MkfifoC, _MkfifoDart>('mkfifo');
  static final _open = _libc.lookupFunction<_OpenC, _OpenDart>('open');
  static final _close = _libc.lookupFunction<_CloseC, _CloseDart>('close');
  static final _writeNonBlock = 0x1 | (Platform.isAndroid ? 0x800 : 0x4); // O_WRONLY | O_NONBLOCK

  static Future<PcmPipe?> create(String name, void Function(double db) onLevel) async {
    final path = '${Directory.systemTemp.path}/$name.pcm';
    try {
      if (File(path).existsSync()) File(path).deleteSync();
      final p = path.toNativeUtf8();
      final r = _mkfifo(p, 384); // 0600
      malloc.free(p);
      // Never hand out an ordinary file: mpv would fill it.
      if (r != 0 || FileStat.statSync(path).type != FileSystemEntityType.pipe) return null;
    } on Object {
      return null;
    }
    return _Fifo(path, onLevel).._listen();
  }

  // The player reopens the pipe whenever its stream restarts, so reading starts
  // again after each end.
  void _listen() {
    if (_closed) return;
    _reader = File(path).openRead().listen(
      _onPcm,
      onDone: () => Future<void>.delayed(const Duration(milliseconds: 200), _listen),
      onError: (_) => Future<void>.delayed(const Duration(seconds: 1), _listen),
      cancelOnError: true,
    );
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    // A reader still waiting for a writer would block forever (and hold one of
    // the IO threads): open the pipe for writing once so it sees the end. Without
    // a reader waiting this fails at once instead of blocking.
    final p = path.toNativeUtf8();
    final fd = _open(p, _writeNonBlock);
    malloc.free(p);
    if (fd >= 0) _close(fd);
    await _reader?.cancel();
    try {
      File(path).deleteSync();
    } on Object {
      // Already gone.
    }
  }
}

// ── Windows ──

// A pipe server in the \\.\pipe\ namespace: nothing there is ever a file on disk.
// Its blocking calls run in a separate isolate; each time the player reopens the
// pipe (stream restarts), a new instance takes the connection.
class _WindowsPipe extends PcmPipe {
  _WindowsPipe(super.path, super.onLevel, this._inbox, this._stop);

  final ReceivePort _inbox;
  final Pointer<Int32> _stop;
  bool _closed = false;

  static Future<PcmPipe?> create(String name, void Function(double db) onLevel) async {
    final path =
        r'\\.\pipe\'
        'homecams_$name';
    final inbox = ReceivePort();
    final stop = calloc<Int32>();
    final ready = Completer<bool>();
    late final _WindowsPipe pipe;
    inbox.listen((msg) {
      if (msg is bool) {
        if (!ready.isCompleted) ready.complete(msg);
      } else if (msg is TransferableTypedData) {
        pipe._onPcm(msg.materialize().asUint8List());
      }
    });
    pipe = _WindowsPipe(path, onLevel, inbox, stop);
    try {
      await Isolate.spawn(_serve, (path, stop.address, inbox.sendPort), debugName: 'pcm pipe');
      if (await ready.future.timeout(const Duration(seconds: 3), onTimeout: () => false)) return pipe;
    } on Object {
      // Falls through: no pipe.
    }
    stop.value = 1;
    inbox.close();
    return null;
  }

  static void _serve((String, int, SendPort) args) {
    final (path, stopAddr, out) = args;
    final stop = Pointer<Int32>.fromAddress(stopAddr);
    final k = _Kernel32();
    final name = path.toNativeUtf16();
    final buf = malloc<Uint8>(4096);
    final read = malloc<Uint32>();
    var first = true;
    while (stop.value == 0) {
      final h = k.createNamedPipe(name, 0x1 /* inbound */, 0 /* byte, wait */, 255, 0, 65536, 0, nullptr);
      if (h == -1) {
        if (first) out.send(false);
        break;
      }
      if (first) out.send(true);
      first = false;
      // Fails with "already connected" when the player opened the pipe between the
      // two calls: reading works then too, and fails when it truly isn't connected.
      k.connectNamedPipe(h, nullptr);
      while (stop.value == 0 && k.readFile(h, buf, 4096, read, nullptr) != 0 && read.value > 0) {
        out.send(TransferableTypedData.fromList([Uint8List.fromList(buf.asTypedList(read.value))]));
      }
      k.disconnectNamedPipe(h);
      k.closeHandle(h);
    }
    malloc.free(name);
    malloc.free(buf);
    malloc.free(read);
    Isolate.exit();
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _stop.value = 1;
    // Wake a server still waiting for the player to connect.
    final k = _Kernel32();
    final name = path.toNativeUtf16();
    final h = k.createFile(name, 0x40000000 /* write */, 0, nullptr, 3 /* existing */, 0, 0);
    if (h != -1) k.closeHandle(h);
    malloc.free(name);
    _inbox.close();
    // The server isolate still reads [_stop] until its pending call returns.
    Future<void>.delayed(const Duration(seconds: 30), () => calloc.free(_stop));
  }
}

final class _Kernel32 {
  _Kernel32() : _lib = DynamicLibrary.open('kernel32.dll');
  final DynamicLibrary _lib;

  late final createNamedPipe = _lib
      .lookupFunction<
        IntPtr Function(Pointer<Utf16>, Uint32, Uint32, Uint32, Uint32, Uint32, Uint32, Pointer<Void>),
        int Function(Pointer<Utf16>, int, int, int, int, int, int, Pointer<Void>)
      >('CreateNamedPipeW');
  late final connectNamedPipe = _lib
      .lookupFunction<Int32 Function(IntPtr, Pointer<Void>), int Function(int, Pointer<Void>)>('ConnectNamedPipe');
  late final disconnectNamedPipe = _lib.lookupFunction<Int32 Function(IntPtr), int Function(int)>(
    'DisconnectNamedPipe',
  );
  late final readFile = _lib
      .lookupFunction<
        Int32 Function(IntPtr, Pointer<Uint8>, Uint32, Pointer<Uint32>, Pointer<Void>),
        int Function(int, Pointer<Uint8>, int, Pointer<Uint32>, Pointer<Void>)
      >('ReadFile');
  late final createFile = _lib
      .lookupFunction<
        IntPtr Function(Pointer<Utf16>, Uint32, Uint32, Pointer<Void>, Uint32, Uint32, IntPtr),
        int Function(Pointer<Utf16>, int, int, Pointer<Void>, int, int, int)
      >('CreateFileW');
  late final closeHandle = _lib.lookupFunction<Int32 Function(IntPtr), int Function(int)>('CloseHandle');
}
