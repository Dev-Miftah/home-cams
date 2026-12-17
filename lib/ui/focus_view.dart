import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/motion.dart';
import '../core/night_filter.dart';
import '../services/camera_stream.dart';
import '../services/platform.dart';
import '../state/app_controller.dart';
import 'camera_tile.dart';
import 'camera_settings.dart';
import 'theme.dart';
import 'widgets/motion_badge.dart';
import 'widgets/status_pill.dart';
import 'widgets/stream_overlay.dart';
import 'zone_layer.dart';

class FocusView extends StatefulWidget {
  const FocusView({
    super.key,
    required this.app,
    required this.cameraId,
    required this.fullScreen,
    required this.onToggleFullScreen,
    required this.onSnapshot,
    required this.onSettings,
    required this.captureKey,
  });

  final AppController app;
  final String cameraId;
  final GlobalKey captureKey;
  final bool fullScreen;
  final VoidCallback onToggleFullScreen;
  final VoidCallback onSnapshot;
  final VoidCallback onSettings;

  @override
  State<FocusView> createState() => _FocusViewState();
}

class _FocusViewState extends State<FocusView> {
  bool _controlsVisible = true;
  Timer? _hideTimer;
  ZoneKind _drawKind = ZoneKind.area;

  @override
  void initState() {
    super.initState();
    _poke();
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    super.dispose();
  }

  // Touch: a tap shows the controls (they hide again after 3 s) or hides them.
  void _toggleControls() {
    if (_controlsVisible && !widget.app.editingZones && !widget.app.cameraPanel) {
      _hideTimer?.cancel();
      setState(() => _controlsVisible = false);
    } else {
      _poke();
    }
  }

  void _onSwipe(DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    if (v.abs() > 300) widget.app.focusStep(v < 0 ? 1 : -1);
  }

  void _poke() {
    _hideTimer?.cancel();
    if (!_controlsVisible) setState(() => _controlsVisible = true);
    _hideTimer = Timer(const Duration(seconds: 3), () {
      // Keep everything on screen while drawing zones.
      if (mounted && !widget.app.editingZones && !widget.app.cameraPanel) setState(() => _controlsVisible = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final grid = app.gridStream(widget.cameraId);
    final hd = app.focusStream;

    return ListenableBuilder(
      listenable: Listenable.merge([grid, ?hd]),
      builder: (context, _) {
        final hdLive = hd?.isLive ?? false;
        final shown = hdLive ? hd! : grid;
        final statusSource = (hdLive || grid.isLive) ? shown : (hd ?? grid);
        final editing = app.editingZones;
        if (editing && !_controlsVisible) _controlsVisible = true;
        final touch = PlatformInfo.isMobile;
        final compact = touch && MediaQuery.sizeOf(context).width < 900;
        return MouseRegion(
          onHover: (_) => _poke(),
          cursor: _controlsVisible ? MouseCursor.defer : SystemMouseCursors.none,
          child: GestureDetector(
            onDoubleTap: widget.onToggleFullScreen,
            onTap: touch ? _toggleControls : null,
            // Swipe to the previous / next camera, except while drawing zones.
            onHorizontalDragEnd: touch && !editing && app.cameras.length > 1 ? _onSwipe : null,
            child: ColoredBox(
              color: Colors.black,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Black bands above and below, whatever the window's shape, so the
                  // control bar sits on black instead of covering the picture.
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: _band),
                    child: _framedVideo(shown, grid, hd, hdLive),
                  ),
                  if (!hdLive && !grid.isLive)
                    StreamOverlay(
                      stream: statusSource,
                      onRetry: () => app.retry(widget.cameraId),
                      onSettings: widget.onSettings,
                      onStart: () => app.setStopped(widget.cameraId, false),
                    ),
                  if (app.showStats) Positioned(left: 16, bottom: 16, child: _StatsPanel(stream: shown)),
                  _fade(
                    Align(
                      alignment: Alignment.topCenter,
                      child: SafeArea(
                        bottom: false,
                        child: compact
                            ? _CompactControlBar(
                                app: app,
                                stream: statusSource,
                                hdLive: hdLive,
                                fullScreen: widget.fullScreen,
                                onToggleFullScreen: widget.onToggleFullScreen,
                                onSnapshot: widget.onSnapshot,
                              )
                            : _ControlBar(
                                app: app,
                                stream: statusSource,
                                hdLive: hdLive,
                                audioStream: hd,
                                fullScreen: widget.fullScreen,
                                onToggleFullScreen: widget.onToggleFullScreen,
                                onSnapshot: widget.onSnapshot,
                              ),
                      ),
                    ),
                  ),
                  // Phones swipe between cameras instead.
                  if (app.cameras.length > 1 && !editing && !touch) ...[
                    _fade(
                      Align(
                        alignment: Alignment.centerLeft,
                        child: _SideArrow(left: true, onTap: () => app.focusStep(-1)),
                      ),
                    ),
                    _fade(
                      Align(
                        alignment: Alignment.centerRight,
                        child: _SideArrow(left: false, onTap: () => app.focusStep(1)),
                      ),
                    ),
                  ],
                  if (app.cameraPanel && compact)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      height: MediaQuery.sizeOf(context).height * 0.72,
                      child: _CameraPanel(app: app, cameraId: widget.cameraId, sheet: true),
                    )
                  else if (app.cameraPanel)
                    Positioned(
                      top: _band,
                      right: 0,
                      bottom: 0,
                      child: _CameraPanel(app: app, cameraId: widget.cameraId),
                    ),
                  if (editing)
                    Align(
                      alignment: Alignment.bottomCenter,
                      child: SafeArea(
                        top: false,
                        child: _ZoneEditBar(
                          app: app,
                          cameraId: widget.cameraId,
                          drawKind: _drawKind,
                          onKind: (k) => setState(() => _drawKind = k),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  // The capture boundary hugs the picture (no letterbox bars) so snapshots
  // contain exactly the video as shown, night shader included.
  static const _band = 56.0; // the control bar's height

  Widget _framedVideo(CameraStream shown, CameraStream grid, CameraStream? hd, bool hdLive) {
    // While drawing zones, show the stream the detector watches so its live
    // boxes line up with the picture (the HD stream runs on its own timing).
    final detectorOnHd = widget.app.camera(widget.cameraId).motion.highDetail;
    final showHd = hdLive && !(widget.app.editingZones && !detectorOnHd);
    Widget video = RepaintBoundary(
      key: widget.captureKey,
      child: Stack(
        fit: StackFit.expand,
        children: [
          CameraVideo(stream: grid),
          if (hd != null)
            AnimatedOpacity(
              opacity: showHd ? 1 : 0,
              duration: const Duration(milliseconds: 250),
              child: CameraVideo(stream: hd),
            ),
        ],
      ),
    );
    final w = shown.player.state.width, h = shown.player.state.height;
    if (w != null && h != null && w > 0 && h > 0) {
      final app = widget.app;
      final motion = app.camera(widget.cameraId).motion;
      final showZones = app.editingZones || (motion.enabled && motion.zones.isNotEmpty);
      video = Center(
        child: AspectRatio(
          aspectRatio: w / h,
          // Zones sit outside the capture boundary so they never end up in snapshots.
          child: Stack(
            fit: StackFit.expand,
            children: [
              video,
              if (showZones)
                ZoneLayer(
                  zones: motion.zones,
                  editing: app.editingZones,
                  drawKind: _drawKind,
                  dim: !app.editingZones,
                  onAdd: _addZone,
                  onRemove: _removeZone,
                  preview: app.motionPreview,
                ),
            ],
          ),
        ),
      );
    }
    return video;
  }

  void _addZone(MotionZone z) {
    final app = widget.app;
    final cfg = app.camera(widget.cameraId);
    final wasOff = !cfg.motion.enabled;
    app.updateMotion(cfg.id, cfg.motion.copyWith(zones: [...cfg.motion.zones, z], enabled: true));
    if (wasOff) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(duration: const Duration(seconds: 3), content: Text('Motion detection is on for ${cfg.name}')),
      );
    }
  }

  void _removeZone(MotionZone z) {
    final cfg = widget.app.camera(widget.cameraId);
    widget.app.updateMotion(
      cfg.id,
      cfg.motion.copyWith(
        zones: [
          for (final x in cfg.motion.zones)
            if (x.id != z.id) x,
        ],
      ),
    );
  }

  Widget _fade(Widget child) => IgnorePointer(
    ignoring: !_controlsVisible && !widget.app.editingZones,
    child: AnimatedOpacity(
      opacity: _controlsVisible ? 1 : 0,
      duration: const Duration(milliseconds: 220),
      child: child,
    ),
  );
}

class _ControlBar extends StatelessWidget {
  const _ControlBar({
    required this.app,
    required this.stream,
    required this.hdLive,
    required this.audioStream,
    required this.fullScreen,
    required this.onToggleFullScreen,
    required this.onSnapshot,
  });

  final AppController app;
  final CameraStream stream;
  final bool hdLive;
  final CameraStream? audioStream;
  final bool fullScreen;
  final VoidCallback onToggleFullScreen;
  final VoidCallback onSnapshot;

  @override
  Widget build(BuildContext context) {
    final cfg = stream.config;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 28),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.black.withValues(alpha: 0.72), Colors.transparent],
        ),
      ),
      child: Row(
        children: [
          TextButton.icon(
            onPressed: app.closeFocus,
            style: TextButton.styleFrom(foregroundColor: AppColors.text),
            icon: const Icon(Icons.grid_view_rounded, size: 18),
            label: const Text('All cameras'),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              cfg.name,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppColors.text, fontSize: 15, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 10),
          StatusPill(stream: stream),
          const SizedBox(width: 6),
          _Badge(label: hdLive || app.gridHd(cfg) ? 'HD' : 'SD', highlight: hdLive || app.gridHd(cfg)),
          MotionBadge(event: app.eventFor(cfg.id)),
          const Spacer(),
          _NightControls(app: app, stream: stream),
          const SizedBox(width: 8),
          _BarButton(
            tooltip: app.soundOn ? 'Mute (M)' : 'Sound on (M)',
            icon: app.soundOn ? Icons.volume_up_rounded : Icons.volume_off_rounded,
            active: app.soundOn,
            onPressed: app.toggleSound,
          ),
          if (app.soundOn) _VolumeSlider(key: ValueKey('volume-${cfg.id}'), app: app, cameraId: cfg.id),
          _BarButton(
            tooltip: 'Motion zones (Z)',
            icon: Icons.highlight_alt_rounded,
            active: app.editingZones || cfg.motion.enabled,
            onPressed: app.toggleZoneEditing,
          ),
          _BarButton(tooltip: 'Save snapshot (S)', icon: Icons.photo_camera_outlined, onPressed: onSnapshot),
          _BarButton(
            tooltip: 'Stream info (I)',
            icon: Icons.info_outline_rounded,
            active: app.showStats,
            onPressed: app.toggleStats,
          ),
          _BarButton(
            tooltip: 'Camera settings',
            icon: Icons.tune_rounded,
            active: app.cameraPanel,
            onPressed: app.toggleCameraPanel,
          ),
          _BarButton(
            tooltip: fullScreen ? 'Exit full screen (F)' : 'Full screen (F)',
            icon: fullScreen ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded,
            onPressed: onToggleFullScreen,
          ),
        ],
      ),
    );
  }
}

// Phones: Back, name and status, sound and settings; everything else under ⋮.
class _CompactControlBar extends StatelessWidget {
  const _CompactControlBar({
    required this.app,
    required this.stream,
    required this.hdLive,
    required this.fullScreen,
    required this.onToggleFullScreen,
    required this.onSnapshot,
  });

  final AppController app;
  final CameraStream stream;
  final bool hdLive;
  final bool fullScreen;
  final VoidCallback onToggleFullScreen;
  final VoidCallback onSnapshot;

  @override
  Widget build(BuildContext context) {
    final cfg = stream.config;
    final hd = hdLive || app.gridHd(cfg);
    return Container(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.black.withValues(alpha: 0.72), Colors.transparent],
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'All cameras',
                onPressed: app.closeFocus,
                color: AppColors.text,
                icon: const Icon(Icons.arrow_back_rounded),
              ),
              // Name over the status line, so a long name or a MOTION badge can't push the
              // buttons off a narrow phone.
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      cfg.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: AppColors.text, fontSize: 15, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 3),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          StatusPill(stream: stream),
                          const SizedBox(width: 6),
                          _Badge(label: hd ? 'HD' : 'SD', highlight: hd),
                          MotionBadge(event: app.eventFor(cfg.id)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              _BarButton(
                tooltip: app.soundOn ? 'Mute' : 'Sound on',
                icon: app.soundOn ? Icons.volume_up_rounded : Icons.volume_off_rounded,
                active: app.soundOn,
                onPressed: app.toggleSound,
              ),
              _BarButton(
                tooltip: 'Camera settings',
                icon: Icons.tune_rounded,
                active: app.cameraPanel,
                onPressed: app.toggleCameraPanel,
              ),
              _MoreMenu(
                app: app,
                stream: stream,
                fullScreen: fullScreen,
                onToggleFullScreen: onToggleFullScreen,
                onSnapshot: onSnapshot,
              ),
            ],
          ),
          if (app.soundOn)
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                const Icon(Icons.volume_down_rounded, size: 18, color: AppColors.textDim),
                _VolumeSlider(key: ValueKey('volume-${cfg.id}'), app: app, cameraId: cfg.id, width: 200),
                const SizedBox(width: 8),
              ],
            ),
        ],
      ),
    );
  }
}

class _MoreMenu extends StatelessWidget {
  const _MoreMenu({
    required this.app,
    required this.stream,
    required this.fullScreen,
    required this.onToggleFullScreen,
    required this.onSnapshot,
  });

  final AppController app;
  final CameraStream stream;
  final bool fullScreen;
  final VoidCallback onToggleFullScreen;
  final VoidCallback onSnapshot;

  @override
  Widget build(BuildContext context) {
    final cfg = stream.config;
    PopupMenuItem<VoidCallback> item(IconData icon, String label, VoidCallback action, {bool on = false}) =>
        PopupMenuItem(
          value: action,
          child: Row(
            children: [
              Icon(icon, size: 20, color: on ? AppColors.accent : AppColors.textDim),
              const SizedBox(width: 12),
              Expanded(child: Text(label)),
              if (on) const Icon(Icons.check_rounded, size: 18, color: AppColors.accent),
            ],
          ),
        );
    return PopupMenuButton<VoidCallback>(
      tooltip: 'More',
      color: AppColors.surfaceHigh,
      icon: const Icon(Icons.more_vert_rounded, color: AppColors.text),
      onSelected: (action) => action(),
      itemBuilder: (_) => [
        for (final m in NightMode.values)
          item(
            Icons.nightlight_round,
            'Night filter: ${m.label}',
            () => app.updateCamera(cfg.copyWith(nightMode: m)),
            on: cfg.nightMode == m,
          ),
        const PopupMenuDivider(),
        for (final p in NightPreset.values)
          item(
            Icons.tonality_rounded,
            'Strength: ${p.label}',
            () => app.updateCamera(cfg.copyWith(nightPreset: p)),
            on: cfg.nightPreset == p,
          ),
        const PopupMenuDivider(),
        item(
          Icons.highlight_alt_rounded,
          'Motion zones',
          app.toggleZoneEditing,
          on: app.editingZones || cfg.motion.enabled,
        ),
        item(Icons.photo_camera_outlined, 'Save snapshot', onSnapshot),
        item(Icons.info_outline_rounded, 'Stream info', app.toggleStats, on: app.showStats),
        item(
          fullScreen ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded,
          fullScreen ? 'Exit full screen' : 'Full screen',
          onToggleFullScreen,
        ),
      ],
    );
  }
}

class _VolumeSlider extends StatefulWidget {
  const _VolumeSlider({super.key, required this.app, required this.cameraId, this.width = 110});
  final AppController app;
  final String cameraId;
  final double width;

  @override
  State<_VolumeSlider> createState() => _VolumeSliderState();
}

class _VolumeSliderState extends State<_VolumeSlider> {
  late double _value = widget.app.camera(widget.cameraId).volume.toDouble();

  @override
  Widget build(BuildContext context) {
    // A fixed height: Slider grows to all the height it's allowed, which stretched the
    // whole top bar to the window's height and pushed it to the middle.
    return SizedBox(
      width: widget.width,
      height: 32,
      child: SliderTheme(
        data: SliderTheme.of(context).copyWith(
          trackHeight: 3,
          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
          overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
          activeTrackColor: AppColors.accent,
          inactiveTrackColor: AppColors.border,
          thumbColor: AppColors.accent,
        ),
        child: Slider(
          value: _value,
          max: 100,
          semanticFormatterCallback: (v) => 'Volume ${v.round()}%',
          onChanged: (v) {
            setState(() => _value = v);
            widget.app.previewVolume(v.round());
          },
          onChangeEnd: (v) => widget.app.saveVolume(widget.cameraId, v.round()),
        ),
      ),
    );
  }
}

// This camera's settings beside the picture; changes apply while you watch.
class _CameraPanel extends StatelessWidget {
  const _CameraPanel({required this.app, required this.cameraId, this.sheet = false});
  final AppController app;
  final String cameraId;
  final bool sheet; // phones: a sheet over the lower part of the screen

  @override
  Widget build(BuildContext context) {
    final cams = app.cameras;
    final index = cams.indexWhere((c) => c.id == cameraId);
    if (index < 0) return const SizedBox.shrink();
    final width = sheet ? null : math.min(560.0, MediaQuery.sizeOf(context).width * 0.5);
    return Container(
      width: width,
      decoration: sheet
          ? const BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
              border: Border(top: BorderSide(color: AppColors.border)),
              boxShadow: [BoxShadow(color: Colors.black54, blurRadius: 24)],
            )
          : const BoxDecoration(
              color: AppColors.background,
              border: Border(left: BorderSide(color: AppColors.border)),
              boxShadow: [BoxShadow(color: Colors.black54, blurRadius: 24)],
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 8, 4),
            child: Row(
              children: [
                const Text(
                  'Camera settings',
                  style: TextStyle(color: AppColors.text, fontSize: 15, fontWeight: FontWeight.w600),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Close (Esc)',
                  iconSize: 20,
                  color: AppColors.textDim,
                  onPressed: app.toggleCameraPanel,
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(12, 0, 12, 24 + (sheet ? MediaQuery.paddingOf(context).bottom : 0)),
              child: CameraSettingsCard(
                key: ValueKey('panel-$cameraId'),
                app: app,
                config: cams[index],
                index: index,
                count: cams.length,
                inPanel: true,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ZoneEditBar extends StatelessWidget {
  const _ZoneEditBar({required this.app, required this.cameraId, required this.drawKind, required this.onKind});
  final AppController app;
  final String cameraId;
  final ZoneKind drawKind;
  final ValueChanged<ZoneKind> onKind;

  @override
  Widget build(BuildContext context) {
    final cfg = app.camera(cameraId);
    final motion = cfg.motion;
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Wrap(
        spacing: 14,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.center,
        children: [
          const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.highlight_alt_rounded, size: 18, color: AppColors.accent),
              SizedBox(width: 6),
              Text(
                'Draw zones',
                style: TextStyle(color: AppColors.text, fontWeight: FontWeight.w600),
              ),
            ],
          ),
          SegmentedButton<ZoneKind>(
            showSelectedIcon: false,
            segments: [
              for (final k in ZoneKind.values)
                ButtonSegment(
                  value: k,
                  tooltip: k.hint,
                  icon: Icon(k == ZoneKind.area ? Icons.crop_square_rounded : Icons.swap_horiz_rounded, size: 16),
                  label: Text(k.label),
                ),
            ],
            selected: {drawKind},
            onSelectionChanged: (s) => onKind(s.first),
          ),
          Text(
            '${drawKind.hint}. Drag on the picture.',
            style: const TextStyle(color: AppColors.textDim, fontSize: 12.5),
          ),
          if (motion.enabled)
            const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.crop_din_rounded, size: 14, color: AppColors.error),
                SizedBox(width: 4),
                Text('= what the detector sees moving now', style: TextStyle(color: AppColors.textDim, fontSize: 12.5)),
              ],
            ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Detection', style: TextStyle(color: AppColors.text, fontSize: 13)),
              const SizedBox(width: 6),
              Switch(
                value: motion.enabled,
                onChanged: (v) => app.updateMotion(cameraId, motion.copyWith(enabled: v)),
              ),
            ],
          ),
          if (motion.zones.isNotEmpty)
            TextButton(
              onPressed: () => app.updateMotion(cameraId, motion.copyWith(zones: const [])),
              child: const Text('Clear all'),
            ),
          FilledButton(onPressed: app.toggleZoneEditing, child: const Text('Done')),
        ],
      ),
    );
  }
}

class _NightControls extends StatelessWidget {
  const _NightControls({required this.app, required this.stream});
  final AppController app;
  final CameraStream stream;

  @override
  Widget build(BuildContext context) {
    final cfg = stream.config;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.nightlight_round, size: 16, color: stream.nightActive ? AppColors.night : AppColors.textDim),
        const SizedBox(width: 8),
        SegmentedButton<NightMode>(
          showSelectedIcon: false,
          segments: [for (final m in NightMode.values) ButtonSegment(value: m, label: Text(m.label))],
          selected: {cfg.nightMode},
          onSelectionChanged: (s) => app.updateCamera(cfg.copyWith(nightMode: s.first)),
        ),
        const SizedBox(width: 6),
        PopupMenuButton<NightPreset>(
          tooltip: 'Filter strength',
          initialValue: cfg.nightPreset,
          color: AppColors.surfaceHigh,
          onSelected: (p) => app.updateCamera(cfg.copyWith(nightPreset: p)),
          itemBuilder: (_) => [for (final p in NightPreset.values) PopupMenuItem(value: p, child: Text(p.label))],
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              border: Border.all(color: AppColors.border),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(cfg.nightPreset.label, style: const TextStyle(color: AppColors.text, fontSize: 13)),
                const Icon(Icons.expand_more_rounded, size: 16, color: AppColors.textDim),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _BarButton extends StatelessWidget {
  const _BarButton({required this.tooltip, required this.icon, required this.onPressed, this.active = false});
  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      iconSize: 20,
      color: active ? AppColors.accent : AppColors.text,
      icon: Icon(icon),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.label, required this.highlight});
  final String label;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: highlight ? AppColors.accent : AppColors.textDim),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: highlight ? AppColors.accent : AppColors.textDim,
          fontSize: 10,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
        ),
      ),
    );
  }
}

class _SideArrow extends StatelessWidget {
  const _SideArrow({required this.left, required this.onTap});
  final bool left;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: IconButton.filled(
        tooltip: left ? 'Previous camera (←)' : 'Next camera (→)',
        style: IconButton.styleFrom(
          backgroundColor: Colors.black.withValues(alpha: 0.45),
          foregroundColor: AppColors.text,
        ),
        onPressed: onTap,
        icon: Icon(left ? Icons.chevron_left_rounded : Icons.chevron_right_rounded),
      ),
    );
  }
}

class _StatsPanel extends StatefulWidget {
  const _StatsPanel({required this.stream});
  final CameraStream stream;

  @override
  State<_StatsPanel> createState() => _StatsPanelState();
}

class _StatsPanelState extends State<_StatsPanel> {
  StreamStats? _stats;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    final s = await widget.stream.stats();
    if (mounted) setState(() => _stats = s);
  }

  @override
  Widget build(BuildContext context) {
    final s = _stats;
    final cfg = widget.stream.config;
    final rows = <(String, String)>[
      ('Source', widget.stream.source == StreamSource.cloud ? 'EZVIZ cloud' : 'Direct (this Wi-Fi)'),
      ('Stream', widget.stream.hd ? 'Main (HD)' : 'Sub (SD)'),
      ('Resolution', s?.width != null ? '${s!.width} × ${s.height}' : '—'),
      ('Frame rate', s?.fps != null ? '${s!.fps!.toStringAsFixed(1)} fps' : '—'),
      ('Bitrate', (s?.bitrateKbps ?? 0) > 0 ? '${s!.bitrateKbps!.round()} kbps' : '—'),
      ('Decoder', s?.decoder ?? 'software'),
      ('Night filter', widget.stream.nightActive ? cfg.nightPreset.label : 'off'),
      ('Address', widget.stream.source == StreamSource.cloud ? cfg.serial : cfg.host),
    ];
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.7), borderRadius: BorderRadius.circular(10)),
      child: DefaultTextStyle(
        style: const TextStyle(fontSize: 12, color: AppColors.text, fontFeatures: [FontFeature.tabularFigures()]),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (k, v) in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 1.5),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 92,
                      child: Text(k, style: const TextStyle(color: AppColors.textDim)),
                    ),
                    Text(v),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
