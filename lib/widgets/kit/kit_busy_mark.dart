import 'package:flutter/widgets.dart';

import 'kit_shell.dart' show KitQuill;

/// §6.1 State — Busy (ADR-237, addendum 1): the one drawing of "this control's
/// own request is on its way" — the brand quill writing an ellipsis AFTER the
/// label: three dots, one at a time, then the quill glides back and writes them
/// again. To change what busy looks like, change this file: no screen and no
/// control draws its own.
///
/// It follows the label (`Text('Saving'), KitBusyMark(...)`), and a busy label
/// types no "…" of its own: the quill writes it. [size] is the label's size
/// (1em); the mark is 1.4em wide and 1em tall, the quill 0.72em square — as
/// tall as the label's capitals (Geist's cap height is 0.71em; ADR-237
/// addendum 2, Xavier 2026-12-11: "the plume should be the same size as the
/// letters") — its top on the cap line and its nib on the baseline at the dot
/// it is writing, the dots 0.15em, 0.3em apart, on the baseline. It
/// carries its own small gap after the word; [solo] drops it, for an icon-only
/// control whose icon it replaces. [dots] draws the three dots alone in an 11
/// square, for a switch's knob or a swatch's face, where there is no room for
/// the pen. Reduced motion stops the writing, not the mark: the quill rests at
/// its first dot with all three drawn. Decorative to a screen reader: the busy
/// label or the control's name says it in words.
class KitBusyMark extends StatefulWidget {
  final double size;
  final Color color;
  final bool solo;
  final bool dots;

  const KitBusyMark({
    super.key,
    this.size = 14,
    required this.color,
    this.solo = false,
    this.dots = false,
  });

  /// The width the mark takes beside a label of [size] — its gap included,
  /// unless [solo]. A row that measures its children counts this, never a
  /// number of its own (row_width_rounding_test).
  static double widthFor(double size, {bool solo = false}) =>
      (solo ? 1.4 : 1.7) * size;

  @override
  State<KitBusyMark> createState() => _KitBusyMarkState();
}

class _KitBusyMarkState extends State<KitBusyMark>
    with SingleTickerProviderStateMixin {
  // One cycle: web's `busy-mark-write` and `busy-mark-dot1..3`, 2s.
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2000),
  );
  bool _still = false;

  static const Cubic _write = Cubic(0.65, 0, 0.35, 1);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (_still) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  /// The quill's step, in em: 0 → .3 → .6, then back (web's keyframe stops).
  static double _quillAt(double t) {
    double seg(double a, double b, double from, double to) =>
        from + (to - from) * _write.transform(((t - a) / (b - a)).clamp(0, 1));
    if (t < 0.12) return 0;
    if (t < 0.26) return seg(0.12, 0.26, 0, 0.3);
    if (t < 0.38) return 0.3;
    if (t < 0.52) return seg(0.38, 0.52, 0.3, 0.6);
    if (t < 0.80) return 0.6;
    if (t < 0.96) return seg(0.80, 0.96, 0.6, 0);
    return 0;
  }

  /// A dot's (opacity, scale): in from 0.3 between [start] and [full], held,
  /// and all three out between 80% and 92%.
  static (double, double) _dotAt(double t, double start, double full) {
    if (t < start) return (0, 0.3);
    if (t < full) {
      final k = (t - start) / (full - start);
      return (k, 0.3 + 0.7 * k);
    }
    if (t < 0.80) return (1, 1);
    if (t < 0.92) return (1 - (t - 0.80) / 0.12, 1);
    return (0, 1);
  }

  static const List<(double, double)> _dotTimes = [
    (0.06, 0.10), (0.30, 0.34), (0.56, 0.60),
  ];

  Widget _dot(double d, double opacity, double scale) => Opacity(
        opacity: opacity,
        child: Transform.scale(
          scale: scale,
          child: Container(
            width: d,
            height: d,
            decoration: BoxDecoration(
              color: widget.color,
              shape: BoxShape.circle,
            ),
          ),
        ),
      );

  Widget _frame(double? t) {
    if (widget.dots) {
      // The knob's form: 2px dots, 3.5 apart, centred in an 11 square.
      return SizedBox.square(
        dimension: 11,
        child: Stack(children: [
          for (var i = 0; i < 3; i++)
            Positioned(
              left: 1 + 3.5 * i,
              top: 4.5,
              child: () {
                final (o, s) = t == null
                    ? (1.0, 1.0)
                    : _dotAt(t, _dotTimes[i].$1, _dotTimes[i].$2);
                return _dot(2, o, s);
              }(),
            ),
        ]),
      );
    }
    final em = widget.size;
    return Padding(
      padding: EdgeInsets.only(left: widget.solo ? 0 : 0.3 * em),
      child: SizedBox(
        width: 1.4 * em,
        height: em,
        child: Stack(clipBehavior: Clip.none, children: [
          for (var i = 0; i < 3; i++)
            Positioned(
              left: 0.3 * em * i,
              bottom: 0.12 * em,
              child: () {
                final (o, s) = t == null
                    ? (1.0, 1.0)
                    : _dotAt(t, _dotTimes[i].$1, _dotTimes[i].$2);
                return _dot(0.15 * em, o, s);
              }(),
            ),
          // The box is centred on the label, so its top stands 0.875em over
          // the baseline (web's `vertical-align: -0.125em`): the quill's top
          // on the cap line is 0.875 − 0.72 = 0.155em down. Its path fills its
          // box, so at 1em it stood 1.05em over the baseline.
          Positioned(
            left: (0.06 + (t == null ? 0 : _quillAt(t))) * em,
            top: 0.155 * em,
            child: KitQuill(size: 0.72 * em, color: widget.color),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: _still
            ? _frame(null)
            : AnimatedBuilder(
                animation: _c,
                builder: (context, _) => _frame(_c.value),
              ),
      );
}
