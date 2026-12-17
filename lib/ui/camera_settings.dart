import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/camera_brand.dart';
import '../core/camera_config.dart';
import '../core/motion.dart';
import '../core/night_filter.dart';
import '../core/sound.dart';
import '../services/app_folders.dart';
import '../services/platform.dart';
import '../services/camera_finder.dart';
import '../services/rtsp_probe.dart';
import '../state/app_controller.dart';
import 'theme.dart';

// One camera's settings, shared by the Settings screen and the panel in full view.
class SettingsCard extends StatelessWidget {
  const SettingsCard({super.key, required this.title, this.subtitle, required this.children, this.trailing});
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    // A Material (not a decorated box) so the list tiles inside paint correctly.
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Material(
        color: AppColors.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: AppColors.border),
        ),
        child: LayoutBuilder(
          builder: (context, box) {
            // Phones: buttons go under the title instead of beside it.
            final narrow = box.maxWidth < 520;
            final heading = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(color: AppColors.text, fontSize: 15, fontWeight: FontWeight.w600),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 3),
                  Text(subtitle!, style: const TextStyle(color: AppColors.textDim, fontSize: 12.5)),
                ],
              ],
            );
            return Padding(
              padding: EdgeInsets.all(narrow ? 14 : 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (narrow) ...[
                    heading,
                    if (trailing != null) ...[
                      const SizedBox(height: 10),
                      SingleChildScrollView(scrollDirection: Axis.horizontal, child: trailing),
                    ],
                  ] else
                    Row(
                      children: [
                        Expanded(child: heading),
                        ?trailing,
                      ],
                    ),
                  const SizedBox(height: 14),
                  ...children,
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      text,
      style: const TextStyle(color: AppColors.textDim, fontSize: 12, fontWeight: FontWeight.w500),
    ),
  );
}

class ResultLine extends StatelessWidget {
  const ResultLine({super.key, required this.ok, required this.text});
  final bool? ok;
  final String text;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (ok) {
      true => (Icons.check_circle_rounded, AppColors.live),
      false => (Icons.error_rounded, AppColors.error),
      null => (Icons.info_rounded, AppColors.warn),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, style: const TextStyle(color: AppColors.text, fontSize: 13)),
          ),
        ],
      ),
    );
  }
}

// ── Cameras ──

class CameraSettingsCard extends StatefulWidget {
  const CameraSettingsCard({
    super.key,
    required this.app,
    required this.config,
    required this.index,
    required this.count,
    this.inPanel = false,
  });
  final AppController app;
  final CameraConfig config;
  final int index;
  final int count;
  final bool inPanel; // in the full-view panel: no reorder or remove

  @override
  State<CameraSettingsCard> createState() => _CameraSettingsCardState();
}

class _CameraSettingsCardState extends State<CameraSettingsCard> {
  late final _name = TextEditingController(text: widget.config.name);
  late final _host = TextEditingController(text: widget.config.host);
  late final _code = TextEditingController(text: widget.config.code);
  late final _port = TextEditingController(text: '${widget.config.port}');
  late final _user = TextEditingController(text: widget.config.username);
  late final _main = TextEditingController(text: widget.config.mainPath);
  late final _sub = TextEditingController(text: widget.config.subPath);
  late final _mainUrl = TextEditingController(text: widget.config.mainUrl);
  late final _subUrl = TextEditingController(text: widget.config.subUrl);
  late final _serial = TextEditingController(text: widget.config.serial);
  late final _fields = [_name, _host, _code, _port, _user, _main, _sub, _mainUrl, _subUrl, _serial];

  bool _showCode = false;
  bool _testing = false;
  ProbeStatus? _testResult;
  (bool, String)? _testNote; // a search result instead of a single check: (ok, text)

  CameraBrand get _brand => widget.config.brand;

  @override
  void initState() {
    super.initState();
    for (final f in _fields) {
      f.addListener(_onEdit);
    }
  }

  @override
  void didUpdateWidget(covariant CameraSettingsCard old) {
    super.didUpdateWidget(old);
    final o = old.config, n = widget.config;
    // Camera search can move a camera to a new address; reflect it unless the user is editing that field.
    void sync(TextEditingController c, String before, String after) {
      if (before != after && c.text == before) c.text = after;
    }

    sync(_host, o.host, n.host);
    sync(_port, '${o.port}', '${n.port}');
    if (o.brand != n.brand) {
      _user.text = n.username;
      _main.text = n.mainPath;
      _sub.text = n.subPath;
    }
  }

  @override
  void dispose() {
    for (final f in _fields) {
      f.dispose();
    }
    super.dispose();
  }

  void _onEdit() => setState(() {
    _testResult = null;
    _testNote = null;
  });

  CameraConfig get _draft {
    final b = _brand;
    String or(String v, String fallback) => v.trim().isEmpty ? fallback : v.trim();
    return widget.config.copyWith(
      name: or(_name.text, widget.config.name),
      host: _host.text.trim(),
      code: b.upperCasePassword ? _code.text.trim().toUpperCase() : _code.text,
      port: int.tryParse(_port.text.trim()) ?? 554,
      username: b == CameraBrand.ezviz ? or(_user.text, 'admin') : _user.text.trim(),
      mainPath: or(_main.text, b.mainPath),
      subPath: or(_sub.text, b.subPath),
      mainUrl: _mainUrl.text.trim(),
      subUrl: _subUrl.text.trim(),
      serial: _serial.text.trim().toUpperCase(),
    );
  }

  bool get _dirty {
    final d = _draft, c = widget.config;
    return d.name != c.name || !d.sameStreamAs(c);
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    await widget.app.updateCamera(_draft);
    if (mounted) setState(() {});
  }

  Future<void> _test() async {
    final draft = _draft;
    // EZVIZ without an address: look for the camera by its code, as Save would.
    if (draft.locatable && draft.host.isEmpty) {
      setState(() {
        _testing = true;
        _testResult = null;
        _testNote = null;
      });
      final cameras = [for (final c in widget.app.cameras) c.id == draft.id ? draft : c];
      if (!cameras.any((c) => c.id == draft.id)) cameras.add(draft);
      final report = await CameraFinder.locate(cameras, only: draft.id);
      if (!mounted) return;
      final ip = report.matched[draft.id];
      final refused = report.refusedBy[draft.id] ?? const [];
      if (ip != null) _host.text = ip;
      final learned = report.serials[draft.id];
      if (learned != null && _serial.text.trim().isEmpty) _serial.text = learned;
      setState(() {
        _testing = false;
        _testNote = ip != null
            ? (true, 'Connected: found at $ip. Click Save.')
            : refused.isNotEmpty
            ? (false, refusedMessage(draft, refused, report.seen))
            : report.elsewhere.contains(draft.id)
            ? (false, '${draft.name} isn\'t on this Wi-Fi. It plays through EZVIZ cloud when you\'re elsewhere.')
            : (false, 'No EZVIZ camera answered on this network. Check it\'s on this Wi-Fi with RTSP on.');
      });
      return;
    }
    if (!draft.hasLocal) {
      setState(() => _testResult = ProbeStatus.unreachable);
      return;
    }
    setState(() => _testing = true);
    final result = await RtspProbe.check(draft);
    if (mounted) {
      setState(() {
        _testing = false;
        _testResult = result;
      });
    }
  }

  Future<void> _remove() async {
    final cfg = widget.config;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text('Remove ${cfg.name}?'),
        content: const Text(
          'Its settings and zones are removed from Home Cams. Saved pictures stay in your Pictures folder.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok == true) await widget.app.removeCamera(cfg.id);
  }

  Widget _field(String label, TextEditingController c, {String hint = '', bool secret = false, bool upper = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FieldLabel(label),
        TextField(
          controller: c,
          obscureText: secret && !_showCode,
          autocorrect: false,
          inputFormatters: upper ? [UpperCaseFormatter()] : null,
          decoration: InputDecoration(
            hintText: hint.isEmpty ? null : hint,
            suffixIcon: secret
                ? IconButton(
                    tooltip: _showCode ? 'Hide' : 'Show',
                    iconSize: 18,
                    onPressed: () => setState(() => _showCode = !_showCode),
                    icon: Icon(_showCode ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                  )
                : null,
          ),
        ),
      ],
    );
  }

  static const _gap = SizedBox(height: 12);

  String get _hostHint => _brand == CameraBrand.ezviz ? 'Found automatically' : '192.168.1.50';

  // Fields side by side: a width, or null to share what's left.
  Widget _row(List<(Widget, double?)> fields) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final (i, (w, width)) in fields.indexed) ...[
        if (i > 0) const SizedBox(width: 12),
        if (width == null) Expanded(child: w) else SizedBox(width: width, child: w),
      ],
    ],
  );

  @override
  Widget build(BuildContext context) {
    final cfg = widget.config;
    final app = widget.app;
    final b = _brand;
    final password = _field(b.passwordLabel, _code, hint: b.passwordHint, secret: true, upper: b.upperCasePassword);
    final user = _field('Username', _user, hint: b.userHint);

    return SettingsCard(
      title: cfg.name,
      subtitle: cfg.stopped
          ? 'Stopped: no connection until you start it'
          : (cfg.serial.isEmpty ? null : 'Serial ${cfg.serial}'),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          PopupMenuButton<CameraBrand>(
            tooltip: 'Camera brand',
            color: AppColors.surfaceHigh,
            initialValue: b,
            onSelected: (nb) => app.updateCamera(cfg.withBrand(nb)),
            itemBuilder: (_) => [for (final x in CameraBrand.values) PopupMenuItem(value: x, child: Text(x.label))],
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                border: Border.all(color: AppColors.border),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(b.label.split(' (').first, style: const TextStyle(color: AppColors.text, fontSize: 12.5)),
                  const Icon(Icons.expand_more_rounded, size: 16, color: AppColors.textDim),
                ],
              ),
            ),
          ),
          IconButton(
            tooltip: cfg.stopped ? 'Start camera (P)' : 'Stop camera (P)',
            iconSize: 18,
            color: cfg.stopped ? AppColors.warn : null,
            onPressed: () => app.setStopped(cfg.id, !cfg.stopped),
            icon: Icon(cfg.stopped ? Icons.play_arrow_rounded : Icons.pause_rounded),
          ),
          if (!widget.inPanel) ...[
            IconButton(
              tooltip: 'Move up',
              iconSize: 18,
              onPressed: widget.index > 0 ? () => app.moveCamera(cfg.id, -1) : null,
              icon: const Icon(Icons.arrow_upward_rounded),
            ),
            IconButton(
              tooltip: 'Move down',
              iconSize: 18,
              onPressed: widget.index < widget.count - 1 ? () => app.moveCamera(cfg.id, 1) : null,
              icon: const Icon(Icons.arrow_downward_rounded),
            ),
            IconButton(
              tooltip: 'Remove camera',
              iconSize: 18,
              onPressed: _remove,
              icon: const Icon(Icons.delete_outline_rounded),
            ),
          ],
        ],
      ),
      children: [
        LayoutBuilder(
          builder: (context, box) {
            // Same breakpoint as the buttons below: on a phone, fields that sit side by
            // side on a desktop would be squeezed to a sliver.
            final narrow = box.maxWidth < 460;
            final port = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const FieldLabel('Port'),
                TextField(controller: _port, inputFormatters: [FilteringTextInputFormatter.digitsOnly]),
              ],
            );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: b.usesUrls
                  ? [
                      if (narrow) ...[
                        _field('Name', _name),
                        _gap,
                        _field('HD stream address', _mainUrl, hint: 'rtsp://192.168.1.50:554/stream1'),
                        _gap,
                        _field('Grid stream address (optional)', _subUrl, hint: 'Smaller stream for the grid'),
                        _gap,
                        _row([(user, null), (password, null)]),
                      ] else ...[
                        _row([
                          (_field('Name', _name), 200),
                          (_field('HD stream address', _mainUrl, hint: 'rtsp://192.168.1.50:554/stream1'), null),
                        ]),
                        _gap,
                        _row([
                          (
                            _field('Grid stream address (optional)', _subUrl, hint: 'Smaller stream for the grid'),
                            null,
                          ),
                          (user, 150),
                          (password, 170),
                        ]),
                      ],
                    ]
                  : [
                      if (narrow) ...[
                        _row([(_field('Name', _name), null), (_field('IP address', _host, hint: _hostHint), null)]),
                        _gap,
                        _row([if (b != CameraBrand.ezviz) (user, null), (password, null)]),
                      ] else
                        _row([
                          (_field('Name', _name), null),
                          (_field('IP address', _host, hint: _hostHint), null),
                          if (b != CameraBrand.ezviz) (user, null),
                          (password, null),
                        ]),
                      Theme(
                        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                        child: ExpansionTile(
                          tilePadding: EdgeInsets.zero,
                          childrenPadding: const EdgeInsets.only(bottom: 8),
                          dense: true,
                          title: const Text('Advanced', style: TextStyle(color: AppColors.textDim, fontSize: 13)),
                          children: [
                            if (narrow) ...[
                              _row([(port, 90), if (b == CameraBrand.ezviz) (user, null)]),
                              _gap,
                              _row([(_field('HD stream path', _main), null), (_field('Grid stream path', _sub), null)]),
                            ] else
                              _row([
                                (port, 90),
                                if (b == CameraBrand.ezviz) (user, 120),
                                (_field('HD stream path', _main), null),
                                (_field('Grid stream path', _sub), null),
                              ]),
                            if (b.cloud) ...[
                              _gap,
                              Align(
                                alignment: Alignment.centerLeft,
                                child: SizedBox(
                                  width: 222,
                                  child: _field('Serial number (for EZVIZ cloud)', _serial, upper: true),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
            );
          },
        ),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, box) {
            final note = _testNote != null
                ? ResultLine(ok: _testNote!.$1, text: _testNote!.$2)
                : _testResult == null
                ? null
                : ResultLine(
                    ok: _testResult == ProbeStatus.ok ? true : (_testResult == ProbeStatus.rtspOff ? null : false),
                    text: _testResult == ProbeStatus.unreachable && !_draft.hasLocal
                        ? (b.usesUrls ? 'Enter the stream address first.' : 'Enter the IP address and password first.')
                        : _testResult!.messageFor(b),
                  );
            final wide = box.maxWidth >= 460;
            final test = OutlinedButton.icon(
              onPressed: _testing ? null : _test,
              icon: _testing
                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 1.8))
                  : const Icon(Icons.network_check_rounded, size: 18),
              label: const Text('Test connection'),
            );
            final guide = wide
                ? TextButton.icon(
                    onPressed: () => AppFolders.openUrl(b.guideUrl),
                    icon: const Icon(Icons.menu_book_outlined, size: 16),
                    label: const Text('Setup guide'),
                  )
                : IconButton(
                    tooltip: 'Setup guide',
                    onPressed: () => AppFolders.openUrl(b.guideUrl),
                    icon: const Icon(Icons.menu_book_outlined, size: 18),
                  );
            final save = FilledButton(onPressed: _dirty ? _save : null, child: const Text('Save'));
            if (wide) {
              return Row(
                children: [
                  test,
                  const SizedBox(width: 4),
                  guide,
                  const SizedBox(width: 8),
                  if (note != null) Expanded(child: note) else const Spacer(),
                  save,
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [test, guide, const Spacer(), save]),
                if (note != null) Padding(padding: const EdgeInsets.only(top: 6), child: note),
              ],
            );
          },
        ),
        const Divider(height: 28),
        // Wraps onto two lines in the narrow full-view panel.
        Wrap(
          spacing: 16,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.nightlight_round, size: 16, color: AppColors.night),
                    SizedBox(width: 8),
                    Text('Night filter', style: TextStyle(color: AppColors.text, fontSize: 13)),
                  ],
                ),
                SegmentedButton<NightMode>(
                  showSelectedIcon: false,
                  segments: [for (final m in NightMode.values) ButtonSegment(value: m, label: Text(m.label))],
                  selected: {cfg.nightMode},
                  onSelectionChanged: (s) => app.updateCamera(cfg.copyWith(nightMode: s.first)),
                ),
              ],
            ),
            Wrap(
              spacing: 12,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text('Strength', style: TextStyle(color: AppColors.text, fontSize: 13)),
                SegmentedButton<NightPreset>(
                  showSelectedIcon: false,
                  segments: [for (final p in NightPreset.values) ButtonSegment(value: p, label: Text(p.label))],
                  selected: {cfg.nightPreset},
                  onSelectionChanged: (s) => app.updateCamera(cfg.copyWith(nightPreset: s.first)),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 6),
        const Text(
          'Auto turns the filter on when the camera switches to black & white night vision, and off at sunrise.',
          style: TextStyle(color: AppColors.textDim, fontSize: 12),
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          value: cfg.hdInGrid,
          onChanged: (v) => app.updateCamera(cfg.copyWith(hdInGrid: v)),
          title: const Text('Use HD in the grid', style: TextStyle(color: AppColors.text, fontSize: 13)),
          subtitle: Text(
            app.hdPaused(cfg.id)
                ? 'HD kept dropping, so the grid shows the smaller stream until ${_clock(app.hdPausedUntil(cfg.id)!)}. '
                      'Switch this off and on to try HD again now. A weak Wi-Fi link to the camera, or other HD '
                      'viewers, usually cause this.'
                : 'Sharper tiles, but more network and CPU. Full view is always HD.',
            style: TextStyle(color: app.hdPaused(cfg.id) ? AppColors.warn : AppColors.textDim, fontSize: 12),
          ),
        ),
        if (b.cloud)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            value: cfg.cloudFallback,
            onChanged: (v) => app.updateCamera(cfg.copyWith(cloudFallback: v)),
            title: const Text(
              'Watch through EZVIZ cloud when not on this Wi-Fi',
              style: TextStyle(color: AppColors.text, fontSize: 13),
            ),
            subtitle: Text(
              !app.prefs.cloudReady
                  ? 'Add EZVIZ cloud keys below to use this.'
                  : cfg.serial.isEmpty
                  ? 'Needs the camera\'s serial number (Advanced).'
                  : 'Only used when the camera can\'t be reached directly. Direct is faster and has no time limits.',
              style: const TextStyle(color: AppColors.textDim, fontSize: 12),
            ),
          ),
        const Divider(height: 28),
        _MotionSection(app: app, config: cfg),
        const Divider(height: 20, color: AppColors.border),
        _SoundSection(app: app, config: cfg),
      ],
    );
  }
}

class _MotionSection extends StatelessWidget {
  const _MotionSection({required this.app, required this.config});
  final AppController app;
  final CameraConfig config;

  @override
  Widget build(BuildContext context) {
    final m = config.motion;
    void set(MotionSettings next) => app.updateMotion(config.id, next);
    final zones = m.zones.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          value: m.enabled,
          onChanged: (v) => set(m.copyWith(enabled: v)),
          secondary: const Icon(Icons.motion_photos_on_rounded, color: Color(0xFFFF9A3C), size: 20),
          title: const Text('Motion detection', style: TextStyle(color: AppColors.text, fontSize: 13)),
          subtitle: Text(
            zones == 0
                ? 'No zones yet, so the whole picture is watched. Open the camera and press Z to draw zones.'
                : '$zones zone${zones == 1 ? '' : 's'}. Edit them in full view with Z. A picture is saved each time something moves.',
            style: const TextStyle(color: AppColors.textDim, fontSize: 12),
          ),
        ),
        if (m.enabled) ...[
          const SizedBox(height: 4),
          Row(
            children: [
              const SizedBox(width: 4),
              const Text('Sensitivity', style: TextStyle(color: AppColors.text, fontSize: 13)),
              const SizedBox(width: 12),
              SegmentedButton<MotionSensitivity>(
                showSelectedIcon: false,
                segments: [for (final v in MotionSensitivity.values) ButtonSegment(value: v, label: Text(v.label))],
                selected: {m.sensitivity},
                onSelectionChanged: (v) => set(m.copyWith(sensitivity: v.first)),
              ),
              const SizedBox(width: 12),
              const Flexible(
                child: Text(
                  'High catches small, far-away movement but also more leaves and bugs.',
                  style: TextStyle(color: AppColors.textDim, fontSize: 12),
                ),
              ),
            ],
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            value: m.onlyPeople,
            onChanged: (v) => set(m.copyWith(onlyPeople: v)),
            title: const Text('Only save when a person is seen', style: TextStyle(color: AppColors.text, fontSize: 13)),
            subtitle: Text(
              'Uses ${PlatformInfo.hasVision ? 'the ${PlatformInfo.device}\'s built-in' : 'an on-device'} person detector '
              'to skip leaves, insects and rain. Off = every movement is saved, and people are labelled PERSON.',
              style: TextStyle(color: AppColors.textDim, fontSize: 12),
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            value: m.highDetail,
            onChanged: (v) => set(m.copyWith(highDetail: v)),
            title: const Text(
              'High detail (watch the HD stream)',
              style: TextStyle(color: AppColors.text, fontSize: 13),
            ),
            subtitle: const Text(
              'Better for small or far-away people, such as heads behind a wall, and saves sharper pictures. Uses more data and CPU.',
              style: TextStyle(color: AppColors.textDim, fontSize: 12),
            ),
          ),
        ],
      ],
    );
  }
}

class _SoundSection extends StatelessWidget {
  const _SoundSection({required this.app, required this.config});
  final AppController app;
  final CameraConfig config;

  @override
  Widget build(BuildContext context) {
    final snd = config.sound;
    void set(SoundSettings next) => app.updateCamera(config.copyWith(sound: next));
    final listening = app.soundListening(config.id);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          value: snd.enabled,
          onChanged: (v) => set(snd.copyWith(enabled: v)),
          secondary: const Icon(Icons.graphic_eq_rounded, color: AppColors.error, size: 20),
          title: const Text('Sound detection', style: TextStyle(color: AppColors.text, fontSize: 13)),
          subtitle: Text(
            !snd.enabled
                ? 'Shows SOUND on the camera when something is clearly louder than its usual background, '
                      'like a shout, a bang or a dog barking. Only loudness is measured; no sound is recorded.'
                : listening
                ? 'Listening now.'
                : 'Starts listening a few seconds after the camera starts playing.',
            style: TextStyle(color: snd.enabled && listening ? AppColors.live : AppColors.textDim, fontSize: 12),
          ),
        ),
        if (snd.enabled) ...[
          const SizedBox(height: 4),
          Row(
            children: [
              const SizedBox(width: 4),
              const Text('Sensitivity', style: TextStyle(color: AppColors.text, fontSize: 13)),
              const SizedBox(width: 12),
              SegmentedButton<SoundSensitivity>(
                showSelectedIcon: false,
                segments: [for (final v in SoundSensitivity.values) ButtonSegment(value: v, label: Text(v.label))],
                selected: {snd.sensitivity},
                onSelectionChanged: (v) => set(snd.copyWith(sensitivity: v.first)),
              ),
              const SizedBox(width: 12),
              const Flexible(
                child: Text(
                  'High also catches quieter sounds, such as talking nearby.',
                  style: TextStyle(color: AppColors.textDim, fontSize: 12),
                ),
              ),
            ],
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            value: snd.savePictures,
            onChanged: (v) => set(snd.copyWith(savePictures: v)),
            title: const Text(
              'Save a picture when sound is detected',
              style: TextStyle(color: AppColors.text, fontSize: 13),
            ),
            subtitle: const Text(
              'Saved with the motion pictures and shown in Motion events as "Sound".',
              style: TextStyle(color: AppColors.textDim, fontSize: 12),
            ),
          ),
        ],
      ],
    );
  }
}

// When the camera's own serial number answered at that address, the code is the
// problem, not the search; say so plainly.
String refusedMessage(CameraConfig cam, List<String> refused, Map<String, String> seen) {
  final pinned = cam.serial.isNotEmpty && refused.any((ip) => (seen[ip] ?? '').contains(cam.serial.toUpperCase()));
  return pinned
      ? '${cam.name} is at ${refused.join(', ')}, but it didn\'t accept this verification code. If the code is '
            'right, switch on RTSP for it in the EZVIZ app (LAN Live View → Local Server Settings).'
      : '${cam.name}: the EZVIZ camera at ${refused.join(', ')} didn\'t accept this verification code. '
            'Check the letters on that camera\'s sticker.';
}

String _clock(DateTime t) {
  String two(int v) => v.toString().padLeft(2, '0');
  final today = DateTime.now();
  final day = t.day == today.day ? 'today' : 'tomorrow';
  return '${two(t.hour)}:${two(t.minute)} $day';
}

class UpperCaseFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) =>
      newValue.copyWith(text: newValue.text.toUpperCase());
}

// ── EZVIZ cloud ──
