import 'package:flutter/material.dart';

import '../core/camera_brand.dart';
import '../core/camera_config.dart';
import '../services/camera_finder.dart';
import '../services/onvif.dart';
import '../state/app_controller.dart';
import 'theme.dart';

// ── Add a camera by brand ──

Future<CameraBrand?> showBrandPicker(BuildContext context) {
  return showDialog<CameraBrand>(
    context: context,
    builder: (c) => SimpleDialog(
      backgroundColor: AppColors.surface,
      title: const Text('Which camera brand?'),
      children: [
        for (final b in CameraBrand.values)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(c, b),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Icon(
                    b == CameraBrand.other ? Icons.link_rounded : Icons.videocam_outlined,
                    size: 20,
                    color: AppColors.accent,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(b.label, style: const TextStyle(color: AppColors.text, fontSize: 14)),
                        Text(_brandHint(b), style: const TextStyle(color: AppColors.textDim, fontSize: 12)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}

String _brandHint(CameraBrand b) => switch (b) {
  CameraBrand.ezviz => 'IP + verification code. Can also play through EZVIZ cloud from anywhere.',
  CameraBrand.hikvision => 'IP + the admin password of the camera.',
  CameraBrand.dahua => 'IP + the camera\'s admin password (Imou: device password).',
  CameraBrand.reolink => 'IP + the camera\'s admin password.',
  CameraBrand.tapo => 'IP + the "camera account" you create in the Tapo app.',
  CameraBrand.other => 'Paste the camera\'s RTSP address. Works with almost any IP camera.',
};

// Returns the new camera's id so the caller can show it.
Future<String?> addCameraFlow(BuildContext context, AppController app) async {
  final brand = await showBrandPicker(context);
  if (brand == null) return null;
  final cam = CameraConfig.create(brand, app.nextCameraName());
  await app.addCamera(cam);
  return cam.id;
}

// ── Find cameras on the network ──

class _Found {
  _Found(this.ip);
  final String ip;
  OnvifDevice? onvif;
  bool rtspOpen = false;

  String get title {
    if (onvif != null && onvif!.title.isNotEmpty) return onvif!.title;
    return rtspOpen ? 'RTSP camera' : 'EZVIZ / Hikvision camera (RTSP is off)';
  }
}

Future<String?> showFindCameras(BuildContext context, AppController app) => showDialog<String>(
  context: context,
  builder: (_) => _FindDialog(app: app),
);

class _FindDialog extends StatefulWidget {
  const _FindDialog({required this.app});
  final AppController app;

  @override
  State<_FindDialog> createState() => _FindDialogState();
}

class _FindDialogState extends State<_FindDialog> {
  bool _searching = false;
  double _progress = 0;
  List<_Found> _results = const [];

  @override
  void initState() {
    super.initState();
    _search();
  }

  Future<void> _search() async {
    setState(() {
      _searching = true;
      _progress = 0;
      _results = const [];
    });
    // ONVIF answers in ~3 s; the port scan takes a few more. Run both at once.
    final onvifF = Onvif.discover().catchError((_) => <OnvifDevice>[]);
    final scanF = CameraFinder.scan(
      onProgress: (p) {
        if (mounted) setState(() => _progress = p);
      },
    ).catchError((_) => <FoundDevice>[]);
    final onvif = await onvifF;
    final scan = await scanF;
    final byIp = <String, _Found>{};
    for (final d in onvif) {
      byIp.putIfAbsent(d.ip, () => _Found(d.ip)).onvif = d;
    }
    for (final d in scan) {
      byIp.putIfAbsent(d.ip, () => _Found(d.ip)).rtspOpen = d.rtspOpen;
    }
    if (!mounted) return;
    setState(() {
      _searching = false;
      _results = byIp.values.toList()..sort((a, b) => _ipKey(a.ip).compareTo(_ipKey(b.ip)));
    });
  }

  static int _ipKey(String ip) => ip.split('.').fold(0, (v, p) => v * 256 + (int.tryParse(p) ?? 0));

  bool _added(String ip) => widget.app.cameras.any((c) => c.lanHost == ip);

  Future<void> _add(_Found f) async {
    final app = widget.app;
    String? id;
    if (f.onvif != null) {
      id = await showDialog<String>(
        context: context,
        builder: (_) => _OnvifLoginDialog(app: app, device: f.onvif!),
      );
    } else {
      final brand = await showBrandPicker(context);
      if (brand == null) return;
      final cam = CameraConfig.create(brand, app.nextCameraName()).copyWith(host: f.ip);
      await app.addCamera(cam);
      id = cam.id;
    }
    if (id != null && mounted) Navigator.pop(context, id);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.surface,
      title: const Text('Find cameras on your network'),
      content: SizedBox(
        width: 560,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Looks for cameras on this Wi-Fi using ONVIF (most brands) and open camera ports. '
              'Then pick one to add it.',
              style: TextStyle(color: AppColors.textDim, fontSize: 12.5),
            ),
            const SizedBox(height: 12),
            if (_searching) ...[
              LinearProgressIndicator(value: _progress, minHeight: 3, borderRadius: BorderRadius.circular(2)),
              const SizedBox(height: 8),
              const Text('Searching…', style: TextStyle(color: AppColors.textDim, fontSize: 12)),
            ] else if (_results.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'No cameras found. Check the camera is on the same Wi-Fi and has RTSP or ONVIF turned on '
                  '(see the setup guide for your brand), or add it by hand.',
                  style: TextStyle(color: AppColors.text, fontSize: 13),
                ),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 360),
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final f in _results)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          f.onvif != null ? Icons.videocam_rounded : Icons.router_outlined,
                          color: f.rtspOpen || f.onvif != null ? AppColors.accent : AppColors.textDim,
                        ),
                        title: Text(f.title, style: const TextStyle(color: AppColors.text, fontSize: 13.5)),
                        subtitle: Text(
                          '${f.ip}${f.onvif != null ? ' · ONVIF' : ''}${f.rtspOpen ? ' · RTSP' : ''}',
                          style: const TextStyle(color: AppColors.textDim, fontSize: 12),
                        ),
                        trailing: _added(f.ip)
                            ? const Text('Added', style: TextStyle(color: AppColors.live, fontSize: 12.5))
                            : FilledButton.tonal(onPressed: () => _add(f), child: const Text('Add')),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _searching ? null : _search, child: const Text('Search again')),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
      ],
    );
  }
}

// Asks for the camera's login, then reads its real stream addresses over ONVIF.
class _OnvifLoginDialog extends StatefulWidget {
  const _OnvifLoginDialog({required this.app, required this.device});
  final AppController app;
  final OnvifDevice device;

  @override
  State<_OnvifLoginDialog> createState() => _OnvifLoginDialogState();
}

class _OnvifLoginDialogState extends State<_OnvifLoginDialog> {
  late CameraBrand _brand = CameraBrand.guess(widget.device.title);
  late final _user = TextEditingController(text: _brand.defaultUser.isEmpty ? 'admin' : _brand.defaultUser);
  final _pass = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _user.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final s = await Onvif.streams(widget.device, _user.text.trim(), _pass.text);
      final cam = cameraFromOnvif(
        brand: _brand,
        name: widget.device.name.isNotEmpty ? widget.device.name : widget.app.nextCameraName(),
        ip: widget.device.ip,
        streams: s,
        user: _user.text.trim(),
        password: _pass.text,
      );
      await widget.app.addCamera(cam);
      if (mounted) Navigator.pop(context, cam.id);
    } on OnvifException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.surface,
      title: Text('Add ${widget.device.title.isEmpty ? widget.device.ip : widget.device.title}'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${widget.device.ip} · enter the camera\'s login (the same one its own app uses).',
              style: const TextStyle(color: AppColors.textDim, fontSize: 12.5),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<CameraBrand>(
              initialValue: _brand,
              dropdownColor: AppColors.surfaceHigh,
              decoration: const InputDecoration(labelText: 'Brand'),
              items: [for (final b in CameraBrand.values) DropdownMenuItem(value: b, child: Text(b.label))],
              onChanged: (b) => setState(() => _brand = b ?? _brand),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _user,
              decoration: const InputDecoration(labelText: 'Username'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _pass,
              obscureText: true,
              decoration: InputDecoration(labelText: _brand.passwordLabel),
              onSubmitted: (_) => _connect(),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: const TextStyle(color: AppColors.error, fontSize: 12.5)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: _busy ? null : _connect,
          child: _busy
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Add camera'),
        ),
      ],
    );
  }
}

// A brand preset when the camera's ONVIF stream path matches it (so the brand's
// guide and options apply); otherwise the exact ONVIF addresses as "Other".
CameraConfig cameraFromOnvif({
  required CameraBrand brand,
  required String name,
  required String ip,
  required OnvifStreams streams,
  required String user,
  required String password,
}) {
  final main = Uri.tryParse(streams.main);
  final matchesPreset =
      brand != CameraBrand.other &&
      main != null &&
      main.path.isNotEmpty &&
      main.path == Uri.parse('rtsp://x${brand.mainPath}').path;
  if (matchesPreset) {
    return CameraConfig.create(brand, name).copyWith(
      host: main.host.isNotEmpty ? main.host : ip,
      port: main.port > 0 ? main.port : 554,
      username: user,
      code: password,
    );
  }
  return CameraConfig.create(
    CameraBrand.other,
    name,
  ).copyWith(mainUrl: streams.main, subUrl: streams.sub ?? '', username: user, code: password);
}
