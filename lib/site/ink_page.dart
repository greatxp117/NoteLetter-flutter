// The landing's line, drawn (ADR-317): web's `pages/landing/inkPage.js`.
// `ink_line.dart` says where it goes and `ink_pace.dart` how fast; this lays it on
// the page as the page stands, draws the ink, moves the quill, and turns on what
// the quill goes by.
//
// The page is a stack of bands, each a ground of its own. Each band draws the
// part of the line that crosses it, under its words ([InkUnder]), and carries the
// quill in a layer over them ([InkOver]). So the line changes color exactly at a
// band's edge, and with the theme, and nothing here knows its color; and the ink
// is part of the page, so a phone thrown down it cannot leave it behind.
//
// The quill draws the page as far as the reader has scrolled, and no further.
// With the page at its top it has drawn the rule under the menu and a little way
// down beside the film, and waits there. The clock runs while something moves
// and stops a few seconds after. Under reduced motion it never runs: the line is
// found drawn, a quill standing at the headline and at the foot.
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../widgets/kit/kit_shell.dart' show KitQuill;
import 'ink_line.dart';
import 'ink_pace.dart';

/// Samples in one path down a margin (about 350px of line), and the most in any.
const int _piece = 60, _long = 1600;

/// A new question's answers are marked again in this many milliseconds; the
/// quill sways this long once nothing moves.
const double _askedMs = 1500, _restMs = 2800;

/// The ground kept clear around an upright quill.
const double _haloPx = 12;

// ─── what the pen turns on ───────────────────────────────────────────────────

/// A word, a cover or a day the pen turns on as it goes by, and off again if it
/// goes back. [value] runs from 0 to 1 over [takes] seconds.
class InkLight extends ChangeNotifier implements ValueListenable<double> {
  final double takes;
  InkLight(this.takes, {bool on = false})
      : _on = on,
        _v = on ? 1 : 0;

  bool _on;
  double _v;
  bool get on => _on;
  @override
  double get value => _v;

  /// [dt] seconds nearer to where it is going; false once it is there.
  bool _step(double dt) {
    final to = _on ? 1.0 : 0.0, by = dt / takes;
    _v = _v < to ? math.min(to, _v + by) : math.max(to, _v - by);
    notifyListeners();
    return _v != to;
  }
}

/// How long each kind of thing takes to come up.
const Map<InkPass, double> _takes = {
  InkPass.stand: .55, InkPass.read: .5, InkPass.word: .12, InkPass.hop: .25, //
  InkPass.key0: .12, InkPass.key1: .12, InkPass.key2: .12,
};

// ─── the paths ───────────────────────────────────────────────────────────────

/// The line in pieces short enough to redraw. Two pieces meet where the line
/// comes straight down a margin; anywhere else their round ends would show, twice
/// over at the line's soft edge, as a nub. So a run across the page, with its two
/// corners, is one piece. [at]: places along the line to cut at as well.
List<({int from, int to, bool grows})> inkCut(InkLine l, [List<double> at = const []]) {
  final n = l.length, out = <({int from, int to, bool grows})>[];
  bool grows(int i) => i < n && (l.w[i] - l.w[i - 1]).abs() > 0.004;
  bool edge(int i) => at.any((e) => l.at[i - 1] < e && l.at[i] >= e);
  bool down(int i) => i > 0 && i < n - 1 && (l.x[i + 1] - l.x[i]).abs() < 0.01 && (l.x[i] - l.x[i - 1]).abs() < 0.01;
  for (var i = 1, a = 0; i < n; i++) {
    final joint = down(i) && (i - a >= _piece || !down(i - 1) || !down(i + 1));
    if (i == n - 1 || joint || i - a >= _long || grows(i + 1) != grows(i) || edge(i)) {
      out.add((from: a, to: i, grows: grows(i)));
      a = i;
    }
  }
  return out;
}

typedef _End = ({double x, double y, double w});

/// Samples a..b as one stroke, on to [end] when the pen is between two.
Path _stroke(InkLine l, int a, int b, [_End? end]) {
  final d = Path()..moveTo(l.x[a], l.y[a]);
  var px = l.x[a], py = l.y[a];
  for (var i = a + 1; i <= b; i++) {
    final x = l.x[i], y = l.y[i];
    if (i < b && ((x - px) * (l.y[i + 1] - y) - (y - py) * (l.x[i + 1] - x)).abs() < 0.02) continue; // straight on: one point will do
    d.lineTo(x, y);
    px = x;
    py = y;
  }
  if (end != null) d.lineTo(end.x, end.y);
  return d;
}

/// The same samples where the ink thickens or thins: their outline, round at
/// both ends.
Path _outline(InkLine l, int a, int b, [_End? end]) {
  final n = b - a + 1 + (end == null ? 0 : 1), on = b - a + 1;
  double x(int k) => k < on ? l.x[a + k] : end!.x;
  double y(int k) => k < on ? l.y[a + k] : end!.y;
  double r(int k) => (k < on ? l.w[a + k] : end!.w) / 2;
  final out = <Offset>[], back = <Offset>[];
  for (var k = 0; k < n; k++) {
    final i = math.max(0, k - 1), j = math.min(n - 1, k + 1), dx = x(j) - x(i), dy = y(j) - y(i);
    var far = math.sqrt(dx * dx + dy * dy);
    if (far == 0) far = 1;
    final nx = -dy / far * r(k), ny = dx / far * r(k);
    out.add(Offset(x(k) + nx, y(k) + ny));
    back.add(Offset(x(k) - nx, y(k) - ny));
  }
  final d = Path()..moveTo(out.first.dx, out.first.dy);
  for (final p in out.skip(1)) {
    d.lineTo(p.dx, p.dy);
  }
  d.arcToPoint(back.last, radius: Radius.circular(r(n - 1)), clockwise: false);
  for (final p in back.reversed.skip(1)) {
    d.lineTo(p.dx, p.dy);
  }
  return d
    ..arcToPoint(out.first, radius: Radius.circular(r(0)), clockwise: false)
    ..close();
}

class _Piece {
  final int from, to;
  final bool grows;

  /// Where it lies down the page.
  final double top, foot;

  /// It as far as the pen has come: null, a part of it, or the whole, which is
  /// kept.
  Path? drawn, whole;
  _Piece(this.from, this.to, this.grows, this.top, this.foot);
}

class _Layer extends ChangeNotifier {
  void go() => notifyListeners();
}

/// Where a band starts and ends down the page.
typedef InkBand = ({double top, double foot});

// ─── the page's line ─────────────────────────────────────────────────────────

class InkPage {
  /// Reduced motion: all of it drawn, but the run between the headline's quill
  /// and the first shelf, and no clock.
  final bool calm;

  /// What the pen turns on, in the order it stands on the page.
  final Map<InkPass, List<InkLight>> lights = {};

  final List<_Layer> _under, _over;
  final _moving = <InkLight>{};
  late final Ticker _ticker;

  InkLine? _l;
  List<InkBand> _bands = const [];
  List<_Piece> _pieces = const [];
  int _live = 0, _passed = 0;

  /// How far along the line the pen is, and how fast ([inkStep]). [_s] is how
  /// far the ink is drawn, which is less while answers are marked again.
  final _way = InkWay(double.nan);
  double _s = 0;
  double _scroll = 0, _head = 0, _view = 0;

  /// How the quill stands: its lean along a line, how upright it is, how much
  /// it sways; and when it last moved.
  double _lean = 0, _up = 1, _swing = 0, _time = 0, _rested = 0, _turn = 0, _clear = 0;
  double? _wasX, _replay;
  Duration? _last;
  List<({double x, double y, double q})> _quills = const [];
  bool _gone = false, _due = false;

  InkPage({required TickerProvider vsync, required this.calm, required int bands, required Map<InkPass, int> counts})
      : _under = List.generate(bands, (_) => _Layer()),
        _over = List.generate(bands, (_) => _Layer()) {
    _ticker = vsync.createTicker(_tick);
    counts.forEach(relight);
  }

  /// [n] of them, unlit: a new question's answers have words of their own.
  void relight(InkPass what, int n) {
    for (final was in lights[what] ?? const <InkLight>[]) {
      _moving.remove(was);
    }
    lights[what] = List.generate(n, (_) => InkLight(_takes[what]!, on: calm));
  }

  InkLine? get line => _l;
  List<InkBand> get bands => _bands;

  /// How far the ink is drawn, whether the pen is where the scroll asks for it,
  /// and whether the quill stands upright.
  ({double s, bool still, bool upright}) get pen =>
      (s: _s, still: _way.v == 0 && _l != null && _way.s == _l!.reach(_scroll), upright: _up == 1);

  /// Whether anything is moving.
  bool get running => _ticker.isActive;

  void dispose() {
    _gone = true;
    _ticker.dispose();
  }

  // ── where things stand ──

  /// Lays the line on the page as it has just been laid out. Called from layout,
  /// so the ink is drawn in the same frame as the words it goes with; what it
  /// turns on is told after, because those rebuild.
  void lay(InkPlaces m, List<InkBand> bands, double scroll) {
    final l = _l = InkLine.lay(m);
    _bands = bands;
    _scroll = scroll;
    _head = m.menu;
    _view = m.h;
    // it comes down from the menu on a page opened at its top; on any other it is where the reader is
    if (_way.s.isNaN) _way.s = scroll > 4 ? l.reach(scroll) : l.bend;
    _pieces = [
      for (final p in inkCut(l, calm ? [l.gap.$1, l.gap.$2] : const []))
        () {
          var top = double.infinity, foot = -double.infinity;
          for (var i = p.from; i <= p.to; i++) {
            top = math.min(top, l.y[i] - l.w[i]);
            foot = math.max(foot, l.y[i] + l.w[i]);
          }
          return _Piece(p.from, p.to, p.grows, top, foot);
        }(),
    ];
    _live = 0;
    if (calm) {
      for (final p in _pieces) {
        if (!(l.at[p.from] >= l.gap.$1 - 1 && l.at[p.to] <= l.gap.$2 + 6)) p.drawn = _whole(p);
      }
      _quills = [l.pose(l.s0), l.pose(l.total)];
    } else {
      _s = math.min(_replay == null ? _way.s : _s, l.total);
      _inkTo(_s, null);
      _quills = [l.pose(_s)];
      if (!_due) {
        _due = true;
        SchedulerBinding.instance.addPostFrameCallback((_) {
          _due = false;
          if (_gone) return;
          _passed = 0;
          for (final (at, what, n) in _l!.passes) {
            _light(what, n, at <= _s);
            if (at <= _s) _passed++;
          }
          wake();
        });
      }
    }
    for (final x in [..._under, ..._over]) {
      x.go();
    }
  }

  /// The page has moved.
  void scrolled(double to) {
    _scroll = to;
    wake();
  }

  /// Another question was pressed: its answers are marked again.
  void asked() {
    final l = _l;
    if (calm || l == null) return;
    _replay = _time;
    _s = math.min(_s, l.askFrom);
    wake();
  }

  void wake() {
    if (calm || _gone || _l == null || _ticker.isActive) return;
    _last = null;
    _ticker.start();
  }

  // ── the ink ──

  Path _shape(_Piece p, int b, [_End? end]) => (p.grows ? _outline : _stroke)(_l!, p.from, b, end);
  Path _whole(_Piece p) => p.whole ??= _shape(p, p.to);

  /// Piece [p], as far as [to].
  Path? _part(_Piece p, double to) {
    final l = _l!;
    if (to <= l.at[p.from] + 0.05) return null;
    if (to >= l.at[p.to]) return _whole(p);
    final n = l.find(to), far = l.at[n] - l.at[n - 1], k = (to - l.at[n - 1]) / (far == 0 ? 1 : far);
    double at(List<double> v) => inkMix(v[n - 1], v[n], k);
    return _shape(p, n - 1, (x: at(l.x), y: at(l.y), w: at(l.w)));
  }

  /// The whole line, as far as [to]: only the pieces between here and where it
  /// was change. [touched] hears the ones that did.
  void _inkTo(double to, void Function(_Piece p)? touched) {
    final l = _l!, n = _pieces.length;
    var k = _live;
    while (k < n - 1 && l.at[_pieces[k].to] < to) {
      k++;
    }
    while (k > 0 && l.at[_pieces[k].from] > to) {
      k--;
    }
    void draw(_Piece p, Path? d) {
      if (identical(p.drawn, d)) return;
      p.drawn = d;
      touched?.call(p);
    }

    for (var i = _live; i < k; i++) {
      draw(_pieces[i], _whole(_pieces[i]));
    }
    for (var i = _live; i > k; i--) {
      draw(_pieces[i], null);
    }
    draw(_pieces[k], _part(_pieces[k], to));
    _live = k;
  }

  void _light(InkPass what, int n, bool on) {
    final of = lights[what]!;
    if (n >= of.length || of[n]._on == on) return;
    of[n]._on = on;
    _moving.add(of[n]);
  }

  void _pass(double to) {
    final p = _l!.passes;
    while (_passed < p.length && p[_passed].$1 <= to) {
      final (_, what, n) = p[_passed++];
      _light(what, n, true);
    }
    while (_passed > 0 && p[_passed - 1].$1 > to) {
      final (_, what, n) = p[--_passed];
      _light(what, n, false);
    }
  }

  // ── the quill ──

  /// Its lean at rest in a margin: upright, and off the page on the left, where
  /// every line of words begins. Beside the film it is whole: where the margin is
  /// less than half a quill, a phone's a good deal less, it leans in over the
  /// picture by as much.
  double _leans(({double x, double y, double q}) p, double at) {
    final l = _l!, w = l.pageW;
    if (p.x < w / 2) return l.small ? 1.6 : 1.06;
    if (at < l.over) return 0.8 + 1.7 * math.max(0, 0.36 - (w - p.x) / p.q);
    return l.small ? 0.6 : 0.8;
  }

  /// How the quill stands at rest [at] along: where, and how far it leans.
  ({double x, double y, double q, double turn, bool upright}) rests(double at) {
    final p = _l!.pose(at), upright = _l!.inLane(at, p.x);
    return (x: p.x, y: p.y, q: p.q, turn: upright ? -_leans(p, at) : 0, upright: upright);
  }

  bool _seen(InkBand b, ({double x, double y, double q}) p) => p.y + p.q * 0.35 > b.top && p.y - p.q * 1.2 < b.foot;

  // ── a frame ──

  void _tick(Duration at) {
    final l = _l!, w = l.pageW, ms = _last == null ? 16.0 : math.min(50.0, (at - _last!).inMicroseconds / 1000);
    _last = at;
    _time += ms;
    final was = _s, stood = _quills.first, turned = _turn, cleared = _clear;
    final to = l.reach(_scroll);
    inkStep(l, _way, to, ms / 1000, _scroll + _head, _scroll + _view);
    final replay = _replay;
    if (replay != null) {
      final k = (_time - replay) / _askedMs;
      if (k >= 1) {
        _replay = null;
      } else {
        _s = l.askFrom + (math.max(_way.s, l.askFrom) - l.askFrom) * inkInOut(k);
      }
    }
    if (_replay == null) _s = _way.s;

    // how it stands: along the line it writes, leaning back from where it goes, or upright in a margin
    final p = l.pose(_s), lane = l.inLane(_s, p.x) ? 1.0 : 0.0, vx = _wasX == null ? 0.0 : (p.x - _wasX!) / ms;
    _wasX = p.x;
    _up += (lane - _up) * (1 - math.exp(-ms / 130));
    if ((lane - _up).abs() < 0.004) _up = lane;
    _lean += (inkClamp(-vx * 0.16, -0.34, 0.34) - _lean) * (1 - math.exp(-ms / 110));
    if (_lean.abs() < 0.002) _lean = 0;
    if (_s != was || _replay != null || _way.v != 0 || _up != lane || _lean != 0) _rested = _time;
    final idle = _time - _rested > _restMs;
    _swing += ((idle ? 0 : 1) - _swing) * (1 - math.exp(-ms / 400));
    _turn = _lean * (1 - _up) - _leans(p, _s) * _up + math.sin(_time / 1100) * 0.012 * _swing;
    // upright, it stands on the line it has just drawn, in the same color: the ground is kept clear around it
    _clear = _up > 0.03 && !(l.small && p.x < w / 2) && !(_s > l.askFrom && _s < l.askTo) ? _up : 0;
    _quills = [p];

    final inked = <int>{};
    _inkTo(_s, (piece) {
      for (var b = 0; b < _bands.length; b++) {
        if (piece.top < _bands[b].foot && piece.foot > _bands[b].top) inked.add(b);
      }
    });
    final moved = p != stood || turned != _turn;
    for (var b = 0; b < _bands.length; b++) {
      final on = _seen(_bands[b], p) || _seen(_bands[b], stood);
      if (on && moved) _over[b].go();
      if (inked.contains(b) || on && (moved || cleared != _clear) && (_clear > 0 || cleared > 0)) _under[b].go();
    }
    _pass(_s);
    for (final x in _moving.toList()) {
      if (!x._step(ms / 1000)) _moving.remove(x);
    }
    if (idle && _swing <= 0.01 && _moving.isEmpty) _ticker.stop();
  }

  void _drawQuill(Canvas canvas, ({double x, double y, double q}) p, double turn, void Function(double k) draw) {
    final k = p.q / 512;
    canvas.save();
    canvas.translate(p.x, p.y);
    canvas.rotate(turn);
    canvas.scale(k);
    canvas.translate(-inkCap.dx, -inkCap.dy);
    draw(k);
    canvas.restore();
  }
}

/// What a band draws of the line: its own part, and a pixel over the one before.
/// Between pixels the two share a row, and where both lines are one color (the
/// film's and the headline's) it showed as a hair across the line.
Rect _own(Size size, int band) => Rect.fromLTRB(0, band == 0 ? 0 : -1, size.width, size.height);

/// The part of the line that crosses a band, under the band's words.
class InkUnder extends CustomPainter {
  final InkPage ink;
  final int band;
  final Color line, ground;
  InkUnder(this.ink, this.band, {required this.line, required this.ground}) : super(repaint: ink._under[band]);

  @override
  void paint(Canvas canvas, Size size) {
    final l = ink._l;
    if (l == null) return;
    final b = ink._bands[band];
    canvas.clipRect(_own(size, band));
    canvas.translate(0, -b.top);
    final fill = Paint()..color = line;
    final stroke = Paint()
      ..color = line
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final p in ink._pieces) {
      final d = p.drawn;
      if (d == null || p.top >= b.foot || p.foot <= b.top) continue;
      canvas.drawPath(d, p.grows ? fill : (stroke..strokeWidth = l.w[p.to]));
    }
    final a = ink._clear, q = ink._quills.first;
    if (ink.calm || a <= 0 || !ink._seen(b, q)) return;
    canvas.clipRect(Rect.fromLTRB(0, b.top, size.width, b.foot));
    ink._drawQuill(canvas, q, ink._turn, (k) {
      final c = ground.withValues(alpha: a);
      canvas.drawPath(KitQuill.path, Paint()..color = c);
      canvas.drawPath(
        KitQuill.path,
        Paint()
          ..color = c
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = _haloPx / k,
      );
    });
  }

  @override
  bool shouldRepaint(InkUnder old) => old.ink != ink || old.band != band || old.line != line || old.ground != ground;
}

/// The quill, over a band's words. Less motion stands two of them, one at the
/// headline and one at the foot.
class InkOver extends CustomPainter {
  final InkPage ink;
  final int band;
  final Color line;
  InkOver(this.ink, this.band, {required this.line}) : super(repaint: ink._over[band]);

  @override
  void paint(Canvas canvas, Size size) {
    if (ink._l == null) return;
    final b = ink._bands[band];
    canvas.clipRect(_own(size, band));
    canvas.translate(0, -b.top);
    for (final p in ink._quills) {
      if (!ink._seen(b, p)) continue;
      ink._drawQuill(canvas, p, ink.calm ? 0 : ink._turn, (_) => canvas.drawPath(KitQuill.path, Paint()..color = line));
    }
  }

  @override
  bool shouldRepaint(InkOver old) => old.ink != ink || old.band != band || old.line != line;

  @override
  bool? hitTest(Offset position) => false;
}

// ─── the page, laid out ──────────────────────────────────────────────────────

/// Tells [onLaid] whenever the page under it has been laid out, while it still
/// is: places can be read, and what only paints can be told, so the line is never
/// a frame behind the words.
class InkLaid extends SingleChildRenderObjectWidget {
  final void Function(RenderBox page) onLaid;
  const InkLaid({super.key, required this.onLaid, required Widget super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderLaid(onLaid);
  @override
  void updateRenderObject(BuildContext context, covariant RenderObject renderObject) => (renderObject as _RenderLaid).onLaid = onLaid;
}

class _RenderLaid extends RenderProxyBox {
  /// A new one is a page built again: at another size, or in another theme.
  void Function(RenderBox page) _onLaid;
  _RenderLaid(this._onLaid);
  set onLaid(void Function(RenderBox page) v) {
    if (v == _onLaid) return;
    _onLaid = v;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    super.performLayout();
    invokeLayoutCallback<BoxConstraints>((_) => _onLaid(this));
  }
}

/// Where [box] stands on [page].
Rect inkBox(RenderBox box, RenderBox page) => box.localToGlobal(Offset.zero, ancestor: page) & box.size;
