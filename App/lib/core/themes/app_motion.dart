import 'package:flutter/material.dart';

/// Shared durations and curves for soft, consistent motion across the app.
abstract final class AppMotion {
  AppMotion._();

  /// Material 3 “emphasized” cubic — smooth accel/decel (preferred default).
  static const Curve soft = Curves.easeInOutCubicEmphasized;

  /// Softer single-sided eases (wide SDK support).
  static const Curve easeOutSoft = Curves.easeOutCubic;
  static const Curve easeInSoft = Curves.easeInCubic;

  /// Bottom nav pill / indicator animation (GNav).
  static const Duration tabBar = Duration(milliseconds: 560);

  /// Main tab → page cross-fade slide.
  static const Duration tabPage = Duration(milliseconds: 480);

  static const Duration standard = Duration(milliseconds: 420);
  static const Duration entrance = Duration(milliseconds: 720);
  static const Duration quick = Duration(milliseconds: 260);

  /// Auth screen: tab pill (stays snappy).
  static const Duration authTab = Duration(milliseconds: 500);

  /// Auth form mode switch — slow, gentle cross-fade / slide.
  static const Duration authForm = Duration(milliseconds: 900);

  /// Smoother than [soft] for long form transitions (less “snap”).
  static const Curve authFormEase = Curves.easeInOutCubic;
}
