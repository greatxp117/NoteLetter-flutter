// The app's own line of ink (ADR-319, F-269, F-276): lib/widgets/kit/kit_page_line.dart
// against web's kit/d/pageLine.js, and menu_line.dart against its
// shell/menuLine.js, number for number, on the pages web's own tests use
// (tool/pen_reference.mjs → pen_reference.json). What the line has to
// be (one stroke, down the margins, across the top of each section and nowhere
// else, in each section's color, drawn where the reader is looking) is web's
// tests/contract/page-line.test.js to hold, on the same pages; what it does on
// a drawn page is test/kit/page_line_test.dart's.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Path;

import 'package:flutter_app/theme/app_part.dart';
import 'package:flutter_app/widgets/kit/kit_page_line.dart';
import 'package:flutter_app/widgets/kit/menu_line.dart';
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

  // Web writes a path to a tenth of a pixel.
  void drawn(InkTrack? mine, Object? web, String why) {
    expect(mine == null, web == null, reason: why);
    if (mine != null) near(mine.words, web, why, 0.07);
  }

  const edge = 260.0, top = 8.0;
  for (final r in (ref['rests'] as List).cast<Map<String, dynamic>>()) {
    final page = lines[r['line'] as int]['page'] as Map<String, dynamic>;
    final name = _d(r['name']);
    test('the line from a name at $name into ${page['name']}, down the page and '
        'back up', () {
      final l = PageLine.lay(_page(page));
      final cross = (r['crossings'] as List).cast<List>();
      expect(l.crossings.length, cross.length);
      for (var i = 0; i < cross.length; i++) {
        final c = l.crossings[i];
        near([c.y, c.from, c.to, c.begun, c.done, c.gap], cross[i], 'crossing $i');
      }
      var fold = MenuFold.fresh;
      for (final s in (r['steps'] as List).cast<List>()) {
        final scroll = _d(s[0]);
        final m = MenuRest(
          name, 140,
          MenuSide(line: l, at: _d(s[1]), left: edge, page: top - scroll, edge: edge, top: top),
          fold, _d(s[2]),
        );
        fold = m.fold;
        final why = 'scrolled $scroll';
        drawn(m.menu, s[3], '$why: menu');
        drawn(m.pane, s[4], '$why: pane');
        drawn(m.join, s[5], '$why: join');
        expect(m.cut == null, s[6] == null, reason: '$why: cut');
        if (m.cut != null) {
          near([for (final (x, y) in m.cut!) ...[x, y]], s[6], '$why: cut', 0.07);
        }
        expect([m.front, m.settled], [s[7] == 1, s[8] == 1], reason: why);
        expect(fold.over == null, s[9] == null, reason: why);
        near([fold.over ?? 0, fold.lift], [s[9] ?? 0, s[10]], '$why: fold');
      }
    });
  }

  test('stopping at a name where there is no page to go on to', () {
    final m = MenuRest(422, 131, null);
    drawn(m.menu, ref['name'], 'menu');
    expect(m.pane, isNull);
    expect(m.quill, (131.0, 422.0));
  });

  for (final r in (ref['journeys'] as List).cast<Map<String, dynamic>>()) {
    final line = r['line'] as int?;
    test('drawn by the quill as web draws it, from ${r['from'] ?? 'nowhere'} to '
        '${r['y']}${line == null ? ', in the drawer' : ''}', () {
      final l = line == null
          ? null
          : PageLine.lay(_page(lines[line]['page'] as Map<String, dynamic>));
      final j = MenuJourney(
        from: r['from'] == null ? null : _d(r['from']),
        y: _d(r['y']),
        r: 131,
        same: r['same'] == true,
        side: () => l == null
            ? null
            : MenuSide(line: l, at: l.start, left: edge, page: top, edge: edge, top: top),
      );
      expect(j.ms, closeTo(_d(r['ms']), 0.001));
      for (final s in (r['steps'] as List).cast<List>()) {
        final a = j.at(_d(s[0])), why = 'at ${s[0]}';
        drawn(a.track, s[1], why);
        near([a.a, a.b, a.x, a.y, a.q, a.up, a.put], s.sublist(2, 9), why);
        expect(a.down == null, s[9] == null, reason: why);
        near([a.down ?? 0, a.lit], [s[9] ?? 0, s[10]], why);
        expect(a.done, s[11] == 1, reason: why);
        // What is drawn ends at the nib, all the way.
        final ink = a.track.between(a.a, a.b).computeMetrics().toList();
        if (ink.isNotEmpty) {
          final tip = ink.last.getTangentForOffset(ink.last.length)!.position;
          expect((tip.dx - a.x).abs() + (tip.dy - a.y).abs(), lessThan(1.5), reason: why);
        }
      }
    });
  }

  test('a name lights as the quill goes by, and the tab bar\'s line slides for '
      'as long', () {
    for (final v in (ref['lights'] as List).cast<List>()) {
      expect(menuLights(v[0] == null ? null : _d(v[0]), _d(v[1])), closeTo(_d(v[2]), 0.001));
    }
    for (final v in (ref['slides'] as List).cast<List>()) {
      expect(tabSlideMs(_d(v[0])), v[1]);
    }
  });
}
