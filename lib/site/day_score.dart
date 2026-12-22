// The day — the landing's pinned scene, an afternoon and a night (ADR-313).
// Web `pages/landing/dayScore.js`, ported line for line, and the year's
// schedule under it (web `spacing.js`).
//
// The film (depth_score.dart) runs on a clock; this runs on the reader's own
// scroll, and keeps the film's rule: everything on the stage is a pure
// function of one number, `x`, in screens scrolled since the scene pinned
// (negative while it is still coming up). So it plays backward as exactly as
// it plays forward. `test/contract/day_score_test.dart` holds every number and
// every word here to web's own (`day_reference.json`).
import 'dart:math' as math;

import 'depth_score.dart';
import 'reel_motion.dart';

// ─── what is on the stage ────────────────────────────────────────────────────

class DayShelf {
  final String n, tone;

  /// The shelf nobody had made: the recipe's.
  final bool fresh;
  const DayShelf(this.n, this.tone, {this.fresh = false});
}

final dayShelves = <String, DayShelf>{
  for (final e in depthShelves.entries) e.key: DayShelf(e.value.n, e.value.tone),
  'kit': const DayShelf('Kitchen', 'ochre-500', fresh: true),
};
const dayShelfIds = ['psy', 'stu', 'tim', 'mot', 'slp', 'kit'];

/// The five that are read, in the order they are saved. [min] is the time of
/// day, in minutes: the eyebrow's clock runs between them.
class DayStop {
  final String key, l1, l2, text;
  final int min;
  final String? s;
  const DayStop(this.key, this.min, this.l1, this.l2, this.text, {this.s});
}

class DayItem {
  final String id, type, t, by, s;
  final (int, int)? on;
  final int i;
  final DayStop? stop;
  const DayItem(this.i, this.id, this.type, this.t, this.by, this.s, this.on, this.stop);
}

const dayStops = <String, DayStop>{
  'pod': DayStop('podcast', 14 * 60 + 15, 'A podcast is heard,', 'then written down.',
      'The whole episode becomes a transcript, timed line by line. Something said in minute twelve can be found and quoted, with its minute attached.'),
  'note': DayStop('handwriting', 14 * 60 + 32, 'Handwriting', 'keeps its shape.',
      'Photograph a page. Lines stay lines, an underline stays an emphasis, and a word it couldn’t be sure of is marked, so you can see it and fix it.'),
  'shot': DayStop('screenshot', 15 * 60 + 10, 'A screenshot', 'becomes the article.',
      'Save a picture of a headline. NoteLetter finds the piece and keeps its full text, with your screenshot as the original.',
      s: 'tim'),
  'rcp': DayStop('recipe', 17 * 60 + 40, 'A recipe', 'loses the life story.',
      'The yield, the times, the ingredients and the steps come to the front. The story around them is kept, and stays out of your searches and letters.'),
  'reel': DayStop('reel', 18 * 60 + 5, 'A TikTok gives up', 'every word in it.',
      'What is said, what is written on the screen and the caption, in one timeline, beside the frames that show what the words leave out.'),
};

/// The recipe is not in the film's line: it is the one thing with no shelf.
const _recipe = DepthThing.pile('rcp', 'article', 'The Ramen That Got Me Through Finals', '14 min read', 'kit');
const _rest = ['vid', 'pdf', 'art', 'book', 'syl', 'later', 'tabs', 'hl', 'deck', 'sleep', 'news', 'vid2', 'lec5', 'doc', 'shot2', 'pod2', 'quiz', 'why'];

DepthThing _film(String id) =>
    id == 'rcp' ? _recipe : [...depthSources, ...depthPile].firstWhere((o) => o.id == id);

final List<DayItem> dayItems = () {
  final ids = [...dayStops.keys, ..._rest];
  return [
    for (var i = 0; i < ids.length; i++)
      () {
        final o = _film(ids[i]), st = dayStops[ids[i]];
        return DayItem(i, o.id, o.type, o.t, o.by, st?.s ?? o.s, o.on, st);
      }(),
  ];
}();
final dayStopItems = dayItems.where((o) => o.stop != null).toList();

class DayHit {
  final String s, src, q;
  const DayHit(this.s, this.src, this.q);
}

class DayAsk {
  final String q;
  final List<DayHit> hits;
  const DayAsk(this.q, this.hits);
}

/// What can be asked. No answer shares a word that means anything with its
/// question (web `day.test.js` holds that).
const dayAsks = [
  DayAsk('how do I stop forgetting what I study?', [
    DayHit('psy', 'Lecture · 41:20', 'Four short sessions outlast one long one.'),
    DayHit('stu', 'Textbook · p. 212', 'Testing yourself strengthens memory more than rereading does.'),
    DayHit('stu', 'Your note · Oct 2', 'Quiz yourself, don’t reread. Space it out: 25 minutes, then a walk.'),
  ]),
  DayAsk('why can’t I make myself begin?', [
    DayHit('mot', 'Podcast · 12:05', 'Motivation follows action. Start for two minutes and it usually shows up.'),
    DayHit('mot', 'Book · ch. 2', 'A first step should be so small it cannot be refused.'),
    DayHit('tim', 'Article · ¶ 4', 'Plan tomorrow before you close today.'),
  ]),
  DayAsk('should I pull an all-nighter?', [
    DayHit('psy', 'Slides · slide 9', 'Most of a lecture is gone within a week, unless it is reviewed.'),
    DayHit('slp', 'Textbook · p. 214', 'Sleep is when the day’s learning is filed away.'),
    DayHit('slp', 'Podcast · 31:40', 'A tired hour of study is worth half a rested one.'),
  ]),
];

// ─── the clock, in screens ───────────────────────────────────────────────────

abstract final class DayAt {
  static const double lead = 0.1, stopLen = 0.56, fileLen = 1.15, duskLen = 0.6, nightLen = 1.0, dawnLen = 0.5;
  static const int n = 5;
  static double stop(int i) => lead + i * stopLen;
  static const double file = lead + n * stopLen;
  static const double dusk = file + fileLen;
  static const double night = dusk + duskLen;
  static const double dawn = night + nightLen;
  static const double end = dawn + dawnLen;
}

/// The still of each part: where a link lands, and all a reader who asked for
/// less motion is shown.
final List<double> dayStills = [
  for (var i = 0; i < DayAt.n; i++) DayAt.stop(i) + 0.74 * DayAt.stopLen,
  DayAt.file + 0.98,
  DayAt.night + 0.4,
];
double dayStillOf(double x) {
  if (x >= DayAt.dusk + 0.2) return dayStills[DayAt.n + 1];
  if (x >= DayAt.file) return dayStills[DayAt.n];
  return dayStills[((x - DayAt.lead) / DayAt.stopLen).floor().clamp(0, DayAt.n - 1)];
}

/// One clock from the first thing saved to the letter: (at, minutes, how long
/// before it the clock begins to move). It rests while a page is being read,
/// and from the filing on it never stops.
final List<(double, int, double)> _keys = [
  for (var i = 0; i < DayAt.n; i++) (DayAt.stop(i) + 0.1, dayStopItems[i].stop!.min, 0.2),
  (DayAt.file + 0.1, 18 * 60 + 6, 0.2),
  (DayAt.file + 0.98, 18 * 60 + 30, double.infinity),
  (DayAt.dusk + 0.08, 18 * 60 + 52, double.infinity),
  (DayAt.dusk + 0.42, 22 * 60 + 40, double.infinity),
  (DayAt.night + 0.4, 23 * 60 + 40, double.infinity),
  (DayAt.dawn, 25 * 60 + 30, double.infinity),
  (DayAt.end, 29 * 60 + 40, double.infinity),
];

/// JavaScript's `Math.round`: a half goes up.
int _round(double v) => (v + 0.5).floor();

/// The time of day at [x], in minutes; past midnight it goes on counting.
int dayMinuteAt(double x) {
  if (x <= _keys.first.$1) return _keys.first.$2;
  for (var i = 1; i < _keys.length; i++) {
    final (b, vb, run) = _keys[i];
    final (a, va, _) = _keys[i - 1];
    if (x <= b) return _round(lerp(va.toDouble(), vb.toDouble(), seg(x, math.max(a, b - run), b)));
  }
  return _keys.last.$2;
}

/// The morning's: [p] is how far up the window its hour has come, 0 at the
/// foot and 1 at the top.
int dayMorningAt(double p) => _round(lerp(dayMinuteAt(DayAt.end).toDouble(), 30 * 60 + 30, seg(p, 0.02, 0.64)));

String dayClock(int min) {
  final m = min % 1440, h = m ~/ 60;
  return '${(h + 11) % 12 + 1}:${'${m % 60}'.padLeft(2, '0')} ${h < 12 ? 'AM' : 'PM'}';
}

/// How dark it is, 0 to 1 (night). Paper never fades straight to ink, which is
/// a gray: the evening's own sky ([dayDusk]) comes between them, both ways.
double dayNight(double x, DepthEase e) =>
    e.inOut(seg(x, DayAt.dusk + 0.18, DayAt.dusk + 0.5)) * (1 - e.inOut(seg(x, DayAt.dawn + 0.03, DayAt.dawn + 0.28)));
double dayDusk(double x, DepthEase e) =>
    e.inOut(seg(x, DayAt.dusk - 0.04, DayAt.dusk + 0.2)) * (1 - e.inOut(seg(x, DayAt.dawn + 0.22, DayAt.dawn + 0.5)));

// ─── the stage ───────────────────────────────────────────────────────────────

const double dayCw = 161, dayCh = 230;

/// One cover: its center, scale, turn, fog, opacity and stacking.
class DayPose {
  final double x, y, s, ry, fog, o;
  final int z;
  const DayPose(this.x, this.y, this.s, {this.ry = 0, this.fog = 0, this.o = 1, this.z = 0});
}

DayPose _mix(DayPose a, DayPose b, double p, [double arc = 0]) => DayPose(
      lerp(a.x, b.x, p),
      lerp(a.y, b.y, p) - math.sin(math.pi * p) * arc,
      lerp(a.s, b.s, p),
      ry: lerp(a.ry, b.ry, p),
      fog: lerp(a.fog, b.fog, p),
    );

const double _persp = 1100;
({double x, double y, double k}) _project(double ox, double oy, double x, double y, double z) {
  final k = _persp / (_persp - z);
  return (x: ox + (x - ox) * k, y: oy + (y - oy) * k, k: k);
}

class DayStage {
  final bool tall;
  final double w, h, top, foot;
  final DayPose read;
  final ({double x, double y, double w, double h}) sheet;
  final double gs, gOff, gGap;
  final List<double> gBase;
  final int gPer;
  final Map<String, (double, double)> fieldC;
  final double fieldR, fieldLab;
  final double hitX, hitW;
  final List<double> hitY;

  /// On the tall stage an answer's line runs down this margin, never across the words.
  final double? hitRail;
  final (double, double) box;
  const DayStage._({
    required this.tall, required this.w, required this.h, required this.top, required this.foot, required this.read,
    required this.sheet, required this.gs, required this.gOff, required this.gGap, required this.gBase, required this.gPer,
    required this.fieldC, required this.fieldR, required this.fieldLab, required this.hitX, required this.hitW,
    required this.hitY, this.hitRail, required this.box,
  });

  static const wide = DayStage._(
    tall: false, w: 1200, h: 675, top: 92, foot: 640,
    read: DayPose(654, 412, 1.24, ry: -14),
    sheet: (x: 712, y: 236, w: 424, h: 376),
    gs: 0.67, gOff: 16.5, gGap: 26, gBase: [556], gPer: 6,
    fieldC: {'psy': (606, 218), 'stu': (762, 184), 'tim': (590, 404), 'mot': (742, 388), 'slp': (616, 586), 'kit': (766, 574)},
    fieldR: 66, fieldLab: 14,
    hitX: 866, hitW: 272, hitY: [170, 330, 490],
    box: (504, 410),
  );
  static const tallStage = DayStage._(
    tall: true, w: 420, h: 800, top: 80, foot: 760,
    read: DayPose(82, 462, 0.74, ry: -14),
    sheet: (x: 108, y: 318, w: 288, h: 350),
    gs: 0.44, gOff: 10, gGap: 18, gBase: [486, 652], gPer: 3,
    fieldC: {'psy': (84, 438), 'stu': (212, 430), 'tim': (342, 440), 'mot': (88, 514), 'slp': (216, 510), 'kit': (340, 516)},
    fieldR: 28, fieldLab: 12,
    hitX: 44, hitW: 352, hitY: [562, 624, 694], hitRail: 22,
    box: (210, 300),
  );

  /// The tall stage on a phone, and on anything held upright.
  static DayStage of(double w, double h) => w < 760 || w / h < 1 ? tallStage : wide;

  /// The film's line, waiting in the distance: place [s] of it.
  DayPose line(double s) {
    final p = tall ? _project(398, 356, 236 + 5 * s, 478, -300 * s) : _project(1136, 112, 812 + 6 * s, 208, 40 - 250 * s);
    return DayPose(p.x, p.y, (tall ? 0.6 : 0.66) * p.k, ry: -24, fog: clamp01(0.07 * s, 0, 0.94));
  }

  /// Where what has been read stands, on the shelf at the foot.
  DayPose done(int i) => tall ? DayPose(24.0 + 21 + i * 50, 760 - 29, 0.25) : DayPose(64.0 + 24 + i * 60, 640 - 33, 0.285);
}

/// Where each cover stands once it is filed: fanned on its shelf, the newest
/// on the left and in front, every shelf on the same board.
({Map<String, DayPose> at, Map<String, ({double x, double y, double w})> heads}) dayFiled(DayStage l) {
  final w = dayCw * l.gs, h = dayCh * l.gs;
  final at = <String, DayPose>{}, heads = <String, ({double x, double y, double w})>{};
  for (var row = 0; row * l.gPer < dayShelfIds.length; row++) {
    final ids = dayShelfIds.sublist(row * l.gPer, math.min(dayShelfIds.length, (row + 1) * l.gPer));
    double span(String id) => w + l.gOff * (dayItems.where((o) => o.s == id).length - 1);
    final total = ids.fold(0.0, (a, id) => a + span(id)) + l.gGap * (ids.length - 1);
    var x = (l.w - total) / 2;
    for (final id in ids) {
      heads[id] = (x: x, y: l.gBase[row], w: span(id));
      final mine = dayItems.where((o) => o.s == id).toList();
      for (var k = 0; k < mine.length; k++) {
        at[mine[k].id] = DayPose(x + w / 2 + k * l.gOff, l.gBase[row] - h / 2, l.gs, z: 30 - k);
      }
      x += span(id) + l.gGap;
    }
  }
  return (at: at, heads: heads);
}

// ─── each cover, at x ────────────────────────────────────────────────────────

double _local(double x, int i) => (x - DayAt.stop(i)) / DayAt.stopLen;
// The first comes up with the scene; the others as the one before is put down.
double _arrive(double x, int i, DepthEase e) => i > 0 ? e.glide(seg(_local(x, i), -0.14, 0.2)) : e.glide(seg(x, -0.6, -0.05));
double _leave(double x, int i, DepthEase e) => e.glide(seg(_local(x, i), 0.82, 1.4));

/// How much of stop [i] has been read: the reading line's way across it.
double dayReadOf(double x, int i) => seg(_local(x, i), 0.27, 0.68);

({double o, double inn, double out}) daySheetOf(double x, int i, DepthEase e) {
  final l = _local(x, i);
  return (o: seg(l, 0.14, 0.22) * (1 - seg(l, 0.84, 0.92)), inn: e.quill(seg(l, 0.14, 0.32)), out: e.glide(seg(l, 0.82, 0.94)));
}

({double inn, double out}) dayWordsOf(double x, int i, DepthEase e) => (
      inn: e.quill(i > 0 ? seg(_local(x, i), 0, 0.2) : seg(x, -0.4, -0.1)),
      out: e.inOut(seg(_local(x, i), 0.82, 0.93)),
    );

class DayScore {
  final DayStage l;
  final DepthEase e;
  late final ({Map<String, DayPose> at, Map<String, ({double x, double y, double w})> heads}) filed = dayFiled(l);
  late final List<double> _jit = () {
    final r = prng(11);
    return [for (final _ in dayItems) r()];
  }();
  DayScore(this.l, [DepthEase? ease]) : e = ease ?? DepthEase.tokens;

  DayPose cover(DayItem o, double x) {
    var gone = 0.0;
    for (var i = 0; i < DayAt.n; i++) {
      gone += _arrive(x, i, e);
    }
    var c = l.line(math.max(0, o.i - gone));
    var z = 60 - o.i;
    if (o.stop != null) {
      final a = _arrive(x, o.i, e), v = _leave(x, o.i, e);
      if (a > 0) {
        c = _mix(c, l.read, a, 26);
        z = 70 + o.i;
      }
      if (v > 0) {
        c = _mix(c, l.done(o.i), v, -18);
        z = 72;
      }
    }
    final f0 = DayAt.file + 0.1 + o.i * 0.014, f = e.glide(seg(x, f0, f0 + 0.52));
    if (f > 0) {
      final h = filed.at[o.id]!;
      c = _mix(c, h, f, 60);
      z = f > 0.5 ? h.z : 60 - o.i;
    }
    final d0 = DayAt.dusk + 0.1 + _jit[o.i] * 0.1;
    return DayPose(c.x, c.y, c.s, ry: c.ry, fog: c.fog, o: 1 - e.inOut(seg(x, d0, d0 + 0.2)), z: z);
  }
}

// ─── the field ───────────────────────────────────────────────────────────────

/// A passage: [x],[y] where it settles by meaning, [fx],[fy] the cover it was in.
class DayPt {
  final String s;
  final double x, y, z, fx, fy, r, w, ph;
  const DayPt(this.s, this.x, this.y, this.z, this.fx, this.fy, this.r, this.w, this.ph);
}

/// Every passage a point, and the dust that is the rest of the sky.
class DayField {
  final List<DayPt> pts, dust;
  final List<(int, int)> edges;

  /// Each question's three stars.
  final List<List<int>> stars;
  const DayField(this.pts, this.dust, this.edges, this.stars);

  factory DayField.of(DayScore day) {
    final l = day.l, rnd = prng(29);
    double gauss() => (rnd() + rnd() + rnd() - 1.5) / 1.5;
    final pts = <DayPt>[], edges = <(int, int)>[], held = <(int, int)>{};
    for (final s in dayShelfIds) {
      final mine = dayItems.where((o) => o.s == s).toList();
      final n = s == 'kit' ? 13 : 30 + mine.length * 2, first = pts.length;
      final (cx, cy) = l.fieldC[s]!;
      for (var k = 0; k < n; k++) {
        final h = day.filed.at[mine[k % mine.length].id]!;
        // the reference's order of draws is the shape of the sky
        final x = cx + gauss() * l.fieldR * 1.25, y = cy + gauss() * l.fieldR * 0.95, z = rnd() * 2 - 1;
        final fx = h.x + (rnd() - 0.5) * dayCw * h.s * 0.8, fy = h.y + (rnd() - 0.5) * dayCh * h.s * 0.9;
        final v = rnd();
        pts.add(DayPt(s, x, y, z, fx, fy, (l.tall ? 1 : 1.35) + v * v * 2, rnd(), rnd() * math.pi * 2));
      }
      for (var i = first; i < pts.length; i++) {
        final near = [
          for (var j = first; j < pts.length; j++)
            if (j != i) (_hypot(pts[j].x - pts[i].x, pts[j].y - pts[i].y), j),
        ]..sort((a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2));
        for (final (_, j) in near.take(2)) {
          if (held.add((math.min(i, j), math.max(i, j)))) edges.add((i, j));
        }
      }
    }
    final dust = [
      for (var i = 0; i < (l.tall ? 170 : 460); i++)
        () {
          final x = lerp(-0.35, 1.35, rnd()) * l.w, y = lerp(-0.1, 1.1, rnd()) * l.h, z = rnd() * 2 - 1, v = rnd();
          return DayPt('', x, y, z, 0, 0, 0.4 + v * v * v * 1.3, rnd(), rnd() * math.pi * 2);
        }(),
    ];
    // the point of the answer's shelf nearest its line of words
    final used = <int>{};
    final stars = [
      for (final a in dayAsks)
        [
          for (var i = 0; i < a.hits.length; i++)
            () {
              var best = -1, d = double.infinity;
              for (var j = 0; j < pts.length; j++) {
                if (pts[j].s != a.hits[i].s || used.contains(j)) continue;
                final e = _hypot(pts[j].x - l.hitX, pts[j].y - l.hitY[i]);
                if (e < d) {
                  d = e;
                  best = j;
                }
              }
              used.add(best);
              return best;
            }(),
        ],
    ];
    return DayField(pts, dust, edges, stars);
  }
}

double _hypot(double a, double b) => math.sqrt(a * a + b * b);

// ─── the year's schedule ─────────────────────────────────────────────────────

/// Study's own transition (contracts `spec/features/study-program.md` §SM-2
/// transition), as web `spacing.js` writes it.
enum StudyGrade {
  again('Again', 1),
  hard('Hard', 3),
  good('Good', 4),
  easy('Easy', 5);

  const StudyGrade(this.label, this.q);
  final String label;
  final int q;
}

class YearCard {
  final double ease;
  final int interval, reps, day;
  final List<int> seen;
  const YearCard({this.ease = 2.5, this.interval = 0, this.reps = 0, this.day = 0, this.seen = const [0]});

  /// Python's round, half to even: the backend's.
  static int _halfEven(double v) {
    final f = v.floor(), d = v - f;
    return d > 0.5 || (d == 0.5 && f.isOdd) ? f + 1 : f;
  }

  YearCard grade(StudyGrade g) {
    final int iv, rp;
    final double es;
    if (g.q < 3) {
      rp = 0;
      iv = 1;
      es = math.max(1.3, ease - 0.2);
    } else {
      rp = reps + 1;
      iv = rp == 1 ? 1 : (rp == 2 ? 6 : _halfEven(double.parse((interval * ease).toStringAsFixed(6))));
      es = math.max(1.3, ease + (0.1 - (5 - g.q) * (0.08 + (5 - g.q) * 0.02)));
    }
    return YearCard(ease: es, interval: iv, reps: rp, day: day + iv, seen: [...seen, day + iv]);
  }

  /// How far back a wait stands, 0 (here) to 1 (a year out): by its log.
  static double depthOf(int days) => math.min(1, math.log(1 + days) / math.log(366));
}
