import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:screen_retriever/screen_retriever.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/window_manager.dart';

// Windows: the window comes back at the size and place it was left at. (macOS
// does this natively in MainFlutterWindow.swift.)
class WindowFrame with WindowListener {
  WindowFrame._();

  static const _key = 'window.frame.v1';
  final _prefs = SharedPreferencesAsync();
  Timer? _save;

  static Future<void> restoreAndTrack() async {
    final frame = WindowFrame._();
    await frame._restore();
    windowManager.addListener(frame);
  }

  Future<void> _restore() async {
    final saved = (await _prefs.getString(_key))?.split(',').map(double.tryParse).toList();
    if (saved == null || saved.length != 4 || saved.contains(null)) return;
    final rect = Rect.fromLTWH(saved[0]!, saved[1]!, saved[2]!, saved[3]!);
    // Only onto a screen that is still there (a monitor may have been unplugged).
    final displays = await screenRetriever.getAllDisplays();
    final visible = displays.any((d) {
      final area = (d.visiblePosition ?? Offset.zero) & (d.visibleSize ?? d.size);
      return area.overlaps(rect.deflate(40));
    });
    if (visible) await windowManager.setBounds(rect);
  }

  @override
  void onWindowResized() => _later();

  @override
  void onWindowMoved() => _later();

  void _later() {
    _save?.cancel();
    _save = Timer(const Duration(milliseconds: 600), () async {
      if (await windowManager.isFullScreen() || await windowManager.isMaximized()) return;
      final b = await windowManager.getBounds();
      await _prefs.setString(_key, [b.left, b.top, b.width, b.height].join(','));
    });
  }
}
