// Study's own schedule (ADR-313), for the days the landing's line lands on
// (`ink_line.dart` [inkDays]): the transition in contracts
// `spec/features/study-program.md` §SM-2, web's `pages/landing/spacing.js`
// (`test/contract/ink_line_test.dart`). The backend's `round` is half to even,
// so the rounding is written out.
import 'dart:math' as math;

enum SpacingGrade {
  again(1),
  hard(3),
  good(4),
  easy(5);

  final int quality;
  const SpacingGrade(this.quality);
}

class Spacing {
  final double ease;
  final int interval, reps, day;

  /// Every day the passage was asked, the first (0) with them.
  final List<int> seen;
  const Spacing({this.ease = 2.5, this.interval = 0, this.reps = 0, this.day = 0, this.seen = const [0]});

  static int _halfEven(double v) {
    final f = v.floor(), d = v - f;
    return d > 0.5 || (d == 0.5 && f.isOdd) ? f + 1 : f;
  }

  Spacing grade(SpacingGrade g) {
    final q = g.quality;
    final int wait, known;
    final double next;
    if (q < 3) {
      known = 0;
      wait = 1;
      next = math.max(1.3, ease - 0.2);
    } else {
      known = reps + 1;
      wait = known == 1 ? 1 : (known == 2 ? 6 : _halfEven(double.parse((interval * ease).toStringAsFixed(6))));
      next = math.max(1.3, ease + (0.1 - (5 - q) * (0.08 + (5 - q) * 0.02)));
    }
    return Spacing(ease: next, interval: wait, reps: known, day: day + wait, seen: [...seen, day + wait]);
  }
}
