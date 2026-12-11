import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../theme/app_motion.dart';
import '../../theme/tokens.dart';
import 'kit_d_parts.dart' show KitD;
import 'kit_shell.dart' show KitQuill;

/// The form [KitProgress] draws, from its data (web `Progress.jsx`).
enum KitProgressForm { figure, done, live, waiting }

/// §50 Progress (UI-only at 5.110.0; web `kit/d/Progress.jsx`, `.hx-prog`): the
/// one drawing of work in flight that outlasts a press — the chapter rule, and
/// the quill writing on it. Every loading bar mounts this; none is drawn by
/// hand. The DATA picks the form:
///
/// - [value] 0..1, a MEASURED fraction (bytes sent, tasks done of total): a
///   brick line as long as the work done, the quill riding its end; it moves
///   only when the figure does. Never a fraction of time or a guess.
/// - [done]: the line fills, the quill lifts away, the brick tick lands.
/// - [waiting]: queued, nothing started — the rule alone.
/// - neither: no figure — the quill crosses the rule, its stroke fading behind
///   it, so nothing reads as an amount done.
///
/// The part is [size] + 2 tall ([size] is its text size, 1em: 11; 10 in a
/// register row's 32-wide stage): the rule 2 tall in `--border-strong` on its
/// floor, the line `--accent`, the quill 1em square in `--fg` with its foot on
/// the line's end. Reduced motion: nothing moves — a figure jumps, the live
/// stroke stands at the start with its quill, done shows the line and tick.
///
/// A meter of something already true (a ledger's *Passages read 20 of 64*) is
/// not this part. The figure, where there is one, is said in words beside it;
/// the part is decorative.
class KitProgress extends StatefulWidget {
  final double? value;
  final bool done;
  final bool waiting;
  final double size;

  const KitProgress({
    super.key,
    this.value,
    this.done = false,
    this.waiting = false,
    this.size = 11,
  });

  /// Which form the data asks for: done, then waiting, then a figure.
  KitProgressForm get form => done
      ? KitProgressForm.done
      : waiting
      ? KitProgressForm.waiting
      : value != null
      ? KitProgressForm.figure
      : KitProgressForm.live;

  @override
  State<KitProgress> createState() => _KitProgressState();
}

class _KitProgressState extends State<KitProgress>
    with TickerProviderStateMixin {
  // The live stroke's crossing: web `hx-prog-cross`, 2.6s ease-in-out.
  late final AnimationController _cross = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  );
  // Done: the quill lifts over the first --dur-slow, the tick lands over the
  // second (web `hx-prog-lift`, then `hx-prog-tick` delayed by --dur-slow).
  late final AnimationController _land = AnimationController(
    vsync: this,
    duration: AppMotion.durSlow * 2,
  );
  bool _still = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = KitD.still(context);
    _sync(null);
  }

  @override
  void didUpdateWidget(KitProgress old) {
    super.didUpdateWidget(old);
    _sync(old.form);
  }

  void _sync(KitProgressForm? was) {
    final form = widget.form;
    final cross = form == KitProgressForm.live && !_still;
    if (cross && !_cross.isAnimating) _cross.repeat();
    if (!cross && _cross.isAnimating) _cross.stop();
    if (form == KitProgressForm.done) {
      if (_still) {
        _land.value = 1;
      } else if (was != KitProgressForm.done && _land.value == 0) {
        _land.forward();
      }
    } else {
      _land.value = 0;
    }
  }

  @override
  void dispose() {
    _cross.dispose();
    _land.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final em = widget.size;
    final form = widget.form;
    Widget quill() => KitQuill(size: em, color: t.fg);
    Widget line(double w, {Gradient? gradient}) => Container(
      width: math.max(0, w),
      height: 2,
      decoration: BoxDecoration(
        color: gradient == null ? t.accent : null,
        gradient: gradient,
        borderRadius: BorderRadius.circular(1),
      ),
    );
    final rule = Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      height: 2,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: t.borderStrong,
          borderRadius: BorderRadius.circular(1),
        ),
      ),
    );

    return ExcludeSemantics(
      child: SizedBox(
        height: em + 2,
        child: LayoutBuilder(
          builder: (context, c) {
            final w = c.maxWidth.isFinite ? c.maxWidth : 32.0;
            return SizedBox(
              width: w,
              child: _form(t, form, w, em, rule, line, quill),
            );
          },
        ),
      ),
    );
  }

  Widget _form(
    Tokens t,
    KitProgressForm form,
    double w,
    double em,
    Widget rule,
    Widget Function(double, {Gradient? gradient}) line,
    Widget Function() quill,
  ) {
    switch (form) {
      case KitProgressForm.waiting:
        return Stack(children: [rule]);
      case KitProgressForm.live:
        // A stroke 40% of the rule, transparent into --accent, from
        // just before the rule's start to past its end, quill and all;
        // the part clips it (`.hx-prog.live{overflow:hidden}`).
        final sw = 0.4 * w;
        Widget stroke(double dx) => Positioned(
          left: dx,
          bottom: 0,
          width: sw + em,
          height: em,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: 0,
                bottom: 0,
                child: line(
                  sw,
                  gradient: LinearGradient(
                    colors: [t.accent.withValues(alpha: 0), t.accent],
                  ),
                ),
              ),
              Positioned(left: sw, bottom: 0, child: quill()),
            ],
          ),
        );
        return ClipRect(
          child: Stack(
            children: [
              rule,
              if (_still)
                stroke(0)
              else
                AnimatedBuilder(
                  animation: _cross,
                  builder: (context, _) {
                    final p = AppMotion.easeInOut.transform(_cross.value);
                    // translateX(-100%) → translateX(250% + 1em).
                    final from = -sw, to = 2.5 * sw + em;
                    return Stack(children: [stroke(from + (to - from) * p)]);
                  },
                ),
            ],
          ),
        );
      case KitProgressForm.figure:
      case KitProgressForm.done:
        final done = form == KitProgressForm.done;
        final v = (widget.value ?? 0).clamp(0.0, 1.0);
        final target = done ? w : (w - em) * v;
        return TweenAnimationBuilder<double>(
          tween: Tween(end: target),
          duration: KitD.dur(context, AppMotion.durSlow),
          curve: AppMotion.easeQuill,
          builder: (context, lw, _) => AnimatedBuilder(
            animation: _land,
            builder: (context, _) {
              final lift = AppMotion.easeOut.transform(
                (_land.value * 2).clamp(0.0, 1.0),
              );
              final tick = AppMotion.easeQuill.transform(
                (_land.value * 2 - 1).clamp(0.0, 1.0),
              );
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  rule,
                  Positioned(left: 0, bottom: 0, child: line(lw)),
                  if (!done || lift < 1)
                    Positioned(
                      left: lw,
                      bottom: 0,
                      child: Opacity(
                        opacity: done ? 1 - lift : 1,
                        child: Transform(
                          alignment: Alignment.bottomLeft,
                          transform: Matrix4.translationValues(
                            4 * lift,
                            -8 * lift,
                            0,
                          )..rotateZ(-8 * math.pi / 180 * lift),
                          child: quill(),
                        ),
                      ),
                    ),
                  if (done)
                    Positioned(
                      right: 6,
                      bottom: -4,
                      width: 2,
                      height: 10,
                      child: Transform.scale(
                        scaleX: 1,
                        scaleY: tick,
                        child: ColoredBox(
                          key: const ValueKey('kit-progress-tick'),
                          color: t.accent,
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        );
    }
  }
}
