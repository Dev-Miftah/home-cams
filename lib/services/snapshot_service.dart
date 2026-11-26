import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:image/image.dart' as img;

import 'app_folders.dart';

abstract final class SnapshotService {
  static const folderLabel = 'Pictures › Home Cams';

  static Directory get _folder => Directory(AppFolders.snapshots);

  // Captures what is on screen (mpv applies the night shader while rendering,
  // so its own screenshot would miss it), scaled up to the camera's native width.
  static Future<String?> save({
    required RenderRepaintBoundary boundary,
    required String cameraName,
    required int? videoWidth,
  }) async {
    final logicalWidth = boundary.size.width;
    if (logicalWidth <= 0) return null;
    final ratio = videoWidth != null && videoWidth > 0 ? (videoWidth / logicalWidth).clamp(1.0, 4.0) : 2.0;

    final image = await boundary.toImage(pixelRatio: ratio);
    final rgba = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final (w, h) = (image.width, image.height);
    image.dispose();
    if (rgba == null) return null;

    final jpeg = await compute(_encode, (rgba.buffer.asUint8List(), w, h));
    final dir = _folder;
    await dir.create(recursive: true);
    final file = File('${dir.path}/${_safe(cameraName)} ${_timestamp(DateTime.now())}.jpg');
    await file.writeAsBytes(jpeg, flush: true);
    return file.path;
  }

  static Uint8List _encode((Uint8List, int, int) frame) {
    final (bytes, w, h) = frame;
    final image = img.Image.fromBytes(
      width: w,
      height: h,
      bytes: bytes.buffer,
      numChannels: 4,
      order: img.ChannelOrder.rgba,
    );
    return img.encodeJpg(image, quality: 92);
  }

  static String _safe(String name) => name.replaceAll(RegExp(r'[/\\:*?"<>|]'), '-').trim();

  static String _timestamp(DateTime t) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${t.year}-${two(t.month)}-${two(t.day)} at ${two(t.hour)}.${two(t.minute)}.${two(t.second)}';
  }
}
