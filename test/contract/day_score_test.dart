// The landing's day (ADR-313): lib/site/day_score.dart against web's own
// dayScore.js and spacing.js, number for number and word for word
// (tool/day_reference.mjs → day_reference.json), on both stages.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_app/site/day_score.dart';
import 'package:flutter_app/site/depth_score.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final ref = jsonDecode(File('test/contract/day_reference.json').readAsStringSync()) as Map<String, dynamic>;
  final xs = [for (final x in ref['xs'] as List) (x as num).toDouble()];
  final e = DepthEase.tokens;
  void near(Iterable<num> mine, Object? web, String why, [double by = 1e-6]) {
    final w = (web as List).cast<num>().toList(), m = mine.toList();
    expect(m.length, w.length, reason: why);
    for (var i = 0; i < m.length; i++) {
      expect(m[i], closeTo(w[i], by), reason: '$why [$i]');
    }
  }

  test('the clock is web\'s, in screens and in hours', () {
    final at = ref['AT'] as Map<String, dynamic>;
    near([for (var i = 0; i < DayAt.n; i++) DayAt.stop(i)], at['stop'], 'stops');
    near([DayAt.file, DayAt.dusk, DayAt.night, DayAt.dawn, DayAt.end], [at['file'], at['dusk'], at['night'], at['dawn'], at['end']], 'parts');
    near(dayStills, ref['STILLS'], 'stills');
    near(xs.map(dayStillOf), ref['still'], 'the still at x');
    expect(xs.map(dayMinuteAt), ref['minutes']);
    expect(xs.map((x) => dayClock(dayMinuteAt(x))), ref['clocks']);
    for (final m in ref['morning'] as List) {
      expect(dayMorningAt(((m as List)[0] as num).toDouble()), m[1], reason: 'the morning at ${m[0]}');
    }
    near(xs.map((x) => dayNight(x, e)), ref['night'], 'night');
    near(xs.map((x) => dayDusk(x, e)), ref['dusk'], 'dusk');
  });

  test('from the filing to the letter the clock never rests, and never goes back', () {
    var last = 0;
    for (var x = DayAt.file + 0.12; x <= DayAt.end; x += 0.05) {
      expect(dayMinuteAt(x), greaterThan(last));
      last = dayMinuteAt(x);
    }
    expect(dayMorningAt(0), dayMinuteAt(DayAt.end));
    expect(dayClock(dayMorningAt(1)), '6:30 AM');
  });

  test('every word is web\'s', () {
    expect([for (final o in dayStopItems) [o.id, o.stop!.key, o.type, o.t, o.by, o.s, o.stop!.min, o.stop!.l1, o.stop!.l2, o.stop!.text]], ref['stops']);
    expect([for (final o in dayItems) [o.id, o.type, o.t, o.by, o.s]], ref['items']);
    expect([for (final s in dayShelfIds) [s, dayShelves[s]!.n, dayShelves[s]!.tone, dayShelves[s]!.fresh]], ref['shelves']);
    expect([for (final a in dayAsks) [a.q, for (final h in a.hits) [h.s, h.src, h.q]]], ref['asks']);
  });

  test('one page is read at a time, as web reads it', () {
    for (var k = 0; k < xs.length; k++) {
      for (var i = 0; i < DayAt.n; i++) {
        final s = daySheetOf(xs[k], i, e), w = dayWordsOf(xs[k], i, e);
        near([dayReadOf(xs[k], i), s.o, s.inn, s.out, w.inn, w.out], ((ref['read'] as List)[k] as List)[i], 'stop $i at ${xs[k]}');
      }
    }
  });

  for (final (name, l) in [('wide', DayStage.wide), ('tall', DayStage.tallStage)]) {
    group('the $name stage', () {
      final r = ref[name] as Map<String, dynamic>;
      final day = DayScore(l), f = DayField.of(day);
      test('every cover, at every moment asked', () {
        for (var k = 0; k < xs.length; k++) {
          for (final o in dayItems) {
            final c = day.cover(o, xs[k]);
            near([c.x, c.y, c.s, c.ry, c.fog, c.o, c.z], ((r['covers'] as List)[k] as List)[o.i], '${o.id} at ${xs[k]}');
          }
        }
        for (var i = 0; i < dayShelfIds.length; i++) {
          final h = day.filed.heads[dayShelfIds[i]]!;
          near([h.x, h.y, h.w], (r['heads'] as List)[i], dayShelfIds[i]);
        }
      });
      test('the same sky', () {
        expect(f.pts.length, (r['pts'] as List).length);
        for (var i = 0; i < f.pts.length; i++) {
          final p = f.pts[i];
          near([p.x, p.y, p.z, p.fx, p.fy, p.r, p.w, p.ph], (r['pts'] as List)[i], 'point $i');
        }
        expect([for (final (a, b) in f.edges) [a, b]], r['edges']);
        expect(f.dust.length, r['nDust']);
        for (var i = 0; i < 40; i++) {
          final p = f.dust[i];
          near([p.x, p.y, p.z, p.r, p.w, p.ph], (r['dust'] as List)[i], 'dust $i');
        }
        expect(f.stars, r['stars']);
      });
      test('the same places for the words', () {
        final h = r['hits'] as Map<String, dynamic>, s = r['sheet'] as Map<String, dynamic>;
        near([l.hitX, l.hitW, ...l.hitY], [h['x'], h['w'], ...h['y'] as List], 'answers');
        expect(l.hitRail, h['rail']);
        near([l.box.$1, l.box.$2, l.top, l.foot], [...r['box'] as List, r['top'], r['foot']], 'box');
        near([l.sheet.x, l.sheet.y, l.sheet.w, l.sheet.h], [s['x'], s['y'], s['w'], s['h']], 'sheet');
      });
    });
  }

  test('the year is Study\'s schedule', () {
    void play(List<StudyGrade> gs, Object? web) {
      var c = const YearCard();
      for (var i = 0; i < gs.length; i++) {
        c = c.grade(gs[i]);
        near([c.interval, c.day, c.reps, c.ease], (web as List)[i], '${gs[i]} $i');
      }
    }

    const g = StudyGrade.good;
    play(List.filled(6, g), ref['goods']);
    play([g, g, StudyGrade.again, StudyGrade.hard, StudyGrade.easy, g, StudyGrade.easy], ref['mixed']);
    var y = const YearCard();
    for (var i = 0; i < 5; i++) {
      y = y.grade(g);
    }
    expect(y.seen, [0, 1, 7, 22, 60, 155]);
    for (final d in ref['depth'] as List) {
      expect(YearCard.depthOf((d as List)[0] as int), closeTo(d[1] as num, 1e-9));
    }
  });
}
