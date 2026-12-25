// The landing's film and its bar (ADR-317): web's Film.jsx and filmHandle.js.
//
// The film stands on the page's own ground, in the page's own ink, with no edge:
// the portrait cut in a window that is narrow and tall (`landing_depth.dart`,
// F-192), and the older cut (`landing_reel.dart`) in any other until the wide
// stage in depth is ported.
//
// It plays once, while any of it is in the window, and stops on its last frame.
// Anything that moves for longer than five seconds can be paused (WCAG 2.2.2),
// and the track is a slider that scrubs. It names no chapter: Xavier had their
// names off (2026-12-25), over the picture and under it.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import '../widgets/kit/kit_lift.dart';
import 'landing_bits.dart' show landingTop;
import 'landing_copy.dart';
import 'landing_depth.dart';
import 'landing_parts.dart';
import 'landing_reel.dart';

/// Where a part of the film starts, and the frame that shows it best at rest.
typedef FilmChapter = ({double at, double key});

/// What pressing the film's button does.
enum FilmDoes {
  pause(LandingCopy.pause),
  play(LandingCopy.play),
  again(LandingCopy.again);

  final String says;
  const FilmDoes(this.says);
}

/// The clock both cuts run on: while the film plays, on screen, not being
/// scrubbed. It tells its listeners of every frame, and every start and stop.
class FilmClock extends ChangeNotifier {
  final double total;
  final List<FilmChapter> chapters;

  /// [still]: the frame less motion opens on, not playing.
  FilmClock({required TickerProvider vsync, required this.total, required this.chapters, double? still})
      : _t = still ?? 0,
        _playing = still == null,
        _still = still != null {
    _ticker = vsync.createTicker(_tick);
    _run();
    _tell();
  }

  late final Ticker _ticker;
  final does = ValueNotifier(FilmDoes.pause);
  final second = ValueNotifier(0);
  double _t;
  bool _playing, _still, _ended = false, _visible = true, _scrubbing = false;
  Duration? _last;

  double get t => _t;
  bool get playing => _playing;
  bool get ended => _ended;

  /// From the top when it has run, and from the still that less motion opens on.
  void play(bool on) {
    if (on && (_ended || _still || _t > total - .2)) _go(0);
    _playing = on;
    _run();
    _tell();
  }

  void seek(double to) {
    _go(to);
    _tell();
  }

  /// A page at a time is a chapter: from its start while it plays, and at rest
  /// its still.
  void leaf(int by) {
    final at = chapters.lastIndexWhere((c) => _t >= c.at), c = chapters[(at + by).clamp(0, chapters.length - 1)];
    seek(_playing ? c.at : c.key);
  }

  set visible(bool v) {
    _visible = v;
    _run();
  }

  set scrubbing(bool v) {
    _scrubbing = v;
    _run();
  }

  void _go(double to) {
    _t = to.clamp(0, total - .01);
    _ended = _still = false;
  }

  void _run() {
    final go = _playing && _visible && !_scrubbing;
    if (go == _ticker.isActive) return;
    if (go) {
      _last = null;
      _ticker.start();
    } else {
      _ticker.stop();
    }
  }

  void _tick(Duration now) {
    final last = _last;
    _last = now;
    if (last == null) return;
    _t += math.min(.1, (now - last).inMicroseconds / 1e6);
    if (_t >= total) {
      _t = total - .01;
      _ended = true;
      _playing = false;
      _run();
    }
    _tell();
  }

  void _tell() {
    does.value = _ended ? FilmDoes.again : (_playing ? FilmDoes.pause : FilmDoes.play);
    second.value = _t.floor();
    notifyListeners();
  }

  @override
  void dispose() {
    _ticker.dispose();
    does.dispose();
    second.dispose();
    super.dispose();
  }
}

/// The bar under the picture is this tall.
const double _barHeight = 62;

class LandingFilm extends StatefulWidget {
  final Lp lp;
  final VoidCallback onSignUp;
  const LandingFilm({super.key, required this.lp, required this.onSignUp});

  @override
  State<LandingFilm> createState() => LandingFilmState();
}

class LandingFilmState extends State<LandingFilm> with TickerProviderStateMixin {
  final _plate = GlobalKey();
  FilmClock? _clock;
  late bool _tall;
  ScrollPosition? _pos;

  FilmClock get clock => _clock!;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _cut();
    final pos = Scrollable.maybeOf(context)?.position;
    if (pos != _pos) {
      _pos?.removeListener(_see);
      _pos = pos?..addListener(_see);
    }
  }

  @override
  void didUpdateWidget(LandingFilm oldWidget) {
    super.didUpdateWidget(oldWidget);
    _cut();
  }

  /// The cut this window is for, from its start; a window that turns gets the
  /// other one.
  void _cut() {
    final tall = widget.lp.w < 760 && widget.lp.h > widget.lp.w, was = _clock;
    if (was != null && tall == _tall) return;
    _tall = tall;
    final (total, chapters, still) = tall ? LandingDepth.film : LandingReel.film;
    _clock = FilmClock(vsync: this, total: total, chapters: chapters, still: MediaQuery.disableAnimationsOf(context) ? still : null);
    if (was != null) WidgetsBinding.instance.addPostFrameCallback((_) => was.dispose());
  }

  @override
  void dispose() {
    _pos?.removeListener(_see);
    _clock?.dispose();
    super.dispose();
  }

  double? get _foot {
    final at = _plate.currentContext, top = at == null ? null : landingTop(at);
    return top == null ? null : top + at!.size!.height;
  }

  void _see() {
    final foot = _foot;
    if (foot != null) clock.visible = foot > 0;
  }

  /// Its bar can be in the window with most of the picture gone by: asked for
  /// more, the page goes back up to it.
  void _show() {
    final foot = _foot, pos = _pos;
    if (foot != null && pos != null && foot < _plate.currentContext!.size!.height * .6) landingScrollTo(pos, 0, still: MediaQuery.disableAnimationsOf(context));
  }

  @override
  Widget build(BuildContext context) {
    final lp = widget.lp, high = lp.h - _barHeight - lp.head;
    // The menu, the film and its bar share one window. In one too short for the film at the page's whole width, its own margin
    // stands on the page's: the mark, the film's words, its bar and the headline have one left edge, and what is left over is at
    // the right, where the quill comes down.
    final (margin, ratio, least) = _tall ? (LandingDepth.margin, LandingDepth.ratio, 480.0) : (LandingReel.margin, LandingReel.ratio, 760.0);
    final wide = math.min(lp.w, math.max(least, high * ratio));
    final film = _tall
        ? LandingDepth(clock: clock, cta: LandingButton(LandingCopy.start, lp: lp, onTap: widget.onSignUp))
        : LandingReel(clock: clock);
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: LandingCopy.film,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: EdgeInsets.only(left: math.max(0, lp.gut - wide * margin)),
          child: SizedBox(key: _plate, width: wide, child: film),
        ),
        Padding(
          padding: EdgeInsets.only(left: lp.gut),
          child: SizedBox(
            width: math.min(lp.w - 2 * lp.gut, wide * (1 - 2 * margin)),
            height: _barHeight,
            child: _Bar(lp: lp, clock: clock, show: _show),
          ),
        ),
      ]),
    );
  }
}

class _Bar extends StatelessWidget {
  final Lp lp;
  final FilmClock clock;
  final VoidCallback show;
  const _Bar({required this.lp, required this.clock, required this.show});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final press = ValueListenableBuilder(
      valueListenable: clock.does,
      builder: (context, does, _) => LandingTap(
        key: const ValueKey('film-press'),
        label: does.says,
        onTap: () {
          if (does == FilmDoes.pause) return clock.play(false);
          show();
          clock.play(true);
        },
        face: KitLiftFace.ground,
        radius: BorderRadius.circular(19),
        child: SizedBox.square(dimension: 38, child: CustomPaint(painter: _Glyph(does, t.fg, t.bg))),
      ),
    );
    return Row(children: [press, SizedBox(width: lp.small ? 12 : 16), Expanded(child: _track(t))]);
  }

  Widget _track(Tokens t) => LayoutBuilder(builder: (context, box) {
        void to(double dx) => clock.seek((dx / box.maxWidth).clamp(0, 1) * clock.total);
        void scrub(bool on) => clock.scrubbing = on;
        String says(double s) => '${s.clamp(0, clock.total).floor()} seconds of ${clock.total.floor()}';
        return ListenableBuilder(
          listenable: clock.second,
          builder: (context, child) => Semantics(
            container: true,
            slider: true,
            label: LandingCopy.position,
            value: says(clock.t),
            increasedValue: says(clock.t + 1),
            decreasedValue: says(clock.t - 1),
            onIncrease: () => clock.seek(clock.t + 1),
            onDecrease: () => clock.seek(clock.t - 1),
            child: child,
          ),
          child: Focus(
            onKeyEvent: _key,
            child: GestureDetector(
              key: const ValueKey('film-track'),
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onTapDown: (d) => to(d.localPosition.dx),
              onHorizontalDragStart: (d) {
                scrub(true);
                to(d.localPosition.dx);
              },
              onHorizontalDragUpdate: (d) => to(d.localPosition.dx),
              onHorizontalDragEnd: (_) => scrub(false),
              onHorizontalDragCancel: () => scrub(false),
              child: Builder(
                builder: (context) => CustomPaint(
                  painter: _Track(clock, t.fg),
                  foregroundPainter: Focus.of(context).hasPrimaryFocus ? LandingRing(t.fg) : null,
                  child: const SizedBox(height: 44, width: double.infinity),
                ),
              ),
            ),
          ),
        );
      });

  KeyEventResult _key(FocusNode node, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    void leaf(int by) {
      show();
      clock.leaf(by);
    }

    final does = {
      LogicalKeyboardKey.arrowRight: () => clock.seek(clock.t + 1),
      LogicalKeyboardKey.arrowLeft: () => clock.seek(clock.t - 1),
      LogicalKeyboardKey.pageDown: () => leaf(1),
      LogicalKeyboardKey.pageUp: () => leaf(-1),
      LogicalKeyboardKey.home: () => clock.seek(0),
      LogicalKeyboardKey.end: () => clock.seek(clock.total),
    }[e.logicalKey];
    if (does == null) return KeyEventResult.ignored;
    does();
    return KeyEventResult.handled;
  }
}

/// A faint rule, and over it as much of the film as has played.
class _Track extends CustomPainter {
  final FilmClock clock;
  final Color words;
  _Track(this.clock, this.words) : super(repaint: clock);

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2 - 1;
    canvas.drawRect(Rect.fromLTWH(0, y, size.width, 2), Paint()..color = words.withValues(alpha: .24));
    canvas.drawRect(Rect.fromLTWH(0, y, size.width * clock.t / clock.total, 2), Paint()..color = words);
  }

  @override
  bool shouldRepaint(_Track old) => old.clock != clock || old.words != words;
}

/// The film's button: a disc of the page's words, and what it does cut from it.
class _Glyph extends CustomPainter {
  final FilmDoes does;
  final Color disc, cut;
  const _Glyph(this.does, this.disc, this.cut);

  static final _again = Path()
    ..moveTo(20, 12)
    ..arcToPoint(const Offset(17.4, 6.1), radius: const Radius.circular(8), largeArc: true)
    ..lineTo(20, 8.5)
    ..moveTo(20, 3.6)
    ..lineTo(20, 8.5)
    ..lineTo(15.1, 8.5);
  static final _play = Path()
    ..moveTo(7, 4)
    ..lineTo(7, 20)
    ..lineTo(20, 12)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero), s = does == FilmDoes.again ? 19.0 : 16.0, p = Paint()..color = cut;
    canvas.drawCircle(c, size.width / 2, Paint()..color = disc);
    canvas.translate(c.dx - s / 2, c.dy - s / 2);
    canvas.scale(s / 24);
    switch (does) {
      case FilmDoes.pause:
        for (final x in const [5.0, 14.0]) {
          canvas.drawRRect(RRect.fromLTRBR(x, 4, x + 5, 20, const Radius.circular(1)), p);
        }
      case FilmDoes.play:
        canvas.drawPath(_play, p);
      case FilmDoes.again:
        canvas.drawPath(
          _again,
          p
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.6
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
    }
  }

  @override
  bool shouldRepaint(_Glyph old) => old.does != does || old.disc != disc || old.cut != cut;
}

/// Both cuts' stage clip: nothing over it or under it, and past its sides as far
/// as the page goes.
class FilmClip extends CustomClipper<Rect> {
  const FilmClip();
  @override
  Rect getClip(Size s) => Rect.fromLTRB(-s.width, 0, 2 * s.width, s.height);
  @override
  bool shouldReclip(FilmClip old) => false;
}

/// The film's small print is the page's sans.
TextStyle filmSans(double size, Color c, {double height = 1, FontWeight weight = FontWeight.w600, bool tabular = false}) => TextStyle(
      fontFamily: AppTheme.fontSans, fontSize: size, fontWeight: weight, color: c, height: height, leadingDistribution: TextLeadingDistribution.even,
      fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
    );
