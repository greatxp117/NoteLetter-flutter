import 'dart:math' as math;
import 'dart:ui' show Offset, Path;

import 'kit_page_line.dart' show PageCrossing, PageLine;
import 'pen.dart';

// The line in the menu, as numbers (component-kit §55): one stroke of the pen
// that comes down the rail's margin, passes under the open page's name, goes
// along the pane's edge and becomes the line under the page's title (§54).
//
// Web's `shell/menuLine.js`, number for number (`tool/pen_reference.mjs` →
// `test/contract/pen_reference_test.dart`). `kit_menu_line.dart` measures and
// draws. Everything is in the shell's own pixels, but for a [MenuRest.join] and a
// [MenuRest.cut], which are the page's.

/// The line's one thickness, here and on the page.
const double kLineWidth = 4;

/// Down the rail's margin; under a name's box; and its corners in the rail and
/// along the pane, which are the pane's own from inside.
const double kLineMargin = 12, kLineGap = 10, kLineRound = 12;

/// The quill where the line stops at a name: a phone's.
const double kLineQuill = 28;

/// A crossing that comes up to the top edge is folded over this much scrolling.
const double _fold = 56;

/// How near the quill passes a name to light it.
const double _near = 34;

/// The edge of the pane, shared between the two halves.
const double _apart = 110, _tail = 72, _end = 42;

double inkSoft(double t) => (1 - math.cos(math.pi * t)) / 2;
double inkSeg(double t, double a, double b) =>
    b > a ? inkClamp((t - a) / (b - a)) : (t >= b ? 1 : 0);
double _hyp((double, double) a, (double, double) b) =>
    inkHypot(a.$1 - b.$1, a.$2 - b.$2);

class _Leg {
  /// A straight run from [a] to [b], or a quarter turn from [a] to [b] round
  /// [center], with its corner at [corner].
  final InkPt a, b;
  final InkPt? center, corner;
  final double from, length;
  const _Leg(this.a, this.b, this.from, this.length,
      [this.center, this.corner]);
}

/// Right angles, each corner rounded as far as its two sides allow: to draw
/// ([path]), and to be some way along ([on]).
class InkTrack {
  final Path path;

  /// The path's numbers in order, as web writes them.
  final List<double> words;
  final double length;

  /// How far along the middle of each corner is.
  final List<double> bends;
  final List<_Leg> _legs;
  const InkTrack._(this.path, this.words, this.length, this.bends, this._legs);

  factory InkTrack(List<InkPt> pts, List<double> radii) {
    final path = Path()..moveTo(pts.first.$1, pts.first.$2);
    final words = [pts.first.$1, pts.first.$2];
    final legs = <_Leg>[], bends = <double>[];
    var len = 0.0, at = pts.first;
    void go(InkPt to) {
      final l = _hyp(to, at);
      if (l > 0.01) legs.add(_Leg(at, to, len, l));
      len += l;
      at = to;
    }

    for (var i = 1; i < pts.length - 1; i++) {
      final before = pts[i - 1], turn = pts[i], after = pts[i + 1];
      final (x, y) = turn;
      final a = _hyp(turn, before), b = _hyp(after, turn);
      if (a < 0.5 || b < 0.5) {
        bends.add(len + a);
        continue;
      }
      final r = math.min(
        radii[i - 1],
        math.min(a / (i > 1 ? 2 : 1), b / (i < pts.length - 2 ? 2 : 1)),
      );
      const k = 0.4477;
      final p = (x - (x - before.$1) / a * r, y - (y - before.$2) / a * r);
      final q = (x + (after.$1 - x) / b * r, y + (after.$2 - y) / b * r);
      go(p);
      final c = [
        inkMix(x, p.$1, k), inkMix(y, p.$2, k), //
        inkMix(x, q.$1, k), inkMix(y, q.$2, k), q.$1, q.$2,
      ];
      path
        ..lineTo(p.$1, p.$2)
        ..cubicTo(c[0], c[1], c[2], c[3], c[4], c[5]);
      words.addAll([p.$1, p.$2, ...c]);
      legs.add(_Leg(p, q, len, r * math.pi / 2,
          (p.$1 + q.$1 - x, p.$2 + q.$2 - y), turn));
      bends.add(len + r * math.pi / 4);
      len += r * math.pi / 2;
      at = q;
    }
    go(pts.last);
    path.lineTo(pts.last.$1, pts.last.$2);
    words.addAll([pts.last.$1, pts.last.$2]);
    return InkTrack._(path, words, len, bends, legs);
  }

  /// Where it is [v] along, and how much of the way it is heading there is down.
  ({double x, double y, double down}) on(double v) {
    v = inkClamp(v, 0, length);
    var g = _legs.first;
    for (final l in _legs) {
      if (l.from > v) break;
      g = l;
    }
    final t = inkClamp((v - g.from) / (g.length == 0 ? 1 : g.length));
    final c = g.center;
    if (c == null) {
      return (
        x: inkMix(g.a.$1, g.b.$1, t),
        y: inkMix(g.a.$2, g.b.$2, t),
        down: (g.b.$2 - g.a.$2).sign,
      );
    }
    final w = t * math.pi / 2, s = math.sin(w), k = math.cos(w);
    return (
      x: c.$1 + (g.a.$1 - c.$1) * k + (g.b.$1 - c.$1) * s,
      y: c.$2 + (g.a.$2 - c.$2) * k + (g.b.$2 - c.$2) * s,
      down: (g.b.$2 - g.a.$2).sign * ((g.a.$2 - g.corner!.$2).abs() < 0.1 ? s : k),
    );
  }

  /// What of it lies between [a] and [b] along.
  Path between(double a, double b) {
    final out = Path();
    if (b <= a) return out;
    for (final m in path.computeMetrics()) {
      out.addPath(m.extractPath(math.max(0, a), math.min(m.length, b)), Offset.zero);
    }
    return out;
  }
}

/// The page's side of it, in the shell's pixels: its line and how far along the
/// pen is; where the page starts, across and down; and the pane's left and top
/// edges.
class MenuSide {
  final PageLine line;
  final double at, left, page, edge, top;
  const MenuSide({
    required this.line,
    required this.at,
    required this.left,
    required this.page,
    required this.edge,
    required this.top,
  });

  double get _sx => edge + kLineWidth / 2;
  double get _hold => top + kLineWidth / 2;
  double get _rule => page + line.y.first;
  double get _from => left + line.x.first + 1;
  double get _lane => left + line.lane;
}

/// What is folded, from one step to the next: how far across the top the line
/// goes, 0 round by the top to 1 straight in, and the crossing last gone by.
class MenuFold {
  final double? over;
  final double lift;
  final PageCrossing? last;
  const MenuFold([this.over, this.lift = 0, this.last]);
  static const fresh = MenuFold();
}

/// The line with nothing being drawn.
class MenuRest {
  /// The path for each side of the pane's edge.
  final InkTrack menu;
  final InkTrack? pane;

  /// The end of it that lies in the page and scrolls with it, in the page's
  /// pixels.
  final InkTrack? join;

  /// What is left of the page's own line, in the page's pixels: a shape to clip
  /// it to. Null: all of it.
  final List<InkPt>? cut;

  /// Whether it holds over the page's words.
  final bool front;
  final bool settled;
  final MenuFold fold;

  /// Where the quill lies, where the line stops at a name.
  final InkPt? quill;
  const MenuRest._(this.menu, this.fold,
      {this.pane,
      this.join,
      this.cut,
      this.front = false,
      this.settled = true,
      this.quill});

  /// The line with the page at rest, or being scrolled. While the title is in
  /// sight it goes along the pane's edge to the rule under it. Once that has gone
  /// up past the top, it holds along the top edge and comes down in whichever
  /// margin the page's own line is in; a crossing that comes up to the top is
  /// folded away as it is scrolled, never cut; and in the left margin, where there
  /// is nothing to go round, it runs straight in from the name.
  ///
  /// [y]: how high it lies under the open name (its middle). [r]: where it stops
  /// where there is no page to go on to. [p]: the page's side, or null. [ease]:
  /// how much of the way the folds go toward where they belong in this step.
  factory MenuRest(double y, double r, MenuSide? p,
      [MenuFold mem = MenuFold.fresh, double ease = 1]) {
    const x = kLineMargin, w = kLineWidth, round = kLineRound;
    final start = <InkPt>[(x, 0), (x, y)];
    if (p == null) {
      return MenuRest._(InkTrack([...start, (r, y)], const [round]),
          MenuFold.fresh, quill: (r, y));
    }
    final l = p.line, at = p.at, left = p.left, page = p.page, turn = l.round;
    final sx = p._sx, hold = p._hold, rule = p._rule, begin = p._from;
    InkTrack menu(double dir) => InkTrack(
        [...start, (sx, y), (sx, y + dir * 40)], const [round, round]);

    if (rule > hold) {
      final dir = rule > y ? 1.0 : -1.0;
      if ((rule - y).abs() < _apart) {
        final d = InkTrack([...start, (sx, y), (sx, rule), (begin, rule)],
            const [round, round, round]);
        return MenuRest._(d, MenuFold.fresh, pane: d);
      }
      final y0 = l.y.first;
      return MenuRest._(
        menu(dir),
        MenuFold.fresh,
        pane: InkTrack([...start, (sx, y), (sx, rule - dir * _end)],
            const [round, round]),
        join: InkTrack([
          (sx - left, y0 - dir * _tail), (sx - left, y0), (begin - left, y0), //
        ], const [round]),
      );
    }

    // `one`: no list beside the column.
    final one = left + l.gutter < begin, low = hold + turn;
    double sy(PageCrossing c) => page + c.y;
    PageCrossing? c, up;
    var over = mem.over, lift = mem.lift;
    final last = mem.last;
    for (final q in l.crossings) {
      final zone = one && q.to == l.lane ? -turn : math.min(_fold, q.gap - turn);
      if (at >= q.done && sy(q) <= low + zone) {
        c = q;
      } else {
        up = q;
        break;
      }
    }
    final to = left + (c?.to ?? l.lane), from = left + (c?.from ?? l.lane);
    final cy = c == null ? -1e9 : sy(c);
    final goal = c != null && !(one && c.to == l.lane)
        ? inkMix(to, from,
            inkClamp((cy - low) / math.min(_fold, c.gap - turn)))
        : to;
    // A rule that comes up level is the title's over again: nothing to fold.
    if (one && c != null && last != null && !identical(c, last) && over != null) {
      if (c.to == l.lane) {
        over = to;
        lift = 0;
      } else if (last.to == l.lane && last.y > c.y) {
        over = to;
        lift = 1;
      }
    }
    over = over == null ? goal : over + (goal - over) * ease;
    if ((goal - over).abs() < 0.6) over = goal;

    final nib = page + l.pose(at).y;
    final inLeft = one && c != null && c.to == l.gutter &&
        (over - to).abs() < 1 && cy <= low;
    final ny = up != null && at >= up.begun ? sy(up) : double.infinity;
    final near = ny < y + 120, straight = inLeft && y > low ? 1.0 : 0.0;
    lift += (straight - lift) * ease;
    if ((straight - lift).abs() < 0.004) lift = straight;

    final h = inkMix(
        hold,
        math.max(hold,
            math.min(y, math.min(ny, near ? double.infinity : nib - 124))),
        lift);
    final dir = (from - to) == 0 ? 1.0 : (from - to).sign;
    // No further than the pen has come, or than the page's line stays in this
    // margin.
    double foot(double v) => math.min(v + 1, math.min(nib, ny - turn));
    final edge = lift == 1 && h == y ? <InkPt>[] : <InkPt>[(sx, y), (sx, h)];
    List<InkPt> pts, cut = const [];
    // Past the corner of the crossing that has just gone by, which is not
    // straight yet.
    double? low2 = math.max(h + turn, cy + turn * 1.1 + 1);
    if (inLeft && near && (lift == 1 || ny - h < 2 * turn + 6)) {
      low2 = null;
      final vx = lift == 1 ? inkMix(sx, to, inkClamp((ny - y - 30) / 90)) : to;
      final a = to + turn - left;
      final y1 = math.max(ny - 90, cy + w + 1) - page, y2 = ny + w - page;
      pts = [
        ...start,
        if (lift == 1) ...[(vx, y), (vx, ny)] //
        else ...[(sx, y), (sx, h), (vx, h), (vx, ny)],
        (to + turn + 3, ny),
      ];
      cut = [
        (a, y1), (9999, y1), (9999, 99999), (-99, 99999), (-99, y2), (a, y2), //
      ];
    } else if ((over - to).abs() < 1) {
      pts = [...start, ...edge, (to, h), (to, foot(low2))];
    } else if (cy >= low && (over - to).abs() > 2 * turn + 6) {
      low2 = null;
      pts = [
        ...start, (sx, y), (sx, hold), (over, hold), (over, cy), //
        (over - dir * (turn + 3), cy),
      ];
      final a = over - dir * turn - left, y1 = cy - w - page, y2 = cy + w - page;
      final s = dir > 0 ? -99.0 : a, e = dir > 0 ? a : 9999.0;
      cut = [
        (s, y1), (e, y1), (e, y2), (9999, y2), (9999, 99999), (-99, 99999), //
        (-99, y2), (s, y2),
      ];
    } else {
      var yc = math.max(cy, low);
      low2 = yc + turn * 1.1 + 1;
      if (foot(low2) < low2) {
        low2 = foot(low2) - 1;
        yc = math.min(yc, (hold + low2) / 2);
      }
      pts = [
        ...start, (sx, y), (sx, hold), (over, hold), (over, yc), (to, yc), //
        (to, low2 + 1),
      ];
    }
    if (low2 != null) {
      final v = low2 - page;
      cut = [(-99, v), (9999, v), (9999, 99999), (-99, 99999)];
    }
    final d = InkTrack(pts, [
      for (var n = 0; n < pts.length - 2; n++)
        (pts[n + 1].$1 >= over - 1 &&
                    (pts[n + 1].$2 - hold).abs() < 1 &&
                    lift == 0) ||
                n == pts.length - 3
            ? turn
            : round,
    ]);
    return MenuRest._(
      // In the rail it only turns up the pane's edge, whatever it does beyond it.
      lift == 0 ? menu(-1) : d,
      MenuFold(over, lift, c),
      pane: d,
      cut: cut,
      front: true,
      settled: over == goal && lift == straight,
    );
  }
}

/// The line at one moment of being drawn.
typedef MenuStep = ({
  /// The whole path, of which [a] to [b] is drawn.
  InkTrack track,
  double a,
  double b,

  /// The quill: its nib, how big it is, and how upright.
  double x,
  double y,
  double q,
  double up,

  /// How far it has been put down.
  double put,

  /// How far it has got down the menu; null once it is there.
  double? down,

  /// How far the open name has inked in.
  double lit,
  bool done,
});

/// Another page: the quill draws the line to it. It is put down in the margin
/// beside the name it was at, goes along to the new one, and lays the line from
/// there: under the name, along the pane's edge, under the title, to its place.
class MenuJourney {
  /// How high the line lay under the old name; null: the menu had none, and it
  /// comes in at the top and draws it all.
  final double? from;

  /// The new name's, as in [MenuRest].
  final double y, r;

  /// The page's side, read again at every step; null: it stops at the name.
  final MenuSide? Function() side;

  /// Another page of the same name's: the line in the menu stands, and the quill
  /// draws what is past the pane's edge.
  final bool same;
  final double _slide, _run;

  MenuJourney({
    required this.from,
    required this.y,
    required this.r,
    required this.side,
    this.same = false,
  }) : _slide = from == null || same
           ? 0
           : 200 + math.min(130, (y - from).abs() * 0.32),
       _run = side() != null ? 620 : 380;

  double get _begin => _slide * 0.5;
  double get ms => math.max(_slide, _begin + _run);

  MenuStep at(double t) {
    const x = kLineMargin, round = kLineRound;
    final from = this.from, u = inkSoft(inkSeg(t, 0, _slide));
    final h = from == null ? y : inkMix(from, y, u);
    final w = inkSeg(t, _begin, _begin + _run), page = side();
    final InkTrack d;
    var q = kLineQuill;
    if (page != null) {
      final end = page.line.pose(page.line.start);
      q = end.q;
      d = InkTrack([
        (x, 0), (x, h), (page._sx, h), (page._sx, page._rule), //
        (page._lane, page._rule), (page._lane, page.page + end.y),
      ], [round, round, round, page.line.round]);
    } else {
      d = InkTrack([(x, 0), (x, h), (r, h)], const [round]);
    }
    final v0 = same
        ? (d.bends.length > 1 ? d.bends[1] : d.bends[0])
        : from == null
        ? 0.0
        : math.max(0.0, h - 14);
    final b = inkMix(v0, d.length, inkSoft(math.pow(w, 0.86).toDouble()));
    final p = d.on(b), left = d.length - b;
    var up = 0.0;
    for (var n = -3; n <= 3; n++) {
      up += math.max(0, d.on(b + n * 9).down) / 7;
    }
    // It is left standing in the page's margin, and lying at a name's end.
    if (page != null && left < 27) up = math.max(up, 1 - left / 27 * (1 - up));
    if (page == null && left < 27) up *= left / 27;
    final passed = p.x > x + 1 || w > 0.5;
    return (
      track: d,
      a: same || from == null ? 0 : v0 * (1 - inkSoft(inkSeg(t, 0, 130))),
      b: b,
      x: p.x,
      y: p.y,
      q: q,
      up: up,
      put: inkSeg(t, 0, 70),
      down: u < 1 ? h : null,
      lit: same
          ? 1
          : passed
          ? inkSoft(inkSeg(p.x, r - (page != null ? 11 : 40),
                r + (page != null ? 35 : 0)))
          : 0,
      done: t >= ms,
    );
  }
}

/// How near the quill, [h] down the menu, is to a name whose line lies at [y].
double menuLights(double? h, double y) =>
    h == null ? 0 : inkSoft(inkClamp(1 - (h - y).abs() / _near));

/// The tab bar (§30): a plain line that slides from the old name to the new one,
/// and stretches to it. No quill.
int tabSlideMs(double dx) =>
    math.min(300, 190 + dx.abs() * 0.3).round();
