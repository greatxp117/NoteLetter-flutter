import 'package:flutter/animation.dart';

/// Motion tokens (`spec/design-tokens.md` §motion; source `theme.css`
/// `--ease-*` / `--dur-*`).
///
/// The curves are [Cubic]s, so a widget can hand one straight to an
/// `AnimatedFoo`; their control points ([Cubic.a]…[Cubic.d]) are also what
/// the landing's film reads and solves itself (`site/reel_motion.dart`), the
/// way web's `motionFrom()` reads the custom properties — so the film moves
/// the way the app moves and a token change moves both.
///
/// `--ease-in-out` is in `theme.css` (and ADR-178 names it) but not in
/// design-tokens.md's one-line motion summary; its value here is theme.css's.
class AppMotion {
  AppMotion._();

  /// `--ease-out` — what most of the app's transitions settle on.
  static const Cubic easeOut = Cubic(0.22, 0.61, 0.36, 1);

  /// `--ease-quill` — the long, quick-then-slow stroke of a pen.
  static const Cubic easeQuill = Cubic(0.16, 1, 0.3, 1);

  /// `--ease-in-out` — symmetric, for a thing that moves between two rests.
  static const Cubic easeInOut = Cubic(0.65, 0, 0.35, 1);

  /// `--ease-glide` — a slow, even start and finish, for a thing that travels
  /// a long way (the film's flights; ADR-178 addendum 18).
  static const Cubic easeGlide = Cubic(0.37, 0, 0.63, 1);

  /// `--ease-toss` — let go quickly and caught softly: a thing thrown to its
  /// place (the film's points and words in flight; ADR-178 addendum 18).
  static const Cubic easeToss = Cubic(0.3, 0, 0.2, 1);

  /// `--dur-fast` · `--dur-base` · `--dur-slow`.
  static const Duration durFast = Duration(milliseconds: 120);
  static const Duration durBase = Duration(milliseconds: 200);
  static const Duration durSlow = Duration(milliseconds: 360);

  /// §49 Lift — `--lift-rise` `-5px` (up, toward the hand) and `--lift-turn`
  /// `-0.5deg` (counter-clockwise), about the target's centre, over [durBase]
  /// [easeQuill]. The same at every size: a chip and a cover move alike.
  static const double liftRise = 5;
  static const double liftTurn = -0.5;

  /// §49 *On touch* (ADR-309, the phone form) — what a FINGER gets instead of
  /// the lift: a box or an object settles to [pressSettle] about its centre; a
  /// control that is only words or an icon dims to [pressDim] (a native bar
  /// button's press); under reduced motion a settle dims to [pressDimSettle]
  /// instead of moving. On over [durFast], off over [durBase], [easeOut].
  static const double pressSettle = 0.97;
  static const double pressDim = 0.4;
  static const double pressDimSettle = 0.7;
}
