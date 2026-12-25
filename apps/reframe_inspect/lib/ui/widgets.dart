import 'dart:io';

import 'package:flutter/material.dart';

import 'motion.dart';
import 'theme.dart';

/// The four corner marks of a viewfinder: Reframe's signature.
class BracketPainter extends CustomPainter {
  const BracketPainter({
    required this.color,
    this.arm = 12,
    this.stroke = 2,
    this.radius = 4,
    this.inset = 0,
  });

  final Color color;
  final double arm, stroke, radius, inset;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final box = (Offset.zero & size).deflate(inset + stroke / 2);
    for (final (corner, dx, dy) in [
      (box.topLeft, 1.0, 1.0),
      (box.topRight, -1.0, 1.0),
      (box.bottomLeft, 1.0, -1.0),
      (box.bottomRight, -1.0, -1.0),
    ]) {
      canvas.drawPath(
        Path()
          ..moveTo(corner.dx, corner.dy + dy * arm)
          ..lineTo(corner.dx, corner.dy + dy * radius)
          ..quadraticBezierTo(
            corner.dx,
            corner.dy,
            corner.dx + dx * radius,
            corner.dy,
          )
          ..lineTo(corner.dx + dx * arm, corner.dy),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(BracketPainter old) =>
      old.color != color || old.inset != inset || old.arm != arm;
}

/// A photo thumbnail. With a [mark] colour it is framed by brackets.
class PhotoThumb extends StatelessWidget {
  const PhotoThumb({
    super.key,
    required this.path,
    this.size = 56,
    this.mark,
    this.dim = false,
    this.icon = Icons.add_a_photo_outlined,
    this.heroTag,
  });

  final String? path;
  final double size;
  final Color? mark;

  /// Shows the picture faintly, for a view that is still to be taken.
  final bool dim;
  final IconData icon;
  final Object? heroTag;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget picture = ClipRRect(
      borderRadius: BorderRadius.circular(Corners.thumb),
      child: path == null
          ? ColoredBox(
              color: c.raised,
              child: Icon(icon, color: c.muted, size: size * 0.36),
            )
          : Image.file(
              File(path!),
              fit: BoxFit.cover,
              width: double.infinity,
              height: double.infinity,
              cacheWidth: (size * 3).round(),
              opacity: dim ? const AlwaysStoppedAnimation(0.4) : null,
            ),
    );
    if (heroTag != null) picture = Hero(tag: heroTag!, child: picture);
    return SizedBox.square(
      dimension: size,
      child: mark == null
          ? picture
          : CustomPaint(
              foregroundPainter: BracketPainter(
                color: mark!,
                arm: size * 0.2,
                radius: Corners.thumb,
              ),
              child: Padding(padding: const EdgeInsets.all(5), child: picture),
            ),
    );
  }
}

/// A tappable card with press feedback.
class Tile extends StatelessWidget {
  const Tile({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(Gap.m),
    this.borderColor,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.s),
      child: PressScale(
        enabled: onTap != null,
        child: Semantics(
          button: onTap != null,
          child: Material(
            color: c.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(Corners.card),
              side: BorderSide(color: borderColor ?? c.line),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Padding(padding: padding, child: child),
            ),
          ),
        ),
      ),
    );
  }
}

/// Small coloured words with an icon, so state never relies on colour alone.
class Status extends StatelessWidget {
  const Status(this.text, {super.key, required this.color, this.icon});

  final String text;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (icon != null) ...[
        Icon(icon, size: 15, color: color),
        const SizedBox(width: Gap.xs),
      ],
      Flexible(
        child: Text(
          text,
          style: context.type.bodySmall?.copyWith(
            color: color,
            fontWeight: FontWeight.w500,
            fontFeatures: digits,
          ),
        ),
      ),
    ],
  );
}

/// The large title at the top of a screen's content.
class PageTitle extends StatelessWidget {
  const PageTitle(this.title, {super.key, this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Semantics(
        header: true,
        child: Text(title, style: context.type.displaySmall),
      ),
      if (subtitle != null) ...[
        const SizedBox(height: Gap.xs),
        Text(
          subtitle!,
          style: context.type.bodyMedium?.copyWith(color: context.colors.muted),
        ),
      ],
    ],
  );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: Gap.xl, bottom: Gap.s),
    child: ConstrainedBox(
      constraints: BoxConstraints(minHeight: trailing == null ? 24 : 48),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(title, style: context.type.titleMedium),
            ),
          ),
          ?trailing,
        ],
      ),
    ),
  );
}

/// The screen's main actions, held at the bottom within thumb reach.
class BottomActions extends StatelessWidget {
  const BottomActions({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(Gap.screen, Gap.s, Gap.screen, Gap.l),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
}

/// A tinted panel that states something and, optionally, offers the fix.
class Notice extends StatelessWidget {
  const Notice({
    super.key,
    required this.color,
    required this.icon,
    this.title,
    this.body,
    this.action,
  });

  final Color color;
  final IconData icon;
  final String? title, body;
  final Widget? action;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: Motion.state,
    width: double.infinity,
    padding: const EdgeInsets.all(Gap.l),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.09),
      borderRadius: BorderRadius.circular(Corners.card),
      border: Border.all(color: color.withValues(alpha: 0.35)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: color, size: 22),
        const SizedBox(width: Gap.m),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (title != null)
                Text(
                  title!,
                  style: context.type.titleSmall?.copyWith(color: color),
                ),
              if (body != null) Text(body!, style: context.type.bodyMedium),
              ?action,
            ],
          ),
        ),
      ],
    ),
  );
}

/// Grey blocks that stand in for content while it loads.
class Skeleton extends StatefulWidget {
  const Skeleton({super.key, this.rows = 3, this.height = 80});

  final int rows;
  final double height;

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton>
    with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    reduceMotion(context) ? _pulse.stop() : _pulse.repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Loading',
    child: FadeTransition(
      opacity: Tween(begin: 1.0, end: 0.45).animate(_pulse),
      child: Padding(
        padding: const EdgeInsets.all(Gap.screen),
        child: SingleChildScrollView(
          physics: const NeverScrollableScrollPhysics(),
          child: Column(
            children: [
              for (var i = 0; i < widget.rows; i++)
                Container(
                  height: widget.height,
                  margin: const EdgeInsets.only(bottom: Gap.s),
                  decoration: BoxDecoration(
                    color: context.colors.raised,
                    borderRadius: BorderRadius.circular(Corners.card),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// An icon that the brackets close in on, for empty and first-run states.
class Framed extends StatelessWidget {
  const Framed(this.icon, {super.key, this.size = 132});

  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ExcludeSemantics(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: reduceMotion(context) ? 1 : 0, end: 1),
        duration: const Duration(milliseconds: 600),
        curve: Motion.snap,
        builder: (context, t, _) => CustomPaint(
          size: Size.square(size),
          painter: BracketPainter(
            color: c.attentionFill,
            arm: size * 0.18,
            stroke: 3,
            radius: 10,
            inset: -14 * (1 - t),
          ),
          child: SizedBox.square(
            dimension: size,
            child: Icon(icon, size: size * 0.42, color: c.text),
          ),
        ),
      ),
    );
  }
}

/// A rounded sheet of choices. Returns the value of the one tapped.
Future<T?> showChoices<T>(
  BuildContext context, {
  String? title,
  required List<(T, IconData, String, String?)> choices,
  T? destructive,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  builder: (context) => SafeArea(
    child: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (title != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Gap.screen,
                0,
                Gap.screen,
                Gap.m,
              ),
              child: Text(title, style: context.type.headlineSmall),
            ),
          for (final (value, icon, label, detail) in choices)
            ListTile(
              minTileHeight: 56,
              contentPadding: const EdgeInsets.symmetric(horizontal: Gap.xl),
              leading: Icon(
                icon,
                color: value == destructive ? context.colors.alert : null,
              ),
              title: Text(label, style: context.type.titleMedium),
              subtitle: detail == null
                  ? null
                  : Text(detail, style: context.type.bodySmall),
              onTap: () {
                Haptics.select();
                Navigator.pop(context, value);
              },
            ),
          const SizedBox(height: Gap.s),
        ],
      ),
    ),
  ),
);
