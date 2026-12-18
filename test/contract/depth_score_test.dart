// Plate I in depth — the score (lib/site/depth_score.dart; web
// pages/landing/depthScore.js, ADR-178 addendum 22; F-192).
//
// The score is a pure function of time. These hold it two ways:
//   - the WIDE stage is the reference's, number for number: every cover's
//     pose at 25 moments across 01, 02 and 06, every point of the field,
//     each cover's crossing of the reading line and the cut's two clocks, as
//     web's own score computes them (tool/depth_reference.mjs →
//     depth_wide_reference.json);
//   - the TALL stage (the portrait cut) keeps the reference's clock and its
//     story and keeps everything on its stage.
// What a running plate has to show is landing_depth_test.dart.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_app/site/depth_score.dart';

void main() {
  final ref = jsonDecode(
    File('test/contract/depth_wide_reference.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final wide = DepthScore(DepthGeo.wide);
  final tall = DepthScore(DepthGeo.tall);

  group('the wide stage is the reference', () {
    test('the reading line, the crossings and the cut', () {
      expect(wide.rl, closeTo(ref['RL'] as num, 1e-9));
      expect(wide.rdEnd, closeTo(ref['RDEND'] as num, 1e-9));
      expect(wide.cut, ref['CUT']);
      expect(wide.total, ref['TOTAL']);
      final c = ref['c'] as List;
      for (var i = 0; i < wide.items.length; i++) {
        expect(wide.items[i].c0, closeTo((c[i] as List)[0] as num, 1e-9), reason: wide.items[i].o.id);
        expect(wide.items[i].c1, closeTo((c[i] as List)[1] as num, 1e-9), reason: wide.items[i].o.id);
      }
      final ch = ref['chapters'] as List;
      for (var i = 0; i < ch.length; i++) {
        expect(wide.chapters[i].at, closeTo((ch[i] as List)[0] as num, 1e-9));
        expect(wide.chapters[i].key, closeTo((ch[i] as List)[1] as num, 1e-9));
      }
    });

    test('every cover, at every moment the reference was asked', () {
      final covers = ref['covers'] as Map<String, dynamic>;
      covers.forEach((ts, list) {
        final t = double.parse(ts);
        final l = list as List;
        for (var i = 0; i < wide.items.length; i++) {
          final want = l[i] as List?;
          final got = wide.coverAt(wide.items[i], t);
          final why = '${wide.items[i].o.id} at $t';
          if (want == null) {
            expect(got, isNull, reason: why);
            continue;
          }
          expect(got, isNotNull, reason: why);
          final g = [got!.x, got.y, got.z, got.ry, got.sc, got.vis, got.rest, got.face, got.fogLen, got.sweep, got.rib, got.dim];
          for (var k = 0; k < g.length; k++) {
            expect(g[k], closeTo(want[k] as num, 1e-6), reason: '$why [$k]');
          }
        }
      });
    });

    test('the field: every point, and each shelf drawn together', () {
      expect(wide.pts.length, ref['nPts']);
      final edges = ref['edges'] as List;
      expect(wide.edges.length, edges.length);
      for (var i = 0; i < edges.length; i++) {
        expect([wide.edges[i].$1.id, wide.edges[i].$2.id], edges[i]);
      }
      (ref['fld'] as Map<String, dynamic>).forEach((ts, list) {
        final t = double.parse(ts);
        final l = list as List;
        for (var i = 0; i < wide.pts.length; i++) {
          final p = wide.fieldAt(wide.pts[i], t), w = l[i] as List;
          expect(p.$1, closeTo(w[0] as num, 1e-6), reason: 'pt $i at $t');
          expect(p.$2, closeTo(w[1] as num, 1e-6), reason: 'pt $i at $t');
          expect(p.$3, closeTo(w[2] as num, 1e-9), reason: 'pt $i at $t');
        }
      });
    });

    test('the reading line spans the covers as they cross', () {
      final rd = ref['rd'] as Map<String, dynamic>;
      final got = wide.readLine();
      expect(got.t, closeTo(rd['t'] as num, 1e-6));
      expect(got.b, closeTo(rd['b'] as num, 1e-6));
      expect(got.cy, closeTo(rd['cy'] as num, 1e-6));
    });
  });

  group('the library', () {
    test('mixes its colors: no two neighbors share a family', () {
      final line = [...depthSources, ...depthPile];
      for (var i = 1; i < line.length; i++) {
        expect(depthFamOf(line[i]), isNot(depthFamOf(line[i - 1])), reason: '${line[i - 1].id}+${line[i].id}');
      }
    });
    test('gives each source the passages it lets go of, once each', () {
      final ps = depthSources.expand((s) => s.ps).toList();
      expect(ps.toSet().length, ps.length);
      expect(ps.toSet(), depthPasses.keys.toSet());
    });
    test('lifts, for every pair of words in 06, something it names', () {
      final line = [...depthSources, ...depthPile];
      for (final c in depthCyc) {
        expect(line.any((o) => o.nm.contains(c.$1)), isTrue, reason: c.$1);
      }
      expect(depthCyc.last, ('notes', 'read'));
    });
  });

  group('the tall stage (the portrait cut)', () {
    final g = DepthGeo.tall;

    test('reads every cover across its line inside 02', () {
      for (final o in tall.items) {
        expect(o.c0.isNaN, isFalse, reason: o.o.id);
        expect(o.c1.isNaN, isFalse, reason: o.o.id);
        expect(o.c1, lessThan(12), reason: o.o.id);
      }
      expect(tall.cut, greaterThan(tall.rdEnd));
      expect(tall.cut, lessThanOrEqualTo(depthCh[2].at));
      expect(tall.scoreT(tall.cut + dO + 1e-9), closeTo(depthCh[2].at, 1e-6));
    });

    test('runs about a minute, as the wide one does', () {
      expect(tall.total, greaterThan(58));
      expect(tall.total, lessThan(66));
      expect((tall.total - wide.total).abs(), lessThan(1.5));
    });

    test('keeps the front of every line on its stage', () {
      bool on(P3 p, double k) {
        final hw = g.cw * k / 2, hh = g.chh * k / 2;
        return p.$1 - hw > -1 && p.$1 + hw < g.w + 1 && p.$2 - hh > -1 && p.$2 + hh < g.h + 1;
      }

      final f = g.slot(0), f6 = g.slot6(0);
      final p = g.pj(f.$1, f.$2, f.$3), p6 = g.pj(f6.$1, f6.$2, f6.$3);
      expect(on(p, p.$3), isTrue, reason: 'the front of the line, $p');
      expect(on(p6, p6.$3), isTrue, reason: "06's front, $p6");
      final h = g.hero, ph = g.pj(h.$1, h.$2, h.$3);
      expect(on(ph, ph.$3), isTrue, reason: 'where a source is saved, $ph');
      // the reading line stands just past the front of the line
      expect(tall.rl, inInclusiveRange(-1.5, 1.5));
    });

    test('hangs the field and its names on the stage', () {
      tall.sortPlan(200, 60, 150, (_) => 90);
      for (final t in [12.0, 14.5, 16.0, 19.0, 26.8]) {
        final f = tall.fc(t);
        for (final pt in tall.pts) {
          final p = tall.fieldAt(pt, t, f);
          expect(p.$1, inInclusiveRange(4, g.w - 4), reason: 'pt ${pt.id} x at $t');
          expect(p.$2, inInclusiveRange(4, g.h - 4), reason: 'pt ${pt.id} y at $t');
        }
      }
      // every name above its shelf and under the board
      for (final sh in depthShk) {
        final l = tall.labAt(sh, 16);
        expect(l.x, inInclusiveRange(4, g.w - 110), reason: sh);
        expect(l.y, greaterThan(g.by + 3 * g.lh), reason: sh);
      }
    });

    test('hangs every passage clear of the board', () {
      for (final id in depthPids) {
        final p = tall.fieldAt(tall.pid[id]!, 11.5);
        expect(p.$2, greaterThan(g.by + 3 * g.lh + 24), reason: id);
        expect(p.$1, inInclusiveRange(60, g.w - 60), reason: id);
      }
    });

    test('lands a cover on screen no faster than a frame can show', () {
      // 28 world px a 60 fps frame on the wide stage (Addendum 18) — on the
      // tall one, the same bar in its own unit
      final bar = 28 * g.u * 1.02;
      var worst = 0.0;
      String? at;
      for (var t = -dO; t < dDUR; t += 1 / 60) {
        if (t < tall.cut && t + 1 / 60 >= tall.cut) continue;
        for (final o in tall.items) {
          final a = tall.coverScreen(o, t), b = tall.coverScreen(o, t + 1 / 60);
          if (a == null || b == null) continue;
          final sa = tall.coverAt(o, t)!, sb = tall.coverAt(o, t + 1 / 60)!;
          if (sa.vis < 0.05 || sb.vis < 0.05) continue;
          final d = math.sqrt(math.pow(a.$1 - b.$1, 2) + math.pow(a.$2 - b.$2, 2));
          if (d > worst) {
            worst = d;
            at = '${o.o.id} at ${t.toStringAsFixed(3)}';
          }
        }
      }
      expect(worst, lessThanOrEqualTo(bar), reason: at);
    });
  });
}
