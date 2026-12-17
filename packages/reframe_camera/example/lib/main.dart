import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:reframe_camera/reframe_camera.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(MaterialApp(theme: ThemeData.dark(), home: const CameraPage()));
}

class CameraPage extends StatefulWidget {
  const CameraPage({super.key});

  @override
  State<CameraPage> createState() => _CameraPageState();
}

class _CameraPageState extends State<CameraPage> {
  ReframeCameraController? _camera;
  final _subscriptions = <StreamSubscription<Object?>>[];
  CameraBackend _backend = CameraBackend.automatic;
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
    final camera = ReframeCameraController(
      backend: _backend,
      lensDirection: _lens,
    );
    setState(() {
      _camera = camera;
      _message = null;
      _zoom = 1;
      _torch = false;
    });
    try {
      if (!await camera.requestPermission()) {
        _show('Camera permission was denied. Enable it in Settings.');
      } else {
        await camera.initialize();
        _subscriptions.add(
          camera.captures.listen((photo) {
            HapticFeedback.mediumImpact();
            if (mounted) setState(() => _last = photo);
          }),
        );
        _subscriptions.add(camera.errors.listen((e) => _show('$e')));
      }
    } on PlatformException catch (e) {
      _show('${e.code}: ${e.message}');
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

  /// Runs a camera command and reports its failure on screen.
  Future<void> _run(Future<void> Function() command) async {
    try {
      await command();
    } catch (e) {
      _show('$e');
    }
  }

  @override
  void dispose() {
    _close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final camera = _camera;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: camera == null
            ? const Center(child: CircularProgressIndicator())
            : Column(
                children: [
                  Expanded(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ListenableBuilder(
                          listenable: camera,
                          builder: (_, _) => ReframeCameraPreview(
                            controller: camera,
                            fit: BoxFit.contain,
                            overlay: camera.referencePath == null
                                ? null
                                : IgnorePointer(
                                    child: Image.file(
                                      File(camera.referencePath!),
                                      fit: BoxFit.cover,
                                      cacheWidth: 1080,
                                      opacity: const AlwaysStoppedAnimation(
                                        0.35,
                                      ),
                                    ),
                                  ),
                          ),
                        ),
                        Align(
                          alignment: Alignment.topRight,
                          child: Padding(
                            padding: const EdgeInsets.all(8),
                            child: ListenableBuilder(
                              listenable: camera,
                              builder: (_, _) => _referenceControls(camera),
                            ),
                          ),
                        ),
                        Align(
                          alignment: Alignment.topLeft,
                          child: ListenableBuilder(
                            listenable: camera,
                            builder: (_, _) => _Diagnostics(camera),
                          ),
                        ),
                        if (_message != null)
                          Align(
                            alignment: Alignment.bottomCenter,
                            child: Material(
                              color: Colors.red.shade900,
                              child: ListTile(
                                title: Text(_message!),
                                trailing: const Icon(Icons.close),
                                onTap: () => setState(() => _message = null),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  ListenableBuilder(
                    listenable: camera,
                    builder: (_, _) => _controls(camera),
                  ),
                ],
              ),
      ),
    );
  }

  static const _instructions = {
    Guidance.searching: 'Looking for the reference',
    Guidance.improveLighting: 'Too little detail: improve the lighting',
    Guidance.notRecognised: 'Reference not recognised',
    Guidance.rotateClockwise: 'Rotate clockwise',
    Guidance.rotateCounterclockwise: 'Rotate counterclockwise',
    Guidance.moveCloser: 'Move closer',
    Guidance.moveFarther: 'Move farther away',
    Guidance.moveLeft: 'Move left',
    Guidance.moveRight: 'Move right',
    Guidance.tiltUp: 'Tilt up',
    Guidance.tiltDown: 'Tilt down',
    Guidance.aligned: 'Aligned: hold steady',
  };

  static String _percent(double? fraction) =>
      '${((fraction ?? 0) * 100).toStringAsFixed(1)}%';

  Widget _referenceControls(ReframeCameraController camera) {
    final guidance = camera.guidance;
    final last = _last;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (guidance == null)
          FilledButton(
            onPressed:
                last == null ||
                    !camera.isInitialized ||
                    _lens != LensDirection.back
                ? null
                : () => _run(() => camera.setReference(last.path)),
            child: const Text('Use last photo as reference'),
          )
        else ...[
          FilledButton.tonal(
            onPressed: () => _run(camera.clearReference),
            child: const Text('Clear reference'),
          ),
          Container(
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.all(8),
            color: guidance == Guidance.aligned
                ? Colors.green.shade800
                : Colors.black87,
            child: Text(
              '${_instructions[guidance]}\n'
              'score ${camera.alignment?.score.toStringAsFixed(0) ?? '-'}  '
              'inliers ${camera.alignment?.inliers ?? 0}  '
              '${(camera.alignment?.processingMicros ?? 0) ~/ 1000} ms\n'
              'x ${_percent(camera.alignment?.offsetX)}  '
              'y ${_percent(camera.alignment?.offsetY)}  '
              'size ${_percent((camera.alignment?.scale ?? 1) - 1)}  '
              'rot ${camera.alignment?.rotationDegrees.toStringAsFixed(1)}°',
              textAlign: TextAlign.end,
            ),
          ),
        ],
      ],
    );
  }

  Widget _controls(ReframeCameraController camera) {
    final caps = camera.capabilities;
    final auto = camera.autoCapture.phase != AutoCapturePhase.disabled;
    final ready = camera.isInitialized && !camera.isCapturing;
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (caps != null && caps.maxZoom > caps.minZoom)
            Slider(
              value: _zoom.clamp(caps.minZoom, caps.maxZoom),
              min: caps.minZoom,
              max: caps.maxZoom.clamp(caps.minZoom, 10),
              label: 'Zoom',
              onChanged: (value) {
                setState(() => _zoom = value);
                _run(() => camera.setZoom(value));
              },
            ),
          LinearProgressIndicator(value: camera.autoCapture.progress),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              SizedBox(
                width: 56,
                height: 56,
                child: _last == null
                    ? null
                    : Image.file(
                        File(_last!.path),
                        fit: BoxFit.cover,
                        cacheWidth: 160,
                        semanticLabel: 'Last photo',
                      ),
              ),
              IconButton(
                tooltip: 'Torch',
                icon: Icon(_torch ? Icons.flash_on : Icons.flash_off),
                onPressed: caps?.hasTorch ?? false
                    ? () => _run(() async {
                        await camera.setTorch(!_torch);
                        setState(() => _torch = !_torch);
                      })
                    : null,
              ),
              IconButton.filled(
                tooltip: 'Take photo',
                iconSize: 44,
                icon: const Icon(Icons.camera),
                onPressed: ready
                    ? () => _run(() async => camera.takePicture())
                    : null,
              ),
              IconButton(
                tooltip: 'Automatic capture',
                isSelected: auto,
                icon: const Icon(Icons.motion_photos_auto_outlined),
                selectedIcon: const Icon(Icons.motion_photos_auto),
                onPressed: camera.isInitialized
                    ? () => camera.setAutoCapture(!auto)
                    : null,
              ),
              IconButton(
                tooltip: 'Switch camera',
                icon: const Icon(Icons.cameraswitch),
                onPressed: () {
                  _lens = _lens == LensDirection.back
                      ? LensDirection.front
                      : LensDirection.back;
                  _open();
                },
              ),
            ],
          ),
          if (Platform.isAndroid)
            SegmentedButton<CameraBackend>(
              segments: const [
                ButtonSegment(
                  value: CameraBackend.automatic,
                  label: Text('Auto'),
                ),
                ButtonSegment(
                  value: CameraBackend.cameraX,
                  label: Text('CameraX'),
                ),
                ButtonSegment(
                  value: CameraBackend.camera2,
                  label: Text('Camera2'),
                ),
              ],
              selected: {_backend},
              onSelectionChanged: (selection) {
                _backend = selection.first;
                _open();
              },
            ),
        ],
      ),
    );
  }
}

class _Diagnostics extends StatelessWidget {
  const _Diagnostics(this.camera);

  final ReframeCameraController camera;

  @override
  Widget build(BuildContext context) {
    final a = camera.analysis;
    final session = camera.session;
    if (a == null || session == null) return const SizedBox.shrink();
    final warnings = camera.quality!.warnings.map((w) => w.name).join(', ');
    return Container(
      color: Colors.black54,
      padding: const EdgeInsets.all(8),
      child: Text(
        '${session.activeBackend.name} '
        '${session.previewWidth}x${session.previewHeight}\n'
        'sharpness ${a.sharpness.toStringAsFixed(0)}  '
        'luma ${a.meanLuma.toStringAsFixed(0)}\n'
        'gyro ${a.angularVelocity?.toStringAsFixed(2) ?? 'n/a'}  '
        'diff ${a.frameDifference.toStringAsFixed(1)}\n'
        'analysis ${a.processingMicros} µs\n'
        '${warnings.isEmpty ? 'frame OK' : warnings}\n'
        'auto: ${camera.autoCapture.phase.name}',
        style: const TextStyle(fontSize: 12),
      ),
    );
  }
}
