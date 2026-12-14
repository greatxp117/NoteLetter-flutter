import 'package:flutter/services.dart';

/// The phone's touch answer, felt (ADR-309, `features/native-phone.md`).
///
/// A native app ticks under the thumb when a CHOICE changes: a switch flips, a
/// segment or an option is chosen, a box is ticked. It does not tick on every
/// press, on a scroll or on a page change — a phone that buzzes at everything
/// says nothing. One place, so the kit's controls tick alike and a new control
/// reaches for the same call. A platform with no haptics (web, a desktop)
/// ignores it.
class KitHaptics {
  KitHaptics._();

  /// A choice changed: a switch, a segment, an option, a check, a day.
  static void select() => HapticFeedback.selectionClick();

  /// Wraps [f] so it ticks first; null stays null (a held control).
  static VoidCallback? onSelect(VoidCallback? f) => f == null
      ? null
      : () {
          select();
          f();
        };

  /// The same for a control that hands back what was chosen.
  static ValueChanged<T>? onSelectValue<T>(ValueChanged<T>? f) => f == null
      ? null
      : (v) {
          select();
          f(v);
        };
}
