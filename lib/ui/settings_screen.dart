import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/camera_brand.dart';
import '../services/app_folders.dart';
import '../services/platform.dart';
import '../services/ezviz_cloud.dart';
import '../services/motion_store.dart';
import '../services/settings_store.dart';
import '../state/app_controller.dart';
import 'camera_settings.dart';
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
              final side = MediaQuery.sizeOf(context).width < 600 ? 10.0 : 24.0;
              return SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(side, 8, side, 40 + MediaQuery.paddingOf(context).bottom),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: Column(
                      children: [
                        _CamerasCard(app: app, onAdded: _scrollTo),
                        for (var i = 0; i < cams.length; i++)
                          KeyedSubtree(
                            key: _keyFor(cams[i].id),
                            child: CameraSettingsCard(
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
                        if (!PlatformInfo.isMobile) const _ShortcutsCard(),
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

    return SettingsCard(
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
            for (final e in r.matched.entries) ResultLine(ok: true, text: '${nameOf(e.key)} found at ${e.value}'),
            for (final ip in r.rtspOff.where((ip) => !r.matched.containsValue(ip)))
              ResultLine(ok: null, text: 'A camera at $ip has RTSP turned off (see the EZVIZ setup guide).'),
            for (final id in r.missing.where((id) => app.cameras.any((c) => c.id == id)))
              if (r.refusedBy[id]?.isNotEmpty ?? false)
                ResultLine(ok: false, text: refusedMessage(app.camera(id), r.refusedBy[id]!, r.seen))
              else if (r.elsewhere.contains(id) && !app.camera(id).canUseCloud(cloudReady: app.prefs.cloudReady))
                ResultLine(
                  ok: false,
                  text: '${nameOf(id)} isn\'t on this Wi-Fi. Add EZVIZ cloud keys below to watch it from here.',
                )
              else if (app.camera(id).canUseCloud(cloudReady: app.prefs.cloudReady))
                ResultLine(ok: null, text: '${nameOf(id)} isn\'t on this Wi-Fi, so it plays through EZVIZ cloud.')
              else
                ResultLine(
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
    return SettingsCard(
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
                  const FieldLabel('AppKey'),
                  TextField(controller: _key, autocorrect: false),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const FieldLabel('AppSecret'),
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
                  const FieldLabel('API server (leave empty for the default)'),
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
        if (_error != null) ...[const SizedBox(height: 10), ResultLine(ok: false, text: _error!)],
        if (_devices != null) ...[
          const SizedBox(height: 10),
          ResultLine(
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
    return SettingsCard(
      title: 'App',
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          value: p.keepAwake,
          onChanged: (v) => app.updatePrefs(p.copyWith(keepAwake: v)),
          title: Text(
            PlatformInfo.isMobile ? 'Keep the screen on while open' : 'Keep ${PlatformInfo.device} awake while open',
            style: const TextStyle(color: AppColors.text, fontSize: 13),
          ),
          subtitle: const Text(
            'Stops the display from sleeping so the cameras stay visible.',
            style: TextStyle(color: AppColors.textDim, fontSize: 12),
          ),
        ),
        if (PlatformInfo.hasWindow)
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
          if (PlatformInfo.canRevealFolders)
            TextButton.icon(
              onPressed: () async {
                try {
                  await AppFolders.reveal(path);
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context)
                        .showSnackBar(SnackBar(content: Text('Could not open the folder: $e')));
                  }
                }
              },
              icon: const Icon(Icons.folder_open_rounded, size: 18),
              label: Text('Show in ${PlatformInfo.fileBrowser}'),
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
    return SettingsCard(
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
    final rows = [
      ('1 – 9', 'Open a camera in full view'),
      ('Esc', 'Back to all cameras'),
      ('← / →', 'Previous / next camera'),
      ('F', 'Full screen on / off'),
      ('N', 'Night filter: Auto → On → Off'),
      ('S', 'Save a snapshot to ${AppFolders.snapshotsLabel}'),
      ('M', 'Sound on / off (full view opens muted)'),
      ('P', 'Stop / start the camera'),
      ('I', 'Stream info'),
      ('Z', 'Draw motion zones (in full view)'),
      ('E', 'Motion events (saved pictures)'),
      ('R', 'Reconnect'),
      if (PlatformInfo.hasWindow) ('T', 'Keep window on top'),
      ('${PlatformInfo.mod} ,', 'Settings'),
    ];
    return SettingsCard(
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
