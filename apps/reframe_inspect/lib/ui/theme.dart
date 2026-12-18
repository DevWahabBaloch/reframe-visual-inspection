import 'package:flutter/material.dart';

/// A measuring instrument, not a social camera: matte black, warm white, one
/// signal colour. Green is reserved for "aligned".
abstract final class Palette {
  static const ink = Color(0xFF0B0C0D);
  static const panel = Color(0xFF17191C);
  static const line = Color(0xFF2B2E33);
  static const paper = Color(0xFFF2EEE6);
  static const muted = Color(0xFF8D9198);
  static const signal = Color(0xFFFFB000);
  static const good = Color(0xFF35D07F);
  static const alert = Color(0xFFFF5D4D);
}

/// Small spaced capitals used for every label.
const labelStyle = TextStyle(
  fontSize: 11,
  fontWeight: FontWeight.w700,
  letterSpacing: 1.6,
  color: Palette.muted,
);

const digits = [FontFeature.tabularFigures()];

ThemeData buildTheme() => ThemeData(
  brightness: Brightness.dark,
  scaffoldBackgroundColor: Palette.ink,
  colorScheme: const ColorScheme.dark(
    primary: Palette.signal,
    onPrimary: Palette.ink,
    surface: Palette.panel,
    onSurface: Palette.paper,
    error: Palette.alert,
  ),
  splashFactory: InkSparkle.splashFactory,
);
