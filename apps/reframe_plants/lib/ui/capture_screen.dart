import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:reframe_camera/reframe_camera.dart';

import '../data/services.dart';
import 'controls.dart';
import 'theme.dart';
import 'viewfinder.dart';

/// Takes one photo and returns it (`Navigator.pop`). With a [referencePath] it
/// shows that photo faintly and says how to move to line up with it.
class CaptureScreen extends StatefulWidget {
  const CaptureScreen({
    super.key,
    required this.title,
    this.referencePath,
    this.hint,
  });

  final String title;
  final String? referencePath;

  /// Advice shown over the picture until the first reference is taken.
  final String? hint;

  @override
  State<CaptureScreen> createState() => _CaptureScreenState();
}

class _CaptureScreenState extends State<CaptureScreen> {
  ReframeCameraController? _camera;
  StreamSubscription<CaptureResult>? _captures;
  StreamSubscription<CameraError>? _errors;
  String? _message;
  double _zoom = 1;
  bool _torch = false;
  int _ghost = 1;
  bool _done = false;

  static const _ghostLevels = [0.0, 0.35, 0.6];

  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    WidgetsBinding.instance.addPostFrameCallback((_) => _open());
  }

  Future<void> _open() async {
    final camera = ServicesScope.of(context).createCamera(LensDirection.back);
    setState(() => _camera = camera);
    try {
      if (!await camera.requestPermission()) {
        _show('Camera access is off. Turn it on in Settings.');
        return;
      }
      await camera.initialize();
      _captures = camera.captures.listen((photo) {
        if (_done || !mounted) return;
        _done = true;
        HapticFeedback.mediumImpact();
        Navigator.of(context).pop(photo);
      });
      _errors = camera.errors.listen(_report);
      final reference = widget.referencePath;
      if (reference != null) {
        try {
          await camera.setReference(reference);
        } catch (_) {
          _show(
            'The first photo has too little detail to guide you, so there '
            'are no movement hints. You can still take the photo.',
          );
        }
      }
    } catch (e) {
      _report(e);
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _captures?.cancel();
    _errors?.cancel();
    _camera?.dispose();
    super.dispose();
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
      'no_camera' => 'No camera is available on this device.',
      'capture_failed' => 'The photo was not saved. Try again.',
      _ => 'Camera problem${code.isEmpty ? '' : ' ($code)'}.',
    });
  }

  Future<void> _run(Future<void> Function() command) async {
    try {
      await command();
    } catch (e) {
      _report(e);
    }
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

  (String, Color) _status(ReframeCameraController camera) {
    if (!camera.isInitialized) return ('STARTING', Palette.muted);
    if (camera.isCapturing) return ('SAVING', Palette.signal);
    final warnings = camera.quality?.warnings ?? const <QualityWarning>{};
    for (final entry in warningText.entries) {
      if (warnings.contains(entry.key)) {
        return (entry.value.toUpperCase(), Palette.signal);
      }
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
            tooltip: 'Back',
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.of(context).pop(),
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
          if (widget.referencePath != null)
            IconButton(
              tooltip: 'Reference overlay',
              color: _ghost == 0 ? Palette.muted : Palette.paper,
              icon: Icon(
                _ghost == 0 ? Icons.layers_clear_outlined : Icons.layers,
              ),
              onPressed: () =>
                  setState(() => _ghost = (_ghost + 1) % _ghostLevels.length),
            ),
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
            : Padding(
                padding: const EdgeInsets.all(24),
                child: Text(_message!, textAlign: TextAlign.center),
              ),
      );
    }
    final turned = session.rotationDegrees % 180 != 0;
    final aspect = turned
        ? session.previewHeight / session.previewWidth
        : session.previewWidth / session.previewHeight;
    final reference = camera.referencePath;
    final opacity = _ghostLevels[_ghost];
    return Center(
      child: AspectRatio(
        aspectRatio: aspect,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ReframeCameraPreview(
              controller: camera,
              overlay: reference == null || opacity == 0
                  ? null
                  : IgnorePointer(
                      child: Image.file(
                        File(reference),
                        fit: BoxFit.cover,
                        cacheWidth: 1080,
                        opacity: AlwaysStoppedAnimation(opacity),
                      ),
                    ),
            ),
            ViewfinderHud(camera),
            if (widget.hint != null && reference == null)
              Positioned(
                left: 16,
                right: 16,
                bottom: 16,
                child: _Panel(widget.hint!),
              ),
            if (_message != null)
              Positioned(
                top: 12,
                left: 12,
                right: 12,
                child: _Panel(
                  _message!,
                  onClose: () => setState(() => _message = null),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _deck(ReframeCameraController camera) {
    final caps = camera.capabilities;
    final auto = camera.autoCapture.phase != AutoCapturePhase.disabled;
    final ready = camera.isInitialized && !camera.isCapturing;
    final canAuto =
        widget.referencePath != null && camera.referencePath != null;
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
          Shutter(
            auto: auto,
            progress: camera.autoCapture.progress,
            color: stateColor(camera),
            onPressed: ready
                ? () => _run(() async => camera.takePicture())
                : null,
          ),
          ModeSwitch(
            auto: auto,
            onChanged: camera.isInitialized && (canAuto || auto)
                ? camera.setAutoCapture
                : null,
          ),
          Text(
            auto
                ? 'Takes the photo when you are lined up and still'
                : widget.title,
            style: const TextStyle(color: Palette.muted, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel(this.text, {this.onClose});

  final String text;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
      decoration: BoxDecoration(
        color: Palette.ink.withValues(alpha: 0.88),
        borderRadius: BorderRadius.circular(6),
        border: const Border(left: BorderSide(color: Palette.signal, width: 4)),
      ),
      child: Row(
        children: [
          Expanded(child: Text(text, style: const TextStyle(fontSize: 14))),
          if (onClose != null)
            IconButton(
              tooltip: 'Dismiss',
              icon: const Icon(Icons.close, size: 18),
              onPressed: onClose,
            ),
        ],
      ),
    );
  }
}
