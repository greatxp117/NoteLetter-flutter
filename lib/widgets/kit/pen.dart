// A line of ink, as numbers: laid down sample by sample, and read back by how
// far along it is (web's `shared/pen.js`, number for number). Two things draw
// one: the landing's, under its menu and on to the foot of the page
// (`site/ink_line.dart`, ADR-317), and every page of the app's
// (`kit_page_line.dart`, ADR-319).
import 'dart:math' as math;
import 'dart:ui' show Offset;

double inkClamp(double v, [double a = 0, double b = 1]) => v < a ? a : (v > b ? b : v);
double inkMix(double a, double b, double t) => a + (b - a) * t;

/// The quill's own art is 512 square: its nib's center is at [inkCap], and its
/// shaft is this share of its width. A line as thick as the shaft is the shaft.
const Offset inkCap = Offset(24.11, 486.19);
const double inkStem = 48 / 512;

/// Samples this far apart.
const double inkStepLength = 6;

/// JavaScript's: a half goes up.
double inkRound(double v) => (v + 0.5).floorToDouble();

double inkHypot(double a, double b) => math.sqrt(a * a + b * b);
double _or1(double v) => v == 0 ? 1 : v;

typedef InkPt = (double, double);

/// Lays samples down one after another. Thickness and quill size travel to what
/// [thick] last asked for over the distance it was given.
class InkPen {
  final xs = <double>[], ys = <double>[], ws = <double>[], qs = <double>[], at = <double>[];
  double x = 0, y = 0, w = 0, q = 0, len = 0, _toW = 0, _toQ = 0, _over = 0;

  void raw(double nx, double ny, double nw, double nq) {
    if (at.isNotEmpty) len += inkHypot(nx - x, ny - y);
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
      final d = inkHypot(nx - x, ny - y), k = math.min(1.0, d / _over);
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

  void line(double nx, double ny, [double step = inkStepLength]) {
    final x0 = x, y0 = y, n = math.max(1, (inkHypot(nx - x0, ny - y0) / step).ceil());
    for (var i = 1; i <= n; i++) {
      put(x0 + (nx - x0) * i / n, y0 + (ny - y0) * i / n);
    }
  }

  void arc(double cx, double cy, double r, double a0, double a1) {
    final n = math.max(3, ((a1 - a0).abs() * r / inkStepLength).ceil());
    for (var i = 1; i <= n; i++) {
      final a = a0 + (a1 - a0) * i / n;
      put(cx + r * math.cos(a), cy + r * math.sin(a));
    }
  }

  /// Straight runs with rounded corners, like a transit map.
  void route(List<InkPt> pts, double r) {
    for (var i = 0; i < pts.length; i++) {
      final (px, py) = pts[i];
      if (i + 1 >= pts.length) {
        line(px, py);
        return;
      }
      final next = pts[i + 1];
      final a = _or1(inkHypot(px - x, py - y)), b = _or1(inkHypot(next.$1 - px, next.$2 - py));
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

// ── Reading it ──────────────────────────────────────────────────────────────

/// How far along the pen is with the page scrolled to [y]: [knots] are (how far
/// along, how far scrolled), both rising.
double inkReach(List<(double, double)> knots, double y) {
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
int inkFind(List<double> at, double s) {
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
({double x, double y, double q}) inkPose(List<double> x, List<double> y, List<double> q, List<double> at, double s) {
  final i = math.max(1, inkFind(at, s)), k = inkClamp((s - at[i - 1]) / _or1(at[i] - at[i - 1]));
  return (x: inkMix(x[i - 1], x[i], k), y: inkMix(y[i - 1], y[i], k), q: q[i]);
}

/// A step toward [to]: a critically damped spring, solved and not summed, so a
/// long frame is as true as a short one. It sets off from the speed it has, and
/// comes in without going past. [most]: the fastest it may go, which it nears as
/// gently. Answers (at, speed).
(double, double) inkFollow(double at, double v, double to, double dt, double w, [double most = double.infinity]) {
  final far = 2 * most / w, end = at + inkClamp(to - at, -far, far), d = at - end, c = (v + w * d) * dt, e = math.exp(-w * dt);
  return (end + (d + c) * e, (v - w * c) * e);
}
