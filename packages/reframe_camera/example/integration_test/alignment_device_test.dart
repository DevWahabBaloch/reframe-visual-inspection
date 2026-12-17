// Runs on a real phone, pointed at a still, detailed scene:
//   flutter drive --driver=test_driver/integration_test.dart \
//     --target=integration_test/alignment_device_test.dart -d <device>
//
// The phone is not moved. Movement is simulated by altering the reference photo.
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:reframe_camera/reframe_camera.dart';

/// Also written to a file, so results can be read without a debugger attached:
/// tmp/reframe_results.txt in the app's container.
final results = File('${Directory.systemTemp.path}/reframe_results.txt');

void log(String message) {
  debugPrint('REFRAME $message');
  results.writeAsStringSync('$message\n', mode: FileMode.append);
}

Future<String> save(
  ui.Picture picture,
  int width,
  int height,
  String name,
) async {
  final image = await picture.toImage(width, height);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  final file = File('${Directory.systemTemp.path}/$name.png');
  await file.writeAsBytes(bytes!.buffer.asUint8List());
  return file.path;
}

/// A copy of [source] with its content shifted (fraction of width) and turned.
Future<String> altered(
  ui.Image source,
  String name, {
  double dx = 0,
  double degrees = 0,
}) {
  final w = source.width.toDouble(), h = source.height.toDouble();
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder)
    ..translate(w / 2 + dx * w, h / 2)
    ..rotate(degrees * math.pi / 180)
    ..drawImage(source, ui.Offset(-w / 2, -h / 2), ui.Paint());
  return save(recorder.endRecording(), source.width, source.height, name);
}

/// Random shapes: detailed, but certainly not the room.
Future<String> unrelated(bool shapes) {
  final random = math.Random(7);
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder)
    ..drawColor(const Color(0xFF888888), BlendMode.src);
  for (var i = 0; shapes && i < 400; i++) {
    canvas.drawRect(
      Rect.fromLTWH(
        random.nextDouble() * 720,
        random.nextDouble() * 960,
        8 + random.nextDouble() * 70,
        8 + random.nextDouble() * 50,
      ),
      Paint()..color = Color(0xFF000000 | random.nextInt(0xFFFFFF)),
    );
  }
  return save(recorder.endRecording(), 720, 960, shapes ? 'shapes' : 'flat');
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'capture and alignment on a device',
    (tester) async {
      if (results.existsSync()) results.deleteSync();
      log('started');
      final camera = ReframeCameraController();
      final errors = <String>[];
      camera.errors.listen((e) => errors.add('${e.code} ${e.message}'));
      expect(await camera.requestPermission(), isTrue);
      await camera.initialize();
      await tester.pumpWidget(
        MaterialApp(home: ReframeCameraPreview(controller: camera)),
      );

      Future<void> wait(int ms) async {
        await Future<void>.delayed(Duration(milliseconds: ms));
        await tester.pump();
      }

      // Let a propped phone settle after the launch before the first photo.
      await wait(10000);
      final session = camera.session!;
      log(
        'session ${session.activeBackend.name} '
        '${session.previewWidth}x${session.previewHeight} '
        'sharpness ${camera.analysis?.sharpness.toStringAsFixed(0)} '
        'luma ${camera.analysis?.meanLuma.toStringAsFixed(0)}',
      );

      final photo = await camera.takePicture();
      final buffer = await ui.ImmutableBuffer.fromFilePath(photo.path);
      final codec = await ui.instantiateImageCodecFromBuffer(
        buffer,
        targetWidth: 960,
      );
      final image = (await codec.getNextFrame()).image;
      log(
        'photo ${photo.width}x${photo.height} shown as '
        '${image.width}x${image.height} iso ${photo.iso} '
        'focal ${photo.focalLengthMm}',
      );

      final failures = <String>[];
      Future<void> scenario(
        String name,
        String reference,
        Set<Guidance> allowed, {
        double zoom = 1,
      }) async {
        await camera.setZoom(zoom);
        await wait(800);
        await camera.setReference(reference);
        await wait(3000);
        final r = camera.alignment;
        final ok = allowed.contains(camera.guidance);
        if (!ok) failures.add(name);
        log(
          '${ok ? 'PASS' : 'FAIL'} $name: ${camera.guidance?.name} '
          '${r?.status.name} score ${r?.score.toStringAsFixed(0)} '
          'x ${r?.offsetX.toStringAsFixed(3)} y ${r?.offsetY.toStringAsFixed(3)} '
          'scale ${r?.scale.toStringAsFixed(3)} '
          'rot ${r?.rotationDegrees.toStringAsFixed(1)} inliers ${r?.inliers} '
          '${(r?.processingMicros ?? 0) ~/ 1000}ms '
          'gyro ${camera.analysis?.angularVelocity?.toStringAsFixed(3)}',
        );
        await camera.clearReference();
      }

      final same = photo.path;
      await scenario('same view', same, {Guidance.aligned});
      await scenario('zoomed in', same, {Guidance.moveFarther}, zoom: 1.25);
      await scenario('content right', await altered(image, 'l', dx: -0.1), {
        Guidance.moveRight,
      });
      await scenario('content left', await altered(image, 'r', dx: 0.1), {
        Guidance.moveLeft,
      });
      await scenario(
        'content clockwise',
        await altered(image, 'c', degrees: -9),
        {Guidance.rotateClockwise},
      );
      await scenario(
        'content counterclockwise',
        await altered(image, 'a', degrees: 9),
        {Guidance.rotateCounterclockwise},
      );
      await scenario('unrelated picture', await unrelated(true), {
        Guidance.notRecognised,
      });

      // Tells a phone that shifted after the first photo (old reference stays
      // off, fresh one is aligned) from photos that never match live frames.
      await scenario('first photo again', same, {Guidance.aligned});
      final second = await camera.takePicture();
      await scenario('fresh photo', second.path, {Guidance.aligned});
      await File(second.path).delete();

      await expectLater(
        camera.setReference(await unrelated(false)),
        throwsA(anything),
      );
      log('PASS blank reference refused');

      await camera.setZoom(1);
      await camera.setTorch(true);
      await wait(800);
      await camera.setTorch(false);
      log('torch on and off accepted');

      await camera.dispose();
      final front = ReframeCameraController(lensDirection: LensDirection.front);
      await front.initialize();
      await wait(1500);
      final selfie = await front.takePicture();
      log('front photo ${selfie.width}x${selfie.height}');
      await File(selfie.path).delete();
      await front.dispose();
      await File(photo.path).delete();

      log('errors: $errors');
      log('done, failures: $failures');
      expect(failures, isEmpty);
    },
    timeout: const Timeout(Duration(minutes: 4)),
  );
}
