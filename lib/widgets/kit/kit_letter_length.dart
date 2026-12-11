import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'kit_busy_mark.dart';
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
/// - [value]: the minutes to draw, the host's draft or what is stored.
/// - [onSlide]: each step of the drag, with the new minutes.
/// - [onCommit]: optional, called with the minutes when the slider is let go.
///   That is pointer up, or a key or a screen reader's step with no further
///   step for 500 ms, or focus leaving. A host that writes on its own (§28's
///   panel) writes here, and only when the value differs from what is
///   stored. A draft host (Letter settings, onboarding) leaves it out.
/// - [held]: a write is out. §34's held look and no pointer events, and no
///   key moves it. The slider stays enabled, so focus stays on it. The look
///   dims the slider, its ends and the note; the readout keeps full strength.
/// - [saving]: the write that is out is THIS slider's: *Saving…* with §6.1's
///   busy mark after the minutes, in a live region (Xavier 2026-12-10: the
///   held look alone said nothing). A host whose other controls share one
///   write passes it only when the slider was let go.
///
/// A stored value above 10 is shown and kept. The track's end moves to it,
/// and only moving the slider lowers it. The endpoint takes up to 20.
class KitLetterLength extends StatefulWidget {
  final int value;
  final ValueChanged<int> onSlide;
  final ValueChanged<int>? onCommit;
  final bool held;
  final bool saving;

  const KitLetterLength({
    super.key,
    required this.value,
    required this.onSlide,
    this.onCommit,
    this.held = false,
    this.saving = false,
  });

  @override
  State<KitLetterLength> createState() => _KitLetterLengthState();
}

/// The track's usual end (web `LENGTH_MAX`).
const int kitLengthMax = 10;

/// §48's note, word for word (web `LENGTH_NOTE`).
const String kitLengthNote =
    'A guide, not a rule: letters fill to about this length, and a strong '
    'match goes in even when it runs long.';

/// The track's end for a value: 10, or the stored value when above it (web
/// `lengthMax`).
int kitLengthMaxFor(int n) => math.max(kitLengthMax, n);

/// The slider's value text (web `lengthValueText`).
String kitLengthValueText(int n) =>
    'About $n ${n == 1 ? 'minute' : 'minutes'}';

/// A key's step settles after this long with no further step (web
/// `KEY_SETTLE_MS`).
const Duration _keySettle = Duration(milliseconds: 500);

class _KitLetterLengthState extends State<KitLetterLength> {
  final FocusNode _focus = FocusNode(debugLabel: 'Letter length');
  Timer? _settle;

  /// A pointer went down on the slider since the last change ended. Flutter
  /// ends a keyboard or screen-reader step at once (start, changed, end
  /// within one action), so the end alone cannot say whether the reader let
  /// go. A pointer's end commits now; any other step settles first.
  bool _viaPointer = false;

  /// The value the last step ended on. A drag's end can arrive before a frame
  /// has rebuilt this widget with the host's draft, so [KitLetterLength.value]
  /// may still be the step before (web reads the input's own value).
  int? _ended;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
  }

  @override
  void dispose() {
    _settle?.cancel();
    _focus
      ..removeListener(_onFocus)
      ..dispose();
    super.dispose();
  }

  void _onFocus() {
    if (mounted) setState(() {});
    // Leaving the slider lets it go (web `onBlur={commit}`).
    if (!_focus.hasFocus && _settle != null) _commit();
  }

  void _commit() {
    _settle?.cancel();
    _settle = null;
    final v = _ended ?? widget.value;
    _ended = null;
    if (widget.onCommit == null || widget.held || !mounted) return;
    widget.onCommit!(v);
  }

  void _onEnd(double v) {
    if (widget.onCommit == null || widget.held) return;
    _ended = v.round();
    if (_viaPointer) {
      _viaPointer = false;
      _commit();
      return;
    }
    _settle?.cancel();
    _settle = Timer(_keySettle, _commit);
  }

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final max = kitLengthMaxFor(widget.value);
    final value = widget.value.clamp(1, max);
    final ring = _focus.hasFocus &&
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    return ConstrainedBox(
      // `.d-len { max-width: 440px }`.
      constraints: const BoxConstraints(maxWidth: 440),
      child: IgnorePointer(
        ignoring: widget.held,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // `.d-len-out`: the minutes, then *Saving…* 8 apart on their
            // baseline. The readout is never dimmed, so the mark reads.
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                // `.d-len-min`: serif 600 20/26, tabular, `--fg`.
                Text(
                  'About $value min',
                  style: AppTheme.serif(
                    fontSize: 20,
                    height: 26 / 20,
                    fontWeight: FontWeight.w600,
                    color: t.fg,
                  ).copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()]),
                ),
                const SizedBox(width: 8),
                // `.d-len-saving`: sans 13/19 `--fg-muted`, the busy mark at
                // that size; a polite live region that is always mounted.
                Semantics(
                  liveRegion: true,
                  container: true,
                  child: widget.saving
                      ? Row(
                          key: const ValueKey('d-len-saving'),
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            KitBusyMark(size: 13, color: t.fgMuted),
                            const SizedBox(width: 6.5),
                            Text(
                              'Saving…',
                              style: TextStyle(
                                fontFamily: AppTheme.fontSans,
                                fontSize: 13,
                                height: 19 / 13,
                                color: t.fgMuted,
                              ),
                            ),
                          ],
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ),
            Opacity(
              opacity: widget.held ? AppSpacing.heldOpacity : 1,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
              const SizedBox(height: 6),
              // `.d-len-range`: the pattern's width, 24 tall, the accent;
              // focus is a 2px accent outline at 2px.
              DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(
                  border: ring ? Border.all(color: t.accent, width: 2) : null,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Listener(
                  onPointerDown: (_) => _viaPointer = true,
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
                        onChangeStart: (_) => _settle?.cancel(),
                        // Held: no step moves it, and focus stays.
                        onChanged: (v) {
                          if (widget.held) return;
                          final n = v.round();
                          if (n != widget.value) widget.onSlide(n);
                        },
                        onChangeEnd: _onEnd,
                      ),
                    ),
                  ),
                ),
              ),
              // `.d-len-ends`: mono 11/14, 0.08em, `--fg-subtle`.
              ExcludeSemantics(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('1 min', style: _ends(context, t)),
                    Text('$max min', style: _ends(context, t)),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              // `.d-len-note`: sans 13/19 `--fg-muted`, at most 52ch.
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 52 * 7.15),
                  child: Text(
                    kitLengthNote,
                    style: TextStyle(
                      fontFamily: AppTheme.fontSans,
                      fontSize: 13,
                      height: 19 / 13,
                      color: t.fgMuted,
                    ),
                  ),
                ),
              ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  TextStyle _ends(BuildContext context, Tokens t) => KitText.monoMeta(
        context,
        fontSize: 11,
        letterSpacing: 0.08,
        height: 14 / 11,
        color: t.fgSubtle,
      );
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
