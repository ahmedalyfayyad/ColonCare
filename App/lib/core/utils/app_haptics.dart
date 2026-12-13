import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Centralized haptic feedback — **no-op on web** (no engine support).
/// Use [selection] for toggles/tabs, [light] for buttons, [confirm] for success.
abstract final class AppHaptics {
  AppHaptics._();

  static bool get _eligible => !kIsWeb;

  static void selection() {
    if (!_eligible) return;
    HapticFeedback.selectionClick();
  }

  static void light() {
    if (!_eligible) return;
    HapticFeedback.lightImpact();
  }

  static void medium() {
    if (!_eligible) return;
    HapticFeedback.mediumImpact();
  }

  static void heavy() {
    if (!_eligible) return;
    HapticFeedback.heavyImpact();
  }

  /// Primary actions and important confirmations.
  static void confirm() {
    if (!_eligible) return;
    HapticFeedback.mediumImpact();
  }

  static void vibrate() {
    if (!_eligible) return;
    HapticFeedback.vibrate();
  }

  /// Run [action] after a light tap haptic (buttons, cards).
  static void withLight(VoidCallback action) {
    light();
    action();
  }

  /// Run [action] after a selection haptic (tabs, segments, picks).
  static void withSelection(VoidCallback action) {
    selection();
    action();
  }

  /// Wraps a callback so every invocation fires [light] first (typical for buttons).
  static VoidCallback lightWrapped(VoidCallback action) => () {
        light();
        action();
      };

  /// Wraps a callback so every invocation fires [selection] first (tabs, toggles).
  static VoidCallback selectionWrapped(VoidCallback action) => () {
        selection();
        action();
      };
}
