import 'dart:math' as math;

import 'package:flutter/scheduler.dart' show SchedulerBinding, Ticker;
import 'package:flutter/widgets.dart';

import '../../theme/app_motion.dart';
import '../../theme/app_part.dart';
import '../../theme/app_spacing.dart';
import '../../theme/tokens.dart';
import 'kit_d_parts.dart' show KitD;
import 'kit_laid.dart';
import 'kit_menu_line.dart';
import 'menu_line.dart' show MenuSide;
import 'pen.dart';

// A page's line (component-kit §54, ADR-319): the rule under its title, and the
// same stroke on down the page as it is scrolled, across the top of every
// section from one margin to the other, and at the foot into a quill.
//
// Web's `kit/d/pageLine.js` is the first half of this file, number for number
// (`tool/pen_reference.mjs` → `test/contract/pen_reference_test.dart`), and
// `PageLine.jsx` the second: it measures the page, and draws.

// ── Where it goes ───────────────────────────────────────────────────────────

/// A section this close under the title has the title's rule over it already.
const double _near = 110;

/// A crossing takes this much of a window's height to scroll through, and begins
/// with its section this far down the window.
const double _across = 0.36, _low = 0.86;

/// The ink is drawn in pieces of about this many samples.
const int _piece = 50;

/// A section in order down the page. [head]: a named one, which the line crosses
/// over. Without one it only changes color there, going by.
typedef PageSection = ({double y, AppPart? part, bool head});

/// Where things stand, in the page's own pixels.
class PagePlaces {
  /// The page's width; the window's height onto it; how far it can be scrolled.
  final double w, h, end;

  /// The space under the title the line starts in.
  final ({double x, double y, double r, double h}) rule;

  /// The column's left edge, and the right edge of the side list where one
  /// stands beside it.
  final double main;
  final double? beside;

  /// Where the last thing on the page ends.
  final double foot;

  /// A composer is docked at the page's foot (§38): the line stops beside the
  /// last thing, the pen still upright, and draws no foot of its own.
  final bool open;
  final AppPart? part;
  final List<PageSection> sections;

  const PagePlaces({
    required this.w,
    required this.h,
    required this.end,
    required this.rule,
    required this.main,
    required this.beside,
    required this.foot,
    required this.part,
    required this.sections,
    this.open = false,
  });
}

/// One color's run of ink, between two samples. [grows]: drawn as a shape, since
/// a stroke has one thickness.
typedef PagePiece = ({int a, int b, AppPart? part, bool grows});

/// Where the line goes from one margin to the other: how high, from and to which,
/// how far along it has begun and is over, and how far under the last one it is.
class PageCrossing {
  final double y, from, to, begun, done, gap;
  const PageCrossing(
      this.y, this.from, this.to, this.begun, this.done, this.gap);
}

class PageLine {
  /// The samples, and how far along each is.
  final List<double> x, y, w, q, at;

  /// (How far along, how far the page is scrolled), both rising.
  final List<(double, double)> knots;

  /// (How far along, the part from there on).
  final List<(double, AppPart?)> marks;

  /// Past the first corner; where the pen waits, with the page at its top; the
  /// line's length.
  final double bend, start, total;

  /// The two margins it goes down, and how round its corners are.
  final double lane, gutter, round;
  final bool small, open;

  PageLine._({
    required this.x,
    required this.y,
    required this.w,
    required this.q,
    required this.at,
    required this.knots,
    required this.marks,
    required this.bend,
    required this.start,
    required this.total,
    required this.lane,
    required this.gutter,
    required this.round,
    required this.small,
    required this.open,
  });

  factory PageLine.lay(PagePlaces m) {
    final h = m.h, rule = m.rule, beside = m.beside;
    final small = m.w <= 620, two = beside != null && beside < m.main - 8;
    // One thickness, here and in the menu (§55), and the quill it is the shaft of;
    // a phone's margin has room for a smaller one.
    const w = 4.0;
    final room = math.min(m.w - rule.r, 64.0), q = small ? 28.0 : w / inkStem;
    final lane = inkRound(rule.r + room * 0.5);
    final gutter = two
        ? inkRound((beside + m.main) / 2)
        : inkRound(rule.x * 0.5);
    final r = small ? 13.0 : inkClamp((lane - rule.r) * 1.5, 20, 36);
    final p = InkPen(), y0 = inkRound(rule.y + rule.h / 2);
    final knots = <(double, double)>[], marks = <(double, AppPart?)>[];

    p.thick(w, 0, q);
    p.put(rule.x + w / 2, y0);
    marks.add((0, m.part));
    p.route([(lane, y0), (lane, y0 + r * 1.02)], r);
    final bend = p.len;

    // Low enough to show the quill whole, under the corner.
    final top = y0 + r + 1.36 * q + 6;
    void down(double y) {
      if (y > p.y) p.line(p.x, y);
    }

    var start = -1.0, side = 1;
    void wait(double y) {
      if (start < 0 && y > top) {
        down(top);
        start = p.len;
        knots.add((start, 0));
      }
    }

    // The pen is here when y stands f of the way down the window.
    void here(double y, double f) => knots.add((p.len, y - f * h));
    final heads = [
      for (final s in m.sections)
        if (s.head && s.y - y0 >= _near) s,
    ];
    // A wider page gives the pen longer to cross it.
    final wide = _across * inkClamp((lane - gutter) / 760, 1, 1.35);

    for (final s in m.sections) {
      wait(s.y);
      if (!heads.contains(s)) {
        down(s.y);
        marks.add((p.len, s.part));
        continue;
      }
      final y = inkRound(s.y + 1.5), to = side > 0 ? gutter : lane;
      var next = m.foot + 60;
      for (final o in heads) {
        if (o.y > s.y + 1) {
          next = o.y;
          break;
        }
      }
      final over = math.min(wide, (next - s.y) / h * 0.5);
      down(y - r);
      here(p.y, _low);
      marks.add((p.len, s.part));
      p.route([(p.x, y), (to, y), (to, y + r * 1.1)], r);
      here(y + r, _low - over);
      side = -side;
    }
    wait(m.foot + 400);

    // The foot of the page. From the left the line runs along under the last
    // thing and becomes the quill. Coming down on the right it draws one last
    // rule instead, and the pen is left standing at the end of it.
    final last = math.max(m.foot, p.y);
    if (m.open) {
      down(last);
    } else if (side < 0) {
      final big = small ? 9.0 : 12.0, qb = big / inkStem;
      final foot = inkRound(last + qb * 0.94 + (small ? 14 : 24));
      final nx = lane - (small ? 4 : 6) - 0.9 * qb, turn = qb * 0.34;
      down(foot - r * 1.2);
      here(p.y, 0.84);
      p.route([(p.x, foot), (p.x + r * 2, foot)], r);
      p.thick(big, math.max(120.0, (nx - p.x) * 0.8), qb);
      p.line(nx - turn * 0.72, foot);
      p.arc(p.x, foot - turn, turn, math.pi / 2, math.pi / 4);
    } else {
      final qe = small ? 62.0 : 92.0;
      final foot = inkRound(last + qe * 0.94 + (small ? 14 : 20));
      final stop = two ? m.main : rule.x;
      down(foot - r * 1.2);
      here(p.y, 0.84);
      p.route([(p.x, foot), (p.x - r * 2, foot)], r);
      p.thick(w, math.max(120.0, (p.x - stop) * 0.7), qe);
      p.line(stop, foot);
    }
    knots.add((p.len, m.end - 10));

    // Scroll positions rise with the line, and the last is reached before the
    // page ends.
    var t = -1.0;
    for (var i = 0; i < knots.length; i++) {
      t = math.max(knots[i].$2, t + 6);
      knots[i] = (knots[i].$1, t);
    }
    t = m.end - 10;
    for (var i = knots.length - 1; i > 0; i--) {
      final v = math.min(knots[i].$2, t);
      knots[i] = (knots[i].$1, v);
      t = v - 6;
    }
    return PageLine._(
      x: p.xs, y: p.ys, w: p.ws, q: p.qs, at: p.at, //
      knots: knots, marks: marks, bend: bend, start: start, total: p.len,
      lane: lane, gutter: gutter, round: r, small: small, open: m.open,
    );
  }

  int get length => x.length;

  /// Where it crosses over, in order down the page.
  late final List<PageCrossing> crossings = () {
    final mid = (lane + gutter) / 2, out = <PageCrossing>[], n = x.length;
    var last = y.first;
    for (var i = find(bend) + 1; i < n; i++) {
      final a = x[i - 1] > mid, b = x[i] > mid;
      if (a == b) continue;
      final from = a ? lane : gutter, to = b ? lane : gutter;
      var e = i, f = i;
      while (f > 0 && (x[f] - from).abs() > 40) {
        f--;
      }
      while (e < n && (x[e] - to).abs() > 1) {
        e++;
      }
      if (e == n) break;
      out.add(PageCrossing(y[i], from, to, at[f + 1], at[e], y[i] - last));
      last = y[i];
    }
    return out;
  }();
  double reach(double scroll) => inkReach(knots, scroll);
  int find(double s) => inkFind(at, s);
  ({double x, double y, double q}) pose(double s) => inkPose(x, y, q, at, s);

  /// Whether the pen is going down a margin, where it stands upright; not at the
  /// foot, where it leans as it was drawn.
  bool upright(double s) {
    final px = pose(s).x;
    return (open || s <= total - 60) &&
        math.min((px - lane).abs(), (px - gutter).abs()) < 1.5;
  }

  /// The ink in pieces, each one color: a new one where the color changes, and
  /// where the line begins or stops growing; joined only where it runs straight,
  /// so no joint shows.
  List<PagePiece> pieces() {
    final n = length, out = <PagePiece>[];
    bool grows(int i) => i > 0 && i < n && (w[i] - w[i - 1]).abs() > 0.004;
    var a = 0, k = 1, part = marks.first.$2;
    for (var i = 1; i < n; i++) {
      final turn = k < marks.length && at[i] >= marks[k].$1;
      final straight = i < n - 1 &&
          (x[i + 1] - x[i]).abs() < 0.01 &&
          (x[i] - x[i - 1]).abs() < 0.01;
      if (i == n - 1 ||
          turn ||
          (straight && i - a >= _piece) ||
          grows(i + 1) != grows(i)) {
        out.add((a: a, b: i, part: part, grows: grows(i)));
        a = i;
      }
      while (k < marks.length && at[i] >= marks[k].$1) {
        part = marks[k++].$2;
      }
    }
    return out;
  }

  /// One piece's path, as far as [to] along the line.
  Path ink(PagePiece p, [double to = double.infinity]) {
    final whole = to >= at[p.b], n = whole ? p.b : find(to);
    final step = at[n] - at[n - 1];
    final k = whole ? 1.0 : (to - at[n - 1]) / (step == 0 ? 1 : step);
    final ex = inkMix(x[n - 1], x[n], k), ey = inkMix(y[n - 1], y[n], k);
    final path = Path();
    if (!p.grows) {
      path.moveTo(x[p.a], y[p.a]);
      for (var i = p.a + 1; i < n; i++) {
        // A sample that only carries on straight says nothing.
        final bent = (x[i] - x[i - 1]) * (y[i + 1] - y[i]) -
            (y[i] - y[i - 1]) * (x[i + 1] - x[i]);
        if (bent.abs() > 0.02) path.lineTo(x[i], y[i]);
      }
      return path..lineTo(ex, ey);
    }
    final xs = [...x.sublist(p.a, n), ex], ys = [...y.sublist(p.a, n), ey];
    final ws = [...w.sublist(p.a, n), inkMix(w[n - 1], w[n], k)];
    final back = <Offset>[];
    for (var i = 0; i < xs.length; i++) {
      final a = math.max(0, i - 1), b = math.min(xs.length - 1, i + 1);
      final dx = xs[b] - xs[a], dy = ys[b] - ys[a], l = inkHypot(dx, dy);
      final d = l == 0 ? 1.0 : l;
      final nx = -dy / d * ws[i] / 2, ny = dx / d * ws[i] / 2;
      if (i == 0) {
        path.moveTo(xs[i] + nx, ys[i] + ny);
      } else {
        path.lineTo(xs[i] + nx, ys[i] + ny);
      }
      back.add(Offset(xs[i] - nx, ys[i] - ny));
    }
    path.arcToPoint(
      back.last,
      radius: Radius.circular(ws.last / 2),
      clockwise: false,
    );
    for (final o in back.reversed.skip(1)) {
      path.lineTo(o.dx, o.dy);
    }
    return path..close();
  }

  /// A whole piece's samples, top and bottom: what is off the window is not
  /// drawn.
  (double, double) tall(PagePiece p) {
    var lo = double.infinity, hi = double.negativeInfinity;
    for (var i = p.a; i <= p.b; i++) {
      lo = math.min(lo, y[i]);
      hi = math.max(hi, y[i]);
    }
    return (lo - 8, hi + 8);
  }
}

// ── Drawn on a page ─────────────────────────────────────────────────────────

/// The rule under the title is drawn at its own pace, this long at most.
const double _firstMs = 1400;

/// (Spring, the fastest it may go in px a second).
const (double, double) _opening = (7, 3200), _keen = (15, 9000);

/// [child] is a page: its line goes behind it, and scrolls with it, so a page at
/// rest has a still line. What the scroll moves is how far along it the pen is.
///
/// It takes no touch and says nothing, and is cut at the window's sides: a quill
/// in a margin reaches past them, and a page is never wider for it.
class KitPageLine extends StatefulWidget {
  /// The page's own scroller, and how tall its window is with what stands over
  /// the top of it ([over]: the phone's bar).
  final ScrollController controller;
  final double window;
  final double over;

  /// How far the page's box is from the window's sides.
  final double left, right;

  /// The space under the title, the main column, and the side list's right edge
  /// where it stands beside the column.
  final GlobalKey rule, column;
  final double? beside;

  /// The marks of the main column ([PageMarks]).
  final PageMarkList marks;

  /// [PagePlaces.open].
  final bool open;

  /// Where the menu's line is drawn on this page ([KitPaneLine], §55).
  final LineInk? ink;
  final Widget child;

  const KitPageLine({
    super.key,
    required this.controller,
    required this.window,
    required this.rule,
    required this.column,
    required this.marks,
    required this.child,
    this.over = 0,
    this.left = 0,
    this.right = 0,
    this.beside,
    this.open = false,
    this.ink,
  });

  @override
  State<KitPageLine> createState() => KitPageLineState();
}

class _Drawn {
  final PagePiece piece;
  final double top, bottom;
  Path? whole;
  _Drawn(this.piece, this.top, this.bottom);
}

class KitPageLineState extends State<KitPageLine>
    with SingleTickerProviderStateMixin
    implements MenuLinePage {
  final _box = GlobalKey(debugLabel: 'page-line');
  final _frame = _Redraw();
  late final Ticker _ticker = createTicker(_tick);

  PageLine? _line;
  List<_Drawn> _drawn = const [];

  /// How far along the pen is, how fast, and how upright.
  double _s = double.nan, _v = 0, _up = 0;
  Duration _last = Duration.zero;
  double _open = -1;
  bool _again = false, _still = false, _waits = false;

  /// The quill's color goes over in `--dur-base` when it comes to another part.
  AppPart? _part;
  Color? _from;
  double _turned = 1;

  /// Where a menu stands beside the page the line comes in from it (§55): the
  /// menu's own line draws the beginning of this one, holds the top edge once the
  /// title has gone past it, and cuts this one there. [_met]: the menu knows of
  /// this page; [_whole]: it draws the beginning.
  KitLineLink? _link;
  ModalRoute<Object?>? _route;
  bool _met = false, _whole = false;

  @override
  MenuSide? get menuSide {
    final l = _line, sc = widget.controller;
    if (l == null || _s.isNaN || !sc.hasClients || sc.positions.length != 1) {
      return null;
    }
    return MenuSide(
      line: l, at: _s, edge: AppSpacing.railWidth, top: AppSpacing.shellInset, //
      left: AppSpacing.railWidth + widget.left,
      page: AppSpacing.shellInset - sc.position.pixels,
    );
  }

  @override
  bool get settledIn =>
      (_route?.animation?.isCompleted ?? true) &&
      (_route?.secondaryAnimation?.isDismissed ?? true);

  @override
  void redrawInk() {
    widget.ink?.redraw();
    _frame.redraw();
  }

  void _watchRoute(ModalRoute<Object?>? route) {
    if (identical(route, _route)) return;
    _route?.animation?.removeStatusListener(_routeMoved);
    _route?.secondaryAnimation?.removeStatusListener(_routeMoved);
    _route = route;
    route?.animation?.addStatusListener(_routeMoved);
    route?.secondaryAnimation?.addStatusListener(_routeMoved);
  }

  void _routeMoved(AnimationStatus _) => _relay();

  void _leaveMenu() {
    if (!_met) return;
    _met = false;
    _link?.detach(this);
  }

  /// What the line is, for the tests that ask.
  PageLine? get line => _line;
  double get along => _s;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_wake);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = KitD.still(context);
    final link = KitLineScope.maybeOf(context), route = ModalRoute.of(context);
    if (!identical(link, _link)) _leaveMenu();
    _link = link;
    if (link != null) _watchRoute(route);
    if (link != null && !(route?.isCurrent ?? true)) _leaveMenu();
    _relay();
  }

  @override
  void didUpdateWidget(KitPageLine oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controller, widget.controller)) {
      oldWidget.controller.removeListener(_wake);
      widget.controller.addListener(_wake);
    }
    _relay();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_wake);
    KitD.covered.removeListener(_lifted);
    _watchRoute(null);
    _leaveMenu();
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  double get _scroll =>
      widget.controller.hasClients && widget.controller.positions.length == 1
      ? math.max(0, widget.controller.position.pixels)
      : 0;

  /// A page pulled past its top is at its top.
  double get _wanted => _line!.reach(_scroll);

  /// Laid again whenever the page changes shape: a read lands, a list becomes
  /// covers, the window turns.
  void _relay() {
    if (_again) return;
    _again = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _again = false;
      if (mounted) _lay();
    });
  }

  /// The opening lifts, and the page is seen.
  void _lifted() {
    KitD.covered.removeListener(_lifted);
    _waits = false;
    _relay();
    SchedulerBinding.instance.ensureVisualUpdate();
  }

  PagePlaces? _measure() {
    final page = _box.currentContext?.findRenderObject();
    final rule = widget.rule.currentContext?.findRenderObject();
    final column = widget.column.currentContext?.findRenderObject();
    if (page is! RenderBox || rule is! RenderBox || column is! RenderBox) {
      return null;
    }
    if (!page.hasSize || !rule.hasSize || !column.hasSize) return null;
    if (page.size.width == 0 || rule.size.width == 0) return null;
    final sc = widget.controller;
    if (!sc.hasClients || sc.positions.length != 1) return null;
    if (!sc.position.hasContentDimensions) return null;
    Rect box(RenderBox b) => b.localToGlobal(Offset.zero, ancestor: page) &
        b.size;
    final over = widget.over, r = box(rule).translate(0, over);
    final main = box(column).translate(0, over);
    final part = Tokens.of(context).partName;
    return PagePlaces(
      w: page.size.width,
      h: widget.window,
      end: math.max(0, sc.position.maxScrollExtent),
      rule: (x: r.left, y: r.top, r: r.right, h: r.height),
      main: main.left,
      beside: widget.beside,
      foot: main.bottom,
      open: widget.open,
      part: part,
      sections: [
        for (final s in widget.marks.read(page))
          (y: s.y + over, part: s.own ? part : s.part, head: s.head),
      ],
    );
  }

  void _lay() {
    if (_s.isNaN && KitD.covered.value) {
      if (!_waits) KitD.covered.addListener(_lifted);
      _waits = true;
      return;
    }
    final m = _measure();
    if (m == null || m.end <= 0 && m.foot <= 0) return;
    final l = _line = PageLine.lay(m);
    _drawn = [
      for (final p in l.pieces())
        if (l.tall(p) case (final a, final b)) _Drawn(p, a, b),
    ];
    final link = _link, opens = _s.isNaN;
    if (link != null && !_met && (_route?.isCurrent ?? true)) {
      _met = true;
      _whole = link.attach(this);
    }
    if (opens) {
      // A page opened at its top draws the rule under its title, from the first
      // mark. One come back to is as it was left, and where the line comes in
      // from the menu that draws it.
      final fresh = !_still && !_whole && _scroll <= 4;
      _s = fresh ? 0 : _wanted;
      _up = !fresh && l.upright(_s) ? 1 : 0;
      if (fresh) _open = 0;
      _part = _partAt(_s);
    }
    if (_still) {
      _s = _wanted;
      _up = l.upright(_s) ? 1 : 0;
      _part = _partAt(_s);
    } else {
      _s = math.min(_s, l.total);
    }
    _frame.redraw();
    _wake();
    link?.laid(this);
  }

  int _pieceAt(double s) {
    final at = _line!.at;
    var k = 0;
    while (k < _drawn.length - 1 && at[_drawn[k].piece.b] < s) {
      k++;
    }
    return k;
  }

  AppPart? _partAt(double s) =>
      _drawn.isEmpty ? null : _drawn[_pieceAt(s)].piece.part;

  void _wake() {
    if (_line == null || !mounted) return;
    _link?.drew(this);
    if (_still) {
      _s = _wanted;
      _up = _line!.upright(_s) ? 1 : 0;
      _part = _partAt(_s);
      _from = null;
      _frame.redraw();
      return;
    }
    if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _tick(Duration now) {
    final l = _line!;
    final dt = _last == Duration.zero
        ? 0.016
        : math.min(0.05, (now - _last).inMicroseconds / 1e6);
    _last = now == Duration.zero ? const Duration(microseconds: 1) : now;
    if (_open >= 0) _open += dt * 1000;
    final to = _wanted;
    final (spring, most) =
        _open >= 0 && _open < _firstMs && _s < l.start ? _opening : _keen;
    final (at, speed) = inkFollow(_s, _v, to, dt, spring, most);
    _s = at;
    _v = speed;
    if ((to - _s).abs() < 0.3 && _v.abs() < 8) {
      _s = to;
      _v = 0;
    }
    final want = l.upright(_s) ? 1.0 : 0.0;
    _up += (want - _up) * (1 - math.exp(-dt * 11));
    if ((want - _up).abs() < 0.004) _up = want;
    final part = _partAt(_s);
    if (part != _part) {
      _from = _quillInk(context);
      _part = part;
      _turned = 0;
    } else if (_turned < 1) {
      _turned = math.min(
        1,
        _turned + dt * 1e6 / AppMotion.durBase.inMicroseconds,
      );
    }
    _frame.redraw();
    _link?.drew(this);
    if (_s == to && _up == want && _turned == 1) _ticker.stop();
  }

  Color _inkOf(AppPart? part) =>
      Tokens.forPart(part, dark: Tokens.of(context).isDark).partLine;

  Color _quillInk(BuildContext context) {
    final to = _inkOf(_part), from = _from;
    if (from == null || _turned >= 1) return to;
    return Color.lerp(from, to, AppMotion.easeOut.transform(_turned))!;
  }

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      Positioned.fill(
        child: ExcludeSemantics(
          child: IgnorePointer(
            child: ClipRect(
              clipper: _Sides(widget.left, widget.right),
              child: RepaintBoundary(
                child: CustomPaint(
                  key: const ValueKey('page-line'),
                  painter: _PageLinePainter(this, Tokens.of(context)),
                ),
              ),
            ),
          ),
        ),
      ),
      KitLaid(key: _box, onLayout: _relay, child: widget.child),
    ],
  );
}

class _Redraw extends ChangeNotifier {
  void redraw() => notifyListeners();
}

/// Cut at the window's sides, and nowhere up or down.
class _Sides extends CustomClipper<Rect> {
  final double left, right;
  const _Sides(this.left, this.right);

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(-left, -200, size.width + right, size.height + 200);

  @override
  bool shouldReclip(_Sides old) => old.left != left || old.right != right;
}

class _PageLinePainter extends CustomPainter {
  final KitPageLineState page;
  final Tokens t;
  _PageLinePainter(this.page, this.t) : super(repaint: page._frame);

  @override
  void paint(Canvas canvas, Size size) {
    final l = page._line, s = page._s;
    if (l == null || s.isNaN || s <= 0) return;
    final link = page._met ? page._link : null;
    // The quill is on its way from the menu, and draws this line's beginning.
    if (link != null && page._whole && link.out) return;
    final cut = link?.cutOf(page);
    final over = page.widget.over, h = page.widget.window;
    final from = page._scroll - h, to = page._scroll + 2 * h;
    canvas
      ..save()
      ..translate(0, -over);
    if (cut != null) {
      canvas.clipPath(
        Path()..addPolygon([for (final (x, y) in cut) Offset(x, y)], true),
      );
    }
    final k = page._pieceAt(s);
    for (var i = 0; i <= k; i++) {
      final d = page._drawn[i], p = d.piece;
      if (d.bottom < from || d.top > to) continue;
      if (i == k && s <= l.at[p.a] + 0.05) continue;
      final path = i < k ? d.whole ??= l.ink(p) : l.ink(p, s);
      final paint = Paint()..color = page._inkOf(p.part);
      if (!p.grows) {
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = l.w[p.b]
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;
      }
      canvas.drawPath(path, paint);
    }
    final pose = l.pose(s);
    paintLineQuill(
      canvas,
      x: pose.x, y: pose.y, q: pose.q, up: page._up, //
      ink: page._quillInk(page.context), ground: t.bg,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PageLinePainter old) =>
      !identical(old.t, t) || !identical(old.page, page);
}
