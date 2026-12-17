import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:reframe_camera/reframe_camera.dart';

import 'controls.dart';
import 'theme.dart';
import 'viewfinder.dart';

typedef CameraFactory =
    ReframeCameraController Function(CameraBackend backend, LensDirection lens);

ReframeCameraController _createCamera(
  CameraBackend backend,
  LensDirection lens,
) => ReframeCameraController(backend: backend, lensDirection: lens);

class CameraPage extends StatefulWidget {
  const CameraPage({super.key, this.createCamera = _createCamera});

  final CameraFactory createCamera;

  @override
  State<CameraPage> createState() => _CameraPageState();
}

class _CameraPageState extends State<CameraPage> {
  ReframeCameraController? _camera;
  final _subscriptions = <StreamSubscription<Object?>>[];
  ViewSettings _settings = const ViewSettings();
  LensDirection _lens = LensDirection.back;
  CaptureResult? _last;
  String? _message;
  double _zoom = 1;
  bool _torch = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    if (_busy) return;
    _busy = true;
    await _close();
    final camera = widget.createCamera(_settings.backend, _lens);
    setState(() {
      _camera = camera;
      _message = null;
      _zoom = 1;
      _torch = false;
    });
    try {
      if (!await camera.requestPermission()) {
        _show('Camera access is off. Turn it on in Settings.');
      } else {
        await camera.initialize();
        _subscriptions.add(
          camera.captures.listen((photo) {
            HapticFeedback.mediumImpact();
            if (mounted) setState(() => _last = photo);
          }),
        );
        _subscriptions.add(camera.errors.listen(_report));
      }
    } catch (e) {
      _report(e);
    } finally {
      _busy = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _close() async {
    for (final s in _subscriptions) {
      await s.cancel();
    }
    _subscriptions.clear();
    final camera = _camera;
    _camera = null;
    await camera?.dispose();
  }

  void _show(String message) {
    if (mounted) setState(() => _message = message);
  }

  void _report(Object error) {
    debugPrint('$error');
    final code = switch (error) {
      PlatformException(:final code) => code,
      CameraError(:final code) => code,
      _ => '',
    };
    _show(switch (code) {
      'reference_unusable' =>
        'That photo has too little detail to match. Try another.',
      'no_camera' => 'No camera is available on this device.',
      'capture_failed' => 'The photo was not saved. Try again.',
      _ => 'Camera problem${code.isEmpty ? '' : ' ($code)'}.',
    });
  }

  /// Runs a camera command and reports its failure on screen.
  Future<void> _run(Future<void> Function() command) async {
    try {
      await command();
    } catch (e) {
      _report(e);
    }
  }

  @override
  void dispose() {
    _close();
    super.dispose();
  }

  bool get _canReference =>
      (_camera?.isInitialized ?? false) && _lens == LensDirection.back;

  Future<void> _useAsReference(String path) =>
      _run(() => _camera!.setReference(path));

  void _review(CaptureResult photo) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => _Review(
          photo: photo,
          onUse: _canReference
              ? () {
                  Navigator.of(context).pop();
                  _useAsReference(photo.path);
                }
              : null,
        ),
      ),
    );
  }

  void _openSettings() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Palette.panel,
      showDragHandle: true,
      builder: (_) => SettingsSheet(
        initial: _settings,
        showBackend: Platform.isAndroid,
        onChanged: (next) {
          final reopen = next.backend != _settings.backend;
          setState(() => _settings = next);
          if (reopen) _open();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final camera = _camera;
    return Scaffold(
      body: SafeArea(
        child: camera == null
            ? const SizedBox.shrink()
            : ListenableBuilder(
                listenable: camera,
                builder: (context, _) => Column(
                  children: [
                    _topBar(camera),
                    Expanded(child: _viewfinder(camera)),
                    _deck(camera),
                  ],
                ),
              ),
      ),
    );
  }

  /// One short line about the frame itself.
  (String, Color) _status(ReframeCameraController camera) {
    if (!camera.isInitialized) return ('STARTING', Palette.muted);
    if (camera.isCapturing) return ('SAVING', Palette.signal);
    final warnings = camera.quality?.warnings ?? const <QualityWarning>{};
    for (final entry in warningText.entries) {
      if (warnings.contains(entry.key)) {
        return (entry.value.toUpperCase(), Palette.signal);
      }
    }
    if (camera.autoCapture.phase == AutoCapturePhase.completed) {
      return ('CAPTURED', Palette.good);
    }
    return ('READY', Palette.paper);
  }

  Widget _topBar(ReframeCameraController camera) {
    final (status, color) = _status(camera);
    final torch = camera.capabilities?.hasTorch ?? false;
    return SizedBox(
      height: 56,
      child: Row(
        children: [
          IconButton(
            tooltip: 'Torch',
            color: _torch ? Palette.signal : Palette.paper,
            icon: Icon(_torch ? Icons.flashlight_on : Icons.flashlight_off),
            onPressed: torch
                ? () => _run(() async {
                    await camera.setTorch(!_torch);
                    setState(() => _torch = !_torch);
                  })
                : null,
          ),
          Expanded(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.circle, size: 8, color: color),
                const SizedBox(width: 8),
                Text(status, style: labelStyle.copyWith(color: Palette.paper)),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.tune),
            onPressed: _openSettings,
          ),
        ],
      ),
    );
  }

  Widget _viewfinder(ReframeCameraController camera) {
    final session = camera.session;
    if (session == null) {
      return Center(
        child: _message == null
            ? const CircularProgressIndicator(strokeWidth: 2)
            : _Banner(_message!, onRetry: _open),
      );
    }
    final turned = session.rotationDegrees % 180 != 0;
    final aspect = turned
        ? session.previewHeight / session.previewWidth
        : session.previewWidth / session.previewHeight;
    final reference = camera.referencePath;
    return Center(
      child: AspectRatio(
        aspectRatio: aspect,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ReframeCameraPreview(
              controller: camera,
              overlay: reference == null
                  ? null
                  : IgnorePointer(
                      child: Image.file(
                        File(reference),
                        fit: BoxFit.cover,
                        cacheWidth: 1080,
                        opacity: AlwaysStoppedAnimation(_settings.ghost),
                      ),
                    ),
            ),
            ViewfinderHud(camera),
            if (_settings.diagnostics)
              Positioned(
                top: 8,
                left: 8,
                child: IgnorePointer(child: Diagnostics(camera)),
              ),
            if (_message != null)
              Positioned(
                top: 12,
                left: 12,
                right: 12,
                child: _Banner(
                  _message!,
                  onClose: () => setState(() => _message = null),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _referenceBar(ReframeCameraController camera) {
    final matching = camera.referencePath != null;
    final last = _last;
    final onPressed = matching
        ? () => _run(camera.clearReference)
        : last != null && _canReference
        ? () => _useAsReference(last.path)
        : null;
    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        foregroundColor: matching ? Palette.signal : Palette.paper,
        side: BorderSide(color: matching ? Palette.signal : Palette.line),
        minimumSize: const Size(220, 44),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
      icon: Icon(matching ? Icons.close : Icons.layers_outlined, size: 18),
      label: Text(
        matching
            ? 'Stop matching'
            : _lens == LensDirection.front
            ? 'Matching needs the rear camera'
            : last == null
            ? 'Take a photo to match it'
            : 'Match last photo',
      ),
      onPressed: onPressed,
    );
  }

  Widget _deck(ReframeCameraController camera) {
    final caps = camera.capabilities;
    final auto = camera.autoCapture.phase != AutoCapturePhase.disabled;
    final ready = camera.isInitialized && !camera.isCapturing;
    final last = _last;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 4, 24, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ZoomSteps(
            min: caps?.minZoom ?? 1,
            max: caps?.maxZoom ?? 1,
            value: _zoom,
            onChanged: (value) {
              setState(() => _zoom = value);
              _run(() => camera.setZoom(value));
            },
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              LastPhoto(
                path: last?.path,
                onTap: last == null ? null : () => _review(last),
              ),
              Shutter(
                auto: auto,
                progress: camera.autoCapture.progress,
                color: stateColor(camera),
                onPressed: ready
                    ? () => _run(() async => camera.takePicture())
                    : null,
              ),
              SizedBox.square(
                dimension: 56,
                child: IconButton(
                  tooltip: 'Switch camera',
                  icon: const Icon(Icons.cameraswitch_outlined),
                  onPressed: () {
                    _lens = _lens == LensDirection.back
                        ? LensDirection.front
                        : LensDirection.back;
                    _open();
                  },
                ),
              ),
            ],
          ),
          ModeSwitch(
            auto: auto,
            onChanged: camera.isInitialized ? camera.setAutoCapture : null,
          ),
          _referenceBar(camera),
        ],
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner(this.message, {this.onClose, this.onRetry});

  final String message;
  final VoidCallback? onClose;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      decoration: BoxDecoration(
        color: Palette.panel,
        borderRadius: BorderRadius.circular(6),
        border: const Border(left: BorderSide(color: Palette.alert, width: 4)),
      ),
      child: Row(
        children: [
          Expanded(child: Text(message)),
          if (onClose != null)
            IconButton(
              tooltip: 'Dismiss',
              icon: const Icon(Icons.close),
              onPressed: onClose,
            ),
          if (onRetry != null)
            TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}

/// The last photo, full screen.
class _Review extends StatelessWidget {
  const _Review({required this.photo, required this.onUse});

  final CaptureResult photo;
  final VoidCallback? onUse;

  @override
  Widget build(BuildContext context) {
    final iso = photo.iso;
    final exposure = photo.exposureDurationNs;
    return Scaffold(
      appBar: AppBar(backgroundColor: Palette.ink, title: const Text('Photo')),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: InteractiveViewer(
                child: Center(child: Image.file(File(photo.path))),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                [
                  '${photo.width} × ${photo.height}',
                  if (iso != null) 'ISO $iso',
                  if (exposure != null && exposure > 0)
                    '1/${(1e9 / exposure).round()} s',
                ].join('   '),
                style: labelStyle.copyWith(fontFeatures: digits),
              ),
            ),
            FilledButton(
              onPressed: onUse,
              child: const Text('Match this photo'),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}
