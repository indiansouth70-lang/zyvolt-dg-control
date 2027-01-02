import 'package:flutter/services.dart';

/// Tactile haptic feedback helpers for ZYNVO controls.
class ZynvoHaptics {
  const ZynvoHaptics._();

  /// Light tap for regular buttons, tabs, keypad digits, and steppers.
  static void tap() {
    HapticFeedback.lightImpact();
  }

  /// Crisp click for segmented switches, toggles, and tab selections.
  static void select() {
    HapticFeedback.selectionClick();
  }

  /// Stronger pulse for critical actions: Start, Stop, Connect, Save, Clear.
  static void heavy() {
    HapticFeedback.mediumImpact();
  }

  /// Alert vibration for wrong password/PIN, rejected commands, or errors.
  static void error() {
    HapticFeedback.heavyImpact();
  }
}
