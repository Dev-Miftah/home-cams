import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:gal/gal.dart';
import 'package:share_plus/share_plus.dart';

import '../services/app_folders.dart';
import '../services/platform.dart';
import '../services/motion_store.dart';
import '../state/app_controller.dart';
import 'theme.dart';

class EventsScreen extends StatefulWidget {
  const EventsScreen({super.key, required this.app});
  final AppController app;

  static Future<void> open(BuildContext context, AppController app) => Navigator.of(context).push(
    PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 180),
      reverseTransitionDuration: const Duration(milliseconds: 150),
      pageBuilder: (_, _, _) => EventsScreen(app: app),
      transitionsBuilder: (_, anim, _, child) => FadeTransition(opacity: anim, child: child),
    ),
  );

  @override
  State<EventsScreen> createState() => _EventsScreenState();
}

class _EventsScreenState extends State<EventsScreen> {
  List<SavedEvent> _events = const [];
  bool _loading = true;
  String? _camera; // null = all

  MotionStore get _store => widget.app.motionStore;

  @override
  void initState() {
    super.initState();
    widget.app.eventsVersion.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    widget.app.eventsVersion.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final events = await _store.list();
    if (mounted) {
      setState(() {
        _events = events;
        _loading = false;
      });
    }
  }

  Future<void> _deleteAll() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('Delete all motion pictures?'),
        content: Text('${_events.length} pictures will be removed from ${AppFolders.motionLabel}.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Delete all'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await _store.deleteAll();
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cameras = {for (final e in _events) e.camera}.toList()..sort();
    final shown = _camera == null ? _events : _events.where((e) => e.camera == _camera).toList();
    final totalMb = _events.fold<int>(0, (s, e) => s + e.bytes) / (1024 * 1024);
    final prefs = widget.app.prefs;

    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): () => Navigator.of(context).maybePop()},
      child: Focus(
        autofocus: true,
        child: Scaffold(
          appBar: AppBar(
            backgroundColor: AppColors.background,
            surfaceTintColor: Colors.transparent,
            title: const Text('Motion events', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
            actions: [
              IconButton(tooltip: 'Refresh', onPressed: _load, icon: const Icon(Icons.refresh_rounded)),
              if (PlatformInfo.canRevealFolders)
                TextButton.icon(
                  onPressed: () => AppFolders.reveal(AppFolders.motion),
                  icon: const Icon(Icons.folder_open_rounded, size: 18),
                  label: Text('Show in ${PlatformInfo.fileBrowser}'),
                ),
              if (_events.isNotEmpty)
                TextButton.icon(
                  onPressed: _deleteAll,
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  label: const Text('Delete all'),
                ),
              const SizedBox(width: 8),
            ],
          ),
          body: _loading
              ? const Center(child: CircularProgressIndicator())
              : _events.isEmpty
              ? const _Empty()
              : ListView(
                  padding: EdgeInsets.fromLTRB(
                    _side(context),
                    4,
                    _side(context),
                    32 + MediaQuery.paddingOf(context).bottom,
                  ),
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        ChoiceChip(
                          label: Text('All (${_events.length})'),
                          selected: _camera == null,
                          onSelected: (_) => setState(() => _camera = null),
                        ),
                        for (final c in cameras)
                          ChoiceChip(
                            label: Text('$c (${_events.where((e) => e.camera == c).length})'),
                            selected: _camera == c,
                            onSelected: (_) => setState(() => _camera = c),
                          ),
                        const SizedBox(width: 8),
                        Text(
                          '${totalMb.toStringAsFixed(totalMb < 10 ? 1 : 0)} MB · kept ${prefs.motionKeepDays} days '
                          '(max ${prefs.motionMaxMb >= 1024 ? '${prefs.motionMaxMb ~/ 1024} GB' : '${prefs.motionMaxMb} MB'}) · '
                          '${PlatformInfo.isMobile ? AppFolders.motionLabel : AppFolders.shown(AppFolders.motion)}',
                          style: const TextStyle(color: AppColors.textDim, fontSize: 12),
                        ),
                      ],
                    ),
                    for (final day in _byDay(shown)) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(2, 22, 0, 10),
                        child: Text(
                          _dayLabel(day.first.time),
                          style: const TextStyle(color: AppColors.text, fontSize: 14, fontWeight: FontWeight.w600),
                        ),
                      ),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          for (final e in day)
                            _Thumb(
                              event: e,
                              width: _thumbWidth(context),
                              onTap: () => _openViewer(shown, shown.indexOf(e)),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
        ),
      ),
    );
  }

  Future<void> _openViewer(List<SavedEvent> list, int index) async {
    await showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.92),
      builder: (_) => _Viewer(events: list, index: index, store: _store),
    );
    await _load();
  }

  static double _side(BuildContext context) => MediaQuery.sizeOf(context).width < 600 ? 12 : 24;

  // Two pictures per row on a phone, otherwise a fixed size.
  static double _thumbWidth(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    return w < 600 ? ((w - _side(context) * 2 - 10) / 2).floorToDouble() : 256;
  }

  static List<List<SavedEvent>> _byDay(List<SavedEvent> events) {
    final out = <List<SavedEvent>>[];
    for (final e in events) {
      if (out.isEmpty || !_sameDay(out.last.first.time, e.time)) out.add([]);
      out.last.add(e);
    }
    return out;
  }

  static bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  static String _dayLabel(DateTime d) {
    final now = DateTime.now();
    if (_sameDay(d, now)) return 'Today';
    if (_sameDay(d, now.subtract(const Duration(days: 1)))) return 'Yesterday';
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    const days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    return '${days[d.weekday - 1]}, ${d.day} ${months[d.month - 1]}';
  }
}

String _time(DateTime t) {
  String two(int v) => v.toString().padLeft(2, '0');
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  return '$h:${two(t.minute)}:${two(t.second)} ${t.hour < 12 ? 'AM' : 'PM'}';
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.event, required this.width, required this.onTap});
  final SavedEvent event;
  final double width;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            width: width,
            height: width * 9 / 16,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.file(
                  event.file,
                  fit: BoxFit.cover,
                  cacheWidth: 512,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => const ColoredBox(color: AppColors.surfaceHigh),
                ),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(8, 14, 8, 6),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, Colors.black.withValues(alpha: 0.75)],
                      ),
                    ),
                    child: Row(
                      children: [
                        _LabelChip(label: event.label),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            '${event.camera} · ${_time(event.time)}',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: AppColors.text, fontSize: 11.5),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LabelChip extends StatelessWidget {
  const _LabelChip({required this.label});
  final String label; // Person | Motion | Sound

  @override
  Widget build(BuildContext context) {
    final color = switch (label) {
      'Person' => AppColors.error,
      'Sound' => AppColors.night,
      _ => AppColors.warn,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.9), borderRadius: BorderRadius.circular(4)),
      child: Text(
        label.toUpperCase(),
        style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w700, letterSpacing: 0.5),
      ),
    );
  }
}

class _Viewer extends StatefulWidget {
  const _Viewer({required this.events, required this.index, required this.store});
  final List<SavedEvent> events;
  final int index;
  final MotionStore store;

  @override
  State<_Viewer> createState() => _ViewerState();
}

class _ViewerState extends State<_Viewer> {
  late final _events = List.of(widget.events);
  late int _i = widget.index;

  void _step(int d) {
    if (_events.isEmpty) return;
    setState(() => _i = (_i + d).clamp(0, _events.length - 1));
  }

  Future<void> _share() async {
    final e = _events[_i];
    final box = context.findRenderObject() as RenderBox?;
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(e.file.path, mimeType: 'image/jpeg')],
        sharePositionOrigin: box == null ? null : box.localToGlobal(Offset.zero) & box.size,
      ),
    );
  }

  // Shown inside the viewer: a snack bar would sit behind its dark backdrop.
  String? _note;
  Timer? _noteTimer;

  Future<void> _saveToGallery() async {
    String done;
    try {
      await Gal.putImage(_events[_i].file.path, album: AppFolders.photoAlbum);
      done = 'Saved to ${AppFolders.snapshotsLabel}';
    } on GalException catch (e) {
      done = 'Could not save: ${e.type.message}';
    }
    if (!mounted) return;
    setState(() => _note = done);
    _noteTimer?.cancel();
    _noteTimer = Timer(const Duration(seconds: 2), () => mounted ? setState(() => _note = null) : null);
  }

  @override
  void dispose() {
    _noteTimer?.cancel();
    super.dispose();
  }

  Future<void> _delete() async {
    await widget.store.delete(_events[_i]);
    setState(() {
      _events.removeAt(_i);
      if (_i >= _events.length) _i = _events.length - 1;
    });
    if (_events.isEmpty && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    if (_events.isEmpty) return const SizedBox.shrink();
    final e = _events[_i];
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _step(-1),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () => _step(1),
        const SingleActivator(LogicalKeyboardKey.delete): _delete,
        const SingleActivator(LogicalKeyboardKey.backspace): _delete,
      },
      child: Focus(
        autofocus: true,
        child: Material(
          color: Colors.transparent,
          child: Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  // Phones: swipe to the newer / older picture.
                  onHorizontalDragEnd: (d) {
                    final v = d.primaryVelocity ?? 0;
                    if (v.abs() > 300) _step(v < 0 ? 1 : -1);
                  },
                  child: Padding(
                    padding: PlatformInfo.isMobile
                        ? const EdgeInsets.fromLTRB(4, 64, 4, 24)
                        : const EdgeInsets.fromLTRB(70, 64, 70, 24),
                    child: Image.file(e.file, fit: BoxFit.contain, gaplessPlayback: true),
                  ),
                ),
              ),
              Positioned(
                left: 16,
                right: 16,
                top: 12,
                child: Row(
                  children: [
                    _LabelChip(label: e.label),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '${e.camera} · ${_time(e.time)} · ${_i + 1} of ${_events.length}',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: AppColors.text, fontSize: 14),
                      ),
                    ),
                    if (PlatformInfo.isMobile) ...[
                      IconButton(
                        tooltip: 'Share',
                        onPressed: _share,
                        color: AppColors.text,
                        icon: const Icon(Icons.share_outlined),
                      ),
                      IconButton(
                        tooltip: 'Save to ${PlatformInfo.isIOS ? 'Photos' : 'Gallery'}',
                        onPressed: _saveToGallery,
                        color: AppColors.text,
                        icon: const Icon(Icons.download_rounded),
                      ),
                    ],
                    IconButton(
                      tooltip: PlatformInfo.isMobile ? 'Delete' : 'Delete (⌫)',
                      onPressed: _delete,
                      color: AppColors.text,
                      icon: const Icon(Icons.delete_outline_rounded),
                    ),
                    IconButton(
                      tooltip: 'Close (Esc)',
                      onPressed: () => Navigator.pop(context),
                      color: AppColors.text,
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              if (_note != null)
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Container(
                    margin: const EdgeInsets.all(28),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(color: AppColors.surfaceHigh, borderRadius: BorderRadius.circular(10)),
                    child: Text(_note!, style: const TextStyle(color: AppColors.text)),
                  ),
                ),
              if (_i > 0)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: IconButton.filled(
                      tooltip: 'Newer (←)',
                      style: IconButton.styleFrom(backgroundColor: AppColors.surfaceHigh),
                      onPressed: () => _step(-1),
                      icon: const Icon(Icons.chevron_left_rounded),
                    ),
                  ),
                ),
              if (_i < _events.length - 1)
                Align(
                  alignment: Alignment.centerRight,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: IconButton.filled(
                      tooltip: 'Older (→)',
                      style: IconButton.styleFrom(backgroundColor: AppColors.surfaceHigh),
                      onPressed: () => _step(1),
                      icon: const Icon(Icons.chevron_right_rounded),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.photo_library_outlined, size: 40, color: AppColors.textDim),
          SizedBox(height: 12),
          Text(
            'No motion pictures yet',
            style: TextStyle(color: AppColors.text, fontWeight: FontWeight.w600),
          ),
          SizedBox(height: 4),
          Text(
            'Open a camera and draw a motion zone (Z, or ⋮ › Motion zones on a phone). '
            'When something moves in it, a picture is saved here.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textDim, fontSize: 12.5),
          ),
        ],
      ),
    );
  }
}
