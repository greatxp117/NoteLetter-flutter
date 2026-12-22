// A year — one passage asked back on Study's schedule (ADR-313; web
// `pages/landing/Year.jsx`).
//
// The film's rule once more: distance is time. Say you knew it and the card
// goes back into the fog as far as its wait is long, and the days bring it
// forward again. The intervals are the product's ([YearCard]).
//
// It plays that year once by itself when it is first seen, and stops for good
// at the first press. A reader who asked for less motion finds it played.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../theme/app_radius.dart';
import '../widgets/kit/kit_lift.dart';
import 'day_score.dart';
import 'depth_score.dart' show DepthEase;
import 'landing_bits.dart' show landingTop;
import 'landing_copy.dart';
import 'landing_parts.dart';
import 'reel_motion.dart' show clamp01, lerp, seg;

/// The times it plays itself: a year of knowing it.
const int _run = 5;
const double _away = 0.85, _back = 1.15, _rest = 0.9;

class LandingYear extends StatefulWidget {
  final Lt lt;
  final ScrollController scroll;
  const LandingYear({super.key, required this.lt, required this.scroll});
  @override
  State<LandingYear> createState() => LandingYearState();
}

class LandingYearState extends State<LandingYear> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_step);
  final _e = DepthEase.tokens;

  /// Where the card is on the road, 0 here to 1 a year out, and the day it is.
  final _z = ValueNotifier<double>(0), _day = ValueNotifier<double>(0);
  YearCard _st = const YearCard();
  YearCard? _to;
  bool _open = false, _auto = true, _seen = false, _ready = false, _still = false;
  Timer? _next;

  @visibleForTesting
  YearCard get card => _st;

  Lt get lt => widget.lt;
  bool get _phone => lt.w <= 640;

  @override
  void initState() {
    super.initState();
    widget.scroll.addListener(_see);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
    if (!_ready) {
      _ready = true;
      if (_still) {
        for (var i = 0; i < _run; i++) {
          _st = _st.grade(StudyGrade.good);
        }
        _day.value = _st.day.toDouble();
        _open = true;
        _auto = false;
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _see());
  }

  @override
  void dispose() {
    widget.scroll.removeListener(_see);
    _next?.cancel();
    _ticker.dispose();
    _z.dispose();
    _day.dispose();
    super.dispose();
  }

  void _see() {
    if (!mounted) return;
    final top = landingTop(context); // null until the section is laid out
    final h = top == null ? 0.0 : (context.findRenderObject()! as RenderBox).size.height;
    if (top == null || h <= 0) return;
    _seen = math.min(top + h, lt.h) - math.max(top, 0) >= .45 * h;
    if (_seen && _auto && _next == null) _later(700);
  }

  void _later(int ms) => _next = Timer(Duration(milliseconds: ms), () {
        _next = null;
        if (!mounted || !_auto || !_seen) return;
        if (_st.reps >= _run) {
          _auto = false;
        } else if (_open) {
          _send(StudyGrade.good);
          _later(((_away + _back + _rest) * 1000).round());
        } else {
          setState(() => _open = true);
          _later(1100);
        }
      });

  void _mine() {
    _auto = false;
    _next?.cancel();
    _next = null;
  }

  void _send(StudyGrade g) {
    // a press while the card is away brings it home first, so none is lost
    _home();
    _to = _st.grade(g);
    if (_still) {
      _home();
    } else {
      _ticker.start();
    }
  }

  void _home() {
    if (_ticker.isActive) _ticker.stop();
    final to = _to;
    if (to == null) return;
    _to = null;
    _z.value = 0;
    _day.value = to.day.toDouble();
    setState(() => _st = to);
  }

  void _step(Duration at) {
    final to = _to!, t = at.inMicroseconds / 1e6;
    if (t >= _away + _back) {
      _home();
      return;
    }
    _z.value = YearCard.depthOf(to.interval) * _e.glide(seg(t, 0, _away)) * (1 - _e.glide(seg(t, _away, _away + _back)));
    _day.value = lerp(_st.day.toDouble(), to.day.toDouble(), _e.inOut(seg(t, _away * 0.5, _away + _back * 0.9)));
  }

  void _again() {
    _mine();
    if (_ticker.isActive) _ticker.stop();
    _to = null;
    _z.value = 0;
    _day.value = 0;
    setState(() {
      _st = const YearCard();
      _open = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final head = LandingHead(
      lt: lt,
      eyebrow: LandingEyebrow(
        lt: lt,
        name: LandingCopy.year,
        hold: 'DAY 000',
        hour: (st) => ValueListenableBuilder<double>(
          valueListenable: _day,
          builder: (context, d, _) => Text('${LandingCopy.day} ${d.round()}'.toUpperCase(), semanticsLabel: '${LandingCopy.day} ${d.round()}', style: st, softWrap: false),
        ),
      ),
      head: LandingCopy.yearHead,
      text: LandingCopy.yearText,
    );
    final wide = lt.w > 1060;
    return ClipRect(
      child: Padding(
        padding: EdgeInsets.fromLTRB(lt.gut, lt.vh(140, 22, 260), lt.gut, lt.vh(90, 14, 170)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (wide)
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(flex: 5, child: head), SizedBox(width: lt.w * .04), Expanded(flex: 7, child: _stage(430, 236))])
          else ...[head, const SizedBox(height: 40), _stage(_phone ? 350 : 440, 262)],
          SizedBox(height: wide ? 60 : 40),
          _ruler(),
        ]),
      ),
    );
  }

  /// The road back, and the card on it: [rise] is how far up a year out stands.
  Widget _stage(double height, double rise) => MediaQuery.withClampedTextScaling(
        // the road is drawn to a fixed height, and the card must fit on it
        maxScaleFactor: 1.2,
        child: SizedBox(
        height: height,
        child: LayoutBuilder(builder: (context, box) {
          final w = box.maxWidth, cw = math.min(460.0, w), dx = w - (_phone ? 72 : 156), t = lt.t;
          return Stack(clipBehavior: Clip.none, children: [
            if (!_phone)
              for (final (z, name) in LandingCopy.road)
                Positioned(
                  left: dx * z + cw * (1 - .8 * z) + (lt.w > 1060 ? 14 : 8),
                  bottom: rise * z,
                  child: ExcludeSemantics(
                    child: Container(
                      height: 74 * (1 - .74 * z),
                      padding: const EdgeInsets.only(left: 6),
                      alignment: Alignment.bottomLeft,
                      decoration: BoxDecoration(border: Border(left: BorderSide(color: t.borderStrong))),
                      child: Text(name, softWrap: false, style: lt.serif(17 - 4 * z, t.fgMuted, line: 17 - 4 * z)),
                    ),
                  ),
                ),
            Positioned(
              left: 0,
              bottom: 0,
              width: cw,
              child: AnimatedBuilder(
                animation: _z,
                child: _card(),
                builder: (context, card) {
                  final z = _z.value;
                  return Transform(
                    alignment: Alignment.bottomLeft,
                    transform: Matrix4.translationValues(dx * z, -rise * z, 0)..scaleByDouble(1 - .8 * z, 1 - .8 * z, 1, 1),
                    child: DecoratedBox(
                      position: DecorationPosition.foreground,
                      decoration: BoxDecoration(color: t.bg.withValues(alpha: clamp01(.93 * z)), borderRadius: AppRadius.mdR),
                      child: card,
                    ),
                  );
                },
              ),
            ),
          ]);
        }),
        ),
      );

  Widget _card() {
    final t = lt.t;
    Widget btn(String s, VoidCallback onTap, {bool good = false, double px = 16}) => LandingTap(
          onTap: onTap,
          face: KitLiftFace.ground,
          radius: AppRadius.controlR(40),
          child: Container(
            height: 40,
            padding: EdgeInsets.symmetric(horizontal: px),
            decoration: BoxDecoration(color: good ? t.accent : t.surface, border: Border.all(color: good ? t.accent : t.borderStrong), borderRadius: AppRadius.controlR(40)),
            child: Center(widthFactor: 1, child: Text(s, maxLines: 1, softWrap: false, style: lt.sans(14, good ? t.accentFg : t.fg, w: FontWeight.w500))),
          ),
        );
    final h = _phone ? 23.0 : 27.0;
    return Container(
      padding: _phone ? const EdgeInsets.fromLTRB(22, 24, 22, 22) : const EdgeInsets.fromLTRB(32, 30, 32, 28),
      decoration: BoxDecoration(color: t.surface, borderRadius: AppRadius.mdR, boxShadow: landingSheetShadow(t)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(LandingCopy.cardFrom.toUpperCase(), semanticsLabel: LandingCopy.cardFrom, style: lt.mono(11, .08, t.accentText, height: 16 / 11, w: FontWeight.w400)),
        const SizedBox(height: 12),
        Semantics(header: true, child: Text(LandingCopy.cardAsk, style: lt.serif(h, t.fg, line: h * 1.24, w: FontWeight.w500, tracking: -.012))),
        const SizedBox(height: 16),
        if (!_open)
          btn(LandingCopy.showAnswer, () {
            _mine();
            setState(() => _open = true);
          })
        else ...[
          Text(LandingCopy.cardAnswer, style: lt.serif(24, t.accentText, line: 40, italic: true)),
          const SizedBox(height: 22),
          Semantics(
            container: true,
            explicitChildNodes: true,
            label: LandingCopy.howWell,
            child: Row(children: [
              for (final g in StudyGrade.values) ...[
                if (g.index > 0) const SizedBox(width: 8),
                Expanded(
                  child: btn(g.label, () {
                    _mine();
                    _send(g);
                  }, good: g == StudyGrade.good, px: 6),
                ),
              ],
            ]),
          ),
        ],
      ]),
    );
  }

  /// The year as a line, with a mark for each time it was asked.
  Widget _ruler() {
    final t = lt.t, seen = [for (final d in _st.seen) if (d <= 365) d];
    final name = lt.mono(11.5, .04, t.fgMuted, height: 16 / 11.5, w: FontWeight.w400);
    final said = _st.interval == 0 ? LandingCopy.yearNew : LandingCopy.asked(_st.seen, _st.grade(StudyGrade.good).interval);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 30),
      ExcludeSemantics(
        child: SizedBox(
          height: 31,
          child: LayoutBuilder(builder: (context, box) {
            double x(num d) => box.maxWidth * d / 365;
            return Stack(clipBehavior: Clip.none, children: [
              Positioned(left: 0, right: 0, top: 0, height: 1, child: ColoredBox(color: t.fg)),
              for (final (i, (d, w)) in LandingCopy.marks.indexed)
                if (!(_phone && i == 1)) ...[
                  Positioned(left: x(d) - (i == 3 ? 1 : 0), top: 1, width: 1, height: 7, child: ColoredBox(color: t.borderStrong)),
                  Positioned(
                    left: x(d),
                    top: 15,
                    child: FractionalTranslation(translation: Offset(i == 0 ? 0 : (i == 3 ? -1 : -.5), 0), child: Text(w, style: name, softWrap: false)),
                  ),
                ],
              for (final d in seen)
                Positioned(
                  left: x(d) - 1,
                  top: -33,
                  width: 3,
                  height: 34,
                  child: DecoratedBox(decoration: BoxDecoration(color: t.accent, borderRadius: const BorderRadius.vertical(top: Radius.circular(1)))),
                ),
              ValueListenableBuilder<double>(
                valueListenable: _day,
                child: DecoratedBox(decoration: BoxDecoration(color: t.accent, borderRadius: AppRadius.pillR(9))),
                builder: (context, d, dot) => Positioned(left: x(clamp01(d / 365) * 365) - 4, top: -4, width: 9, height: 9, child: dot!),
              ),
            ]);
          }),
        ),
      ),
      const SizedBox(height: 20),
      Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 16, runSpacing: 6, children: [
        Semantics(liveRegion: true, child: Text(said, style: lt.serif(18, t.fgMuted, line: 28))),
        if (_st.interval > 0)
          LandingTap(
            key: const ValueKey('year-again'),
            onTap: _again,
            face: KitLiftFace.ghost,
            radius: AppRadius.controlR(36),
            child: Container(
              constraints: const BoxConstraints(minHeight: 36),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: Text(
                  LandingCopy.startOver,
                  style: lt.sans(14, t.fg, height: 36 / 14).copyWith(decoration: TextDecoration.underline, decorationColor: t.linkDecor),
                ),
              ),
            ),
          ),
      ]),
    ]);
  }
}
