// The line of a signed-out page that is one window (contracts
// screens/account.md): the landing's own last stretch, laid once and still. It
// is the rule under the menu, comes round the corner and down the left margin,
// thickens along the foot of the page, and is the quill. Web's
// `pages/start/homeLine.js`, number for number (`tool/ink_reference.mjs` →
// `test/contract/home_line_test.dart`). A change to it starts there.
import 'dart:math' as math;
import 'dart:ui' show Offset, Path;

import '../widgets/kit/pen.dart';

const double _rule = 4;

/// The quill is never smaller than this: where there is no room for one, there
/// is no line round the page and it keeps its rule.
const double _least = 116;

class HomeInk {
  final InkPen _pen;

  /// How big the quill stands at the end of it.
  final double q;
  HomeInk._(this._pen, this.q);

  Offset get nib => Offset(_pen.x, _pen.y);

  /// The two edges of the ink, out along one and back along the other.
  late final List<Offset> edge = () {
    final p = _pen, n = p.xs.length, out = <Offset>[], back = <Offset>[];
    for (var i = 0; i < n; i++) {
      final a = math.max(0, i - 1), b = math.min(n - 1, i + 1), dx = p.xs[b] - p.xs[a], dy = p.ys[b] - p.ys[a];
      var l = inkHypot(dx, dy);
      if (l == 0) l = 1;
      final h = p.ws[i] / 2, at = Offset(p.xs[i], p.ys[i]), off = Offset(-dy / l * h, dx / l * h);
      out.add(at + off);
      back.add(at - off);
    }
    return [...out, ...back.reversed];
  }();

  late final Path path = Path()..addPolygon(edge, true);
}

/// [clear] is where the last words end: a phone's quill stands under them. Null
/// where there is no room for a quill.
HomeInk? homeLine({required double w, required double h, required double top, required double m, required bool small, required double clear}) {
  final foot = small ? 26.0 : inkRound(inkClamp(h * .052, 24, 64));
  final q = small ? inkClamp((h - foot - clear - 6) / 1.17, 0, w * .6) : math.min(w * .36, (h - top) * .66);
  if (q < _least) return null;
  final ink = 2 * inkRound(q * inkStem / 2), quill = ink / inkStem, base = h - foot - ink / 2, xl = inkRound(m / 2), r0 = inkClamp(m * .62, 12, 46), p = InkPen();
  p
    ..thick(_rule)
    ..put(w - m, top + _rule / 2)
    ..line(xl + r0, top + _rule / 2, 40)
    ..route([(xl, top + _rule / 2), (xl, top + _rule / 2 + r0 * 1.1)], r0);
  final nx = w - m * .8 - .955 * quill, d = quill * .06;
  if (small) {
    // the corner itself is the way into the quill
    final r = (nx - xl - .7071 * d) / 1.7071;
    p
      ..line(xl, math.max(p.y, base - r - r0 * 4))
      ..thick(ink, math.max(60, base - r - p.y + r))
      ..line(xl, base - r)
      ..arc(xl + r, base - r, r, math.pi, math.pi / 4)
      ..line(p.x + .7071 * d, p.y - .7071 * d);
  } else {
    final r = quill * .3, ny = base - .2929 * r - .7071 * d, x0 = nx - .7071 * (r + d), turn = math.max(r0, 70.0);
    p
      ..line(xl, base - turn * 1.6)
      ..thick(ink, w * .34)
      ..route([(xl, base), (xl + turn * 2, base)], turn)
      ..line(x0, base)
      ..arc(x0, base - r, r, math.pi / 2, math.pi / 4)
      ..line(nx, ny);
  }
  return HomeInk._(p, quill);
}
