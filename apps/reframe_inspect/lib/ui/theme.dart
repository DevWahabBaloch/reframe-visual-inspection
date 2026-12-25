import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'motion.dart';

/// Reframe looks like a survey instrument: neutral surfaces, ink buttons, and
/// colour only where it means something.
///
/// - [attention] (amber): framing, lining up, something that needs you.
/// - [good] (green): matched, unchanged, intact.
/// - [alert] (red): a confirmed change, or something destructive.
///
/// Every text colour is at least 5.7:1 on [bg] and [surface].
class ReframeColors extends ThemeExtension<ReframeColors> {
  const ReframeColors({
    required this.bg,
    required this.surface,
    required this.raised,
    required this.line,
    required this.text,
    required this.muted,
    required this.attention,
    required this.attentionFill,
    required this.good,
    required this.alert,
  });

  final Color bg, surface, raised, line, text, muted;

  /// Amber for text and icons.
  final Color attention;

  /// Amber for shapes: brackets, meters and boxes.
  final Color attentionFill;
  final Color good, alert;

  static const light = ReframeColors(
    bg: Color(0xFFF4F4F1),
    surface: Color(0xFFFFFFFF),
    raised: Color(0xFFEAEAE5),
    line: Color(0xFFDCDDD8),
    text: Color(0xFF15181B),
    muted: Color(0xFF555B63),
    attention: Color(0xFF855400),
    attentionFill: Color(0xFFE59A00),
    good: Color(0xFF0B6E40),
    alert: Color(0xFFB3261E),
  );

  static const dark = ReframeColors(
    bg: Color(0xFF0C0E10),
    surface: Color(0xFF16191D),
    raised: Color(0xFF22262C),
    line: Color(0xFF2C3138),
    text: Color(0xFFF1F0EB),
    muted: Color(0xFFA3A9B1),
    attention: Color(0xFFFFB42E),
    attentionFill: Color(0xFFFFB42E),
    good: Color(0xFF46D38C),
    alert: Color(0xFFFF7A6E),
  );

  @override
  ReframeColors copyWith() => this;

  @override
  ReframeColors lerp(ReframeColors? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return ReframeColors(
      bg: mix(bg, other.bg),
      surface: mix(surface, other.surface),
      raised: mix(raised, other.raised),
      line: mix(line, other.line),
      text: mix(text, other.text),
      muted: mix(muted, other.muted),
      attention: mix(attention, other.attention),
      attentionFill: mix(attentionFill, other.attentionFill),
      good: mix(good, other.good),
      alert: mix(alert, other.alert),
    );
  }
}

extension ReframeContext on BuildContext {
  ReframeColors get colors => Theme.of(this).extension<ReframeColors>()!;
  TextTheme get type => Theme.of(this).textTheme;
}

/// The 4pt spacing scale.
abstract final class Gap {
  static const xs = 4.0;
  static const s = 8.0;
  static const m = 12.0;
  static const l = 16.0;
  static const xl = 24.0;
  static const xxl = 32.0;
  static const xxxl = 48.0;

  /// Left and right margin of every screen.
  static const screen = 20.0;
}

abstract final class Corners {
  static const finder = 4.0;
  static const thumb = 8.0;
  static const card = 14.0;
  static const button = 16.0;
  static const sheet = 28.0;
}

const digits = [FontFeature.tabularFigures()];

/// Status and navigation bar icons that suit [brightness].
SystemUiOverlayStyle overlayStyle(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final colors = dark ? ReframeColors.dark : ReframeColors.light;
  return (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
      .copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: colors.bg,
        systemNavigationBarIconBrightness: dark
            ? Brightness.light
            : Brightness.dark,
      );
}

ThemeData buildTheme(Brightness brightness) {
  final c = brightness == Brightness.dark
      ? ReframeColors.dark
      : ReframeColors.light;

  TextStyle style(
    double size,
    FontWeight weight, {
    double height = 1.35,
    double spacing = 0,
    Color? color,
  }) => TextStyle(
    fontSize: size,
    fontWeight: weight,
    height: height,
    letterSpacing: spacing,
    color: color ?? c.text,
  );

  final type = TextTheme(
    displaySmall: style(34, FontWeight.w600, height: 1.15, spacing: -0.6),
    headlineSmall: style(22, FontWeight.w600, height: 1.25, spacing: -0.2),
    titleMedium: style(17, FontWeight.w600),
    titleSmall: style(15, FontWeight.w600),
    bodyLarge: style(17, FontWeight.w400, height: 1.45),
    bodyMedium: style(15, FontWeight.w400, height: 1.45),
    bodySmall: style(13, FontWeight.w400, color: c.muted),
    labelLarge: style(16, FontWeight.w600),
    labelMedium: style(13, FontWeight.w600),
    labelSmall: style(11, FontWeight.w600, color: c.muted),
  );

  final buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(Corners.button),
  );
  OutlineInputBorder field(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(Corners.card),
        borderSide: BorderSide(color: color, width: width),
      );

  return ThemeData(
    brightness: brightness,
    extensions: [c],
    scaffoldBackgroundColor: c.bg,
    colorScheme: ColorScheme(
      brightness: brightness,
      primary: c.text,
      onPrimary: c.bg,
      secondary: c.text,
      onSecondary: c.bg,
      secondaryContainer: c.raised,
      onSecondaryContainer: c.text,
      error: c.alert,
      onError: c.bg,
      surface: c.surface,
      onSurface: c.text,
      onSurfaceVariant: c.muted,
      outline: c.line,
      outlineVariant: c.line,
    ),
    textTheme: type,
    splashFactory: NoSplash.splashFactory,
    highlightColor: c.text.withValues(alpha: 0.06),
    appBarTheme: AppBarTheme(
      backgroundColor: c.bg,
      foregroundColor: c.text,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      centerTitle: true,
      titleTextStyle: type.titleMedium,
      systemOverlayStyle: overlayStyle(brightness),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: c.text,
        foregroundColor: c.bg,
        disabledBackgroundColor: c.raised,
        disabledForegroundColor: c.muted,
        minimumSize: const Size(64, 52),
        textStyle: type.labelLarge,
        shape: buttonShape,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: c.text,
        side: BorderSide(color: c.line, width: 1.5),
        minimumSize: const Size(64, 52),
        textStyle: type.labelLarge,
        shape: buttonShape,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: c.text,
        minimumSize: const Size(48, 48),
        textStyle: type.labelLarge?.copyWith(fontSize: 15),
        shape: buttonShape,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.surface,
      contentPadding: const EdgeInsets.all(Gap.l),
      // Muted and regular, so a hint is never mistaken for typed text.
      hintStyle: type.bodyLarge?.copyWith(
        color: c.muted.withValues(alpha: 0.75),
      ),
      helperStyle: type.bodySmall,
      helperMaxLines: 2,
      border: field(c.line),
      enabledBorder: field(c.line),
      focusedBorder: field(c.text, 1.5),
    ),
    cardTheme: CardThemeData(
      color: c.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Corners.card),
        side: BorderSide(color: c.line),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: type.headlineSmall,
      contentTextStyle: type.bodyMedium,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Corners.sheet),
        side: BorderSide(color: c.line),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: c.line,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(Corners.sheet),
        ),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: c.surface,
      surfaceTintColor: Colors.transparent,
      textStyle: type.bodyLarge,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Corners.card),
        side: BorderSide(color: c.line),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: c.text,
      contentTextStyle: type.bodyMedium?.copyWith(color: c.bg),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Corners.card),
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: c.text),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        // Keeps the iOS edge swipe back.
        TargetPlatform.iOS: CalmTransitions(CupertinoPageTransitionsBuilder()),
        TargetPlatform.macOS: CalmTransitions(
          CupertinoPageTransitionsBuilder(),
        ),
        TargetPlatform.android: CalmTransitions(
          FadeForwardsPageTransitionsBuilder(),
        ),
      },
    ),
  );
}

// Used by screens that have not moved to the theme yet.
abstract final class Palette {
  static const ink = Color(0xFF0C0E10);
  static const panel = Color(0xFF16191D);
  static const line = Color(0xFF2C3138);
  static const paper = Color(0xFFF1F0EB);
  static const muted = Color(0xFFA3A9B1);
  static const signal = Color(0xFFFFB42E);
  static const good = Color(0xFF46D38C);
  static const alert = Color(0xFFFF7A6E);
}

const labelStyle = TextStyle(
  fontSize: 11,
  fontWeight: FontWeight.w700,
  letterSpacing: 1.6,
  color: Palette.muted,
);
