import 'package:flutter/material.dart';
import 'package:reframe_camera/reframe_camera.dart';

import 'motion.dart';
import 'theme.dart';
import 'widgets.dart';

/// What the movement instruction says and shows. Directions are the phone's.
const instructions = <Guidance, (String, IconData)>{
  Guidance.searching: ('Looking for the reference', Icons.search),
  Guidance.improveLighting: ('Add more light', Icons.light_mode_outlined),
  Guidance.notRecognised: ('This is not the reference', Icons.help_outline),
  Guidance.rotateClockwise: ('Rotate right', Icons.rotate_right),
  Guidance.rotateCounterclockwise: ('Rotate left', Icons.rotate_left),
  Guidance.moveCloser: ('Move closer', Icons.zoom_in),
  Guidance.moveFarther: ('Step back', Icons.zoom_out),
  Guidance.moveLeft: ('Move left', Icons.arrow_back),
  Guidance.moveRight: ('Move right', Icons.arrow_forward),
  Guidance.tiltUp: ('Tilt up', Icons.arrow_upward),
  Guidance.tiltDown: ('Tilt down', Icons.arrow_downward),
  Guidance.aligned: ('Aligned', Icons.check),
};

const warningText = <QualityWarning, String>{
  QualityWarning.tooDark: 'Too dark',
  QualityWarning.tooBright: 'Too bright',
  QualityWarning.moving: 'Hold still',
  QualityWarning.blurry: 'Not sharp',
  QualityWarning.lowContrast: 'Little detail',
};

const _c = ReframeColors.dark;

/// The colour that sums up the current state.
Color stateColor(ReframeCameraController camera) => switch (camera.guidance) {
  Guidance.aligned => _c.good,
  null => _c.text,
  _ => _c.attention,
};

/// Framing marks, the movement instruction and the match meter.
///
/// The marks are the "lock-on": they sit loose while the view is far off, draw
/// in as the match improves, and snap tight with a tap of haptics once aligned.
class ViewfinderHud extends StatefulWidget {
  const ViewfinderHud(this.camera, {super.key});

  final ReframeCameraController camera;

  @override
  State<ViewfinderHud> createState() => _ViewfinderHudState();
}

class _ViewfinderHudState extends State<ViewfinderHud> {
  late bool _aligned = widget.camera.guidance == Guidance.aligned;

  @override
  void didUpdateWidget(ViewfinderHud old) {
    super.didUpdateWidget(old);
    final aligned = widget.camera.guidance == Guidance.aligned;
    if (aligned && !_aligned) Haptics.medium();
    _aligned = aligned;
  }

  @override
  Widget build(BuildContext context) {
    final camera = widget.camera;
    final guidance = camera.guidance;
    final color = stateColor(camera);
    final alignment = camera.alignment;
    final score = alignment?.status == AlignmentStatus.ok
        ? alignment!.score
        : 0.0;
    final locked = guidance == Guidance.aligned;
    final still = reduceMotion(context);
    final inset = guidance == null || locked || still
        ? 12.0
        : 26 - 14 * (score / 100).clamp(0.0, 1.0);
    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(end: inset),
            duration: still ? Duration.zero : Motion.enter,
            curve: locked ? Motion.snap : Motion.ease,
            builder: (context, inset, _) => TweenAnimationBuilder<double>(
              tween: Tween(end: locked ? 1 : 0),
              duration: still ? Duration.zero : Motion.enter,
              curve: Motion.ease,
              builder: (context, lock, _) => CustomPaint(
                painter: BracketPainter(
                  color: color,
                  inset: inset,
                  arm: 28 + 20 * lock,
                  stroke: 3 + 2 * lock,
                  radius: 8,
                ),
              ),
            ),
          ),
          // A thin frame that closes the gaps between the marks on lock.
          AnimatedOpacity(
            opacity: locked ? 1 : 0,
            duration: Motion.state,
            child: Container(
              margin: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                border: Border.all(color: _c.good.withValues(alpha: 0.55)),
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ),
          if (guidance != null) ...[
            Center(
              child: AnimatedSwitcher(
                duration: Motion.state,
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: still
                      ? child
                      : ScaleTransition(
                          scale: Tween(begin: 0.7, end: 1.0).animate(animation),
                          child: child,
                        ),
                ),
                child: Icon(
                  instructions[guidance]!.$2,
                  key: ValueKey(guidance),
                  size: 76,
                  color: color,
                  shadows: const [Shadow(blurRadius: 14)],
                ),
              ),
            ),
            Positioned(
              // Inside the marks, so they stay visible around it.
              left: 36,
              right: 36,
              bottom: 36,
              child: Semantics(
                liveRegion: true,
                child: _Instruction(
                  text: instructions[guidance]!.$1,
                  color: color,
                  score: score,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Instruction extends StatelessWidget {
  const _Instruction({
    required this.text,
    required this.color,
    required this.score,
  });

  final String text;
  final Color color;
  final double score;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      decoration: BoxDecoration(
        color: _c.bg.withValues(alpha: 0.88),
        borderRadius: BorderRadius.circular(Corners.button),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                child: Text(
                  text,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: Gap.s),
              Text(
                score.toStringAsFixed(0),
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w600,
                  fontFeatures: digits,
                  color: color,
                ),
              ),
              Text(' match', style: TextStyle(fontSize: 12, color: _c.muted)),
            ],
          ),
          const SizedBox(height: 8),
          TweenAnimationBuilder<double>(
            tween: Tween(end: score / 100),
            duration: Motion.state,
            builder: (context, value, _) => LinearProgressIndicator(
              value: value,
              minHeight: 4,
              borderRadius: BorderRadius.circular(2),
              color: color,
              backgroundColor: _c.line,
            ),
          ),
        ],
      ),
    );
  }
}
