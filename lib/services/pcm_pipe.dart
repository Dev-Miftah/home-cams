import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import '../core/sound_detector.dart';

// A named pipe an mpv player writes decoded sound into (ao=pcm, 8 kHz mono s16),
// read here as one loudness value per 100 ms. A pipe holds nothing: the sound is
// never written to disk. Only ever point a player at a pipe that [create]
// returned; if it can't be made, the caller must not turn sound output on, or
// mpv would create an ordinary, ever-growing file at that path.
class PcmPipe {
  PcmPipe._(this.path, this._onLevel);

  final String path;
  final void Function(double db) _onLevel;

  static const sampleRate = 8000;
  static const _blockBytes = sampleRate ~/ 10 * 2; // 100 ms of 16-bit mono

  // The mpv properties that send a player's sound into this pipe.
  Map<String, String> get playerProperties => {
    'ao': 'pcm',
    'ao-pcm-file': path,
    'ao-pcm-waveheader': 'no',
    'audio-format': 's16',
    'audio-channels': 'mono',
    'audio-samplerate': '$sampleRate',
  };

  StreamSubscription<List<int>>? _reader;
  final _pending = BytesBuilder(copy: false);
  bool _closed = false;

  static Future<PcmPipe?> create(String path, void Function(double db) onLevel) async {
    try {
      if (File(path).existsSync()) File(path).deleteSync();
      final r = await Process.run('mkfifo', ['-m', '600', path]);
      // Never hand out an ordinary file: mpv would fill it.
      if (r.exitCode != 0 || !_isPipe(path)) return null;
    } on Object {
      return null;
    }
    return PcmPipe._(path, onLevel).._listen();
  }

  static bool _isPipe(String path) => FileStat.statSync(path).type == FileSystemEntityType.pipe;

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

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    // A reader still waiting for a writer would block forever: open the pipe for
    // writing once so it wakes up and sees the end.
    try {
      final w = await File(path).open(mode: FileMode.writeOnlyAppend).timeout(const Duration(seconds: 1));
      await w.close();
    } on Object {
      // No reader waiting.
    }
    await _reader?.cancel();
    try {
      File(path).deleteSync();
    } on Object {
      // Already gone.
    }
  }
}
