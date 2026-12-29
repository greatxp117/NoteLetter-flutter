// The app's own line of ink (ADR-319, F-269): lib/widgets/kit/kit_page_line.dart
// against web's kit/d/pageLine.js, and kit_nav_pen.dart against its
// shell/navFlight.js, number for number, on the pages and the moves web's own
// tests use (tool/pen_reference.mjs → pen_reference.json). What the line has to
// be (one stroke, down the margins, across the top of each section and nowhere
// else, in each section's color, drawn where the reader is looking) is web's
// tests/contract/page-line.test.js to hold, on the same pages; what it does on
// a drawn page is test/kit/page_line_test.dart's.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Offset, Path;

import 'package:flutter_app/theme/app_part.dart';
import 'package:flutter_app/widgets/kit/kit_nav_pen.dart';
import 'package:flutter_app/widgets/kit/kit_page_line.dart';
import 'package:flutter_test/flutter_test.dart';

double _d(Object? v) => (v! as num).toDouble();
List<double> _ds(Object? v) => [for (final x in v! as List) _d(x)];
AppPart? _part(Object? v) => v == null ? null : AppPart.values.byName(v as String);

PagePlaces _page(Map<String, dynamic> p) {
  final rule = _ds(p['rule']);
  return PagePlaces(
    w: _d(p['W']),
    h: _d(p['H']),
    end: _d(p['end']),
    rule: (x: rule[0], y: rule[1], r: rule[2], h: rule[3]),
    main: _d(p['main']),
    beside: p['beside'] == null ? null : _d(p['beside']),
    foot: _d(p['foot']),
    open: p['open'] == true,
    part: _part(p['part']),
    sections: [
      for (final s in (p['sections'] as List).cast<List>())
        (y: _d(s[0]), part: _part(s[1]), head: s[2] == 1),
    ],
  );
}

double _long(Path p) =>
    p.computeMetrics().fold(0, (sum, m) => sum + m.length);

void main() {
  final ref = jsonDecode(
    File('test/contract/pen_reference.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  void near(List<double> mine, Object? web, String why, [double by = 0.01]) {
    final w = _ds(web);
    expect(mine.length, w.length, reason: why);
    for (var i = 0; i < w.length; i++) {
      expect(mine[i], closeTo(w[i], by), reason: '$why [$i]');
    }
  }

  final lines = (ref['lines'] as List).cast<Map<String, dynamic>>();
  test('every page web lays it on, in three windows each', () {
    expect(lines.length, greaterThanOrEqualTo(39));
    expect(lines.length % 3, 0);
  });

  for (final r in lines) {
    final page = r['page'] as Map<String, dynamic>, m = _page(page);
    group('${page['name']}, in a window ${page['H']} tall:', () {
      final l = PageLine.lay(m);

      test('laid sample for sample', () {
        expect(l.length, r['n']);
        final every = (r['every'] as List).cast<int>();
        near([for (final i in every) l.x[i]], r['x'], 'x');
        near([for (final i in every) l.y[i]], r['y'], 'y');
        near([for (final i in every) l.w[i]], r['w'], 'thickness');
        near([for (final i in every) l.q[i]], r['q'], 'quill');
        near([for (final i in every) l.at[i]], r['at'], 'along');
        near(
          [l.bend, l.start, l.total, l.lane, l.gutter],
          r['turns'],
          'corner, wait, length, margins',
        );
      });

      test('in the same colors, from the same places', () {
        final marks = (r['marks'] as List).cast<List>();
        expect([for (final (_, p) in l.marks) p?.name], [for (final k in marks) k[1]]);
        near([for (final (s, _) in l.marks) s], [for (final k in marks) k[0]], 'marks');
      });

      test('drawn at the same pace', () {
        final knots = (r['knots'] as List).cast<List>();
        near([for (final (s, _) in l.knots) s], [for (final k in knots) k[0]], 'knots, along');
        near([for (final (_, y) in l.knots) y], [for (final k in knots) k[1]], 'knots, scrolled');
        near([for (final y in _ds(r['scrolls'])) l.reach(y)], r['reach'], 'reach', 0.05);
      });

      test('with the quill in the same place, standing or leaning', () {
        final along = _ds(r['along']), pose = (r['pose'] as List).cast<List>();
        for (var i = 0; i < along.length; i++) {
          final p = l.pose(along[i]);
          near([p.x, p.y, p.q], pose[i].sublist(0, 3), 'pose at ${along[i]}');
          expect(l.upright(along[i]), pose[i][3] == 1, reason: 'upright at ${along[i]}');
        }
      });

      test('in the same pieces of ink', () {
        final pieces = l.pieces(), web = (r['pieces'] as List).cast<List>();
        expect(
          [for (final p in pieces) [p.a, p.b, p.part?.name, p.grows ? 1 : 0]],
          [for (final p in web) p.sublist(0, 4)],
        );
        for (var i = 0; i < pieces.length; i++) {
          final p = pieces[i];
          // Web writes a path to a hundredth of a pixel, and an arc is measured
          // here in short straight runs.
          expect(_long(l.ink(p)), closeTo(_d(web[i][4]), 0.6), reason: 'piece $i');
          expect(
            _long(l.ink(p, (l.at[p.a] + l.at[p.b]) / 2)),
            closeTo(_d(web[i][5]), 0.6),
            reason: 'piece $i, half drawn',
          );
        }
      });
    });
  }

  test('the menu\'s quill crosses for as long', () {
    for (final c in (ref['crossings'] as List).cast<List>()) {
      expect(NavFlight.crossing(_d(c[0]), _d(c[1])), c[2]);
    }
  });

  for (final r in (ref['moves'] as List).cast<Map<String, dynamic>>()) {
    Offset? spot(Object? v) => v == null ? null : Offset(_ds(v)[0], _ds(v)[1]);
    test('and moves as web\'s does, from ${r['from'] ?? 'nowhere'} to ${r['to']}', () {
      final f = NavFlight(from: spot(r['from']), to: spot(r['to'])!, width: _d(r['width']));
      expect(f.ms, r['ms']);
      expect(f.draws, closeTo(_d(r['draws']), 0.001));
      final pen = (r['pen'] as List).cast<List>();
      expect(f.pen.length, pen.length);
      for (var i = 0; i < pen.length; i++) {
        final s = f.pen[i];
        near([s.at, s.x, s.y, s.turn, s.opacity], pen[i], 'stop $i');
      }
      // The nib is on the end of the line the whole way it draws.
      final far = _d(r['width']) + 3;
      for (var u = f.draws; u <= 1; u += 0.05) {
        expect(f.penAt(u).x, closeTo(-far * (1 - f.lineAt(u)), 0.01));
      }
    });
  }
}
