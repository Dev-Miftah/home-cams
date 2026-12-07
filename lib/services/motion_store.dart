import 'dart:io';
import 'dart:typed_data';

import 'app_folders.dart';

class SavedEvent {
  const SavedEvent({
    required this.file,
    required this.camera,
    required this.label,
    required this.time,
    required this.bytes,
  });
  final File file;
  final String camera;
  final String label; // Person | Motion | Sound
  final DateTime time;
  final int bytes;
}

// Layout: Pictures/Home Cams/Motion/<camera>/<yyyy-MM-dd>/<HH.mm.ss> <Label>.jpg
// Plain folders, so the pictures are just as easy to browse in Finder.
class MotionStore {
  MotionStore([this._root]);

  final Directory? _root;

  static const folderLabel = 'Pictures › Home Cams › Motion';

  Directory get root => _root ?? Directory(AppFolders.motion);

  Future<String> save(String cameraName, String label, DateTime t, Uint8List jpeg) async {
    String two(int v) => v.toString().padLeft(2, '0');
    final dir = Directory('${root.path}/${_safe(cameraName)}/${t.year}-${two(t.month)}-${two(t.day)}');
    await dir.create(recursive: true);
    final base = '${two(t.hour)}.${two(t.minute)}.${two(t.second)} $label';
    var file = File('${dir.path}/$base.jpg');
    for (var n = 2; await file.exists(); n++) {
      file = File('${dir.path}/$base-$n.jpg');
    }
    await file.writeAsBytes(jpeg, flush: true);
    return file.path;
  }

  Future<List<SavedEvent>> list() async {
    if (!await root.exists()) return const [];
    final out = <SavedEvent>[];
    final name = RegExp(r'^(\d{2})\.(\d{2})\.(\d{2}) (\w+)(?:-\d+)?\.jpg$');
    final day = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');
    await for (final e in root.list(recursive: true, followLinks: false)) {
      if (e is! File) continue;
      final parts = e.path.substring(root.path.length + 1).split('/');
      if (parts.length != 3) continue;
      final d = day.firstMatch(parts[1]), n = name.firstMatch(parts[2]);
      if (d == null || n == null) continue;
      final time = DateTime(
        int.parse(d[1]!),
        int.parse(d[2]!),
        int.parse(d[3]!),
        int.parse(n[1]!),
        int.parse(n[2]!),
        int.parse(n[3]!),
      );
      out.add(SavedEvent(file: e, camera: parts[0], label: n[4]!, time: time, bytes: await e.length()));
    }
    out.sort((a, b) => b.time.compareTo(a.time));
    return out;
  }

  Future<void> delete(SavedEvent e) async {
    if (await e.file.exists()) await e.file.delete();
    await _pruneEmpty(e.file.parent);
  }

  Future<void> deleteAll() async {
    if (await root.exists()) await root.delete(recursive: true);
  }

  // Oldest first: anything past [keepDays], then until the total fits [maxBytes].
  Future<int> cleanup({required int keepDays, required int maxBytes, DateTime? now}) async {
    final events = await list();
    final cutoff = (now ?? DateTime.now()).subtract(Duration(days: keepDays));
    var total = events.fold<int>(0, (s, e) => s + e.bytes);
    var deleted = 0;
    for (final e in events.reversed) {
      if (!e.time.isBefore(cutoff) && total <= maxBytes) break;
      await delete(e);
      total -= e.bytes;
      deleted++;
    }
    return deleted;
  }

  Future<void> _pruneEmpty(Directory dir) async {
    var d = dir;
    while (d.path.startsWith(root.path) && d.path != root.path) {
      if (!await d.exists() || (await d.list().isEmpty)) {
        if (await d.exists()) await d.delete();
        d = d.parent;
      } else {
        break;
      }
    }
  }

  static String _safe(String name) => name.replaceAll(RegExp(r'[/\\:*?"<>|]'), '-').trim();
}
