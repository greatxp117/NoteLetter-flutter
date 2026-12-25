// The landing's line (ADR-317): one stroke of ink from under the menu to the
// foot of the page. This is the whole of it as numbers, in page pixels, from
// where things stand: web's `pages/landing/inkLine.js`, number for number
// (`tool/ink_reference.mjs` → `test/contract/ink_line_test.dart`). A change to
// it starts there. `ink_page.dart` measures the page, draws, and moves the
// quill.
//
// [InkLine.lay] answers samples 6 apart: x, y, how thick the ink is there (w),
// how big the quill is (q), and how far along the line it is (at). Nothing here
// reads the page, so the same page lays the same line.
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Offset;

import 'spacing.dart';

double inkClamp(double v, [double a = 0, double b = 1]) => v < a ? a : (v > b ? b : v);
double inkMix(double a, double b, double t) => a + (b - a) * t;
double inkSoft(double t) => t * t * (3 - 2 * t);
double inkInOut(double t) => t < 0.5 ? 4 * t * t * t : 1 - math.pow(2 - 2 * t, 3) / 2;

/// The quill's own art is 512 square: its nib's centre is at [inkCap], and its
/// shaft is this share of its width. A line as thick as the shaft is the shaft.
const Offset inkCap = Offset(24.11, 486.19);
const double inkStem = 48 / 512;

/// How far right of its nib the feather begins, [h] above it, in shares of the
/// quill's size: never less than this.
double _featherAt(double h) => math.max(0.078, h - 0.44);

/// Samples this far apart; the rule under the menu, this thick.
const double _step = 6, _rule = 4;

/// JavaScript's: a half goes up.
double _round(double v) => (v + 0.5).floorToDouble();

/// A run along an axis is as crisp as a box: an even thickness, laid on a whole
/// pixel, so neither edge falls between two.
double _even(double w) => 2 * _round(w / 2);

/// The days a passage comes back when it is known every time: Study's own
/// schedule, computed, never typed in.
final List<int> inkDays = () {
  var st = const Spacing();
  for (var i = 0; i < 5; i++) {
    st = st.grade(SpacingGrade.good);
  }
  return st.seen.sublist(1);
}();

typedef _Pt = (double, double);

/// Lays samples down one after another. Thickness and quill size travel to what
/// [thick] last asked for over the distance it was given.
class _Pen {
  final xs = <double>[], ys = <double>[], ws = <double>[], qs = <double>[], at = <double>[];
  double x = 0, y = 0, w = 0, q = 0, len = 0, _toW = 0, _toQ = 0, _over = 0;

  void raw(double nx, double ny, double nw, double nq) {
    if (at.isNotEmpty) len += _hypot(nx - x, ny - y);
    x = nx;
    y = ny;
    w = nw;
    q = nq;
    xs.add(x);
    ys.add(y);
    ws.add(w);
    qs.add(q);
    at.add(len);
  }

  void put(double nx, double ny) {
    var nw = _toW, nq = _toQ;
    if (_over > 0 && at.isNotEmpty) {
      final d = _hypot(nx - x, ny - y), k = math.min(1.0, d / _over);
      nw = w + (_toW - w) * k;
      nq = q + (_toQ - q) * k;
      _over -= d;
    }
    raw(nx, ny, nw, nq);
  }

  void thick(double nw, [double dist = 0, double? nq]) {
    _toW = nw;
    _toQ = nq ?? nw / inkStem;
    _over = dist;
    if (dist == 0) {
      w = _toW;
      q = _toQ;
    }
  }

  void line(double nx, double ny, [double step = _step]) {
    final x0 = x, y0 = y, n = math.max(1, (_hypot(nx - x0, ny - y0) / step).ceil());
    for (var i = 1; i <= n; i++) {
      put(x0 + (nx - x0) * i / n, y0 + (ny - y0) * i / n);
    }
  }

  void arc(double cx, double cy, double r, double a0, double a1) {
    final n = math.max(3, ((a1 - a0).abs() * r / _step).ceil());
    for (var i = 1; i <= n; i++) {
      final a = a0 + (a1 - a0) * i / n;
      put(cx + r * math.cos(a), cy + r * math.sin(a));
    }
  }

  /// Straight runs with rounded corners, like a transit map.
  void route(List<_Pt> pts, double r) {
    for (var i = 0; i < pts.length; i++) {
      final (px, py) = pts[i];
      if (i + 1 >= pts.length) {
        line(px, py);
        return;
      }
      final next = pts[i + 1];
      final a = _or1(_hypot(px - x, py - y)), b = _or1(_hypot(next.$1 - px, next.$2 - py));
      final ux = (px - x) / a, uy = (py - y) / a, vx = (next.$1 - px) / b, vy = (next.$2 - py) / b;
      final cross = ux * vy - uy * vx, th = math.acos(inkClamp(ux * vx + uy * vy, -1, 1));
      if (th < 0.02) {
        line(px, py);
        continue;
      }
      final t = math.min(math.min(r * math.tan(th / 2), a * 0.98), b * (i + 2 < pts.length ? 0.5 : 0.98));
      final big = t / math.tan(th / 2), s = cross.sign;
      line(px - ux * t, py - uy * t);
      final cx = x - uy * big * s, cy = y + ux * big * s, a0 = math.atan2(y - cy, x - cx);
      arc(cx, cy, big, a0, a0 + th * s);
    }
  }
}

double _hypot(double a, double b) => math.sqrt(a * a + b * b);
double _or1(double v) => v == 0 ? 1 : v;

/// The parts of the line that only depend on the window: its margins, its
/// corners, its everyday thickness.
class InkFrame {
  final bool small, narrow;
  final double g, left, right, quill, ink, first, r;
  const InkFrame._(this.small, this.narrow, this.g, this.left, this.right, this.quill, this.ink, this.first, this.r);

  factory InkFrame(double w, double gut) {
    final small = w <= 620, g = _round(small ? gut * 0.36 : gut * 0.5);
    final ink = _even(inkClamp(w * 0.1, 84, 152) * inkStem);
    return InkFrame._(small, w <= 1000, g, g, w - g, ink / inkStem, ink, _even(ink * 0.72), small ? 24 : inkClamp(g * 1.35, 32, 64));
  }
}

/// The page, measured (`ink_page.dart`), in page pixels.
class InkPlaces {
  /// The page's width; the tallest the window gets; the text's margin; how far
  /// the page can be scrolled; the menu's height, which is where the page begins.
  final double w, h, gut, end, menu;

  /// The headline's section, the headline's top, its row of covers.
  final ({double y, double h}) say;
  final double h1;
  final ({double y, double b}) shelf;

  /// Each cover's centre, across.
  final List<double> stands;

  /// Each kind's object: its centre and its foot.
  final List<({double x, double b})> row;

  /// The answers' key lines, and the centre of each of their words.
  final List<({double y, double h, List<double> words})> keys;

  /// The letter's section; the letter's foot; every word of it.
  final double band, page;
  final List<({double x, double y, double r, double h})> words;

  /// The study section's days, and how tall one is set.
  final ({double x, double y, double h, double b, double lab}) hops;

  /// The questions, and their heading's words.
  final double faq;
  final ({double x, double b, double r}) faqHead;
  final ({double y, double h, double b}) close;

  const InkPlaces({
    required this.w,
    required this.h,
    required this.gut,
    required this.end,
    required this.menu,
    required this.say,
    required this.h1,
    required this.shelf,
    required this.stands,
    required this.row,
    required this.keys,
    required this.band,
    required this.page,
    required this.words,
    required this.hops,
    required this.faq,
    required this.faqHead,
    required this.close,
  });
}

/// Where each day stands: along the foot of the hops on a wide page, down the
/// margin on a small one, always by the square root of its wait. From the hops'
/// own corner; [top] is null where the day stands at their foot.
List<({double left, double? top})> hopPlaces({required double w, required double gut, required double x, required double h}) {
  final far = math.sqrt(inkDays.last);
  if (w <= 620) return [for (final d in inkDays) (left: 128, top: 26 + (h - 60) * (math.sqrt(d) / far))];
  final x0 = gut + 10, x1 = w - gut - math.min(30, w * 0.02); // the last day stands clear of the quill going down the margin
  return [for (final d in inkDays) (left: x0 + (x1 - x0) * (math.sqrt(d) / far) - x, top: null)];
}

/// What the pen turns on as it goes by.
enum InkPass { stand, read, key0, key1, key2, word, hop }

/// The line, laid.
class InkLine {
  final Float32List x, y, w, q;
  final Float64List at;

  /// [how far along, how far the page is scrolled]: where the pen is for a
  /// scroll position, both rising.
  final List<(double, double)> knots;

  /// [how far along, what, which one]: what the pen turns on going by.
  final List<(double, InkPass, int)> passes;

  /// Where the rule under the menu has turned the corner and heads down; where
  /// the quill waits beside the film, with the page at its top; where the
  /// film's side ends, and the line turns to go over the headline; where it has
  /// gone over it, and heads down the left margin; the first quill the line
  /// becomes, at the headline.
  final double bend, start, turn, over, s0;

  /// The run between the first quill and the first shelf; and the letter
  /// written, with the pen on its way off it.
  final (double, double) gap, read;

  /// Where it waits beside the last words, before it goes to its last place.
  final double home;
  final double askFrom, askTo, total, left, right, askLeft;
  final bool small;
  final double pageW, pageH, biggest;

  const InkLine._({
    required this.x,
    required this.y,
    required this.w,
    required this.q,
    required this.at,
    required this.knots,
    required this.passes,
    required this.bend,
    required this.start,
    required this.turn,
    required this.over,
    required this.s0,
    required this.gap,
    required this.read,
    required this.home,
    required this.askFrom,
    required this.askTo,
    required this.total,
    required this.left,
    required this.right,
    required this.askLeft,
    required this.small,
    required this.pageW,
    required this.pageH,
    required this.biggest,
  });

  factory InkLine.lay(InkPlaces m) {
    final w = m.w, h = m.h, gut = m.gut, f = InkFrame(w, gut), small = f.small, narrow = f.narrow, g = f.g, r = f.r;
    final xl = f.left, xr = f.right, w1 = f.ink, q1 = f.quill;
    final p = _Pen(), knots = <(double, double)>[], passes = <(double, InkPass, int)>[];
    var side = 1; // which margin the line is in: 1 the right, -1 the left
    double sx() => side > 0 ? xr : xl;
    void turn(double x, double y) => p.route([(x, y), (x, y + r * 1.02)], r); // on to the margin, and round the corner
    void here(double y, double k) => knots.add((p.len, y - k * h)); // the pen is here when y stands k of the way down the window
    // turn things on as the pen goes by them, between two samples
    void passing(int from, InkPass what, List<double> xsOf, [List<int>? on]) {
      for (var n = 0; n < xsOf.length; n++) {
        final x = xsOf[n];
        var at = p.len;
        for (var i = from + 1; i < p.xs.length; i++) {
          if ((p.xs[i - 1] - x) * (p.xs[i] - x) <= 0) {
            at = p.at[i];
            break;
          }
        }
        passes.add((at, what, on == null ? n : on[n]));
      }
    }

    // From the top: a rule under the menu, from the words' margin to the other one, round the corner and down the side of
    // the film. It is thinner there, so that the quill beside a film at work is a small one, and stands whole in the margin.
    final cy = _round(m.say.y + (m.h1 - m.say.y) * 0.42), by = m.menu + _rule / 2, qf = f.first / inkStem;
    p.thick(_rule, 0, qf);
    p.put(gut, by);
    p.line(xr - r, by);
    p.thick(f.first, r * 1.4, qf);
    p.route([(xr, by), (xr, by + r * 1.02)], r);
    final bend = p.len;
    // and down: at least as far as shows the quill whole, under the menu and the corner, and on a phone no further, where it
    // has only the film's title beside it. Below that the film goes to the window's edge, and the quill would stand on its words.
    p.line(xr, math.max(m.menu + r + 1.4 * qf + 8, small ? 0 : math.min(0.36 * h, 0.4 * cy)));
    final start = p.len, low = p.y;
    // the headline: thicker, over the top of it, down the margin, along under the covers and up into the quill
    p.line(xr, math.max(low, cy - r * 5));
    p.thick(w1, r * 3.4, q1);
    p.line(xr, cy - r);
    final turnAt = p.len;
    p.route([(xr, cy), (xr - r * 1.1, cy)], r);
    turn(xl, cy);
    final over = p.len;
    final w0 = _even((small ? w * 0.54 : (narrow ? w * 0.46 : math.min(w * 0.345, m.say.h * 0.62))) * inkStem);
    final q0 = w0 / inkStem, top = _round(m.shelf.b);
    // along a baseline, and up into the quill whose feather ends at [right]
    void up(double q, double base, double right) {
      final k = q * 0.3, d = q * 0.06, nx = right - 0.955 * q, ny = base - 0.2929 * k - 0.7071 * d, x0 = nx - 0.7071 * (k + d);
      p.line(x0, base);
      p.arc(x0, base - k, k, math.pi / 2, math.pi / 4);
      p.line(nx, ny);
    }

    // thicker as it goes, its top edge level: the covers stand on it
    void swell(double x, double wB, double qB) {
      final x0 = p.x, wA = p.w, qA = p.q, n = ((x - x0).abs() / _step).ceil();
      for (var i = 1; i <= n; i++) {
        final t = i / n, k = inkMix(wA, wB, inkSoft(t));
        p.raw(x0 + (x - x0) * t, top + k / 2, k, inkMix(qA, qB, inkSoft(t)));
      }
      p.thick(wB, 0, qB);
    }

    p.route([(xl, top + w1 / 2), (xl + r * 1.05, top + w1 / 2)], r);
    final shelf = p.len, stood = p.xs.length - 1;
    if (narrow) {
      // a narrow page: round the end of the shelf and back over it
      final right = w - g * 0.6, nx = right - 0.955 * q0, k = q0 * 0.15, yT = _round(m.shelf.y) - w0 / 2 - 16;
      final xN = nx + 0.7071 * k - 0.7071 * q0 * 0.05, b0 = top + w0 / 2;
      final xe = _round(small ? w - w0 * 0.9 : w - gut * 0.5), rr = small ? 26.0 : 46.0;
      swell(xe - rr * 1.6, w0, q0);
      p.route([(xe, b0), (xe, yT), (xN, yT)], rr);
      p.arc(xN, yT - k, k, math.pi / 2, math.pi * 1.25);
      p.line(p.x + q0 * 0.036, p.y - q0 * 0.036);
    } else {
      final right = w - g * 0.7, nx = right - 0.955 * q0;
      swell(nx - 0.7071 * q0 * 0.36 - 4, w0, q0);
      up(q0, top + w0 / 2, right);
    }
    passing(stood, InkPass.stand, m.stands);
    // Where the pen is until that quill stands. At the top of the page it waits beside the film; from there the scroll takes
    // it down, slowly while it has the film for company, and nowhere faster than a reader follows, however little there is to scroll.
    final s0 = p.len, begun = <(double, double)>[(start, 0)];
    void upTo(double s, double y, double rate) {
      final (s1, y1) = begun.last;
      begun.add((s, math.max(y, y1 + (s - s1) / rate)));
    }

    upTo(turnAt, cy - 0.62 * h, 1.7);
    upTo(over, 0, 5.6);
    upTo(shelf, top - 0.96 * h, 3.6);
    upTo(s0, top - 0.8 * h, 7.5);
    knots.addAll([...begun, (s0 + 0.01, math.max(begun.last.$2 + 12, top - (small ? 0.58 : (narrow ? 0.7 : 0.66)) * h))]);
    // and on, over the top and down the margin
    p.thick(w1, q0 * 1.2, q1);
    p.line(p.x + q0 * 0.24, p.y - q0 * 0.24);
    {
      final k = math.max(30.0, (xr - p.x) / 1.7071);
      p.arc(p.x + k * 0.7071, p.y + k * 0.7071, k, -math.pi * 0.75, 0);
    }

    // what it reads: each row's shelf is the line
    final rows = <({double y, List<int> on})>[];
    for (var n = 0; n < m.row.length; n++) {
      final c = m.row[n], at = rows.indexWhere((k) => (k.y - c.b).abs() < 8);
      if (at >= 0) {
        rows[at].on.add(n);
      } else {
        rows.add((y: c.b, on: [n]));
      }
    }
    var gap = (s0, s0); // the run between the first quill and the first shelf
    for (var k = 0; k < rows.length; k++) {
      final y = _round(rows[k].y - 1) + w1 / 2, from = p.xs.length - 1, far = side > 0 ? xl : xr;
      p.route([(sx(), y), (sx() - side * r * 2, y)], r);
      if (k == 0) gap = (s0, p.len - r * 3);
      here(y, 0.84);
      turn(far, y);
      here(y, small ? 0.6 : 0.55);
      passing(from, InkPass.read, [for (final n in rows[k].on) m.row[n].x], rows[k].on);
      side = -side;
    }

    // the answers: the ink spreads until it is as wide as a line of type
    final kw = _even(m.keys[0].h * (small ? 1.12 : 1.04)), wl = _round(math.min(xl, gut - (small ? 7 : 13) - kw / 2));
    double wide(int s) => s > 0 ? w - wl : wl; // so wide a stroke keeps clear of the words, and runs off the page
    var askFrom = 0.0;
    for (var n = 0; n < m.keys.length; n++) {
      final k = m.keys[n], y = _round(k.y + k.h * 0.53), from = p.xs.length - 1, far = wide(-side);
      if (n == 0) {
        p.line(sx(), y - r * 3.4);
        askFrom = p.len;
        p.thick(kw, r * 2.2, q1);
        p.line(wide(side), y - r * 1.2);
      }
      p.route([(wide(side), y), (wide(side) - side * r * 2, y)], r);
      here(y, 0.84);
      turn(far, y);
      here(y, 0.7);
      passing(from, InkPass.values[InkPass.key0.index + n], k.words);
      side = -side;
    }
    p.thick(w1, r * 2.6, q1);
    p.line(sx(), p.y + r * 2.8);
    final askTo = p.len + q1;

    // the letter: the ink goes in under the paper and comes out as words
    void cross(double at, double k) {
      // down the margin to the corner, and only then over: the pen stays in the window
      final to = side > 0 ? xl : xr, y = _round(at);
      p.line(sx(), y - r * 1.1);
      here(p.y, 0.95);
      p.route([(sx(), y), (to, y), (to, y + r * 1.2)], r);
      side = -side;
      here(y, k - 0.2);
    }

    if (side > 0) cross(m.band + (small ? 34 : 56), 0.9);
    final lines = <({double y, double base, List<int> on})>[];
    for (var n = 0; n < m.words.length; n++) {
      final b = m.words[n];
      if (lines.isEmpty || (lines.last.y - b.y).abs() > 8) lines.add((y: b.y, base: _round(b.y + b.h * 0.78), on: []));
      lines.last.on.add(n);
    }
    double edge(({double y, double base, List<int> on}) l, [bool end = false]) => end ? m.words[l.on.last].r + 3 : m.words[l.on.first].x - 4;
    p.route([(sx(), lines[0].base), (edge(lines[0]), lines[0].base)], r);
    here(lines[0].base, 0.84);
    p.thick(w1, 60, q1 * 0.86);
    for (var k = 0; k < lines.length; k++) {
      final l = lines[k];
      if (k > 0) {
        // back to the start of the next line, a little off the paper
        final x = edge(l), x0 = p.x, y0 = p.y;
        for (var i = 1; i <= 8; i++) {
          final t = i / 8;
          p.put(x0 + (x - x0) * t, y0 + (l.base - y0) * t - math.sin(math.pi * t) * 7);
        }
      }
      final from = p.xs.length - 1;
      p.line(edge(l, true), l.base, 10);
      passing(from, InkPass.word, [for (final n in l.on) m.words[n].r - 2], l.on);
    }
    here(p.y, small ? 0.8 : 0.78);
    // and is left to be read: the pen goes at once to where its last lines leave the paper empty, and from there off the foot
    // of it and back to the margin, its feather clear of the words all the way
    final (double, double) read;
    {
      final base = p.y, q = p.q, k = _round(q * 0.2);
      var x = p.x + 40;
      for (final l in lines) {
        final up = (base + k - l.base) / q - 0.06;
        x = math.max(x, up > 0.95 ? 0 : edge(l, true) + 9 - _featherAt(up) * q);
      }
      x = _round(x);
      final y = _round(math.max(m.page + (small ? 40 : 54), base + q * 0.95 + 14));
      p.line(x - k, base);
      p.arc(x - k, base + k, k, -math.pi / 2, 0);
      final from = p.len;
      knots.add((p.len, base - (small ? 0.765 : 0.745) * h));
      p.route([(x, y), (xl, y), (xl, y + r * 1.3)], r);
      read = (from, p.len);
      p.thick(w1, 80, q1);
    }
    side = -1;

    // study: one hop to a wait
    final places = hopPlaces(w: w, gut: gut, x: m.hops.x, h: m.hops.h);
    if (!small) {
      final y = _round(m.hops.b - m.hops.lab - 20) - w1 / 2;
      p.line(xl, y);
      here(y, 0.96);
      var a = xl;
      for (var i = 0; i < places.length; i++) {
        final x = m.hops.x + places[i].left, high = math.min((x - a) * 0.72, m.hops.h - m.hops.lab - 50), y0 = p.y, xa = a;
        for (var k = 1, n = (40 + (x - a) / 8).toInt(); k <= n; k++) {
          final t = k / n * math.pi;
          p.put(xa + (x - xa) * (1 - math.cos(t)) / 2, y0 - high * math.sin(t));
        }
        passes.add((p.len, InkPass.hop, i));
        a = x;
      }
      here(y, 0.6);
      {
        final xa = a, y0 = p.y;
        for (var k = 1; k <= 20; k++) {
          final t = k / 20 * math.pi;
          p.put(xa + (xr - xa) * (1 - math.cos(t)) / 2, y0 - 70 * math.sin(t));
        }
      }
      side = 1;
    } else {
      var a = m.hops.y - 10;
      p.line(xl, a);
      here(a, 0.78);
      for (var i = 0; i < places.length; i++) {
        final y = m.hops.y + places[i].top!, high = math.min((y - a) * 0.62, 104.0), ya = a;
        for (var k = 1, n = (24 + (y - a) / 8).toInt(); k <= n; k++) {
          final t = k / n * math.pi;
          p.put(xl + high * math.sin(t), ya + (y - ya) * (1 - math.cos(t)) / 2);
        }
        passes.add((p.len, InkPass.hop, i));
        here(y, 0.74);
        a = y;
      }
    }

    // questions: a flourish beside the heading, then down the right margin, clear of the words
    p.thick(_even(w1 * 0.8), 200, q1);
    {
      final k = small ? 21.0 : math.min(58.0, w * 0.04), n = small ? 5 : 4;
      final yc = _round(small ? (m.faqHead.b + m.faq) / 2 + k * 0.9 : m.faqHead.b - 4);
      final a0 = side > 0 ? xr - r * 1.6 : xl + r * 1.6;
      final a1 = small ? xr - r * 1.6 : math.max(a0 - (xr - m.faqHead.x) * 0.42, m.faqHead.r + k * 1.6 + 40);
      final dir = (a1 - a0).sign, v = (a1 - a0).abs() / (n * 2 * math.pi);
      p.route([(sx(), yc), (a0, yc)], r);
      here(yc, 0.88);
      final x0 = p.x;
      for (var i = 1, all = n * 60; i <= all; i++) {
        final t = i / all * n * 2 * math.pi;
        p.put(x0 + dir * (v * t + k * math.sin(t)), yc - k * (1 - math.cos(t)));
      }
      here(yc, small ? 0.77 : 0.66); // on a phone it runs under the heading, and is quick about it
      if (dir < 0) {
        final q = _round(k * 1.44) / 2;
        p.arc(p.x, yc + q, q, -math.pi / 2, -math.pi * 1.5);
        p.route([(xr, yc + 2 * q), (xr, yc + 2 * q + r * 1.2)], r);
      } else {
        p.route([(xr, yc), (xr, yc + r * 1.2)], r);
      }
      side = 1;
      here(p.y, 0.6);
    }

    // and home: the line thickens and is the quill again
    final w9 = _even((small ? math.min(w * 0.7, 280) : math.min(w * 0.38, m.close.h * 0.62)) * inkStem), q9 = w9 / inkStem;
    final b9 = _round(m.close.b) - (small ? 44 : 60) - w9 / 2;
    p.thick(w1, 200, q1);
    if (side > 0) cross(m.close.y + (small ? 50 : 70), 0.86);
    p.line(xl, b9 - (small ? r * 4 : math.min(r * 4, w * 0.1)));
    p.thick(w9, w * 0.42); // it grows once it is past the words beside it
    final nx = w - g * 0.6 - 0.955 * q9, d = q9 * 0.06, k = (nx - xl - 0.7071 * d) / 1.7071;
    final double home;
    if (small && k < 84) {
      // a phone's stands under its words, and is the corner itself
      p.line(xl, b9 - k);
      p.arc(xl + k, b9 - k, k, math.pi, math.pi / 4);
      p.line(p.x + 0.7071 * d, p.y - 0.7071 * d);
      home = p.len;
      knots.add((home, m.end - 24));
    } else {
      // it waits beside the last words and the button, and goes at once: all the way along under them it is over them
      home = p.len;
      here(p.y, 0.86);
      final waits = knots.last.$2;
      p.route([(xl, b9), (xl + r * 3, b9)], math.max(r, 70));
      up(q9, b9, w - g * (small ? 0.6 : 0.8));
      knots.add((p.len, waits + h / 30));
    }

    // scroll positions rise with the line, and the last is reached before the page ends
    var t = -1e9;
    for (var i = 0; i < knots.length; i++) {
      t = math.max(knots[i].$2, t + 6);
      knots[i] = (knots[i].$1, t);
    }
    t = m.end - 24;
    for (var i = knots.length - 1; i > 0; i--) {
      final y = math.min(knots[i].$2, t);
      knots[i] = (knots[i].$1, y);
      t = y - 6;
    }
    // in the order the pen goes by them, and as they were laid where two are passed at once
    final order = [for (var i = 0; i < passes.length; i++) i]
      ..sort((a, b) {
        final by = passes[a].$1.compareTo(passes[b].$1);
        return by != 0 ? by : a - b;
      });

    return InkLine._(
      x: Float32List.fromList(p.xs),
      y: Float32List.fromList(p.ys),
      w: Float32List.fromList(p.ws),
      q: Float32List.fromList(p.qs),
      at: Float64List.fromList(p.at),
      knots: knots,
      passes: [for (final i in order) passes[i]],
      bend: bend,
      start: start,
      turn: turnAt,
      over: over,
      s0: s0,
      gap: gap,
      read: read,
      home: home,
      askFrom: askFrom,
      askTo: askTo,
      total: p.len,
      left: xl,
      right: xr,
      askLeft: wl,
      small: small,
      pageW: w,
      pageH: h,
      biggest: math.max(q0, q9),
    );
  }

  int get length => x.length;

  /// How far along the pen is with the page scrolled to [y].
  double reach(double y) {
    if (y <= knots[0].$2) return knots[0].$1;
    var i = 0;
    while (i < knots.length - 2 && knots[i + 1].$2 < y) {
      i++;
    }
    final (l0, t0) = knots[i];
    final (l1, t1) = knots[i + 1];
    return y >= t1 ? l1 : l0 + (l1 - l0) * (y - t0) / (t1 - t0);
  }

  /// The first sample at or past [s].
  int find(double s) {
    var a = 0, b = at.length - 1;
    while (a < b) {
      final c = (a + b) >> 1;
      if (at[c] < s) {
        a = c + 1;
      } else {
        b = c;
      }
    }
    return a;
  }

  /// Where the pen is [s] along: its nib, and how big the quill is there.
  ({double x, double y, double q}) pose(double s) {
    final i = math.max(1, find(s)), k = inkClamp((s - at[i - 1]) / _or1(at[i] - at[i - 1]));
    return (x: inkMix(x[i - 1], x[i], k), y: inkMix(y[i - 1], y[i], k), q: q[i]);
  }

  /// Whether the pen is coming down a margin, where it stands upright, clear of
  /// the words.
  bool inLane(double s, double px) {
    if (math.min((px - left).abs(), (px - right).abs()) < 3) return true;
    return s > askFrom && s < askTo && math.min((px - askLeft).abs(), (px - pageW + askLeft).abs()) < (small ? 34 : 74);
  }
}
