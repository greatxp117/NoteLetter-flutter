import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'kit_text.dart';

/// Component kit §48: the letter's length, set as a reading time (5.106.0,
/// ADR-299). Web `LetterLength` (`kit/d/LetterLength.jsx`, `.d-len*`).
///
/// The value IS `itemsPerNewsletter`, in MINUTES. Since 5.109.0 (ADR-302) the
/// build fills a letter by words, best match first, to about that many
/// minutes, and the passage that crosses the line goes in whole. So no
/// passage count is drawn here. The host draws its own group label, *Letter
/// length*.
///
/// - [value]: the minutes to draw, the host's draft.
/// - [onSlide]: each step of the drag, with the new minutes.
///
/// Both hosts (Letter settings, onboarding) hold a draft and have a button
/// that sends it, so the slider writes nothing itself.
///
/// A stored value above 10 is shown and kept. The track's end moves to it,
/// and only moving the slider lowers it. The endpoint takes up to 20.
class KitLetterLength extends StatefulWidget {
  final int value;
  final ValueChanged<int> onSlide;

  /// Setup's page sets it larger: how large the length is said, and how wide the
  /// slider goes.
  final double? size;
  final double width;

  const KitLetterLength({
    super.key,
    required this.value,
    required this.onSlide,
    this.size,
    this.width = 440,
  });

  @override
  State<KitLetterLength> createState() => _KitLetterLengthState();
}

/// The track's usual end (web `LENGTH_MAX`).
const int kitLengthMax = 10;

/// §48's note, word for word (web `LENGTH_NOTE`).
const String kitLengthNote =
    'Letters fill to about this length. A strong match goes in even if it '
    'runs a little long.';

/// The track's end for a value: 10, or the stored value when above it (web
/// `lengthMax`).
int kitLengthMaxFor(int n) => math.max(kitLengthMax, n);

/// The slider's value text (web `lengthValueText`).
String kitLengthValueText(int n) =>
    'About $n ${n == 1 ? 'minute' : 'minutes'}';

class _KitLetterLengthState extends State<KitLetterLength> {
  final FocusNode _focus = FocusNode(debugLabel: 'Letter length');

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
  }

  @override
  void dispose() {
    _focus
      ..removeListener(_onFocus)
      ..dispose();
    super.dispose();
  }

  void _onFocus() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final max = kitLengthMaxFor(widget.value);
    final value = widget.value.clamp(1, max);
    final ring = _focus.hasFocus &&
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    final large = widget.size;
    var ends = KitText.small(context, color: t.fgSubtle, height: 14);
    var note = KitText.ui(context, color: t.fgMuted, height: 19);
    if (large != null) {
      ends = ends.copyWith(fontSize: 15, height: 1.4, color: t.fgMuted);
      note = note.copyWith(fontSize: 15, height: 1.4);
    }
    // `.d-len { max-width: 440px }`, at the start of a column that stretches
    // what it holds.
    return Align(
      alignment: AlignmentDirectional.topStart,
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: widget.width),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // `.d-len-min`: serif `heading` 20/26, tabular, `--fg`.
            Text(
              'About $value min',
              style: AppTheme.serif(
                SerifRole.heading,
                t,
                fontSize: large ?? 20,
                height: large == null ? 26 / 20 : 1.1,
                color: t.fg,
              ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
            ),
            const SizedBox(height: 6),
            // `.d-len-range`: the pattern's width, 24 tall, the accent;
            // focus is a 2px accent outline at 2px.
            DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                border: ring ? Border.all(color: t.accent, width: 2) : null,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Semantics(
                label: 'Letter length',
                child: SliderTheme(
                  data: SliderThemeData(
                    trackHeight: 8,
                    activeTrackColor: t.accent,
                    inactiveTrackColor: t.surface,
                    thumbColor: t.accent,
                    overlayShape: SliderComponentShape.noOverlay,
                    tickMarkShape: SliderTickMarkShape.noTickMark,
                    showValueIndicator: ShowValueIndicator.never,
                    thumbShape: const _LengthThumb(),
                    trackShape: _LengthTrack(t.borderStrong),
                    padding: EdgeInsets.zero,
                  ),
                  child: Slider(
                    focusNode: _focus,
                    value: value.toDouble(),
                    min: 1,
                    max: max.toDouble(),
                    divisions: max - 1,
                    semanticFormatterCallback: (v) =>
                        kitLengthValueText(v.round()),
                    onChanged: (v) {
                      final n = v.round();
                      if (n != widget.value) widget.onSlide(n);
                    },
                  ),
                ),
              ),
            ),
            // `.d-len-ends`: sans 12/14, `--fg-subtle`.
            ExcludeSemantics(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('1 min', style: ends),
                  Text('$max min', style: ends),
                ],
              ),
            ),
            const SizedBox(height: 8),
            // `.d-len-note`: sans 13/19 `--fg-muted`, at most 52ch.
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: ConstrainedBox(
                constraints:
                    BoxConstraints(maxWidth: 52 * KitText.ch(context, note)),
                child: Text(kitLengthNote, style: note),
              ),
            ),
          ],
        ),
      ),
    );
  }

}

/// A native range's thumb: a 16 accent disc in a 24-tall slot, so the
/// slider is 24 tall and all of it takes a touch.
class _LengthThumb extends SliderComponentShape {
  const _LengthThumb();

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) => const Size(16, 24);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    context.canvas.drawCircle(
      center,
      8,
      Paint()..color = sliderTheme.thumbColor!,
    );
  }
}

/// A native range's track: the whole width, round-ended, ruled, filled in the
/// accent up to the thumb. The thumb travels within it, so the rect the
/// slider maps values onto is inset by the thumb's radius at each end, and
/// the track is painted past it to the slider's edges.
class _LengthTrack extends SliderTrackShape {
  final Color rim;
  const _LengthTrack(this.rim);

  static const double _inset = 8;

  @override
  Rect getPreferredRect({
    required RenderBox parentBox,
    Offset offset = Offset.zero,
    required SliderThemeData sliderTheme,
    bool isEnabled = false,
    bool isDiscrete = false,
  }) {
    final h = sliderTheme.trackHeight ?? 8;
    return Rect.fromLTWH(
      offset.dx + _inset,
      offset.dy + (parentBox.size.height - h) / 2,
      math.max(0, parentBox.size.width - 2 * _inset),
      h,
    );
  }

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isEnabled = false,
    bool isDiscrete = false,
    required TextDirection textDirection,
  }) {
    final pr = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
    );
    final r = Rect.fromLTRB(
      offset.dx,
      pr.top,
      offset.dx + parentBox.size.width,
      pr.bottom,
    );
    final rr = RRect.fromRectAndRadius(r, Radius.circular(r.height / 2));
    final c = context.canvas;
    c.drawRRect(rr, Paint()..color = sliderTheme.inactiveTrackColor!);
    c.save();
    c.clipRRect(rr);
    final fillTo = textDirection == TextDirection.ltr
        ? Rect.fromLTRB(r.left, r.top, thumbCenter.dx, r.bottom)
        : Rect.fromLTRB(thumbCenter.dx, r.top, r.right, r.bottom);
    c.drawRect(fillTo, Paint()..color = sliderTheme.activeTrackColor!);
    c.restore();
    c.drawRRect(
      rr.deflate(0.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = rim,
    );
  }
}
