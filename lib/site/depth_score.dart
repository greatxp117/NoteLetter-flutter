// Plate I in depth — the score. Web `pages/landing/depthScore.js` (ADR-178
// addendum 22), ported line for line, with the STAGE as a parameter: where
// the line of covers runs, where the field hangs, where the letter and the
// inbox stand. [DepthGeo.wide] is the web plate's 1200 × 600 world, number
// for number, so the port can be held to the reference
// (`test/contract/depth_score_test.dart`); [DepthGeo.tall] is the portrait
// cut (F-192), designed on this client first.
//
// One continuous cut, 01 to 06, in one language: distance is time and fog is
// forgetting, and every chapter brings something back out of it.
//
//   01 Forgotten  the lockup waits in the top-right corner. The problem rises
//                 line by line; each source is saved, its ribbon drawn, and
//                 goes into a line that runs back into the stage; the rest of
//                 the term streams in behind; the days take the line into the
//                 fog, its words and its color, the first saved first. As the
//                 problem sinks out of its lines the lockup comes down into
//                 the place of its first line.
//   02 Read       a second quill writes "brings them back / by reading them."
//                 as the line comes forward out of the fog; it stops at the
//                 front with its reading line and the line comes through it:
//                 each source turns over to its page and lets its passage
//                 lift away; the clutter goes through fast and breaks into
//                 points.
//   03 Index      the field turns to face you; the quill sorts it shelf by
//                 shelf and writes each shelf's name.
//   04 Ask        the quill writes the question and sends it; the ripple
//                 lights the field by meaning; it chooses three answers and
//                 only then do they open, together; it underlines "meaning".
//   05 Return     the quill writes the letter's title; four passages are
//                 caught at the fog's edge into the letter; it folds the flap
//                 and becomes the seal; the envelope flies into the inbox at
//                 6:30; the quill reads the email aloud into the episode and
//                 presses play.
//   06 Begin      the line in color, the lockup at the foot; the quill writes
//                 the headline, the pairs change and each lifts what it
//                 names; it signs, and the way in comes.
//
// Every frame is a pure function of `t`. The cut is scored on one clock (the
// score's) and played on another (the player's): 02 reads in one pass and is
// done by `cut`, so everything after it plays `sh` sooner.
//
// Everything here is illustrative CONTENT — a specimen library, not a
// measurement — and it shows no figure that reads as one.
import 'dart:math' as math;

import '../theme/app_motion.dart';
import 'reel_motion.dart' show Ease, clamp01, lerp, seg, solveToken;

typedef P2 = (double, double);
typedef P3 = (double, double, double);

// ─── the curves ──────────────────────────────────────────────────────────────

/// The six curves the film is written in: linear and the five tokens.
class DepthEase {
  final Ease lin, out, quill, inOut, glide, toss;
  const DepthEase({
    required this.lin,
    required this.out,
    required this.quill,
    required this.inOut,
    required this.glide,
    required this.toss,
  });

  static double _lin(double p) => p;

  static final DepthEase tokens = DepthEase(
    lin: _lin,
    out: solveToken(AppMotion.easeOut),
    quill: solveToken(AppMotion.easeQuill),
    inOut: solveToken(AppMotion.easeInOut),
    glide: solveToken(AppMotion.easeGlide),
    toss: solveToken(AppMotion.easeToss),
  );
}

// ─── the specimen library ────────────────────────────────────────────────────

/// One thing in the line: a source (saved, read, turned over to its page) or
/// a piece of the term's clutter. It draws as the object its [type] is (§33)
/// in its shelf's cloth. [nm] is what 06's word cycle calls it; [on] the day
/// it was saved ([month from 0, day]) for the objects that print a date.
class DepthThing {
  final String id, type, t, by, s;
  final (int, int)? on;
  final bool src;
  final String kind, at, pre, mk;
  final List<String> ps, nm;
  const DepthThing.source(
    this.id,
    this.type,
    this.t,
    this.by,
    this.s, {
    this.on,
    required this.kind,
    required this.at,
    this.pre = '',
    required this.mk,
    required this.ps,
    this.nm = const [],
  }) : src = true;
  const DepthThing.pile(
    this.id,
    this.type,
    this.t,
    this.by,
    this.s, {
    this.on,
    this.nm = const [],
  }) : src = false,
       kind = '',
       at = '',
       pre = '',
       mk = '',
       ps = const [];
}

const depthSources = [
  DepthThing.source('note', 'plain', 'Psych notebook', 'Oct 2', 'stu', on: (9, 2), kind: 'Your note', at: 'Oct 2', mk: 'Quiz yourself, don’t reread. Space it out: 25 minutes, then a walk.', ps: ['p3'], nm: ['notes']),
  DepthThing.source('vid', 'video', 'Psych 101 · Week 6', 'Lecture', 'psy', kind: 'Lecture', at: '41:20', pre: 'Cramming feels efficient. ', mk: 'Four short sessions outlast one long one.', ps: ['p1'], nm: ['lectures']),
  DepthThing.source('pod', 'podcast', 'The Focus Hour', 'Episode 31', 'mot', kind: 'Podcast', at: '12:05', mk: 'Motivation follows action. Start for two minutes and it usually shows up.', ps: ['p4', 'p10'], nm: ['podcasts']),
  DepthThing.source('deck', 'pptx', 'Week 6 · Memory', '28 slides', 'psy', kind: 'Slides', at: 'Slide 9', mk: 'Most of a lecture is gone within a week, unless it is reviewed.', ps: ['p5'], nm: ['slides']),
  DepthThing.source('art', 'article', 'Plan the Week on Sunday', '6 min read', 'tim', kind: 'Article', at: '¶ 4', mk: 'Plan tomorrow before you close today. The first hour is then a decision already made.', ps: ['p6'], nm: ['articles']),
  DepthThing.source('pdf', 'pdf', 'Intro to Psychology', 'Chapter 7', 'stu', kind: 'Textbook', at: 'p. 212', pre: 'Rereading feels like learning. ', mk: 'Testing yourself is what strengthens memory.', ps: ['p2', 'p9'], nm: ['chapters']),
  DepthThing.source('memo', 'audio', 'Walk home', '0:48', 'tim', kind: 'Voice memo', at: '0:48', mk: 'Quiz on Friday. One chapter tonight, one Wednesday.', ps: ['p7']),
  DepthThing.source('book', 'epub', 'Small Starts', 'Chapter 2', 'mot', kind: 'EPUB', at: 'ch. 2', mk: 'Make the start so small it cannot be refused. The rest follows.', ps: ['p8'], nm: ['chapters']),
];

const depthPile = [
  DepthThing.pile('later', 'youtube', 'Watch Later', '47 videos', 'stu', nm: ['videos']),
  DepthThing.pile('hl', 'epub', 'On Attention', '214 highlights', 'mot', nm: ['highlights']),
  DepthThing.pile('syl', 'pdf', 'Syllabus, Fall Term', 'syllabus_v3', 'psy'),
  DepthThing.pile('tabs', 'url', 'How to Take Notes', 'Bookmark', 'tim'),
  DepthThing.pile('board', 'image', 'Whiteboard', 'IMG_4127', 'psy', on: (9, 7), nm: ['screenshots']),
  DepthThing.pile('shot', 'image', 'Screenshot', 'Oct 3', 'slp', on: (9, 3), nm: ['screenshots']),
  DepthThing.pile('news', 'article', 'The Weekly Digest', '38 unread', 'tim', nm: ['articles']),
  DepthThing.pile('cal', 'plain', 'Study group, Thursday', 'Oct 9', 'tim', on: (9, 9), nm: ['notes']),
  DepthThing.pile('fwd', 'url', 'Read This!!', 'Forwarded', 'stu'),
  DepthThing.pile('lec5', 'video', 'Week 5 Recording', 'Lecture', 'psy', nm: ['lectures']),
  DepthThing.pile('reel', 'tiktok', 'Study with me', 'Saved', 'mot', nm: ['videos']),
  DepthThing.pile('mail2', 'plain', 'Re: study group', 'Oct 12', 'stu', on: (9, 12), nm: ['notes']),
  DepthThing.pile('flash', 'pptx', 'Flashcards, Ch. 6', '120 cards', 'psy'),
  DepthThing.pile('sleep', 'article', 'Sleep and Memory', 'Saved article', 'slp', nm: ['articles']),
  DepthThing.pile('doc', 'docx', 'Study plan (1)', 'Draft', 'tim', nm: ['notes']),
  DepthThing.pile('shot2', 'image_set', 'Screenshots', '23 images', 'slp', on: (9, 11), nm: ['screenshots']),
  DepthThing.pile('link', 'url', 'Read Later', '12 links', 'tim'),
  DepthThing.pile('rec', 'audio', 'Recording 12', '1:02:14', 'psy'),
  DepthThing.pile('vid2', 'youtube', 'Memory Tricks', '11:40', 'stu', nm: ['videos']),
  DepthThing.pile('quiz', 'pdf', 'Practice Quiz 3', 'Week 6', 'psy'),
  DepthThing.pile('pod2', 'podcast', 'Deep Rest', 'Clip', 'mot', nm: ['podcasts']),
  DepthThing.pile('why', 'article', 'Why We Sleep, ch. 3', 'Saved article', 'slp', nm: ['articles']),
];

/// What a cover draws as, by color: a paper object or its shelf's cloth.
String depthFamOf(DepthThing o) => const ['plain', 'notes', 'docx'].contains(o.type)
    ? 'paper'
    : const {'psy': 'red', 'stu': 'green', 'slp': 'green', 'tim': 'slate', 'mot': 'purple'}[o.s]!;

/// The shelves: a name, the `--shelf-*` tone, and how near each sits in
/// meaning to 04's question. Their centers are the stage's ([DepthGeo.shelfC]).
class DepthShelf {
  final String n, tone;
  final double near;
  const DepthShelf(this.n, this.tone, this.near);
}

const depthShelves = {
  'psy': DepthShelf('Psych 101', 'brick-500', 0.85),
  'stu': DepthShelf('Study skills', 'sage-500', 1),
  'tim': DepthShelf('Time', 'ink-400', 0.3),
  'mot': DepthShelf('Motivation', 'plum-500', 0.25),
  'slp': DepthShelf('Sleep', 'sage-700', 0.45),
};
const depthShk = ['psy', 'stu', 'tim', 'mot', 'slp'];

class DepthPass {
  final String s, lab, q;
  const DepthPass(this.s, this.lab, this.q);
}

const depthPasses = {
  'p1': DepthPass('psy', 'Lecture · 41:20', 'Four short sessions outlast one long one.'),
  'p2': DepthPass('stu', 'Textbook · p. 212', 'Testing yourself strengthens memory more than rereading does.'),
  'p3': DepthPass('stu', 'Your note · Oct 2', 'Quiz yourself, don’t reread. Space it out.'),
  'p4': DepthPass('mot', 'Podcast · 12:05', 'Motivation follows action. Start for two minutes.'),
  'p5': DepthPass('psy', 'Slides · Slide 9', 'Most of a lecture is gone within a week, unless it is reviewed.'),
  'p6': DepthPass('tim', 'Article · ¶ 4', 'Plan tomorrow before you close today.'),
  'p7': DepthPass('tim', 'Voice memo · 0:48', 'Quiz on Friday. One chapter tonight, one Wednesday.'),
  'p8': DepthPass('mot', 'EPUB · ch. 2', 'Make the start so small it cannot be refused.'),
  'p9': DepthPass('slp', 'Textbook · p. 214', 'Sleep is when the day’s learning is filed away.'),
  'p10': DepthPass('slp', 'Podcast · 31:40', 'A tired hour of study is worth half a rested one.'),
};
final depthPids = depthPasses.keys.toList();

class DepthHit {
  final String pid, hk, pre, mk;
  const DepthHit(this.pid, this.hk, this.pre, this.mk);
}

const depthHits = [
  DepthHit('p1', 'Lecture · Psych 101 · Week 6 · 41:20', 'Cramming feels efficient. ', 'Four short sessions outlast one long one.'),
  DepthHit('p2', 'Textbook · Intro to Psychology · p. 212', 'Rereading feels like learning. ', 'Testing yourself is what strengthens memory.'),
  DepthHit('p3', 'Your note · Psych notebook · Oct 2', '', 'Quiz yourself, don’t reread. Space it out: 25 minutes, then a walk.'),
];

/// None of the three answers shares a word with it: the line under the box says so.
const depthQuery = 'how do I stop forgetting everything I study?';

class DepthSection {
  final String pid, lab, q;
  final String? back;
  const DepthSection(this.pid, this.lab, this.q, [this.back]);
}

const depthSections = [
  DepthSection('p5', 'Slides · Slide 9', 'Most of a lecture is gone within a week, unless it is reviewed.', 'Third time'),
  DepthSection('p9', 'Textbook · p. 214', 'Sleep is when the day’s learning is filed away. An all-nighter skips the filing.'),
  DepthSection('p4', 'Podcast · 12:05', 'Motivation follows action. Start for two minutes and it usually shows up.', 'Second time'),
  DepthSection('p6', 'Article · ¶ 4', 'Plan tomorrow before you close today. The first hour is then already decided.'),
];

/// 01's problem: each line, its top in board lines, and whether it is the accent.
const depthProblem = [
  ('You saved them all', 0.0, false),
  ('to read later.', 1.0, true),
  ('Every day, they slipped', 2.75, false),
  ('a little further away.', 3.75, true),
];
const depthVerbs = ['reading', 'sorting', 'finding', 'sending'];

/// 06's two words, and when each pair lands: slow enough that every word can be read.
const depthCyc = [
  ('lectures', 'watched'), ('podcasts', 'heard'), ('slides', 'seen'),
  ('videos', 'watched'), ('chapters', 'read'), ('articles', 'read'),
  ('screenshots', 'seen'), ('highlights', 'read'), ('notes', 'read'),
];

/// The episode the letter is read into: the email's first words.
const depthAloud = ['Most', 'of', 'a', 'lecture', 'is', 'gone', 'within', 'a', 'week,'];
const depthBars = 56;

// ─── the clock (the score's seconds) ─────────────────────────────────────────

class DepthChapter {
  final String n, name, caption;
  final double at;
  const DepthChapter(this.n, this.name, this.at, this.caption);
}

/// Score time is local time: 01 runs below zero ([dO] long), 02 starts at 0.
const double dO = 13.25;
const depthCh = [
  DepthChapter('01', 'Forgotten', -dO, 'You save your notes, the lecture, the slides and the reading to read later, and then everything else, until it runs back further than you can see. Every day it slips a little further away, and loses its words and its color as it goes.'),
  DepthChapter('02', 'Read', 0, 'NoteLetter brings it back, first by reading it, all of it: lectures and podcasts transcribed, handwriting typed, and each passage kept with its source and the second it was said.'),
  DepthChapter('03', 'Index', 12.0, 'Then by sorting it: every passage is filed by what it means, not by what it was called, and the shelves form around them on their own.'),
  DepthChapter('04', 'Ask', 17.45, 'By finding it from a question in your own words. The answers come back quoted, with their sources, even when they never used your words.'),
  DepthChapter('05', 'Return', 25.0, 'And by sending it: each morning a letter of the few passages that matter most, drawn from across your shelves and timed to return just before you would forget, in your inbox at the hour you set, or read aloud as a podcast.'),
  DepthChapter('06', 'Begin', 38.6, 'Free to start, and free is genuinely usable: connect one source, set an hour, and tomorrow morning it comes back.'),
];
final double dB6 = depthCh[5].at;

/// Each chapter's still: what a chapter button shows when paused.
const _keys = [-1.85, 7.6, 17.36, 24.6, 37.95];
final List<double> dLC = () {
  var s = dB6 + 3.7;
  final out = <double>[];
  for (final g in const [0, 0.9, 0.7, 0.55, 0.45, 0.42, 0.42, 0.48, 0.68]) {
    s += g;
    out.add(s);
  }
  return out;
}();
final double dLN = dLC.last;
final List<double> dSG = [dLN + 0.85, dLN + 1.55];
final double dDUR = _r2(dLN + 3.3);
const double dAL0 = 35.5, dAG = 0.13, dPLAY0 = 37.75;
const dRows = [(0, 0.6, 1.3), (1, 1.55, 2.35), (2, 2.7, 3.5)];
const dFwd = (0.9, 3.4);
const dSeams = [12.45, 17.8, 25.1];
const dCatches = [28.4, 28.95, 29.5, 30.05];

/// 05: how long a caught passage is in the air.
const double dFL = 0.95;

/// The logo: in 01's corner at [s] (from [inAt], 01's clock), then down into
/// the answer's first line ([fly], the score's clock) with a swoop.
const double lgS = 0.55, lgIn = 0.15;
const lgFly = (-0.5, 0.7);

/// 04: the question written (QW) and sent; the ripple (R04); the three
/// chosen (PK); opened together (EX, each over EXD); "meaning" underlined (UL).
const dQW = (19.3, 20.35);
const double dR04 = 20.55;
const dPK = [21.3, 21.85, 22.4];
const dEX = [22.7, 22.8, 22.9];
const double dEXD = 1;
const dUL = (23.85, 24.25);

/// 06: the quill writes the headline's two lines.
final dHW = [(dB6 + 0.95, dB6 + 1.7), (dB6 + 2.2, dB6 + 2.8)];

/// 03: the quill sorts the heap shelf by shelf.
const dSort = ['psy', 'stu', 'tim', 'mot', 'slp'];

const double _phi0 = -65 * math.pi / 180;
final int dN = depthSources.length + depthPile.length;

double _r2(double v) => (v * 100).round() / 100;

double _hash(int i, [int s = 1]) {
  final x = math.sin(i * 127.1 + s * 311.7) * 43758.5453;
  return x - x.floorToDouble();
}

P3 _rot(P3 p, double a) {
  final c = math.cos(a), s = math.sin(a);
  return (p.$1 * c + p.$3 * s, p.$2, -p.$1 * s + p.$3 * c);
}

double _hyp(double x, double y) => math.sqrt(x * x + y * y);

// ─── the stage ───────────────────────────────────────────────────────────────

/// Where everything stands on one stage, in its world's pixels. Every number
/// the reference wrote into its 1200 × 600 world is here, so the wide stage
/// is the reference's and the tall one is a recomposition, not a squeeze.
class DepthGeo {
  final String name;

  /// The world, and the unit every lift, swoop and offset is scaled by
  /// (1 on the wide stage).
  final double w, h, u;

  /// The perspective's distance and the point the line runs back to.
  final double p;
  final P2 o1;

  /// A cover in the line (7:10).
  final double cw, chh;

  /// The line: slot `s` is [slot0] + s × [slotStep]; 06's is its own.
  final P3 slot0, slotStep, slot60, slot6Step;

  /// 01: where a source comes up to be saved, and where the clutter enters.
  final P3 hero, pileFrom;

  /// 02: the reading line's x on screen; how high a source rises over the
  /// clutter and how far it leans; the way a page goes into the air.
  final double lx, lane, laneX;
  final P3 flyAway;

  /// The field: its center as first seen, as 04 sends it back ([fieldAskZ])
  /// and how far it dims there ([askDim]: on a phone the answers stand over
  /// it, not beside it), and as 05 brings it forward ([fieldBack]).
  final P3 field, fieldBack;
  final double fieldAskZ, askDim;

  /// Each shelf's center in the field's own space.
  final Map<String, P3> shelfC;

  /// 04's choice of two answers from one shelf: their offsets from its center.
  final P3 p2Off, p3Off;

  /// Where each passage hangs in the air after 02 (field space, as first seen).
  final Map<String, P3> hang;

  /// The clutter's scatter before it is sorted (field space).
  final P2 rndX, rndY, rndZ;

  /// 04: where the answers' cards come to rest (top-left).
  final List<P2> hitAt;

  /// 05: the letter's center, and the envelope's height.
  final P2 ltc;
  final double envH;

  /// 06: the lockup at the foot (its top, its left).
  final double lkt, lkl;

  /// The board: its left, the top of its first line, its type and leading;
  /// the eyebrow's middle.
  final double bx, by, fs, lh, ebMid;

  /// A shelf's name: its size, and its baseline under the box's top.
  final double labSize, labBase;

  const DepthGeo({
    required this.name,
    required this.w,
    required this.h,
    required this.u,
    required this.p,
    required this.o1,
    required this.cw,
    required this.chh,
    required this.slot0,
    required this.slotStep,
    required this.slot60,
    required this.slot6Step,
    required this.hero,
    required this.pileFrom,
    required this.lx,
    required this.lane,
    required this.laneX,
    required this.flyAway,
    required this.field,
    required this.fieldBack,
    required this.fieldAskZ,
    this.askDim = 0.42,
    required this.shelfC,
    required this.p2Off,
    required this.p3Off,
    required this.hang,
    required this.rndX,
    required this.rndY,
    required this.rndZ,
    required this.hitAt,
    required this.ltc,
    required this.envH,
    required this.lkt,
    required this.lkl,
    required this.bx,
    required this.by,
    required this.fs,
    required this.lh,
    required this.ebMid,
    required this.labSize,
    required this.labBase,
  });

  /// The reference's stage: web `depthScore.js` and `Depth.jsx`, as written.
  static const wide = DepthGeo(
    name: 'wide',
    w: 1200,
    h: 600,
    u: 1,
    p: 1100,
    o1: (1010, 268),
    cw: 161,
    chh: 230,
    slot0: (640, 378, 60),
    slotStep: (20, -4, -280),
    slot60: (610, 392, 90),
    slot6Step: (20, -4, -275),
    hero: (330, 356, 190),
    pileFrom: (-120, 420, -150),
    lx: 660,
    lane: 300,
    laneX: 60,
    flyAway: (200, -150, -380),
    field: (840, 290, -110),
    fieldBack: (860, 310, -160),
    fieldAskZ: -520,
    shelfC: {
      'psy': (-235, -30, 40),
      'stu': (-15, -128, -120),
      'tim': (215, -92, 60),
      'mot': (175, 122, -70),
      'slp': (-75, 140, 140),
    },
    p2Off: (-36, 14, 10),
    p3Off: (34, -16, -10),
    hang: {
      'p8': (-301, -222, -40), 'p2': (-45, -224, -20), 'p9': (221, -221, -70),
      'p7': (-97, -140, -130), 'p6': (187, -137, -160), 'p5': (301, -6, -140),
      'p4': (286, 98, -100), 'p10': (278, 193, -60), 'p1': (265, 288, -30),
      'p3': (33, 273, 0),
    },
    rndX: (-330, 330),
    rndY: (-190, 190),
    rndZ: (-260, 240),
    hitAt: [(600, 52), (600, 180), (600, 308)],
    ltc: (314, 411),
    envH: 150,
    lkt: 506,
    lkl: 64,
    bx: 64,
    by: 58,
    fs: 50,
    lh: 57,
    ebMid: 40,
    labSize: 16,
    labBase: 12.5,
  );

  /// The portrait cut (F-192): the reel's tall world, 420 × 640. The board
  /// keeps the top; the line runs back from the lower left toward a point
  /// under the board's right; the field, the answers, the letter, the inbox
  /// and the episode stack down the stage instead of standing side by side.
  static const tall = DepthGeo(
    name: 'tall',
    w: 420,
    h: 640,
    u: 0.7,
    p: 760,
    o1: (372, 352),
    cw: 112,
    chh: 160,
    slot0: (150, 492, 42),
    slotStep: (14, -3, -195),
    slot60: (214, 440, 140),
    slot6Step: (14, -3, -191),
    hero: (236, 300, 120),
    pileFrom: (-90, 610, -105),
    lx: 168,
    lane: 210,
    laneX: 42,
    flyAway: (60, -190, -265),
    field: (210, 392, -77),
    fieldBack: (210, 545, -560),
    fieldAskZ: -364,
    askDim: 0.14,
    shelfC: {
      'psy': (-112, -92, 28),
      'stu': (58, -150, -84),
      'tim': (122, 2, 42),
      'mot': (44, 150, -49),
      'slp': (-104, 88, 98),
    },
    p2Off: (-25, 10, 7),
    p3Off: (24, -11, -7),
    // Clear of the board and of the line the clutter still comes through:
    // two columns across the top of the stage, and down the right under it.
    hang: {
      'p8': (-150, -219, -40), 'p9': (-150, -149, -60), 'p6': (-150, -79, -80),
      'p2': (101, -219, -20), 'p7': (101, -141, -40), 'p10': (101, -70, -60), 'p3': (101, 0, -80),
      'p5': (101, 89, -60), 'p4': (101, 167, -40), 'p1': (101, 237, -20),
    },
    rndX: (-180, 180),
    rndY: (-190, 180),
    rndZ: (-182, 168),
    hitAt: [(24, 302), (24, 400), (24, 498)],
    ltc: (210, 300),
    envH: 124,
    lkt: 596,
    lkl: 24,
    bx: 24,
    by: 46,
    fs: 31,
    lh: 36,
    ebMid: 26,
    labSize: 14,
    labBase: 11,
  );

  P3 slot(double s) => (
    slot0.$1 + slotStep.$1 * s,
    slot0.$2 + slotStep.$2 * s,
    slot0.$3 + slotStep.$3 * s,
  );
  P3 slot6(double s) => (
    slot60.$1 + slot6Step.$1 * s,
    slot60.$2 + slot6Step.$2 * s,
    slot60.$3 + slot6Step.$3 * s,
  );

  /// A world point on screen, through the perspective: (x, y, scale).
  P3 pj(double x, double y, double z) {
    final k = p / (p - z);
    return (o1.$1 + (x - o1.$1) * k, o1.$2 + (y - o1.$2) * k, k);
  }
}

// ─── a cubic, measured by its length ─────────────────────────────────────────

/// A cubic curve measured by its length, for a stroke the quill draws:
/// [at] is the point `f` of the way along it.
class DepthCubic {
  final P2 p0, p1, p2, p3;
  final List<P2> _pts = [];
  final List<double> _acc = [];
  late final double len;

  DepthCubic(this.p0, this.p1, this.p2, this.p3) {
    P2 pt(double u) {
      final a = 1 - u;
      return (
        a * a * a * p0.$1 + 3 * a * a * u * p1.$1 + 3 * a * u * u * p2.$1 + u * u * u * p3.$1,
        a * a * a * p0.$2 + 3 * a * a * u * p1.$2 + 3 * a * u * u * p2.$2 + u * u * u * p3.$2,
      );
    }

    const n = 96;
    _pts.add(pt(0));
    _acc.add(0);
    for (var i = 1; i <= n; i++) {
      final q = pt(i / n);
      _acc.add(_acc[i - 1] + _hyp(q.$1 - _pts[i - 1].$1, q.$2 - _pts[i - 1].$2));
      _pts.add(q);
    }
    len = _acc[n];
  }

  P2 at(double f) {
    const n = 96;
    final l = clamp01(f) * len;
    var i = 1;
    while (i < n && _acc[i] < l) {
      i++;
    }
    final u = (l - _acc[i - 1]) / math.max(1e-9, _acc[i] - _acc[i - 1]);
    return (lerp(_pts[i - 1].$1, _pts[i].$1, u), lerp(_pts[i - 1].$2, _pts[i].$2, u));
  }
}

// ─── what the score returns ──────────────────────────────────────────────────

/// A thing in the line, with what the score works out for it once.
class DepthItem {
  final DepthThing o;
  final int i;
  late final int s0, s2;
  late final bool paper;
  double c0 = double.nan, c1 = double.nan;
  double get br => c1 - 0.05;
  double get vs => c1 + 0.32;
  DepthItem(this.o, this.i);
  bool get src => o.src;
}

/// Where a cover is (scene space), and how it looks there.
class CoverPose {
  final double x, y, z, ry, sc, vis, rest, face, fogLen, sweep, rib, dim;
  final double? fk;
  const CoverPose({
    required this.x,
    required this.y,
    required this.z,
    required this.ry,
    this.sc = 1,
    required this.vis,
    required this.rest,
    this.face = 0,
    required this.fogLen,
    this.sweep = -1,
    this.rib = -1,
    this.fk,
    this.dim = 0,
  });
}

/// A point of the field: a piece of a cover broken into the air, or a passage.
class DepthPt {
  final DepthItem? o;
  final String? pass;
  final String sh;
  final double tl;
  late final int id;
  late final double dr, dl;
  late P3 cl, rnd;
  DepthPt({this.o, this.pass, required this.sh, this.tl = 0});
}

class FieldC {
  final double x, y, z, dim, a;
  const FieldC(this.x, this.y, this.z, this.dim, this.a);
}

class LabAt {
  final double x, y, k, wz, cx, cy;
  const LabAt(this.x, this.y, this.k, this.wz, this.cx, this.cy);
}

class HitBox {
  final double x, y, s, v;
  const HitBox(this.x, this.y, this.s, this.v);
}

class CatAt {
  final double f, sc, x, y, px, py, k;
  final P2 tl;
  final P2 Function(double f) at;
  const CatAt(this.f, this.at, this.sc, this.x, this.y, this.tl, this.px, this.py, this.k);
}

class EnvAt {
  final P2 c;
  final double s, o, g;
  const EnvAt(this.c, this.s, this.o, this.g);
}

/// The quill: [p] is [nib x, nib y, turn (deg), scale], [o] its opacity,
/// [c] how far it has turned to the seal's ink.
class QuillPose {
  final double x, y, r, s;
  final double? o;
  final double c;
  const QuillPose(this.x, this.y, this.r, this.s, {this.o, this.c = 0});
}

/// A row of the board as the quill writes it: its start, its end, its baseline.
class DRow {
  final double x0, x1, y, w;
  const DRow(this.x0, this.x1, this.y, this.w);
}

class SortStep {
  final String sh;
  final P2 from, a, b;
  final double w, h0, h1, w1, lift;
  const SortStep(this.sh, this.from, this.a, this.b, this.w, this.h0, this.h1, this.w1, this.lift);
}

class CoverTouch {
  final DepthItem o;
  final double t0, h0;
  double t1 = 0;
  CoverTouch(this.o, this.t0, this.h0);
}

class ReadLine {
  final double x, t, b, cx, cy, k;
  const ReadLine(this.x, this.t, this.b, this.cx, this.cy, this.k);
}

/// What depends on type as it is set, measured by the plate: the answer's
/// lines, the verbs, the question, the letter's parts, the inbox, the
/// episode, the strokes, the logo.
class DepthM {
  final double fs, lh, room, qs;
  final List<DRow> r;
  final List<double> vw;
  final double vx;
  final DRow title;
  final P2 icon;
  final DepthCubic sw, ul;
  final Map<String, (double, double)> sl;
  final List<(double, double)> hits;
  final ({double tx, double ty, double tW, double tH, List<(double, double, double)> aw, double base}) ep;
  final List<({double x, double y, double w, double h})> cats;
  final ({double x0, double w, double y}) q;
  final P2 play;
  final List<DRow> hw;
  final P2 lg;
  late List<SortStep> so;
  late double soBack;
  late final ReadLine rd;
  late final List<CoverTouch> ct;

  DepthM({
    required this.fs,
    required this.lh,
    required this.room,
    required this.qs,
    required this.r,
    required this.vw,
    required this.vx,
    required this.title,
    required this.icon,
    required this.sw,
    required this.ul,
    required this.sl,
    required this.hits,
    required this.ep,
    required this.cats,
    required this.q,
    required this.play,
    required this.hw,
    required this.lg,
  });
}

// ─── the score ───────────────────────────────────────────────────────────────

class DepthScore {
  final DepthGeo g;
  final DepthEase e;
  late final List<DepthItem> items;
  final List<DepthPt> pts = [];
  final Map<String, DepthPt> pid = {};
  final List<(DepthPt, DepthPt, String)> edges = [];

  /// Where 04's ripple starts: just past the question's end (measured).
  P2 q = (514, 330);

  /// 03: when the quill sets off for each shelf's name (its points go to it
  /// then); unset, nothing is sorted.
  Map<String, double>? ga;
  DepthM? _m;
  DepthM get m => _m!;

  // 02's reading
  static const double _off = 1.45, _dr = 0.8, _cv0 = 3.45;
  static const _ro = (0.35, 3.3);
  late final double rl, rdEnd, cut, sh, total;
  late final List<double> _tau;
  late final double Function(double) _adv;
  static final double _cs = math.cos(22 * math.pi / 180), _sn = math.sin(22 * math.pi / 180);

  // 01's line
  static const _up = [0.6, 1.6, 2.45, 3.2, 3.85, 4.4, 4.9, 5.35];
  static const double _go = 0.6, _lead = 0.15, _last = 5.95, _stream = 6.15;
  static const _far = (8.7, 11.9);
  final List<double> _in1 = [];
  late final List<double> _go1;

  late final List<({String n, String name, String caption, double at, double key})> chapters;

  DepthScore(this.g, [DepthEase? ease]) : e = ease ?? DepthEase.tokens {
    final ns = depthSources.length;
    items = [
      for (var i = 0; i < ns; i++) DepthItem(depthSources[i], i),
      for (var j = 0; j < depthPile.length; j++) DepthItem(depthPile[j], ns + j),
    ];
    for (final o in items) {
      o.s0 = dN - 1 - o.i;
      o.paper = depthFamOf(o.o) == 'paper';
      o.s2 = o.src ? ns - 1 - o.i : dN + ns - 1 - o.i;
    }
    // RL: the slot whose screen x is the reading line's
    var lo = -2.0, hi = 2.0;
    for (var i = 0; i < 40; i++) {
      final mm = (lo + hi) / 2, s = g.slot(mm);
      if (g.pj(s.$1, s.$2, s.$3).$1 > g.lx) {
        hi = mm;
      } else {
        lo = mm;
      }
    }
    rl = (lo + hi) / 2;
    // TAU: when each cover is at the line
    _tau = [];
    {
      var s = 4.42;
      for (var k = 0; k < dN; k++) {
        _tau.add(s);
        s += k < ns - 1
            ? 0.45
            : k == ns - 1
            ? 0.4
            : math.max(0.075, 0.27 * math.pow(0.74, k - ns));
      }
    }
    _adv = _makeAdv();
    _crossings();
    rdEnd = items.map((o) => o.c1).reduce(math.max);
    // 01
    for (var i = 0; i < ns; i++) {
      _in1.add(i < ns - 1 ? _up[i + 1] - _lead : _last);
    }
    {
      var s = _stream;
      for (var j = 0; j < dN - ns; j++) {
        _in1.add(s);
        s += math.max(0.075, 0.2 * math.pow(0.87, j));
      }
    }
    _go1 = [for (final o in items) o.src ? _go : 1.3];
    _buildField();
    // the cut's two clocks
    var end02 = rdEnd + 0.7;
    for (final o in items) {
      end02 = math.max(
        end02,
        o.src ? o.c1 + 0.16 + 0.12 * (o.o.ps.length - 1) + 1 : o.br + 0.08 + 0.9,
      );
    }
    cut = _r2(end02 + 0.05);
    sh = depthCh[2].at - cut;
    total = _r2(u2(dDUR) + dO);
    chapters = [
      for (var i = 0; i < depthCh.length; i++)
        (
          n: depthCh[i].n,
          name: depthCh[i].name,
          caption: depthCh[i].caption,
          at: u2(depthCh[i].at) + dO,
          key: i == depthCh.length - 1
              ? total - 0.01
              : u2(i < _keys.length ? _keys[i] : dDUR - 0.01) + dO,
        ),
    ];
  }

  double w2(double t) => t < cut ? t : t + sh;
  double u2(double t) => t < cut ? t : math.max(cut, t - sh);

  /// Score time for a player's time.
  double scoreT(double ft) => w2(ft - dO);

  int chapterAt(double ft) {
    var i = 0;
    for (var j = 0; j < chapters.length; j++) {
      if (ft >= chapters[j].at) i = j;
    }
    return i;
  }

  /// Where each chapter starts on the score's clock (its eyebrow rises then).
  List<double> get chapterTimes => [for (final c in depthCh) c.at];

  void setM(DepthM mm) {
    _m = mm;
  }

  bool get measured => _m != null;

  double _effS(double s) => s >= rl ? s : rl - _dr * (1 - math.exp((s - rl) / _dr));

  /// How much of a cover lies left of the reading line, in its own x.
  double sweepAt(double x, double z) {
    final p = g.p, o1x = g.o1.$1;
    final u = ((g.lx - o1x) * (p - z) - (x - o1x) * p) / (_cs * p + (g.lx - o1x) * _sn);
    return clamp01((u + g.cw / 2) / g.cw);
  }

  double Function(double) _makeAdv() {
    final x = [_cv0, ..._tau, _tau[dN - 1] + 0.9];
    final y = [
      0.0,
      for (var k = 0; k < dN; k++) k + _off - rl,
      dN - 1 + _off - rl + 1.8,
    ];
    final n = x.length;
    final d = [for (var i = 0; i < n - 1; i++) (y[i + 1] - y[i]) / (x[i + 1] - x[i])];
    final mm = <double>[0];
    for (var i = 1; i < n - 1; i++) {
      mm.add(d[i - 1] * d[i] <= 0 ? 0 : 2 / (1 / d[i - 1] + 1 / d[i]));
    }
    mm.add(0);
    return (t) {
      if (t <= x[0]) return 0;
      if (t >= x[n - 1]) return y[n - 1];
      var i = 0;
      while (t > x[i + 1]) {
        i++;
      }
      final hh = x[i + 1] - x[i], u = (t - x[i]) / hh, u2 = u * u, u3 = u2 * u;
      return (2 * u3 - 3 * u2 + 1) * y[i] +
          (u3 - 2 * u2 + u) * hh * mm[i] +
          (-2 * u3 + 3 * u2) * y[i + 1] +
          (u3 - u2) * hh * mm[i + 1];
    };
  }

  double _roOf(DepthItem o, double t) {
    if (!o.src) return e.inOut(seg(t, _ro.$1, _ro.$2));
    final a = _ro.$1 + (depthSources.length - 1 - o.i) * 0.1;
    return e.inOut(seg(t, a, a + _ro.$2 - _ro.$1 - 0.7));
  }

  /// `fw` and `adv` are the same for every cover at one moment, and `rc` for
  /// every piece of the clutter.
  (P3, double) _line02at(DepthItem o, double t, double fw, double adv, double rc) {
    final r = o.src ? _roOf(o, t) : rc;
    var sp = g.slot(_effS(lerp(o.s0.toDouble(), o.s2.toDouble(), r) + _off * fw - adv));
    if (o.src && r > 0 && r < 1) {
      final a = math.sin(math.pi * r);
      sp = (sp.$1 - g.laneX * a, sp.$2 - g.lane * a, sp.$3);
    }
    return (sp, sp.$3 - 1500 * g.u * (1 - fw));
  }

  ({double fw, P3 sp, double z}) _line02(DepthItem o, double t) {
    final fw = e.glide(seg(t, dFwd.$1, dFwd.$2));
    final (sp, z) = _line02at(o, t, fw, _adv(t), e.inOut(seg(t, _ro.$1, _ro.$2)));
    return (fw: fw, sp: sp, z: z);
  }

  /// When each cover starts to cross the reading line (c0) and is across
  /// (c1), on a 2 ms grid, bracketed by a 20 ms scan.
  void _crossings() {
    const dt = 0.002, kk = 10;
    final n = ((12 - _cv0) / dt).ceil();
    double tOf(int k) => _cv0 + k * dt;
    final at = <int, (double, double, double)>{};
    (double, double, double) moment(int k) => at.putIfAbsent(k, () {
      final t = tOf(k);
      return (
        e.glide(seg(t, dFwd.$1, dFwd.$2)),
        _adv(t),
        e.inOut(seg(t, _ro.$1, _ro.$2)),
      );
    });
    double wOf(DepthItem o, int k) {
      final (fw, adv, rc) = moment(k);
      final (sp, z) = _line02at(o, tOf(k), fw, adv, rc);
      return sweepAt(sp.$1, z);
    }

    double first(DepthItem o, bool Function(double) ok) {
      var c = 0;
      while (c * kk < n && !ok(wOf(o, c * kk))) {
        c++;
      }
      if (c * kk >= n) return double.nan;
      for (var k = math.max(0, (c - 1) * kk + 1); k <= c * kk; k++) {
        if (ok(wOf(o, k))) return tOf(k);
      }
      return tOf(c * kk);
    }

    for (final o in items) {
      o.c0 = first(o, (w) => w > 0);
      o.c1 = first(o, (w) => w >= 1);
    }
  }

  // ─── 01 ───
  double _e01t = double.nan;
  late List<double> _e01, _cum;
  late double _sum;
  void _e01at(double t1) {
    if (_e01t == t1) return;
    _e01t = t1;
    _e01 = [
      for (var i = 0; i < _in1.length; i++) e.glide(seg(t1, _in1[i], _in1[i] + _go1[i])),
    ];
    _cum = [];
    var a = 0.0;
    for (final v in _e01) {
      a += v;
      _cum.add(a);
    }
    _sum = a;
  }

  CoverPose? _cover01(DepthItem o, double t1) {
    _e01at(t1);
    final i = o.i, t0 = _far.$1, tt1 = _far.$2, p = g.p;
    final pt = e.inOut(seg(t1, t0, tt1)), extra = 1500 * g.u * pt;
    final fogLen = lerp(3000, 900, pt) * g.u;
    final sp = g.slot(_sum - _cum[i]);
    var x = sp.$1, y = sp.$2, z = sp.$3 - extra, ry = -22.0, vis = 1.0, rib = 1.0;
    if (o.src) {
      final u = _up[i];
      if (t1 < u) return null;
      final up = e.quill(seg(t1, u, u + 0.6));
      final hero = g.hero;
      if (_e01[i] <= 0) {
        x = hero.$1;
        y = hero.$2 + (1 - up) * 40 * g.u;
        z = hero.$3;
        ry = 0;
        vis = up;
      } else {
        final f = _e01[i], k0 = p / (p - hero.$3), k1 = p / (p - z), k = lerp(k0, k1, f);
        z = p - p / k;
        x = lerp(hero.$1, x, f);
        y = lerp(hero.$2, y, f) - math.sin(math.pi * f) * 60 * g.u;
        ry = lerp(0, -22, f);
      }
      rib = e.out(seg(t1, u + 0.35, u + 0.75));
    } else {
      if (t1 < _in1[i]) return null;
      final f = _e01[i], pf = g.pileFrom;
      final k0 = p / (p - pf.$3), k1 = p / (p - z), k = lerp(k0, k1, f);
      z = p - p / k;
      x = lerp(pf.$1, x, f);
      y = lerp(pf.$2, y, f) - math.sin(math.pi * f) * 40 * g.u;
      ry = lerp(10, -22, f);
      vis = seg(t1, _in1[i], _in1[i] + 0.3);
    }
    final q = i / (dN - 1), fa = t0 + (tt1 - t0) * (0.05 + 0.5 * q);
    final forget = e.inOut(seg(t1, fa, fa + (tt1 - t0) * 0.4));
    return CoverPose(x: x, y: y, z: z, ry: ry, vis: vis, rest: 1 - forget, fogLen: fogLen, rib: rib, fk: 1);
  }

  // ─── 06 ───
  bool _names(DepthItem o, int k) => o.o.nm.contains(depthCyc[k].$1);

  /// The word up lifts what it names out of the line, and the rest stand back.
  double liftOf(DepthItem o, double t) {
    var v = 0.0;
    for (var k = 0; k < depthCyc.length; k++) {
      if (!_names(o, k)) continue;
      final a = k > 0 ? dLC[k] - 0.2 : dLC[0] - 0.3, b = k > 0 ? dLC[k] + 0.25 : dLC[0] + 0.15;
      var l = e.out(seg(t, a, b));
      if (k < depthCyc.length - 1) l *= 1 - e.inOut(seg(t, dLC[k + 1] - 0.3, dLC[k + 1] + 0.05));
      v = math.max(v, l);
    }
    return v;
  }

  double _dimOf(double t) =>
      0.18 * e.inOut(seg(t, dLC[0] - 0.3, dLC[0] + 0.2)) * (1 - e.inOut(seg(t, dLN + 0.5, dLN + 1.2)));

  /// Where a cover is (scene space), or null when it is not drawn.
  CoverPose? coverAt(DepthItem o, double t) {
    if (t < 0) return _cover01(o, t + dO);
    if (t < 12) {
      final l = _line02(o, t);
      final fogLen = lerp(900, 2600, l.fw) * g.u;
      var x = l.sp.$1, y = l.sp.$2, z = l.z, ry = -22.0, sc = 1.0, vis = 1.0, face = 0.0;
      final sweep = t < _cv0 ? 0.0 : sweepAt(x, z);
      if (!o.src) {
        final b = e.glide(seg(t, o.br, o.br + 0.2));
        if (b >= 1) return null;
        vis = (1 - b) * (1 - b);
        sc = 1 - 0.4 * b;
        y -= b * 46 * g.u;
      } else {
        // across the line, a source squares up and turns over to its page,
        // then goes back into the air
        final base = lerp(-22, 0, e.glide(seg(t, o.c1 - 0.12, o.c1 + 0.24)));
        final ang = 180 * e.inOut(seg(t, o.c1 - 0.02, o.c1 + 0.28));
        if (base + ang > 90) {
          face = 1;
          ry = base + ang - 180;
        } else {
          ry = base + ang;
        }
        final v = e.glide(seg(t, o.vs, o.vs + 0.38));
        if (v > 0) {
          z += g.flyAway.$3 * v;
          x += g.flyAway.$1 * v;
          y += g.flyAway.$2 * v;
          vis = 1 - seg(v, 0, 0.7);
        }
        if (v >= 1) return null;
      }
      return CoverPose(x: x, y: y, z: z, ry: ry, sc: sc, vis: vis, rest: sweep, face: face, fogLen: fogLen, sweep: sweep);
    }
    if (t >= dB6) {
      final sp = g.slot6(o.i.toDouble()), ta = dB6 + 0.5 + (dN - 1 - o.i) * 0.045;
      if (t < ta) return null;
      final a = e.glide(seg(t, ta, ta + 1));
      final lf = liftOf(o, t);
      return CoverPose(
        x: sp.$1,
        y: sp.$2 - (30 + 50 * clamp01(o.i / 8)) * g.u * lf,
        z: sp.$3 - 1800 * g.u * (1 - a),
        ry: -22,
        vis: seg(t, ta, ta + 0.35),
        rest: 1,
        fogLen: 16000 * g.u,
        dim: _dimOf(t) * (1 - lf),
      );
    }
    return null;
  }

  P3? coverScreen(DepthItem o, double t) {
    final s = coverAt(o, t);
    return s == null ? null : g.pj(s.x, s.y, s.z);
  }

  /// The top of a cover on screen, and the quill's size there (06).
  P3? coverTop(DepthItem o, double t) {
    final s = coverAt(o, t);
    if (s == null) return null;
    final (x, y, k) = g.pj(s.x, s.y - g.chh / 2, s.z);
    return (x, y, (0.5 * k).clamp(0.2, 0.55));
  }

  // ─── the field ───
  double phi(double t) => lerp(_phi0, 0, e.inOut(seg(t, 12.2, 14.1)));

  FieldC fc(double t) {
    var x = g.field.$1, y = g.field.$2, z = g.field.$3, dim = 1.0;
    final rc = e.inOut(seg(t, dR04 + 0.45, dR04 + 1.45)), bk = e.inOut(seg(t, 25.4, 26.5));
    z = lerp(z, g.fieldAskZ, rc);
    dim = lerp(1, g.askDim, rc);
    x = lerp(x, g.fieldBack.$1, bk);
    y = lerp(y, g.fieldBack.$2, bk);
    z = lerp(z, g.fieldBack.$3, bk);
    dim = lerp(dim, 1, bk);
    z -= 500 * g.u * e.inOut(seg(t, 27.3, 31.4));
    return FieldC(x, y, z, dim, 1 - seg(t, 31.8, 32.8));
  }

  void _buildField() {
    for (final o in items) {
      final n = o.src ? 3 : 5;
      for (var q = 0; q < n; q++) {
        pts.add(DepthPt(o: o, sh: o.o.s, tl: o.src ? o.vs + 0.03 * q : o.br + 0.02 * q));
      }
    }
    for (final id in depthPids) {
      final pt = DepthPt(pass: id, sh: depthPasses[id]!.s);
      pid[id] = pt;
      pts.add(pt);
    }
    final u = g.u;
    for (var id = 0; id < pts.length; id++) {
      final pt = pts[id];
      pt.id = id;
      pt.dr = 0.35 + 0.65 * _hash(id, 9);
      final c = g.shelfC[pt.sh]!, th = _hash(id, 5) * math.pi * 2;
      final rad = (pt.pass != null ? 24 : 62) * u * math.sqrt(_hash(id, 4));
      pt.cl = (
        c.$1 + rad * math.cos(th) * 1.15,
        c.$2 + rad * math.sin(th) * 0.8,
        c.$3 + (_hash(id, 6) - 0.5) * (pt.pass != null ? 30 : 90) * u,
      );
      pt.rnd = pt.pass != null
          ? _rot(g.hang[pt.pass]!, -_phi0)
          : (
              lerp(g.rndX.$1, g.rndX.$2, _hash(id, 1)),
              lerp(g.rndY.$1, g.rndY.$2, _hash(id, 2)),
              lerp(g.rndZ.$1, g.rndZ.$2, _hash(id, 3)),
            );
      pt.dl = 0.22 * _hash(id, 11);
    }
    // 04 chooses two answers from one shelf: they stand on either side of it
    final c = g.shelfC['stu']!;
    pid['p2']!.cl = (c.$1 + g.p2Off.$1, c.$2 + g.p2Off.$2, c.$3 + g.p2Off.$3);
    pid['p3']!.cl = (c.$1 + g.p3Off.$1, c.$2 + g.p3Off.$2, c.$3 + g.p3Off.$3);
    // each shelf drawn together: every point to its nearest neighbor before it
    for (final sh in depthShk) {
      final ps = pts.where((p) => p.sh == sh).toList();
      for (var i = 1; i < ps.length; i++) {
        final p = ps[i];
        DepthPt? best;
        var bd = 1e9;
        for (var j = 0; j < i; j++) {
          final q = ps[j];
          final dx = p.cl.$1 - q.cl.$1, dy = p.cl.$2 - q.cl.$2, dz = p.cl.$3 - q.cl.$3;
          final d = math.sqrt(dx * dx + dy * dy + dz * dz);
          if (d < bd) {
            bd = d;
            best = q;
          }
        }
        edges.add((p, best!, sh));
      }
    }
  }

  /// Where a shelf's name stands (top-left, world px), and its center.
  LabAt labAt(String sh, double t, [FieldC? f]) {
    final ff = f ?? fc(t);
    final c = _rot(g.shelfC[sh]!, phi(t));
    final wz = ff.z + c.$3 - 130 * g.u * e.inOut(seg(t, 27.3, 31.4)), k = g.p / (g.p - wz);
    return LabAt(
      ff.x + c.$1 * k - 40 * g.u,
      ff.y + c.$2 * k - 78 * g.u * k - 8 * g.u,
      k,
      wz,
      ff.x + c.$1 * k,
      ff.y + c.$2 * k,
    );
  }

  /// A point of the field on screen: (x, y, scale, world z).
  (double, double, double, double) fieldAt(DepthPt pt, double t, [FieldC? f]) {
    final ff = f ?? fc(t);
    final gs = ga != null ? ga![pt.sh]! + pt.dl : 1e9, mm = e.glide(seg(t, gs, gs + 0.8));
    final b = (
      lerp(pt.rnd.$1, pt.cl.$1, mm),
      lerp(pt.rnd.$2, pt.cl.$2, mm),
      lerp(pt.rnd.$3, pt.cl.$3, mm),
    );
    final r = _rot(b, phi(t));
    final wz = ff.z + r.$3 - 260 * g.u * e.inOut(seg(t, 27.3, 31.4)) * pt.dr;
    final k = g.p / (g.p - wz);
    return (ff.x + r.$1 * k, ff.y + r.$2 * k, k, wz);
  }

  ({double o, double r}) litOf(double t, double x, double y, String sh) {
    final rr = 1100 * g.u * e.out(seg(t, dR04, dR04 + 1.3)), f = 1 - seg(t, 25.2, 26.2);
    final l = clamp01((rr - _hyp(x - q.$1, y - q.$2)) / (70 * g.u)) * f * (t >= dR04 ? 1 : 0);
    final br = depthShelves[sh]!.near;
    return (o: lerp(1, 0.22 + 0.78 * br, l), r: lerp(1, 1 + 0.6 * br, l));
  }

  /// 04: an answer's card, top-left and scale: it opens out of its point.
  HitBox hitBox(int i, double t) {
    final x = depthHits[i], ta = dEX[i];
    final f = e.glide(seg(t, ta, ta + dEXD)), gg = e.glide(seg(t, 25.1 + 0.1 * i, 25.9 + 0.1 * i));
    final v = f * (1 - gg);
    final (w, hh) = m.hits[i];
    final (rx, ry) = g.hitAt[i];
    final p = fieldAt(pid[x.pid]!, t);
    final sc = lerp(0.04, 1, v), cx = lerp(p.$1, rx + w / 2, v), cy = lerp(p.$2, ry + hh / 2, v);
    return HitBox(cx - w * sc / 2, cy - hh * sc / 2, sc, v);
  }

  /// 05: a caught passage — its point, the dot's path, the slip on it.
  CatAt catAt(int i, double t) {
    final tc = dCatches[i], c = m.cats[i];
    final p = fieldAt(pid[depthSections[i].pid]!, t);
    final cx = c.x + c.w / 2, cy = c.y + c.h / 2;
    P2 at(double f) {
      final ee = e.glide(f);
      return (lerp(p.$1, cx, ee), lerp(p.$2, cy, ee) - math.sin(math.pi * f) * 70 * g.u);
    }

    final f = seg(t, tc, tc + dFL), sc = lerp(0.05, 1, e.glide(seg(f, 0.26, 1)));
    final (x, y) = f >= 1 ? (cx, cy) : at(f);
    return CatAt(f, at, sc, x, y, (x - c.w * sc / 2, y - c.h * sc / 2), p.$1, p.$2, p.$3);
  }

  /// The seal, wherever the envelope is.
  EnvAt envAt(double t) {
    final gg = e.glide(seg(t, 33.5, 34.3));
    return EnvAt(
      (lerp(g.ltc.$1, m.icon.$1, gg), lerp(g.ltc.$2, m.icon.$2, gg)),
      lerp(1, 0.125, gg),
      1 - seg(gg, 0.72, 1),
      gg,
    );
  }

  P3 _sealNib(P2 c, double s) {
    final z = m.qs * 0.55 * s;
    return (c.$1 - 0.46 * z, c.$2 + 0.46 * z, 0.55 * s);
  }

  // ─── the quill that works ───
  double _bob(double u, double ee) =>
      -math.sin(u * math.pi * 2 * 3.4) * m.fs * 0.045 * math.sin(math.pi * ee);

  QuillPose _hop(
    double t,
    double a,
    double b,
    P2 aa,
    P2 bb, {
    double lift = 40,
    double r0 = 0,
    double s0 = 1,
    double s1 = 1,
    double tilt = -8,
    Ease? ease,
    double? o,
    double c = 0,
  }) {
    final f = (ease ?? e.glide)(seg(t, a, b));
    return QuillPose(
      lerp(aa.$1, bb.$1, f),
      lerp(aa.$2, bb.$2, f) - math.sin(math.pi * f) * lift * g.u,
      lerp(r0, 0, f) + tilt * math.sin(math.pi * f),
      lerp(s0, s1, f),
      o: o,
      c: c,
    );
  }

  QuillPose quillPose(double t) {
    final mm = m, r = mm.r, s0 = dSeams[0], s1 = dSeams[1], s2 = dSeams[2];
    final v = (mm.vx, r[2].y), vw = mm.vw, u = g.u;
    // 02: it comes in from the left, under the logo, never across the mark
    final w1 = dRows[1].$2;
    if (t < w1) {
      return _hop(t, w1 - 0.75, w1, (-60 * u, r[1].y + 16 * u), (r[1].x0, r[1].y),
          lift: 18, r0: -10, tilt: 0, ease: e.out, o: seg(t, w1 - 0.75, w1 - 0.55));
    }
    for (var ri = 1; ri < 3; ri++) {
      final a = dRows[ri].$2, b = dRows[ri].$3;
      if (t < b && t >= a) {
        final uu = seg(t, a, b), f = e.glide(uu);
        return QuillPose(r[ri].x0 + (r[ri].x1 - r[ri].x0) * f, r[ri].y + _bob(t - a, uu), 0, 1);
      }
      if (ri < 2 && t >= b && t < dRows[ri + 1].$2) {
        return _hop(t, b, dRows[ri + 1].$2, (r[ri].x1, r[ri].y), (r[ri + 1].x0, r[ri + 1].y),
            lift: mm.fs * 0.5 / u, tilt: -6);
      }
    }
    // it stands at the front of the line, its reading line from the nib
    final rp = (mm.rd.x, mm.rd.t);
    if (t < 4.05) return _hop(t, 3.5, 4.05, (r[2].x1, r[2].y), rp, lift: 60, tilt: -10);
    if (t < rdEnd + 0.1) return QuillPose(rp.$1, rp.$2, 0, 1);
    if (t < s0) {
      return _hop(t, rdEnd + 0.1, rdEnd + 0.75, rp, (v.$1 + vw[0], v.$2), lift: 60, tilt: -10);
    }
    // a seam: take the verb back, write the next
    QuillPose seamW(int k) {
      final rr = t - dSeams[k], wo = vw[k], wn = vw[k + 1];
      if (rr < 0.6) return QuillPose(v.$1 + wo * (1 - e.glide(seg(rr, 0.3, 0.6))), v.$2, 0, 1);
      if (rr < 0.7) return QuillPose(v.$1, v.$2, 0, 1);
      if (rr < 1.15) {
        final uu = seg(rr, 0.7, 1.15);
        return QuillPose(v.$1 + wn * e.glide(uu), v.$2 + _bob(rr - 0.7, uu), 0, 1);
      }
      return QuillPose(v.$1 + wn, v.$2, 0, 1);
    }

    if (t < s0 + 1.2) return seamW(0);
    // 03: into the heap, each shelf's name written in turn, then back up
    {
      final so = mm.so, z = so.last.b, bk = mm.soBack;
      if (t < s1 + 0.3 - bk) {
        for (var i = 0; i < so.length; i++) {
          final x = so[i];
          if (t < x.h1) {
            return _hop(t, x.h0, x.h1, x.from, x.a,
                lift: x.lift, s0: i > 0 ? 0.42 : 1, s1: 0.42, tilt: i > 0 ? -6 : -10);
          }
          if (t < x.w1) {
            final uu = seg(t, x.h1, x.w1);
            return QuillPose(lerp(x.a.$1, x.b.$1, e.glide(uu)), x.a.$2 + _bob(t - x.h1, uu) * 0.42, 0, 0.42);
          }
        }
        return QuillPose(z.$1, z.$2, 0, 0.42);
      }
      if (t < s1 + 0.3) {
        return _hop(t, s1 + 0.3 - bk, s1 + 0.3, z, (v.$1 + vw[1], v.$2), lift: 50, s0: 0.42, s1: 1);
      }
    }
    if (t < s1 + 1.2) return seamW(1);
    // 04: it writes the question and sends it, chooses three answers, then underlines why
    final qq = mm.q, qs = (qq.x0, qq.y), qe = (qq.x0 + qq.w, qq.y);
    if (t < dQW.$1) return _hop(t, s1 + 1.2, dQW.$1, (v.$1 + vw[2], v.$2), qs, s1: 0.5);
    if (t < dQW.$2) {
      final uu = seg(t, dQW.$1, dQW.$2);
      return QuillPose(lerp(qs.$1, qe.$1, e.glide(uu)), qs.$2 + _bob(t - dQW.$1, uu) * 0.5, 0, 0.5);
    }
    if (t < dR04 + 0.05) {
      return QuillPose(qe.$1, qe.$2 + 4 * u * math.sin(math.pi * seg(t, dQW.$2 + 0.05, dR04)), 0, 0.5);
    }
    for (var i = 0; i < 3; i++) {
      final tp = dPK[i], h0 = i > 0 ? dPK[i - 1] + 0.1 : dR04 + 0.05, pt = pid[depthHits[i].pid]!;
      if (t < tp) {
        final a = i > 0 ? fieldAt(pid[depthHits[i - 1].pid]!, h0) : (qe.$1, qe.$2, 0.0, 0.0);
        final b = fieldAt(pt, t);
        return _hop(t, h0, tp, (a.$1, a.$2), (b.$1, b.$2), lift: i > 0 ? 30 : 50, s0: 0.5, s1: 0.5, tilt: -6);
      }
      if (t < tp + 0.1) {
        final b = fieldAt(pt, t);
        return QuillPose(b.$1, b.$2 + 3 * u * math.sin(math.pi * seg(t, tp, tp + 0.1)), 0, 0.5);
      }
    }
    final u0 = mm.ul.at(0), u1 = mm.ul.at(1);
    if (t < dUL.$1) {
      final b = fieldAt(pid[depthHits[2].pid]!, math.min(t, dEX[0]));
      return _hop(t, dEX[0], dEX[0] + 0.75, (b.$1, b.$2), u0, s0: 0.5, s1: 0.55);
    }
    if (t < dUL.$2) {
      final p = mm.ul.at(e.glide(seg(t, dUL.$1, dUL.$2)));
      return QuillPose(p.$1, p.$2, 0, 0.55);
    }
    if (t < s2 + 0.3) return _hop(t, s2 - 0.15, s2 + 0.3, u1, (v.$1 + vw[2], v.$2), s0: 0.55, s1: 1);
    if (t < s2 + 1.2) return seamW(2);
    // 05: down to write the letter's title
    final tt = mm.title;
    if (t < 27.0) {
      return _hop(t, s2 + 1.2, s2 + 1.9, (v.$1 + vw[3], v.$2), (tt.x0, tt.y), lift: 80, s1: 0.62, tilt: -10);
    }
    if (t < 27.8) {
      final uu = seg(t, 27.0, 27.8);
      return QuillPose(tt.x0 + (tt.x1 - tt.x0) * e.glide(uu), tt.y + _bob(t - 27.0, uu) * 0.6, 0, 0.62);
    }
    // to each passage at the fog's edge: it takes hold, and the passage flies
    // into the letter; the last it carries in
    for (var i = 0; i < 4; i++) {
      final tc = dCatches[i], h0 = i > 0 ? dCatches[i - 1] + 0.03 : 27.85;
      if (t < tc - 0.12) {
        final a = i > 0 ? catAt(i - 1, h0) : null, b = catAt(i, t);
        return _hop(t, h0, tc - 0.12, a != null ? (a.px, a.py) : (tt.x1, tt.y), (b.px, b.py),
            lift: i > 0 ? 28 : 40, s0: i > 0 ? 0.5 : 0.62, s1: 0.5, tilt: -6);
      }
      if (t < tc + (i < 3 ? 0.03 : 0)) {
        final b = catAt(i, t);
        return QuillPose(b.px, b.py, 0, 0.5);
      }
    }
    final c3 = dCatches[3];
    if (t < c3 + dFL) {
      final b = catAt(3, t);
      return QuillPose(b.tl.$1, b.tl.$2, 0, 0.5);
    }
    // it folds the flap down onto the letter, and becomes the seal's glyph
    final l3 = catAt(3, c3 + dFL).tl;
    P2 tip(double sy) => (g.ltc.$1, g.ltc.$2 - g.envH / 2 + g.envH / 2 * sy);
    if (t < 32.2) return _hop(t, 31.55, 32.2, l3, tip(-1), s0: 0.5, s1: 0.5);
    if (t < 32.6) {
      final p0 = tip(lerp(-1, 1, e.inOut(seg(t, 32.2, 32.6))));
      return QuillPose(p0.$1, p0.$2, 0, 0.5);
    }
    final seal0 = _sealNib(g.ltc, 1);
    if (t < 32.75) {
      final uu = e.glide(seg(t, 32.6, 32.75)), t1 = tip(1);
      return QuillPose(lerp(t1.$1, seal0.$1, uu), lerp(t1.$2, seal0.$2, uu), 0, lerp(0.5, 0.55, uu), c: uu);
    }
    if (t < 33.5) return QuillPose(seal0.$1, seal0.$2, 0, 0.55, c: 1);
    if (t < 34.35) {
      final en = envAt(t), n = _sealNib(en.c, en.s);
      return QuillPose(n.$1, n.$2, 0, n.$3, c: 1);
    }
    // out of the inbox's icon, to read the email aloud: the nib at each word as it lifts off
    final ep = mm.ep, rs = (ep.aw[0].$1, ep.base), n1 = _sealNib(mm.icon, 0.125);
    if (t < 35.0) {
      return _hop(t, 34.45, 35.0, (n1.$1, n1.$2), rs, lift: 30, s0: n1.$3, s1: 0.42,
          c: 1 - seg(t, 34.45, 34.62));
    }
    final na = depthAloud.length, aEnd = dAL0 + dAG * (na - 1) + 0.14;
    if (t < dAL0) return QuillPose(rs.$1, rs.$2, 0, 0.42);
    if (t < aEnd) {
      final j = math.min(na - 1, ((t - dAL0) / dAG).floor()), w = ep.aw[j];
      final x = j < na - 1
          ? lerp(w.$1, ep.aw[j + 1].$1, (t - dAL0 - dAG * j) / dAG)
          : lerp(w.$1, w.$1 + w.$3, seg(t, dAL0 + dAG * j, aEnd));
      return QuillPose(x, rs.$2, 0, 0.42);
    }
    // then it presses play
    final pn = (mm.play.$1 - 4 * u, mm.play.$2 + 5 * u), wl = ep.aw[na - 1];
    if (t < 37.6) return _hop(t, aEnd, 37.6, (wl.$1 + wl.$3, rs.$2), pn, lift: 60, s0: 0.42, s1: 0.5, tilt: -10);
    if (t < dB6 + 0.2) {
      return QuillPose(pn.$1, pn.$2 + 3 * u * math.sin(math.pi * seg(t, 37.6, 37.85)), 0, 0.5);
    }
    // 06: up to the board to write the headline
    final hr = mm.hw;
    if (t < dHW[0].$1) return _hop(t, dB6 + 0.2, dHW[0].$1, pn, (hr[0].x0, hr[0].y), lift: 70, s0: 0.5, tilt: -12);
    if (t < dHW[0].$2) {
      final uu = seg(t, dHW[0].$1, dHW[0].$2);
      return QuillPose(hr[0].x0 + hr[0].w * e.glide(uu), hr[0].y + _bob(t - dHW[0].$1, uu), 0, 1);
    }
    if (t < dHW[1].$1) {
      return _hop(t, dHW[0].$2, dHW[1].$1, (hr[0].x0 + hr[0].w, hr[0].y), (hr[1].x0, hr[1].y),
          lift: mm.fs * 0.5 / u, tilt: -6);
    }
    if (t < dHW[1].$2) {
      final uu = seg(t, dHW[1].$1, dHW[1].$2);
      return QuillPose(hr[1].x0 + hr[1].w * e.glide(uu), hr[1].y + _bob(t - dHW[1].$1, uu), 0, 1);
    }
    // then into the line: as each pair comes up, it touches the cover they name
    final ct = mm.ct, e1 = (hr[1].x0 + hr[1].w, hr[1].y, 1.0);
    for (var k = 0; k < ct.length; k++) {
      final c = ct[k];
      if (t < c.t0) {
        final a = k > 0 ? coverTop(ct[k - 1].o, c.h0)! : e1, b = coverTop(c.o, t)!;
        return _hop(t, c.h0, c.t0, (a.$1, a.$2), (b.$1, b.$2), lift: k > 0 ? 24 : 50, s0: a.$3, s1: b.$3, tilt: -6);
      }
      if (t < c.t1) {
        final b = coverTop(c.o, t)!;
        return QuillPose(b.$1, b.$2, 0, b.$3);
      }
    }
    // and it signs
    final p0 = mm.sw.at(0), l8 = coverTop(ct.last.o, dSG[0] - 0.55)!;
    if (t < dSG[0]) return _hop(t, dSG[0] - 0.55, dSG[0], (l8.$1, l8.$2), p0, lift: 50, s0: l8.$3, s1: 1);
    if (t < dSG[1]) {
      final p = mm.sw.at(e.glide(seg(t, dSG[0], dSG[1])));
      return QuillPose(p.$1, p.$2, 0, 1);
    }
    final pe = mm.sw.at(1), up = e.out(seg(t, dSG[1] + 0.05, dSG[1] + 0.5));
    return QuillPose(pe.$1 + 6 * u * up, pe.$2 - 10 * u * up, 0, 1);
  }

  // ─── what the plate measures ───

  /// 03: the quill leaves "sorting", writes each shelf's name in turn, and the
  /// shelf comes to it as it sets off. [labW] is a name's width.
  ({List<SortStep> so, double back}) sortPlan(
    double vx,
    double vw1,
    double base,
    double Function(String) labW,
  ) {
    final so = <SortStep>[], ga = <String, double>{};
    var cur = (vx + vw1, base);
    var ts = dSeams[0] + 1.2;
    final u = g.u;
    for (var i = 0; i < dSort.length; i++) {
      final sh = dSort[i], l = labAt(sh, 16), w = labW(sh), y = l.y + g.labBase;
      final a = (l.x, y), b = (l.x + w, y);
      final hd = (0.18 + _hyp(a.$1 - cur.$1, a.$2 - cur.$2) / (1000 * u)).clamp(0.26, 0.56);
      final wd = (w / (300 * u)).clamp(0.22, 0.36);
      so.add(SortStep(sh, cur, a, b, w, ts, ts + hd, ts + hd + wd, i > 0 ? 24 : 60));
      ga[sh] = ts - 0.05;
      cur = b;
      ts += hd + wd;
    }
    final z = so.last.b, v = (vx + vw1, base);
    this.ga = ga;
    return (
      so: so,
      back: (0.18 + _hyp(v.$1 - z.$1, v.$2 - z.$2) / (1000 * u)).clamp(0.4, 0.8),
    );
  }

  /// 06: the covers the quill touches, one for each pair of words: the front
  /// one of those it names.
  List<CoverTouch> coverPlan(List<DRow> hw) {
    final ct = <CoverTouch>[];
    P2 prev = (hw[1].x0 + hw[1].w, hw[1].y);
    var free = dHW[1].$2 + 0.05;
    for (var k = 0; k < depthCyc.length; k++) {
      final named = items.where((x) => _names(x, k)).toList()..sort((a, b) => a.i - b.i);
      final o = named.first;
      final t0 = k > 0 ? dLC[k] - 0.2 : dLC[0] - 0.3, b = coverTop(o, t0)!;
      final hd = (0.14 + _hyp(b.$1 - prev.$1, b.$2 - prev.$2) / (1150 * g.u))
          .clamp(0.2, math.max(0.2, t0 - free));
      ct.add(CoverTouch(o, t0, t0 - hd));
      if (k > 0) ct[k - 1].t1 = t0 - hd;
      prev = (b.$1, b.$2);
      free = t0 + 0.1;
    }
    ct.last.t1 = dSG[0] - 0.55;
    return ct;
  }

  /// The reading line spans every cover while it crosses.
  ReadLine readLine() {
    final ca = g.slot(rl + 0.75), cb = g.slot(_effS(rl - 1.6));
    final pa = g.pj(ca.$1, ca.$2, ca.$3), pb = g.pj(cb.$1, cb.$2, cb.$3);
    final hh = g.chh / 2;
    return ReadLine(
      g.lx,
      math.min(pa.$2 - hh * pa.$3, pb.$2 - hh * pb.$3) - 10 * g.u,
      math.max(pa.$2 + hh * pa.$3, pb.$2 + hh * pb.$3) + 8 * g.u,
      g.lx,
      pa.$2,
      pa.$3,
    );
  }
}
