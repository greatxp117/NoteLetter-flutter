// The landing's line (ADR-317, F-261): lib/site/ink_line.dart, ink_pace.dart,
// spacing.dart and ink_page.dart's `inkCut` against web's own inkLine.js,
// pace.js, spacing.js and `cut`, number for number, on the twenty pages web's
// tests lay the line on (tool/ink_reference.mjs → ink_reference.json). What the
// line has to be (one stroke, on the page, under every cover, writing where the
// reader is looking, never sudden) is web's tests/landing to hold, on the same
// pages; what it does on a drawn page is landing_test.dart's.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_app/site/home_line.dart';
import 'package:flutter_app/site/ink_line.dart';
import 'package:flutter_app/site/ink_pace.dart';
import 'package:flutter_app/site/ink_page.dart' show inkCut;
import 'package:flutter_app/site/spacing.dart';
import 'package:flutter_test/flutter_test.dart';

double _d(Object? v) => (v! as num).toDouble();
List<double> _ds(Object? v) => [for (final x in v! as List) _d(x)];

InkPlaces _page(Map<String, dynamic> p) {
  final say = _ds(p['say']), shelf = _ds(p['shelf']), hops = _ds(p['hops']), head = _ds(p['faqHead']), close = _ds(p['close']);
  return InkPlaces(
    w: _d(p['W']), h: _d(p['H']), gut: _d(p['gut']), end: _d(p['end']), menu: _d(p['menu']),
    say: (y: say[0], h: say[1]), bands: [for (final b in p['bands'] as List) (y: _ds(b)[0], h: _ds(b)[1])], h1: _d(p['h1']), shelf: (b: shelf[0], clear: shelf[1]), stands: _ds(p['stands']),
    row: [for (final c in p['row'] as List) (x: _ds(c)[0], b: _ds(c)[1])],
    keys: [for (final k in p['keys'] as List) (y: _d((k as List)[0]), h: _d(k[1]), words: _ds(k[2]))],
    band: _d(p['band']), page: _d(p['foot']),
    words: [for (final b in p['words'] as List) (x: _ds(b)[0], y: _ds(b)[1], r: _ds(b)[2], h: _ds(b)[3])],
    hops: (x: hops[0], h: hops[1], b: hops[2], lab: hops[3]),
    faqHead: (x: head[0], b: head[1], r: head[2]), close: (y: close[0], h: close[1], b: close[2], lede: close[3]),
  );
}

/// A trackpad's flick, as web's pace.test.js throws it.
double Function(double) _flick(double px) =>
    (t) => px / 0.39 * (t < 0.13 ? t * t / 0.26 : 0.065 + 0.325 * (1 - math.exp(-(t - 0.13) / 0.325)));

void main() {
  final ref = jsonDecode(File('test/contract/ink_reference.json').readAsStringSync()) as Map<String, dynamic>;
  // the reference is written to a ten-thousandth; a line of 40,000 pixels is held in floats of about four
  void near(List<double> mine, Object? web, String why, [double by = 0.01]) {
    final w = _ds(web);
    expect(mine.length, w.length, reason: why);
    for (var i = 0; i < w.length; i++) {
      expect(mine[i], closeTo(w[i], by), reason: '$why [$i]');
    }
  }

  test('the line of a page that is one window is web\'s, and is left out where web\'s is', () {
    var drawn = 0, none = 0;
    for (final h in ref['homes'] as List) {
      final of = h['of'] as Map<String, dynamic>, why = '$of';
      final mine = homeLine(w: _d(of['W']), h: _d(of['H']), top: _d(of['top']), m: _d(of['m']), small: of['small'] as bool, clear: _d(of['clear']));
      expect(mine == null, h['line'] == null, reason: why);
      if (mine == null) {
        none++;
        continue;
      }
      drawn++;
      near([mine.nib.dx, mine.nib.dy, mine.q], h['line'], why);
      near([for (final p in mine.edge) ...[p.dx, p.dy]], h['d'], '$why, its edge', .06); // web's is written to a tenth
    }
    expect((drawn > 10, none > 3), (true, true), reason: '$drawn drawn, $none not');
  });

  test('Study\'s days, and its schedule', () {
    expect(inkDays, ref['days']);
    List<List<num>> play(List<SpacingGrade> gs) {
      var st = const Spacing();
      return [
        for (final g in gs)
          () {
            st = st.grade(g);
            return [st.interval, st.day, st.reps, st.ease];
          }(),
      ];
    }

    const again = SpacingGrade.again, hard = SpacingGrade.hard, good = SpacingGrade.good, easy = SpacingGrade.easy;
    expect(play(List.filled(6, good)), ref['goods']);
    expect(play([good, good, again, hard, easy, good, easy]), ref['mixed']);
  });

  final pages = (ref['pages'] as List).cast<Map<String, dynamic>>();
  test('every size web lays it at', () => expect(pages.length, 20));

  for (final p in pages) {
    final m = _page(p['page'] as Map<String, dynamic>), at = '${m.w.toInt()} x ${m.h.toInt()}';
    group(at, () {
      final l = InkLine.lay(m);

      test('is laid sample for sample', () {
        expect(l.length, p['n']);
        final every = (p['every'] as List).cast<int>();
        near([for (final i in every) l.x[i]], p['x'], 'x');
        near([for (final i in every) l.y[i]], p['y'], 'y');
        near([for (final i in every) l.w[i]], p['w'], 'w');
        near([for (final i in every) l.q[i]], p['q'], 'q');
        near([for (final i in every) l.at[i]], p['at'], 'at');
        near([
          l.bend, l.start, l.turn, l.over, l.s0, l.gap.$1, l.gap.$2, l.read.$1, l.read.$2, //
          l.home, l.askFrom, l.askTo, l.total, l.left, l.right, l.askLeft, l.biggest,
        ], p['marks'], 'marks');
      });

      test('is where the scroll asks for it, and passes what it passes', () {
        final knots = p['knots'] as List;
        expect(l.knots.length, knots.length);
        for (var i = 0; i < knots.length; i++) {
          near([l.knots[i].$1, l.knots[i].$2], knots[i], 'knot $i');
        }
        final passes = p['passes'] as List;
        expect([for (final (_, what, n) in l.passes) [what.name, n]], [for (final w in passes) (w as List).sublist(1)]);
        near([for (final (s, _, _) in l.passes) s], [for (final w in passes) (w as List)[0]], 'passes');
        near([for (final y in _ds(p['scrolls'])) l.reach(y)], p['reach'], 'reach', 0.05);
        near(hopPlaces(w: m.w, gut: m.gut, x: m.hops.x), p['hops'], 'hops');
      });

      test('is found, posed and stood upright where web does', () {
        final along = _ds(p['along']), pose = p['pose'] as List;
        for (var i = 0; i < along.length; i++) {
          final s = along[i], a = l.pose(s), w = _ds(pose[i]);
          near([a.x, a.y, a.q], [w[0], w[1], w[2]], 'pose at $s', 0.02);
          // the reference's own place is rounded, so the end of a sample may fall to either side of it
          expect((l.find(s) - w[3]).abs(), lessThanOrEqualTo(1), reason: 'find $s');
          expect(l.inLane(s, a.x) ? 1 : 0, w[4], reason: 'upright at $s');
        }
      });

      test('is cut into the same pieces', () {
        expect([for (final c in inkCut(l)) [c.from, c.to, c.grows ? 1 : 0]], p['cut']);
        expect(inkCut(l, [l.gap.$1, l.gap.$2]).length, p['calm']);
      });

      test('is followed at the same pace', () {
        final head = m.menu;
        List<double> follows(double Function(double) scroll, double from, int secs) {
          final way = InkWay(from), out = <double>[];
          for (var i = 0; i <= secs * 60; i++) {
            final y = scroll(i / 60);
            inkStep(l, way, l.reach(y), 1 / 60, y + head, y + m.h);
            if (i % 6 == 0) out.addAll([way.s, way.v]);
          }
          return out;
        }

        near([for (final y in _ds(p['scrolls']).take(30)) inkUnseen(l, l.start, l.reach(y), y + 64, y + m.h)], p['unseen'], 'unseen', 0.05);
        near(follows((_) => 0, l.bend, 3), p['comes'], 'comes down', 0.05);
        near(follows(_flick(1500), l.start, 4), p['flick'], 'a flick', 0.6);
        near(follows(_flick(9000), l.start, 4), p['thrown'], 'thrown', 6);
        final wait = l.knots[l.knots.length - 2].$2 - 40;
        near(follows((t) => math.min(m.end, wait + _flick(700)(t)), l.reach(wait), 4), p['last'], 'to its last place', 0.6);
      });
    });
  }
}
