import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:reframe_camera/reframe_camera.dart';

import '../data/services.dart';
import 'controls.dart';
import 'motion.dart';
import 'theme.dart';
import 'viewfinder.dart';

const _c = ReframeColors.dark;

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
        Haptics.medium();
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
    // A dark surround keeps the eye on the picture, in either system theme.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayStyle(Brightness.dark),
      child: Theme(
        data: buildTheme(Brightness.dark),
        child: Scaffold(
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
        ),
      ),
    );
  }

  (String, Color) _status(ReframeCameraController camera) {
    if (!camera.isInitialized) return ('Starting', _c.muted);
    if (camera.isCapturing) return ('Saving', _c.attention);
    final warnings = camera.quality?.warnings ?? const <QualityWarning>{};
    for (final entry in warningText.entries) {
      if (warnings.contains(entry.key)) {
        return (entry.value, _c.attention);
      }
    }
    return ('Ready', _c.good);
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
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.of(context).pop(),
          ),
          Expanded(
            child: Center(
              child: AnimatedContainer(
                duration: Motion.state,
                padding: const EdgeInsets.symmetric(
                  horizontal: Gap.m,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.circle, size: 8, color: color),
                    const SizedBox(width: Gap.s),
                    Text(
                      status,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (widget.referencePath != null)
            IconButton(
              tooltip: 'Reference overlay',
              color: _ghost == 0 ? _c.muted : _c.text,
              icon: Icon(
                _ghost == 0 ? Icons.layers_clear_outlined : Icons.layers,
              ),
              onPressed: () =>
                  setState(() => _ghost = (_ghost + 1) % _ghostLevels.length),
            ),
          IconButton(
            tooltip: 'Torch',
            color: _torch ? _c.attention : _c.text,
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
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: opacity),
                        duration: Motion.state,
                        builder: (context, value, _) => Image.file(
                          File(reference),
                          fit: BoxFit.cover,
                          cacheWidth: 1080,
                          opacity: AlwaysStoppedAnimation(value),
                        ),
                      ),
                    ),
            ),
            ViewfinderHud(camera),
            // The blink of a shutter.
            IgnorePointer(
              child: AnimatedOpacity(
                opacity: camera.isCapturing && !reduceMotion(context) ? 0.6 : 0,
                duration: const Duration(milliseconds: 90),
                child: const ColoredBox(color: Colors.white),
              ),
            ),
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
          const SizedBox(height: Gap.m),
          Shutter(
            auto: auto,
            progress: camera.autoCapture.progress,
            color: stateColor(camera),
            onPressed: ready
                ? () => _run(() async => camera.takePicture())
                : null,
          ),
          const SizedBox(height: Gap.m),
          ModeSwitch(
            auto: auto,
            onChanged: camera.isInitialized && (canAuto || auto)
                ? camera.setAutoCapture
                : null,
          ),
          const SizedBox(height: Gap.s),
          Text(
            auto
                ? 'Takes the photo when you are lined up and still'
                : widget.title,
            textAlign: TextAlign.center,
            style: TextStyle(color: _c.muted, fontSize: 13),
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
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      decoration: BoxDecoration(
        color: _c.bg.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(Corners.button),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline, size: 20, color: _c.attention),
          const SizedBox(width: Gap.m),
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
