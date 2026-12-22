// An afternoon and a night — the landing's pinned scene (ADR-313; web
// `pages/landing/Day.jsx`). The score is day_score.dart; this file casts it and
// draws each frame. The page scrolls a tall track; the stage is held over it
// and shows the moment the scroll has reached, eased a little.
//
// What is said of each thing is real text in the page's order, so a screen
// reader reads the afternoon through without any of it moving. What can be
// pressed is out of reach until it is on the stage. A reader who asked for
// less motion gets each part's still, one after another, and nothing between.
//
// Recorded departures: no pointer parallax in the night's field (a phone has
// none), and the stage keeps clear of the status bar and the home indicator,
// which its sky runs under.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/tokens.dart';
import '../widgets/kit/kit_d_covers.dart' show KitCover, kitMixOklab;
import '../widgets/kit/kit_d_parts.dart' show KitShelfTag;
import '../widgets/kit/kit_ground.dart';
import '../widgets/kit/kit_icon.dart';
import '../widgets/kit/kit_lift.dart';
import '../widgets/kit/kit_shell.dart' show KitQuill;
import 'day_score.dart';
import 'depth_score.dart' show DepthEase;
import 'landing_bits.dart' show landingTop;
import 'landing_copy.dart';
import 'landing_pages.dart';
import 'landing_parts.dart';
import 'reel_motion.dart' show clamp01, lerp, seg;

/// What is pinned under the bar.
enum LandingSky { page, pinned, night }

class LandingDay extends StatefulWidget {
  final ScrollController scroll;
  final ValueChanged<LandingSky> onSky;
  const LandingDay({super.key, required this.scroll, required this.onSky});

  @override
  State<LandingDay> createState() => LandingDayState();
}

class LandingDayState extends State<LandingDay> with SingleTickerProviderStateMixin {
  final DepthEase _e = DepthEase.tokens;
  late final Ticker _ticker = createTicker(_step);
  final _beat = _Beat();
  final _clock = ValueNotifier<String>(dayClock(dayMinuteAt(0)));
  late DayStage _l;
  late DayScore _day;
  late DayField _field;
  late Lt _lt, _nt;
  double _h = 0;
  EdgeInsets _inset = EdgeInsets.zero;
  bool _still = false, _ready = false, _live = false;
  LandingSky _sky = LandingSky.page;
  Duration? _last;

  // the moment on the stage
  double _x = -9;
  double _now = 0; // the scene's own seconds, for what moves by itself
  double? _askAt; // when the question up was asked
  int? _ask;
  bool _up = false; // the night can be pressed

  /// The moment on the stage, for a test.
  @visibleForTesting
  double get now => _x;
  @visibleForTesting
  int? get asked => _ask;

  @override
  void initState() {
    super.initState();
    widget.scroll.addListener(_wake);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final size = MediaQuery.sizeOf(context), t = Tokens.of(context), l = DayStage.of(size.width, size.height);
    _h = size.height;
    _inset = MediaQuery.paddingOf(context);
    _still = MediaQuery.disableAnimationsOf(context);
    _lt = Lt(t, size.width, size.height);
    _nt = _lt.on(Tokens.dark);
    if (!_ready || !identical(l, _l)) {
      _l = l;
      _day = DayScore(l, _e);
      _field = DayField.of(_day);
      _ready = true;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _x = _where();
      _paint();
      _wake();
    });
  }

  @override
  void didUpdateWidget(LandingDay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scroll != widget.scroll) {
      oldWidget.scroll.removeListener(_wake);
      widget.scroll.addListener(_wake);
    }
  }

  @override
  void dispose() {
    widget.scroll.removeListener(_wake);
    _ticker.dispose();
    _beat.dispose();
    _clock.dispose();
    super.dispose();
  }

  double _where() {
    final top = landingTop(context);
    if (top == null || _h <= 0) return -9;
    final v = -top / _h; // the track is a window tall for each screen of the score
    return _still ? (v < -0.5 ? -9 : v) : v.clamp(-1.5, DayAt.end + 0.5);
  }

  /// The scroll offset that puts moment [x] on the stage.
  double? offsetOf(double x) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    return RenderAbstractViewport.of(box).getOffsetToReveal(box, 0).offset + x * _h;
  }

  bool get _seen {
    final v = _where();
    return v > -1.2 && v < DayAt.end + 1.2;
  }

  void _wake() {
    if (!mounted || _ticker.isActive) return;
    // Out of sight nothing is drawn, so it is put where the scroll left it: a
    // link out of the night would otherwise leave the bar in the night's colors.
    if (!_seen) {
      final v = _where();
      if (v != _x) {
        _x = v;
        _paint();
      }
      return;
    }
    _last = null;
    _ticker.start();
  }

  void _step(Duration at) {
    final last = _last;
    _last = at;
    final dt = last == null ? 0.016 : math.min(0.064, (at - last).inMicroseconds / 1e6);
    _now += dt;
    final goal = _where(), d = goal - _x;
    _x = _still || d.abs() < 0.0006 || d.abs() > 3 ? goal : _x + d * (1 - math.exp(-dt / 0.085));
    _paint();
    if (!_seen || !((_live && !_still) || _x != goal)) _ticker.stop();
  }

  void _pick(int i) {
    setState(() {
      _ask = i;
      _askAt = _now;
    });
    if (_still) {
      _paint();
    } else {
      _wake();
    }
  }

  // ── one frame, worked out once and read by every part ──
  double _sx = -9, _n = 0, _ev = 0, _nightO = 0, _nightY = 0;

  /// Seconds since the question was asked; under reduced motion it is answered.
  double get _ta => _askAt == null ? -1 : (_still ? 60 : _now - _askAt!);

  void _paint() {
    final x = _still ? dayStillOf(_x) : _x;
    _sx = x;
    _n = _still ? (_x >= DayAt.dusk + 0.2 ? 1 : 0) : dayNight(x, _e);
    _ev = _still ? 0 : dayDusk(x, _e);
    final sky = _x < 0 || _x > DayAt.end ? LandingSky.page : math.max(_n, _ev) > 0.5 ? LandingSky.night : LandingSky.pinned;
    if (sky != _sky) {
      _sky = sky;
      widget.onSky(sky);
    }
    final ni = _e.quill(seg(x, DayAt.dusk + 0.4, DayAt.dusk + 0.6)), no = _e.inOut(seg(x, DayAt.dawn, DayAt.dawn + 0.12));
    _nightO = _still ? _n : math.min(ni, 1 - no);
    _nightY = _still ? 0 : (1 - ni) * 24 - no * 12;
    final up = _nightO > 0.6;
    if (up != _up) setState(() => _up = up);
    if (_nightO > 0.5 && _askAt == null) _pick(0);
    _clock.value = dayClock(dayMinuteAt(x));
    _live = _n > 0.01 || (x > DayAt.dusk && x < DayAt.end);
    _beat.go();
  }

  // ── what a part does at x ──

  /// A part that comes and goes: its opacity, and how far down it stands. It
  /// is still read by a screen reader while it is off the stage.
  Widget _part(({double o, double y}) Function() at, Widget child, {bool said = true}) => AnimatedBuilder(
        animation: _beat,
        child: child,
        builder: (context, child) {
          final p = at();
          return Transform.translate(offset: Offset(0, p.y), child: Opacity(opacity: clamp01(p.o), alwaysIncludeSemantics: said, child: child));
        },
      );

  /// The same, but gone altogether when it is not on the stage: it can be
  /// neither pressed nor reached.
  Widget _reach(({double o, double y}) Function() at, Widget child) => AnimatedBuilder(
        animation: _beat,
        child: child,
        builder: (context, child) {
          final p = at(), o = clamp01(p.o);
          return Visibility(
            visible: o > 0.004,
            maintainState: true,
            maintainAnimation: true,
            maintainSize: true,
            child: IgnorePointer(
              ignoring: o < 0.6,
              child: Transform.translate(offset: Offset(0, p.y), child: Opacity(opacity: o, child: child)),
            ),
          );
        },
      );

  ({double o, double y}) _file() {
    final fi = _e.quill(seg(_sx, DayAt.file + 0.06, DayAt.file + 0.3)), fo = _e.inOut(seg(_sx, DayAt.dusk - 0.06, DayAt.dusk + 0.06));
    return (o: math.min(fi, 1 - fo), y: (1 - fi) * 24 - fo * 12);
  }

  ({double o, double y}) _words(int i) {
    final w = dayWordsOf(_sx, i, _e);
    return (o: math.min(w.inn, 1 - w.out), y: (1 - w.inn) * 24 - w.out * 12);
  }

  double _footO() => math.min(seg(_sx, -0.3, 0), 1 - seg(_sx, DayAt.file, DayAt.file + 0.12));
  double _boardO() => math.min(_e.out(seg(_sx, DayAt.file + 0.3, DayAt.file + 0.5)), 1 - seg(_sx, DayAt.dusk + 0.02, DayAt.dusk + 0.16));
  double _labO(int i) =>
      math.min(_e.out(seg(_sx, DayAt.file + 0.5 + i * 0.05, DayAt.file + 0.66 + i * 0.05)), 1 - seg(_sx, DayAt.dusk + 0.04, DayAt.dusk + 0.18));
  double _hourO() => math.min(seg(_sx, -0.5, -0.2), 1 - seg(_sx, DayAt.dusk - 0.04, DayAt.dusk + 0.08));

  @override
  Widget build(BuildContext context) => SizedBox(
        height: (DayAt.end + 1) * _h,
        child: LandingStick(
          height: _h,
          child: RepaintBoundary(
            child: Semantics(
              container: true,
              explicitChildNodes: true,
              label: 'An afternoon and a night: what you save, and how you find it again',
              child: ClipRect(child: MediaQuery.withNoTextScaling(child: _stage())),
            ),
          ),
        ),
      );

  Widget _stage() {
    final l = _l, w = _lt.w, h = _h - _inset.top - _inset.bottom;
    // fitted to the window clear of a phone's own bars, the stage's top under the page's bar
    final s = math.min(math.min(w / l.w, h / l.h), 1.6), ox = (w - l.w * s) / 2;
    final oy = _inset.top + math.max(0.0, math.max((h - l.h * s) / 2, math.min(84 - l.top * s, h - l.foot * s - 14)));
    return Stack(children: [
      Positioned.fill(child: IgnorePointer(child: _part(() => (o: _n >= 1 ? 0 : _ev, y: 0), const _Dusk(), said: false))),
      Positioned.fill(child: IgnorePointer(child: _part(() => (o: _n, y: 0), const _Night(), said: false))),
      Positioned(
        left: 0,
        top: 0,
        width: l.w,
        height: l.h,
        child: Transform(
          transform: Matrix4.identity()
            ..translateByDouble(ox, oy, 0, 1)
            ..scaleByDouble(s, s, 1, 1),
          child: _world(-ox / s, w / s),
        ),
      ),
    ]);
  }

  /// The cast, in the stage's pixels. [bx] and [bw] are the window's left edge
  /// and width there: a shelf's board runs all of it.
  Widget _world(double bx, double bw) {
    final l = _l, tall = l.tall, t = _lt.t, left = tall ? 24.0 : 64.0;
    final h3 = tall ? _lt.serif(36, t.fg, line: 41, tracking: -.014, opsz: 60) : _lt.serif(50, t.fg, line: 57, tracking: -.014, opsz: 60);
    final p = tall ? _lt.serif(16, t.fgMuted, line: 24) : _lt.serif(18, t.fgMuted, line: 28);
    final heads = _day.filed.heads, dark = t.isDark;

    Widget say(Two head, String text, double pw, ({double o, double y}) Function() at) => Positioned(
          left: left,
          top: tall ? 104 : 116,
          width: tall ? 372 : math.max(460, pw),
          child: IgnorePointer(
            child: _part(
              at,
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Semantics(header: true, child: Text.rich(_lt.two(head, h3), softWrap: false)),
                SizedBox(height: tall ? 12 : 22),
                SizedBox(width: tall ? 372 : pw, child: Text(text, style: p)),
              ]),
            ),
          ),
        );
    Widget line(double y, double Function() o, Color c) =>
        Positioned(left: bx, width: bw, top: y, height: 1, child: IgnorePointer(child: _part(() => (o: o(), y: 0), ColoredBox(color: c), said: false)));

    return Stack(clipBehavior: Clip.none, children: [
      Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _FieldPainter(this)))),
      Positioned(
        left: left,
        top: tall ? 80 : 92,
        child: _part(
          () => (o: _hourO(), y: 0),
          LandingEyebrow(lt: _lt, size: tall ? 12 : 12.5, name: LandingCopy.afternoon, hour: _hour),
        ),
      ),
      for (final (i, o) in dayStopItems.indexed) say((o.stop!.l1, o.stop!.l2), o.stop!.text, 370, () => _words(i)),
      say(LandingCopy.filing, LandingCopy.filingText, 470, _file),
      for (final (i, s) in dayShelfIds.indexed)
        Positioned(
          left: heads[s]!.x,
          top: heads[s]!.y + (tall ? 10 : 16),
          child: IgnorePointer(
            child: _part(
              () => (o: _labO(i), y: 0),
              Row(mainAxisSize: MainAxisSize.min, children: [
                KitShelfTag(title: dayShelves[s]!.n, color: landingShelf(s, dark: dark)),
                if (dayShelves[s]!.fresh) ...[
                  SizedBox(width: tall ? 6 : 9),
                  Text(LandingCopy.fresh, style: _lt.serif(16, t.accentText, italic: true)),
                ],
              ]),
            ),
          ),
        ),
      for (final y in {for (final s in dayShelfIds) heads[s]!.y}) line(y, _boardO, t.borderStrong),
      line(l.foot, _footO, t.borderStrong),
      Positioned.fill(child: _reach(() => (o: _footO(), y: 0), _dots())),
      Positioned.fill(child: _Covers(this, front: false)),
      for (var i = 0; i < DayAt.n; i++) _sheet(i),
      Positioned.fill(child: _Covers(this, front: true)),
      _readingLine(),
      Positioned.fill(child: _reach(() => (o: _nightO, y: _nightY), _nightWorld())),
    ]);
  }

  Widget _hour(TextStyle st) =>
      ValueListenableBuilder<String>(valueListenable: _clock, builder: (context, v, _) => Text(v, style: st, softWrap: false));

  /// The shelf at the foot, where what has been read stands: each place takes
  /// you to its reading.
  Widget _dots() => Semantics(
        container: true,
        explicitChildNodes: true,
        label: LandingCopy.reading,
        child: AnimatedBuilder(
          animation: _beat,
          builder: (context, _) {
            final cur = ((_sx - DayAt.stop(0)) / DayAt.stopLen).floor().clamp(0, DayAt.n - 1), t = _lt.t;
            return Stack(clipBehavior: Clip.none, children: [
              for (final (i, o) in dayStopItems.indexed)
                () {
                  final d = _l.done(i), w = dayCw * d.s, h = dayCh * d.s;
                  return Positioned(
                    key: ValueKey('day-dot-$i'),
                    left: d.x - w / 2,
                    top: d.y - h / 2,
                    width: w,
                    height: h + 11,
                    child: Semantics(
                      button: true,
                      selected: i == cur,
                      label: '${o.stop!.l1} ${o.stop!.l2}',
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _to(dayStills[i]),
                        child: Column(children: [
                          Container(
                            height: h,
                            decoration: BoxDecoration(
                              border: Border.all(color: t.border),
                              borderRadius: const BorderRadius.horizontal(left: Radius.circular(2), right: Radius.circular(5)),
                            ),
                          ),
                          const Spacer(),
                          Container(height: 2, color: i == cur ? t.accent : null),
                        ]),
                      ),
                    ),
                  );
                }(),
            ]);
          },
        ),
      );

  void _to(double x) {
    final at = offsetOf(x);
    if (at != null) landingScrollTo(widget.scroll, at, still: _still);
  }

  /// One source's page: what was saved right of the reading line, what was
  /// read left of it.
  Widget _sheet(int i) {
    final sh = _l.sheet, kind = dayStopItems[i].stop!.key, t = _lt.t;
    final raw = LandingLeaf(lt: _lt, kind: kind, read: false, tall: _l.tall), read = LandingLeaf(lt: _lt, kind: kind, read: true, tall: _l.tall);
    return Positioned(
      left: sh.x,
      top: sh.y,
      width: sh.w,
      height: sh.h,
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: AnimatedBuilder(
            animation: _beat,
            builder: (context, _) {
              final s = daySheetOf(_sx, i, _e);
              if (s.o <= 0.003) return const SizedBox.shrink();
              final p = dayReadOf(_sx, i) * sh.w;
              return Opacity(
                opacity: clamp01(s.o),
                child: Transform.translate(
                  offset: Offset(-96 * (1 - s.inn) - 40 * s.out, 10 * (1 - s.inn)),
                  child: Transform.rotate(
                    angle: -1.6 * (1 - s.inn) * math.pi / 180,
                    child: DecoratedBox(
                      decoration: BoxDecoration(color: t.surface, borderRadius: AppRadius.xsR, boxShadow: landingSheetShadow(t)),
                      child: Stack(fit: StackFit.expand, children: [
                        if (p < sh.w) ClipRect(clipper: _Band(p, sh.w), child: raw),
                        if (p > 0) ClipRect(clipper: _Band(0, p), child: read),
                      ]),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _readingLine() {
    final sh = _l.sheet, t = _lt.t;
    return Positioned.fill(
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: _beat,
          builder: (context, _) {
            var rd = -1.0, at = 0;
            for (var i = 0; i < DayAt.n; i++) {
              final p = dayReadOf(_sx, i);
              if (p > 0 && p < 1) {
                rd = p;
                at = i;
              }
            }
            if (rd < 0) return const SizedBox.shrink();
            final near = math.min(seg(rd, 0, 0.06), 1 - seg(rd, 0.94, 1)), x = sh.x + rd * sh.w, y = sh.y - 6;
            return Opacity(
              opacity: clamp01(near),
              child: Stack(clipBehavior: Clip.none, children: [
                Positioned(
                  left: x,
                  top: y,
                  width: 2,
                  height: sh.h + 12,
                  child: DecoratedBox(
                    decoration: BoxDecoration(color: t.accent, boxShadow: [BoxShadow(color: t.accent.withValues(alpha: .34), blurRadius: 14, spreadRadius: 1)]),
                  ),
                ),
                Positioned(left: x - 2, top: y - 39 + math.sin(rd * 26 + at) * 1.5, child: KitQuill(size: 40, color: t.fg)),
              ]),
            );
          },
        ),
      ),
    );
  }

  // ── the night ──

  Widget _nightWorld() {
    final l = _l, tall = l.tall, t = _nt.t, left = tall ? 24.0 : 64.0, ask = dayAsks[_ask ?? 0];
    final h2 = tall ? _nt.serif(36, t.fg, line: 41, tracking: -.014, opsz: 60) : _nt.serif(50, t.fg, line: 57, tracking: -.014, opsz: 60);
    final q = tall ? _nt.serif(16, t.fg, line: 22.4) : _nt.serif(17.5, t.fg, line: 24.5);
    final more = tall ? _nt.serif(15.5, t.fgMuted, line: 21.7, italic: true) : _nt.serif(17, t.fgMuted, line: 23.8, italic: true);
    final bh = tall ? 52.0 : 58.0;
    return TokenScope(
      brightness: Brightness.dark,
      child: Stack(clipBehavior: Clip.none, children: [
        Positioned(
          left: left,
          top: tall ? 80 : 92,
          child: LandingEyebrow(lt: _nt, size: tall ? 12 : 12.5, name: LandingCopy.night, hour: _hour, hold: '11:40 PM'),
        ),
        Positioned(left: left, top: tall ? 104 : 116, child: Semantics(header: true, child: Text.rich(_nt.two(LandingCopy.nightHead, h2), softWrap: false))),
        Positioned(
          left: left,
          top: tall ? 194 : 250,
          width: tall ? 372 : 400,
          child: Text(LandingCopy.nightText, style: tall ? _nt.serif(15.5, t.fgMuted, line: 23) : _nt.serif(18, t.fgMuted, line: 28)),
        ),
        Positioned(
          left: left,
          top: tall ? 274 : 366,
          width: tall ? 372 : 440,
          height: bh,
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: tall ? 14 : 18),
            decoration: BoxDecoration(
              color: t.surface,
              borderRadius: AppRadius.controlR(bh),
              boxShadow: [
                const BoxShadow(color: AppColors.coverInk800, offset: Offset(0, 18), blurRadius: 40, spreadRadius: -18),
                BoxShadow(color: t.borderStrong, spreadRadius: 1),
              ],
            ),
            child: Row(children: [
              KitIcon(Icons.search, size: 20, color: t.fgSubtle),
              SizedBox(width: tall ? 10 : 13),
              Expanded(child: _question(ask.q, q)),
            ]),
          ),
        ),
        Positioned(
          left: left - 10,
          top: tall ? 330 : 438,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final (i, a) in dayAsks.indexed)
              if (i != (_ask ?? 0))
                Padding(
                  padding: EdgeInsets.only(bottom: tall ? 0 : 2),
                  child: LandingTap(
                    key: ValueKey('day-ask-$i'),
                    onTap: _up ? () => _pick(i) : null,
                    face: KitLiftFace.ghost,
                    radius: AppRadius.smR,
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 10, vertical: tall ? 4 : 7),
                      child: Text(a.q, style: more, softWrap: false),
                    ),
                  ),
                ),
          ]),
        ),
        if (!tall)
          for (final s in dayShelfIds)
            Positioned(
              left: l.fieldC[s]!.$1 - 100,
              width: 200,
              top: l.fieldC[s]!.$2 - l.fieldR - l.fieldLab,
              child: Text(dayShelves[s]!.n, textAlign: TextAlign.center, style: _nt.serif(15, t.fgMuted, line: 15, italic: true)),
            ),
        for (final (i, h) in ask.hits.indexed)
          Positioned(
            left: l.hitX,
            top: l.hitY[i],
            width: l.hitW,
            child: Semantics(
              liveRegion: true,
              child: _ink(
                i,
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                    h.src.toUpperCase(),
                    semanticsLabel: h.src,
                    style: _nt.mono(tall ? 11 : 11.5, .08, landingShelf(h.s, dark: true), height: tall ? 14 / 11 : 16 / 11.5, w: FontWeight.w400),
                  ),
                  SizedBox(height: tall ? 3 : 7),
                  Text(h.q, style: tall ? _nt.serif(16, t.fg, line: 21) : _nt.serif(21, t.fg, line: 21 * 1.38)),
                ]),
              ),
            ),
          ),
      ]),
    );
  }

  /// The question, written as the quill passes.
  Widget _question(String s, TextStyle style) {
    final w = textWidth(s, style), h = style.fontSize! * style.height!;
    return SizedBox(
      height: h,
      child: AnimatedBuilder(
        animation: _beat,
        child: Text(s, style: style, softWrap: false, overflow: TextOverflow.visible),
        builder: (context, text) {
          final k = _e.glide(seg(math.max(0, _ta), 0, 0.9));
          return Stack(clipBehavior: Clip.none, children: [
            ClipRect(clipper: _Band(0, w * k + (k >= 1 ? 8 : 0)), child: text),
            Positioned(left: w * k, bottom: 3, child: KitQuill(size: 25, color: _nt.t.fg)),
          ]);
        },
      ),
    );
  }

  /// An answer, inked in when its line has run out to it.
  Widget _ink(int i, Widget child) => AnimatedBuilder(
        animation: _beat,
        child: child,
        builder: (context, child) {
          final k = _e.out(seg(math.max(0, _ta), 1.4 + i * .26, 2.2 + i * .26));
          return Opacity(
            opacity: clamp01(k),
            alwaysIncludeSemantics: true,
            child: Transform.translate(offset: Offset(-10 * (1 - k), 0), child: child),
          );
        },
      );
}

/// The scroll a link of the page makes: long ones take longer, none lingers.
void landingScrollTo(ScrollController c, double offset, {required bool still}) {
  if (!c.hasClients) return;
  final p = c.position, to = offset.clamp(p.minScrollExtent, p.maxScrollExtent);
  if (still) {
    p.jumpTo(to);
    return;
  }
  final screens = (to - p.pixels).abs() / math.max(1, p.viewportDimension);
  p.animateTo(to, duration: Duration(milliseconds: (420 + 160 * screens).clamp(420, 1500).round()), curve: Curves.easeInOutCubic);
}

class _Beat extends ChangeNotifier {
  void go() => notifyListeners();
}

/// The band of a box from [a] to [b] px across.
class _Band extends CustomClipper<Rect> {
  final double a, b;
  const _Band(this.a, this.b);
  @override
  Rect getClip(Size s) => Rect.fromLTRB(a, -4, b, s.height + 4);
  @override
  bool shouldReclip(_Band old) => old.a != a || old.b != b;
}

// ─── the skies ───────────────────────────────────────────────────────────────

/// Stops mixed in OKLab, as web's `linear-gradient(… in oklab, …)` is: five
/// steps to each pair, so the paper never goes to ink through a gray.
LinearGradient _oklab(List<(double, Color)> stops) {
  final at = <double>[], c = <Color>[];
  for (var i = 0; i + 1 < stops.length; i++) {
    final (a, ca) = stops[i];
    final (b, cb) = stops[i + 1];
    for (var k = 0; k < 5; k++) {
      at.add(lerp(a, b, k / 5));
      c.add(kitMixOklab(ca, cb, 1 - k / 5));
    }
  }
  at.add(stops.last.$1);
  c.add(stops.last.$2);
  return LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: c, stops: at);
}

/// The evening's sky, which is also the morning's.
class _Dusk extends StatelessWidget {
  const _Dusk();
  static final _g = _oklab([
    (0, kitMixOklab(AppColors.warningDark, AppColors.coverPaper200, .58)), // pair-ok: --ochre-400, a sky's own color in either theme
    (.24, kitMixOklab(AppColors.primaryDark, AppColors.coverPaper200, .82)), // pair-ok: --brick-300, a sky's own color in either theme
    (.48, kitMixOklab(AppColors.coverRibbon, AppColors.coverInk400, .45)),
    (.78, AppColors.coverInk500),
    (1, AppColors.coverInk600),
  ]);
  @override
  Widget build(BuildContext context) => DecoratedBox(decoration: BoxDecoration(gradient: _g, image: KitGround.grainImage));
}

class _Night extends StatelessWidget {
  const _Night();
  static final _g = _oklab([(0, AppColors.coverInk600), (.42, AppColors.coverInk700), (1, AppColors.coverInk800)]);
  @override
  Widget build(BuildContext context) => DecoratedBox(decoration: BoxDecoration(gradient: _g, image: KitGround.grainImage));
}

// ─── the covers ──────────────────────────────────────────────────────────────

/// The covers behind the page being read, or before it, back to front.
class _Covers extends StatelessWidget {
  final LandingDayState s;
  final bool front;
  const _Covers(this.s, {required this.front});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final faces = [
      for (final o in dayItems)
        RepaintBoundary(
          child: SizedBox(
            width: dayCw,
            height: dayCh,
            child: KitCover(doc: landingDoc(o.id, o.type, o.t, o.by, o.on), shelf: landingShelf(o.s, dark: t.isDark)),
          ),
        ),
    ];
    return IgnorePointer(
      child: ExcludeSemantics(
        child: AnimatedBuilder(
          animation: s._beat,
          builder: (context, _) {
            final at = <(DayPose, int)>[
              for (final o in dayItems)
                if (s._day.cover(o, s._sx) case final c when c.o > 0.003 && (c.z >= 65) == front) (c, o.i),
            ]..sort((a, b) => a.$1.z != b.$1.z ? a.$1.z.compareTo(b.$1.z) : a.$2.compareTo(b.$2));
            return Stack(clipBehavior: Clip.none, children: [for (final (c, i) in at) _cover(c, i, faces[i], t.bg)]);
          },
        ),
      ),
    );
  }

  Widget _cover(DayPose c, int i, Widget face, Color bg) => Positioned(
        key: ValueKey('day-cv-$i'),
        left: 0,
        top: 0,
        width: dayCw,
        height: dayCh,
        child: Opacity(
          opacity: clamp01(c.o),
          child: Transform(
            transform: Matrix4.identity()
              ..translateByDouble(c.x, c.y, 0, 1)
              ..multiply(Matrix4.identity()..setEntry(3, 2, -1 / 1100))
              ..rotateY(c.ry * math.pi / 180)
              ..scaleByDouble(c.s, c.s, 1, 1)
              ..translateByDouble(-dayCw / 2, -dayCh / 2, 0, 1),
            child: Stack(fit: StackFit.expand, children: [
              face,
              if (c.fog > 0.004)
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: bg.withValues(alpha: clamp01(c.fog)),
                    borderRadius: const BorderRadius.horizontal(left: Radius.circular(2), right: Radius.circular(5)),
                  ),
                ),
            ]),
          ),
        ),
      );
}

// ─── the field ───────────────────────────────────────────────────────────────

const double _speed = 560; // the ripple, in stage pixels a second
const double _lead0 = 1.05, _leadGap = 0.26; // the first answer's line, and the gap to the next

/// The night's field: the covers' passages taking their places by meaning, and
/// the answers' lines out to their words. Web's `drawField`.
class _FieldPainter extends CustomPainter {
  final LandingDayState s;
  final Map<String, (Color, Color)> ink;
  _FieldPainter(this.s) : ink = _inks(s._lt.t), super(repaint: s._beat);

  static Map<String, (Color, Color)> _inks(Tokens t) => {
        for (final id in dayShelfIds) id: (landingShelf(id, dark: t.isDark), landingShelf(id, dark: true)),
        'dust': (t.fgSubtle, Tokens.dark.fgSubtle),
        'accent': (t.accent, Tokens.dark.accent),
      };

  @override
  void paint(Canvas canvas, Size size) {
    if (!s._live) return;
    final x = s._sx, n = s._n, now = s._now * 1000, l = s._l, e = s._e, ta = s._ta, f = s._field;
    final sway = s._still ? 0.0 : 1.0;
    final mixed = {for (final k in ink.entries) k.key: Color.lerp(k.value.$1, k.value.$2, n)!};
    Color col(String id, double a) => mixed[id]!.withValues(alpha: clamp01(a));
    double heard(double px, double py) => ta < 0 ? -1 : ta - math.sqrt(math.pow(px - l.box.$1, 2) + math.pow(py - l.box.$2, 2)) / _speed;
    double left(double w) => 1 - seg(x, DayAt.dawn + 0.02 + w * 0.16, DayAt.dawn + 0.18 + w * 0.16);
    final fill = Paint(), line = Paint()..style = PaintingStyle.stroke;

    for (final p in f.dust) {
      final a = n * left(p.w) * (0.2 + 0.6 * p.w * p.w) * (sway > 0 ? 0.8 + 0.2 * math.sin(now * 0.0009 + p.ph) : 1);
      if (a >= 0.02) canvas.drawCircle(Offset(p.x, p.y), p.r, fill..color = col('dust', a));
    }

    final at = <({Offset o, double m, double a, double h})>[
      for (final p in f.pts)
        () {
          final b = seg(x, DayAt.dusk + 0.1 + p.w * 0.1, DayAt.dusk + 0.2 + p.w * 0.1);
          final m = e.glide(seg(x, DayAt.dusk + 0.17 + p.w * 0.1, DayAt.dusk + 0.48 + p.w * 0.12)), d = sway * m * 1.7;
          final px = lerp(p.fx, p.x, m) + math.sin(now * 0.00042 + p.ph) * d;
          final py = lerp(p.fy, p.y, m) - math.sin(math.pi * m) * 34 + math.cos(now * 0.00037 + p.ph) * d;
          final h = heard(px, py), dim = h > 0 ? lerp(1, 0.55, clamp01(h * 1.4)) + 0.75 * math.exp(-h * 3.2) : 1.0;
          return (o: Offset(px, py), m: m, a: b * left(p.w) * dim, h: h);
        }(),
    ];
    line.strokeWidth = 0.8;
    for (final (i, j) in f.edges) {
      final a = 0.42 * math.min(at[i].a, at[j].a) * seg(math.min(at[i].m, at[j].m), 0.86, 1);
      if (a >= 0.015) canvas.drawLine(at[i].o, at[j].o, line..color = col(f.pts[i].s, a));
    }
    for (var i = 0; i < f.pts.length; i++) {
      final p = f.pts[i];
      if (at[i].a >= 0.02) canvas.drawCircle(at[i].o, p.r, fill..color = col(p.s, math.min(1, at[i].a * (0.6 + 0.4 * p.w))));
    }
    if (ta < 0) return;
    if (ta < 1.7) {
      canvas.drawCircle(Offset(l.box.$1, l.box.$2), ta * _speed, line..strokeWidth = 1.4..color = col('accent', 0.5 * (1 - ta / 1.7)));
    }
    final out = 1 - seg(x, DayAt.dawn, DayAt.dawn + 0.12);
    for (final (i, j) in f.stars[s._ask ?? 0].indexed) {
      final o = at[j].o, sh = f.pts[j].s, up = clamp01(at[j].h * 2.2);
      if (up <= 0 || out <= 0) continue;
      canvas.drawCircle(o, 20, Paint()..shader = ui.Gradient.radial(o, 20, [col(sh, 0.55 * up * out), col(sh, 0)]));
      canvas.drawCircle(o, 3.4, fill..color = col(sh, up * out));
      // its line runs out to the words it stands for
      final k = e.glide(seg(ta, _lead0 + i * _leadGap, _lead0 + i * _leadGap + 0.5));
      if (k <= 0) continue;
      final ty = l.hitY[i] + 6, rail = l.hitRail == null ? null : l.hitRail! - i * 5;
      final tx = rail ?? l.hitX - 14, my = rail != null ? l.hitY[0] - 8 : ty, mx = rail ?? lerp(o.dx, tx, 0.62);
      // beside the words on a wide stage; on a tall one it goes down their margin, never across them
      final bend = rail != null ? math.min(1.0, k * 1.6) : k, by = rail != null ? lerp(o.dy, my, 0.75) : ty;
      final path = Path()..moveTo(o.dx, o.dy);
      for (var u = 0.05; u <= bend + 1e-6; u += 0.05) {
        final v = 1 - u;
        path.lineTo(v * v * o.dx + 2 * v * u * mx + u * u * tx, v * v * o.dy + 2 * v * u * by + u * u * my);
      }
      if (rail != null && k > 0.62) {
        final d = seg(k, 0.62, 1);
        path.lineTo(tx, lerp(my, ty, seg(d, 0, 0.8)));
        if (d > 0.8) path.lineTo(lerp(tx, l.hitX - 6, seg(d, 0.8, 1)), ty);
      }
      canvas.drawPath(path, line..strokeWidth = 1..color = col(sh, 0.75 * out));
    }
  }

  @override
  bool shouldRepaint(_FieldPainter old) => true;
}
