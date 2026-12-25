// The pace the quill keeps (ADR-317): web's `pages/landing/pace.js`, number for
// number (`test/contract/ink_line_test.dart`).
//
// The scroll asks for the pen at a place along the line ([InkLine.reach]), and
// this takes it there: on a spring, so that it sets off and comes in gently,
// and under a limit, so that however hard the page is thrown it is seen to go.
// Nothing here sets off by itself, but for the first moment, when the quill
// comes down from the menu to where it waits.
import 'dart:math' as math;

import 'ink_line.dart';

/// How far along the line the pen is, and how fast it is going.
class InkWay {
  double s, v;
  InkWay(this.s, [this.v = 0]);
}

/// A step toward [to]: a critically damped spring, solved and not summed, so a
/// long frame is as true as a short one. It sets off from the speed it has, and
/// comes in without going past. [most]: the fastest it may go, which it nears
/// as gently. Answers (at, speed).
(double, double) inkFollow(double at, double v, double to, double dt, double w, [double most = double.infinity]) {
  final far = 2 * most / w, end = at + inkClamp(to - at, -far, far), d = at - end, c = (v + w * d) * dt, e = math.exp(-w * dt);
  return (end + (d + c) * e, (v - w * c) * e);
}

/// The spring, a second: slow as it first comes down, gentle until the first big
/// quill is drawn and again on the way to the last, and quick on the page
/// between them.
const double _comes = 3, _calm = 7, _keen = 14;

/// What catching up takes, in seconds, where nobody sees it.
const double _catch = 0.2;

/// How much of the line there is from the pen to where it can next be seen, on
/// its way to [to]; 0 where it can be seen now. The window shows the page from
/// [top] to [foot].
double inkUnseen(InkLine l, double s, double to, double top, double foot) {
  final on = to < s ? -1 : 1, last = l.find(to);
  var i = l.find(s);
  while (i != last && (l.y[i] < top || l.y[i] - l.q[i] > foot)) {
    i += on;
  }
  final far = (l.at[i] - s).abs();
  return far < 6 ? 0 : far;
}

/// The pen's spring and its speed limit at [s]. In sight it takes its time
/// beside the film, and less of it round the headline, and on its way to its
/// last place it goes no faster than there; out of sight it hurries, and is back
/// at its own pace as it comes in.
(double, double) inkPace(InkLine l, double s, double to, double top, double foot) {
  final on = inkSoft(inkClamp((s - l.s0 * 0.95) / (l.s0 * 0.5))) * inkSoft(inkClamp((l.home - s) / 500)), gap = inkUnseen(l, s, to, top, foot);
  final own = (1100 + 1.45 * l.pageW) * inkMix(0.5, 1, inkSoft(inkClamp(1 + (s - l.turn) / 400))) * (1 + 2 * on);
  return (gap > 0 ? _keen : (s < l.start ? _comes : inkMix(_calm, _keen, on)), own * (to < s ? 1.15 : 1) + gap / _catch);
}

/// One frame, [dt] seconds of it: moves the pen toward [to].
void inkStep(InkLine l, InkWay way, double to, double dt, double top, double foot) {
  if ((to - way.s).abs() > 12000) {
    // the page was sent far down, or back
    way.s = to;
    way.v = 0;
  }
  final (w, most) = inkPace(l, way.s, to, top, foot);
  final (s, v) = inkFollow(way.s, way.v, to, dt, w, most);
  way.s = s;
  way.v = v;
  if ((to - way.s).abs() < 0.3 && way.v.abs() < 8) {
    way.s = to;
    way.v = 0;
  }
}
