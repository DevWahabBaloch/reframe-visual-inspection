import 'package:flutter/widgets.dart';

import 'controller.dart';

/// Shows the native camera texture, filling its parent. Tapping focuses there.
class ReframeCameraPreview extends StatelessWidget {
  const ReframeCameraPreview({
    super.key,
    required this.controller,
    this.fit = BoxFit.cover,
    this.overlay,
  });

  final ReframeCameraController controller;
  final BoxFit fit;

  /// Drawn in the preview's coordinate space, e.g. a reference ghost image.
  final Widget? overlay;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final session = controller.session;
        if (session == null) {
          return const ColoredBox(color: Color(0xFF000000));
        }
        final turns = session.rotationDegrees ~/ 90;
        final width = session.previewWidth.toDouble();
        final height = session.previewHeight.toDouble();
        // Size of the picture once it is upright.
        final size = turns.isOdd ? Size(height, width) : Size(width, height);
        Widget texture = RotatedBox(
          quarterTurns: turns,
          child: Texture(textureId: session.textureId),
        );
        if (session.mirrored) {
          texture = Transform.flip(flipX: true, child: texture);
        }
        return ClipRect(
          child: FittedBox(
            fit: fit,
            child: SizedBox.fromSize(
              size: size,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: controller.capabilities?.supportsFocusPoint ?? false
                    ? (tap) => controller
                          .setFocusPoint(
                            tap.localPosition.dx / size.width,
                            tap.localPosition.dy / size.height,
                          )
                          // A focus request superseded by the next tap is fine.
                          .catchError((_) {})
                    : null,
                child: Stack(
                  fit: StackFit.expand,
                  children: [texture, ?overlay],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
