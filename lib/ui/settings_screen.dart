import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/camera_brand.dart';
import '../core/camera_config.dart';
import '../core/motion.dart';
import '../core/night_filter.dart';
import '../services/app_folders.dart';
import '../services/camera_finder.dart';
import '../services/ezviz_cloud.dart';
import '../services/motion_store.dart';
import '../services/rtsp_probe.dart';
import '../services/settings_store.dart';
import '../state/app_controller.dart';
import 'camera_setup.dart';
import 'events_screen.dart';
import 'theme.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.app, this.focusCameraId});
  final AppController app;
  final String? focusCameraId; // scroll to this camera (e.g. one just added)

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _cardKeys = <String, GlobalKey>{};

  GlobalKey _keyFor(String id) => _cardKeys.putIfAbsent(id, GlobalKey.new);

  @override
  void initState() {
    super.initState();
    final id = widget.focusCameraId;
    if (id != null) _scrollTo(id);
  }

  void _scrollTo(String id) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _cardKeys[id]?.currentContext;
      if (ctx != null) Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 350), alignment: 0.05);
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): () => Navigator.of(context).maybePop()},
      child: Focus(
        autofocus: true,
        child: Scaffold(
          appBar: AppBar(
            backgroundColor: AppColors.background,
            surfaceTintColor: Colors.transparent,
            title: const Text('Settings', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
          ),
          body: ListenableBuilder(
            listenable: app,
            builder: (context, _) {
              final cams = app.cameras;
              final showCloud = app.prefs.cloudReady || cams.any((c) => c.brand.cloud);
              // A plain scroll view (not a lazy list) so a camera card can be scrolled into view.
              return SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 40),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: Column(
                      children: [
                        _CamerasCard(app: app, onAdded: _scrollTo),
                        for (var i = 0; i < cams.length; i++)
                          KeyedSubtree(
                            key: _keyFor(cams[i].id),
                            child: _CameraCard(
                              key: ValueKey(cams[i].id),
                              app: app,
                              config: cams[i],
                              index: i,
                              count: cams.length,
                            ),
                          ),
                        if (showCloud) _CloudCard(app: app),
                        _AppCard(app: app),
                        const _GuidesCard(),
                        const _ShortcutsCard(),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

// ── Building blocks ──

class _Card extends StatelessWidget {
  const _Card({required this.title, this.subtitle, required this.children, this.trailing});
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
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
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
                    ),
                  ),
                  ?trailing,
                ],
              ),
              const SizedBox(height: 14),
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);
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

class _ResultLine extends StatelessWidget {
  const _ResultLine({required this.ok, required this.text});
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

class _CamerasCard extends StatelessWidget {
  const _CamerasCard({required this.app, required this.onAdded});
  final AppController app;
  final ValueChanged<String> onAdded;

  @override
  Widget build(BuildContext context) {
    final ezvizWithCode = app.cameras.where((c) => c.brand == CameraBrand.ezviz && c.code.isNotEmpty);
    final r = app.lastReport;
    String nameOf(String id) => app.cameras.where((c) => c.id == id).firstOrNull?.name ?? 'Camera';
    final n = app.cameras.length;

    return _Card(
      title: 'Cameras',
      subtitle: n == 0
          ? 'Add your first camera, or let the app find the ones on your network.'
          : '$n camera${n == 1 ? '' : 's'}. Use ↑ ↓ on a camera to change the order on screen.',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          OutlinedButton.icon(
            onPressed: () async {
              final id = await showFindCameras(context, app);
              if (id != null) onAdded(id);
            },
            icon: const Icon(Icons.wifi_find_rounded, size: 18),
            label: const Text('Find cameras'),
          ),
          const SizedBox(width: 8),
          FilledButton.icon(
            onPressed: () async {
              final id = await addCameraFlow(context, app);
              if (id != null) onAdded(id);
            },
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Add camera'),
          ),
        ],
      ),
      children: [
        if (ezvizWithCode.isNotEmpty) ...[
          Row(
            children: [
              const Expanded(
                child: Text(
                  'EZVIZ cameras are found by their verification code, even after the router gives them a new address.',
                  style: TextStyle(color: AppColors.textDim, fontSize: 12.5),
                ),
              ),
              TextButton(
                onPressed: app.scanning ? null : app.findCameras,
                child: Text(app.scanning ? 'Searching…' : 'Search again'),
              ),
            ],
          ),
          if (app.scanning)
            ValueListenableBuilder(
              valueListenable: app.scanProgress,
              builder: (_, p, _) =>
                  LinearProgressIndicator(value: p, minHeight: 3, borderRadius: BorderRadius.circular(2)),
            ),
          if (r != null && !app.scanning) ...[
            for (final e in r.matched.entries) _ResultLine(ok: true, text: '${nameOf(e.key)} found at ${e.value}'),
            for (final ip in r.rtspOff.where((ip) => !r.matched.containsValue(ip)))
              _ResultLine(ok: null, text: 'A camera at $ip has RTSP turned off (see the EZVIZ setup guide).'),
            for (final id in r.missing.where((id) => app.cameras.any((c) => c.id == id)))
              if (r.refusedBy[id]?.isNotEmpty ?? false)
                _ResultLine(ok: false, text: refusedMessage(app.camera(id), r.refusedBy[id]!, r.seen))
              else if (r.elsewhere.contains(id) && !app.camera(id).canUseCloud(cloudReady: app.prefs.cloudReady))
                _ResultLine(
                  ok: false,
                  text: '${nameOf(id)} isn\'t on this Wi-Fi. Add EZVIZ cloud keys below to watch it from here.',
                )
              else if (app.camera(id).canUseCloud(cloudReady: app.prefs.cloudReady))
                _ResultLine(ok: null, text: '${nameOf(id)} isn\'t on this Wi-Fi, so it plays through EZVIZ cloud.')
              else
                _ResultLine(
                  ok: false,
                  text:
                      '${nameOf(id)}: not found on ${r.subnets.map((s) => '${s}x').join(', ')}. '
                      'If it\'s at another place, add EZVIZ cloud keys below.',
                ),
          ],
        ],
      ],
    );
  }
}

// ── One camera ──

class _CameraCard extends StatefulWidget {
  const _CameraCard({super.key, required this.app, required this.config, required this.index, required this.count});
  final AppController app;
  final CameraConfig config;
  final int index;
  final int count;

  @override
  State<_CameraCard> createState() => _CameraCardState();
}

class _CameraCardState extends State<_CameraCard> {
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
  void didUpdateWidget(covariant _CameraCard old) {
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
        _Label(label),
        TextField(
          controller: c,
          obscureText: secret && !_showCode,
          autocorrect: false,
          inputFormatters: upper ? [_UpperCase()] : null,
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

  @override
  Widget build(BuildContext context) {
    final cfg = widget.config;
    final app = widget.app;
    final b = _brand;
    final password = _field(b.passwordLabel, _code, hint: b.passwordHint, secret: true, upper: b.upperCasePassword);
    final user = _field('Username', _user, hint: b.userHint);

    return _Card(
      title: cfg.name,
      subtitle: cfg.serial.isEmpty ? null : 'Serial ${cfg.serial}',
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
      ),
      children: [
        if (b.usesUrls) ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 200, child: _field('Name', _name)),
              const SizedBox(width: 12),
              Expanded(child: _field('HD stream address', _mainUrl, hint: 'rtsp://192.168.1.50:554/stream1')),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _field('Grid stream address (optional)', _subUrl, hint: 'Smaller stream for the grid')),
              const SizedBox(width: 12),
              SizedBox(width: 150, child: user),
              const SizedBox(width: 12),
              SizedBox(width: 170, child: password),
            ],
          ),
        ] else ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _field('Name', _name)),
              const SizedBox(width: 12),
              Expanded(
                child: _field(
                  'IP address',
                  _host,
                  hint: b == CameraBrand.ezviz ? 'Found automatically' : '192.168.1.50',
                ),
              ),
              if (b != CameraBrand.ezviz) ...[const SizedBox(width: 12), Expanded(child: user)],
              const SizedBox(width: 12),
              Expanded(child: password),
            ],
          ),
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 8),
              dense: true,
              title: const Text('Advanced', style: TextStyle(color: AppColors.textDim, fontSize: 13)),
              children: [
                Row(
                  children: [
                    SizedBox(
                      width: 90,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const _Label('Port'),
                          TextField(controller: _port, inputFormatters: [FilteringTextInputFormatter.digitsOnly]),
                        ],
                      ),
                    ),
                    if (b == CameraBrand.ezviz) ...[const SizedBox(width: 12), SizedBox(width: 120, child: user)],
                    const SizedBox(width: 12),
                    Expanded(child: _field('HD stream path', _main)),
                    const SizedBox(width: 12),
                    Expanded(child: _field('Grid stream path', _sub)),
                  ],
                ),
                if (b.cloud) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      SizedBox(width: 222, child: _field('Serial number (for EZVIZ cloud)', _serial, upper: true)),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
        const SizedBox(height: 8),
        Row(
          children: [
            OutlinedButton.icon(
              onPressed: _testing ? null : _test,
              icon: _testing
                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 1.8))
                  : const Icon(Icons.network_check_rounded, size: 18),
              label: const Text('Test connection'),
            ),
            const SizedBox(width: 4),
            TextButton.icon(
              onPressed: () => AppFolders.openUrl(b.guideUrl),
              icon: const Icon(Icons.menu_book_outlined, size: 16),
              label: const Text('Setup guide'),
            ),
            const SizedBox(width: 8),
            if (_testNote != null)
              Expanded(
                child: _ResultLine(ok: _testNote!.$1, text: _testNote!.$2),
              )
            else if (_testResult != null)
              Expanded(
                child: _ResultLine(
                  ok: _testResult == ProbeStatus.ok ? true : (_testResult == ProbeStatus.rtspOff ? null : false),
                  text: _testResult == ProbeStatus.unreachable && !_draft.hasLocal
                      ? (b.usesUrls ? 'Enter the stream address first.' : 'Enter the IP address and password first.')
                      : _testResult!.messageFor(b),
                ),
              )
            else
              const Spacer(),
            FilledButton(onPressed: _dirty ? _save : null, child: const Text('Save')),
          ],
        ),
        const Divider(height: 28),
        Row(
          children: [
            const Icon(Icons.nightlight_round, size: 16, color: AppColors.night),
            const SizedBox(width: 8),
            const Text('Night filter', style: TextStyle(color: AppColors.text, fontSize: 13)),
            const SizedBox(width: 12),
            SegmentedButton<NightMode>(
              showSelectedIcon: false,
              segments: [for (final m in NightMode.values) ButtonSegment(value: m, label: Text(m.label))],
              selected: {cfg.nightMode},
              onSelectionChanged: (s) => app.updateCamera(cfg.copyWith(nightMode: s.first)),
            ),
            const SizedBox(width: 16),
            const Text('Strength', style: TextStyle(color: AppColors.text, fontSize: 13)),
            const SizedBox(width: 12),
            SegmentedButton<NightPreset>(
              showSelectedIcon: false,
              segments: [for (final p in NightPreset.values) ButtonSegment(value: p, label: Text(p.label))],
              selected: {cfg.nightPreset},
              onSelectionChanged: (s) => app.updateCamera(cfg.copyWith(nightPreset: s.first)),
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
                ? 'The camera kept cutting its HD stream, so the grid shows the smaller stream until the app '
                      'restarts. A weak Wi-Fi link to the camera, or other HD viewers, usually cause this.'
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
            subtitle: const Text(
              'Uses the Mac\'s built-in person detector to skip leaves, insects and rain. '
              'Off = every movement is saved, and people are labelled PERSON.',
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

class _UpperCase extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) =>
      newValue.copyWith(text: newValue.text.toUpperCase());
}

// ── EZVIZ cloud ──

class _CloudCard extends StatefulWidget {
  const _CloudCard({required this.app});
  final AppController app;

  @override
  State<_CloudCard> createState() => _CloudCardState();
}

class _CloudCardState extends State<_CloudCard> {
  late final _key = TextEditingController(text: widget.app.prefs.cloudAppKey);
  late final _secret = TextEditingController(text: widget.app.prefs.cloudAppSecret);
  late final _host = TextEditingController(text: widget.app.prefs.cloudHost);

  bool _showSecret = false;
  bool _testing = false;
  String? _error;
  List<CloudDevice>? _devices;

  @override
  void initState() {
    super.initState();
    for (final c in [_key, _secret, _host]) {
      c.addListener(
        () => setState(() {
          _error = null;
          _devices = null;
        }),
      );
    }
  }

  @override
  void dispose() {
    _key.dispose();
    _secret.dispose();
    _host.dispose();
    super.dispose();
  }

  AppPrefs get _draft => widget.app.prefs.copyWith(
    cloudAppKey: _key.text.trim(),
    cloudAppSecret: _secret.text.trim(),
    cloudHost: _host.text.trim(),
  );

  bool get _dirty {
    final d = _draft, p = widget.app.prefs;
    return d.cloudAppKey != p.cloudAppKey || d.cloudAppSecret != p.cloudAppSecret || d.cloudHost != p.cloudHost;
  }

  Future<void> _test() async {
    if (!_draft.cloudReady) {
      setState(() => _error = 'Enter both the AppKey and the AppSecret first.');
      return;
    }
    setState(() {
      _testing = true;
      _error = null;
      _devices = null;
    });
    try {
      final devices = await widget.app.testCloud(_draft);
      if (mounted) setState(() => _devices = devices);
    } on CloudException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    await widget.app.updatePrefs(_draft);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final known = {for (final c in app.cameras) c.serial: c.name};
    return _Card(
      title: 'EZVIZ cloud (cameras at other places)',
      subtitle:
          'When a camera can\'t be reached on this Wi-Fi, the app plays it through EZVIZ\'s cloud instead. '
          'On this Wi-Fi it always uses the direct connection.',
      trailing: app.prefs.cloudReady
          ? const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.cloud_done_outlined, size: 18, color: AppColors.live),
                SizedBox(width: 6),
                Text('On', style: TextStyle(color: AppColors.live, fontSize: 13)),
              ],
            )
          : null,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _Label('AppKey'),
                  TextField(controller: _key, autocorrect: false),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _Label('AppSecret'),
                  TextField(
                    controller: _secret,
                    obscureText: !_showSecret,
                    autocorrect: false,
                    decoration: InputDecoration(
                      suffixIcon: IconButton(
                        tooltip: _showSecret ? 'Hide' : 'Show',
                        iconSize: 18,
                        onPressed: () => setState(() => _showSecret = !_showSecret),
                        icon: Icon(_showSecret ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: EdgeInsets.zero,
            childrenPadding: const EdgeInsets.only(bottom: 8),
            dense: true,
            title: const Text('How to get these keys', style: TextStyle(color: AppColors.textDim, fontSize: 13)),
            children: const [
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '1. Sign in to the EZVIZ Open Platform (developer site) with the same account you use in the EZVIZ app.\n'
                  '2. Create an application.\n'
                  '3. Copy its AppKey and AppSecret into the fields above, then press Test.\n\n'
                  'Cameras must be on that same EZVIZ account, with Video Encryption switched off '
                  '(EZVIZ app → camera → Settings). H.265 and H.264 cameras both work.',
                  style: TextStyle(color: AppColors.text, fontSize: 12.5, height: 1.45),
                ),
              ),
              SizedBox(height: 12),
            ],
          ),
        ),
        Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: EdgeInsets.zero,
            childrenPadding: const EdgeInsets.only(bottom: 8),
            dense: true,
            title: const Text('Advanced', style: TextStyle(color: AppColors.textDim, fontSize: 13)),
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _Label('API server (leave empty for the default)'),
                  TextField(
                    controller: _host,
                    autocorrect: false,
                    decoration: const InputDecoration(hintText: EzvizCloud.defaultHost),
                  ),
                ],
              ),
            ],
          ),
        ),
        Row(
          children: [
            OutlinedButton.icon(
              onPressed: _testing ? null : _test,
              icon: _testing
                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 1.8))
                  : const Icon(Icons.cloud_sync_outlined, size: 18),
              label: const Text('Test'),
            ),
            const Spacer(),
            FilledButton(onPressed: _dirty ? _save : null, child: const Text('Save')),
          ],
        ),
        if (_error != null) ...[const SizedBox(height: 10), _ResultLine(ok: false, text: _error!)],
        if (_devices != null) ...[
          const SizedBox(height: 10),
          _ResultLine(
            ok: true,
            text: _devices!.isEmpty
                ? 'Signed in, but this account has no cameras yet.'
                : 'Signed in. Cameras on this account:',
          ),
          for (final d in _devices!)
            Padding(
              padding: const EdgeInsets.only(left: 24, top: 2),
              child: Text(
                '${d.serial}  ${d.name}${known[d.serial] != null ? '  (${known[d.serial]})' : ''}'
                '  ·  ${d.online ? 'online' : 'offline'}${d.encrypted ? '  ·  encrypted' : ''}',
                style: TextStyle(color: d.online ? AppColors.text : AppColors.textDim, fontSize: 12.5),
              ),
            ),
        ],
      ],
    );
  }
}

// ── App ──

class _AppCard extends StatelessWidget {
  const _AppCard({required this.app});
  final AppController app;

  @override
  Widget build(BuildContext context) {
    final p = app.prefs;
    return _Card(
      title: 'App',
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          value: p.keepAwake,
          onChanged: (v) => app.updatePrefs(p.copyWith(keepAwake: v)),
          title: const Text('Keep Mac awake while open', style: TextStyle(color: AppColors.text, fontSize: 13)),
          subtitle: const Text(
            'Stops the display from sleeping so the cameras stay visible.',
            style: TextStyle(color: AppColors.textDim, fontSize: 12),
          ),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          value: p.alwaysOnTop,
          onChanged: (v) => app.updatePrefs(p.copyWith(alwaysOnTop: v)),
          title: const Text('Keep window on top', style: TextStyle(color: AppColors.text, fontSize: 13)),
          subtitle: const Text(
            'Handy as a small monitor in a corner while you work.',
            style: TextStyle(color: AppColors.textDim, fontSize: 12),
          ),
        ),
        const Divider(height: 24),
        _MotionStorage(app: app),
      ],
    );
  }
}

class _MotionStorage extends StatelessWidget {
  const _MotionStorage({required this.app});
  final AppController app;

  static const _days = [3, 7, 14, 30];
  static const _sizes = [512, 1024, 2048, 5120];

  @override
  Widget build(BuildContext context) {
    final p = app.prefs;
    String size(int mb) => mb >= 1024 ? '${mb ~/ 1024} GB' : '$mb MB';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          value: p.motionSavePictures,
          onChanged: (v) => app.updatePrefs(p.copyWith(motionSavePictures: v)),
          title: const Text(
            'Save a picture when motion is detected',
            style: TextStyle(color: AppColors.text, fontSize: 13),
          ),
          subtitle: const Text(
            'Off: you still see the MOTION / PERSON badge on the camera, but nothing is saved.',
            style: TextStyle(color: AppColors.textDim, fontSize: 12),
          ),
        ),
        const SizedBox(height: 6),
        const _FolderRow(label: 'Motion pictures', folder: _Folder.motion),
        const _FolderRow(label: 'Snapshots (S key)', folder: _Folder.snapshots),
        const SizedBox(height: 10),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text('Keep for', style: TextStyle(color: AppColors.textDim, fontSize: 13)),
            SegmentedButton<int>(
              showSelectedIcon: false,
              segments: [for (final d in _days) ButtonSegment(value: d, label: Text('$d days'))],
              selected: {_days.contains(p.motionKeepDays) ? p.motionKeepDays : 7},
              onSelectionChanged: (v) => app.updatePrefs(p.copyWith(motionKeepDays: v.first)),
            ),
            const Text('Up to', style: TextStyle(color: AppColors.textDim, fontSize: 13)),
            SegmentedButton<int>(
              showSelectedIcon: false,
              segments: [for (final m in _sizes) ButtonSegment(value: m, label: Text(size(m)))],
              selected: {_sizes.contains(p.motionMaxMb) ? p.motionMaxMb : 1024},
              onSelectionChanged: (v) => app.updatePrefs(p.copyWith(motionMaxMb: v.first)),
            ),
            ValueListenableBuilder<int>(
              valueListenable: app.eventsVersion,
              builder: (context, _, _) => FutureBuilder<List<SavedEvent>>(
                future: app.motionStore.list(),
                builder: (context, snap) {
                  final events = snap.data ?? const <SavedEvent>[];
                  final mb = events.fold<int>(0, (s, e) => s + e.bytes) / (1024 * 1024);
                  return Text(
                    'Using ${mb.toStringAsFixed(mb < 10 ? 1 : 0)} MB (${events.length} pictures)',
                    style: const TextStyle(color: AppColors.textDim, fontSize: 12),
                  );
                },
              ),
            ),
            TextButton.icon(
              onPressed: () => EventsScreen.open(context, app),
              icon: const Icon(Icons.photo_library_outlined, size: 18),
              label: const Text('Open events'),
            ),
          ],
        ),
      ],
    );
  }
}

enum _Folder { motion, snapshots }

class _FolderRow extends StatelessWidget {
  const _FolderRow({required this.label, required this.folder});
  final String label;
  final _Folder folder;

  @override
  Widget build(BuildContext context) {
    final path = folder == _Folder.motion ? AppFolders.motion : AppFolders.snapshots;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          SizedBox(
            width: 130,
            child: Text(label, style: const TextStyle(color: AppColors.textDim, fontSize: 12.5)),
          ),
          Expanded(
            child: SelectableText(
              AppFolders.shown(path),
              style: const TextStyle(color: AppColors.text, fontSize: 12.5, fontFamily: 'Menlo'),
            ),
          ),
          TextButton.icon(
            onPressed: () async {
              try {
                await AppFolders.reveal(path);
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not open the folder: $e')));
                }
              }
            },
            icon: const Icon(Icons.folder_open_rounded, size: 18),
            label: const Text('Show in Finder'),
          ),
        ],
      ),
    );
  }
}

// ── Help ──

class _GuidesCard extends StatelessWidget {
  const _GuidesCard();

  @override
  Widget build(BuildContext context) {
    return _Card(
      title: 'Setup guides',
      subtitle:
          'Most cameras need RTSP (the local video stream) turned on once in their own app. '
          'Step-by-step guides for each brand:',
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final b in CameraBrand.values)
              OutlinedButton.icon(
                onPressed: () => AppFolders.openUrl(b.guideUrl),
                icon: const Icon(Icons.menu_book_outlined, size: 16),
                label: Text(b.label),
              ),
            OutlinedButton.icon(
              onPressed: () => AppFolders.openUrl('${CameraBrand.repoUrl}/blob/main/docs/troubleshooting.md'),
              icon: const Icon(Icons.help_outline_rounded, size: 16),
              label: const Text('Troubleshooting'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        const Text(
          'Tip: give each camera a fixed address in your router (DHCP reservation). '
          'EZVIZ cameras are found again automatically if their address changes.',
          style: TextStyle(color: AppColors.textDim, fontSize: 12),
        ),
      ],
    );
  }
}

class _ShortcutsCard extends StatelessWidget {
  const _ShortcutsCard();

  @override
  Widget build(BuildContext context) {
    const rows = [
      ('1 – 9', 'Open a camera in full view'),
      ('Esc', 'Back to all cameras'),
      ('← / →', 'Previous / next camera'),
      ('F', 'Full screen on / off'),
      ('N', 'Night filter: Auto → On → Off'),
      ('S', 'Save a snapshot to Pictures › Home Cams'),
      ('M', 'Sound on / off'),
      ('I', 'Stream info'),
      ('Z', 'Draw motion zones (in full view)'),
      ('E', 'Motion events (saved pictures)'),
      ('R', 'Reconnect'),
      ('T', 'Keep window on top'),
      ('⌘ ,', 'Settings'),
    ];
    return _Card(
      title: 'Keyboard shortcuts',
      children: [
        for (final (k, v) in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                Container(
                  width: 64,
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.surfaceHigh,
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Text(
                    k,
                    style: const TextStyle(color: AppColors.text, fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(width: 12),
                Text(v, style: const TextStyle(color: AppColors.textDim, fontSize: 13)),
              ],
            ),
          ),
      ],
    );
  }
}
