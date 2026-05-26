// ignore: unnecessary_import
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

/// Centralized motion system for the PulseDesk design language.
/// Enforces a calm, premium, and confident feel across the application.
class AppMotion {
  // ── Durations ──

  /// Very fast interactions (e.g., hover states, simple toggles, opacity changes)
  static const Duration durationFast = Duration(milliseconds: 150);

  /// Standard interactions (e.g., card expansion, standard slide entrances, modal entrances)
  static const Duration durationMedium = Duration(milliseconds: 300);

  /// Slow, pronounced interactions (e.g., full page transitions, complex staggered lists)
  static const Duration durationSlow = Duration(milliseconds: 500);

  // ── Curves ──

  /// Used when elements enter the screen. Starts fast, slows down smoothly.
  static const Curve curveEntrance = Curves.easeOutCubic;

  /// Used when elements exit the screen. Starts slow, speeds up smoothly.
  static const Curve curveExit = Curves.easeInCubic;

  /// Used for elements moving from one place to another on screen.
  static const Curve curveStandard = Curves.easeInOutCubic;

  // ── Transitions ──

  /// Defines the standard page transition theme for the app.
  static const PageTransitionsTheme pageTransitionsTheme = PageTransitionsTheme(
    builders: {
      TargetPlatform.android: ZoomPageTransitionsBuilder(
        allowEnterRouteSnapshotting: false,
      ),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      TargetPlatform.windows: FadeUpwardsPageTransitionsBuilder(),
      TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
      TargetPlatform.linux: FadeUpwardsPageTransitionsBuilder(),
    },
  );
}
