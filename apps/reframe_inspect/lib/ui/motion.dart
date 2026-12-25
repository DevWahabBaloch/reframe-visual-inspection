import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Durations and curves. Most interactions sit between 150 and 400 ms.
abstract final class Motion {
  static const press = Duration(milliseconds: 150);
  static const state = Duration(milliseconds: 250);
  static const enter = Duration(milliseconds: 350);
  static const stagger = Duration(milliseconds: 40);

  static const ease = Curves.easeOutCubic;

  /// A quick settle with a small overshoot, for things that "lock" in place.
  static const snap = Cubic(0.2, 1.4, 0.4, 1);
}

/// True when the system asks for less motion.
bool reduceMotion(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context) ||
    View.of(context).platformDispatcher.accessibilityFeatures.reduceMotion;

abstract final class Haptics {
  static void select() => HapticFeedback.selectionClick();
  static void light() => HapticFeedback.lightImpact();
  static void medium() => HapticFeedback.mediumImpact();
  static void heavy() => HapticFeedback.heavyImpact();
}

/// The platform's own page transition, or a plain fade with reduced motion.
class CalmTransitions extends PageTransitionsBuilder {
  const CalmTransitions(this.platform);

  final PageTransitionsBuilder platform;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => reduceMotion(context)
      ? FadeTransition(opacity: animation, child: child)
      : platform.buildTransitions(
          route,
          context,
          animation,
          secondaryAnimation,
          child,
        );
}

/// Shrinks slightly while a finger is down. It only listens, so the child keeps
/// handling the tap itself.
class PressScale extends StatefulWidget {
  const PressScale({super.key, required this.child, this.enabled = true});

  final Widget child;
  final bool enabled;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _down = false;

  void _set(bool down) {
    if (mounted && down != _down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => _set(widget.enabled),
    onPointerUp: (_) => _set(false),
    onPointerCancel: (_) => _set(false),
    child: AnimatedScale(
      scale: _down && !reduceMotion(context) ? 0.97 : 1,
      duration: Motion.press,
      curve: Motion.ease,
      child: widget.child,
    ),
  );
}

/// Fades and lifts its child in once, [index] steps after the screen appears.
class Reveal extends StatefulWidget {
  const Reveal({super.key, this.index = 0, required this.child});

  final int index;
  final Widget child;

  @override
  State<Reveal> createState() => _RevealState();
}

class _RevealState extends State<Reveal> with SingleTickerProviderStateMixin {
  late final int _steps = widget.index.clamp(0, 6);
  late final _total = Motion.enter + Motion.stagger * _steps;
  late final _controller = AnimationController(vsync: this, duration: _total);
  late final _curve = CurvedAnimation(
    parent: _controller,
    curve: Interval(
      (Motion.stagger * _steps).inMicroseconds / _total.inMicroseconds,
      1,
      curve: Motion.ease,
    ),
  );

  @override
  void initState() {
    super.initState();
    _controller.forward();
  }

  @override
  void dispose() {
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = reduceMotion(context);
    return AnimatedBuilder(
      animation: _curve,
      child: widget.child,
      builder: (context, child) => Opacity(
        opacity: _curve.value,
        alwaysIncludeSemantics: true,
        child: Transform.translate(
          offset: Offset(0, still ? 0 : 16 * (1 - _curve.value)),
          child: child,
        ),
      ),
    );
  }
}
