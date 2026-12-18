// Plate I in depth — the landing's film on a phone: the PORTRAIT CUT (F-192,
// ADR-178 addendum 22), designed on this client first. Web's wide plate is
// `pages/landing/Depth.jsx`; its score is ported in `depth_score.dart`, where
// [DepthGeo.tall] recomposes the stage for a phone held upright: the board
// keeps the top, the line runs back from the lower left, and the field, the
// answers, the letter, the inbox and the episode stack down the stage instead
// of standing side by side.
//
// The cast is built once; every frame after is the score's pure function of
// one number, `t`, handed to each part through one notifier. The covers are
// the kit's own (§33) in their shelf's cloth; the logo is the wordmark with
// its quill; the way in is a real button over the stage (the landing's own),
// and it cannot be reached until the film brings it in.
import 'dart:math' as math;
import 'dart:ui' show PathMetric;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../models/document.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_shadows.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import '../widgets/kit/kit_d_covers.dart' show KitCover;
import '../widgets/kit/kit_ground.dart';
import '../widgets/kit/kit_shell.dart' show KitQuill;
import 'depth_score.dart';
import 'landing_reel.dart' show reelTimecode;
import 'reel_motion.dart' show clamp01, lerp, seg;

/// At the end the film holds on its last frame this long, then begins again.
const double _hold = 2;

/// A broken cover's points take this long to reach the air (Addendum 22).
const double _toss = 1.0;

// ─── type ────────────────────────────────────────────────────────────────────

TextStyle _mono(double size, double tracking, Color c, {double height = 1, FontWeight w = FontWeight.w500}) =>
    TextStyle(
      fontFamily: AppTheme.fontMono,
      fontSize: size,
      fontWeight: w,
      letterSpacing: tracking * size,
      color: c,
      height: height,
      leadingDistribution: TextLeadingDistribution.even,
    );

TextStyle _sans(double size, Color c, {double height = 1.3, FontWeight? weight}) => TextStyle(
      fontFamily: AppTheme.fontSans,
      fontSize: size,
      color: c,
      height: height,
      fontWeight: weight,
      leadingDistribution: TextLeadingDistribution.even,
    );

TextStyle _serif(
  double size,
  Color c, {
  double? height,
  FontWeight weight = FontWeight.w400,
  double tracking = 0,
  bool italic = false,
}) =>
    AppTheme.serif(
      fontSize: size,
      fontWeight: weight,
      color: c,
      height: height,
      fontStyle: italic ? FontStyle.italic : null,
      letterSpacing: tracking * size,
    ).copyWith(leadingDistribution: TextLeadingDistribution.even);

/// The wordmark's spans (`.wordmark`, kit_shell's KitWordmark): NOTELETTER in
/// serif 600 caps tracked 0.12em, its two initials at 1.24em. Built here so
/// what is measured is what is drawn.
TextSpan _wordmark(double size, Color c) {
  TextStyle st(double s) => AppTheme.serif(
        fontSize: s,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.12 * size,
        height: 1,
        color: c,
      ).copyWith(fontVariations: const [FontVariation('wght', 600), FontVariation('opsz', 28)]);
  final init = st(size * 1.24);
  return TextSpan(style: st(size), children: [
    TextSpan(text: 'N', style: init),
    const TextSpan(text: 'OTE'),
    TextSpan(text: 'L', style: init),
    const TextSpan(text: 'ETTER'),
  ]);
}

TextPainter _tp(InlineSpan s, {double? maxWidth, int? maxLines}) =>
    TextPainter(text: s, textDirection: TextDirection.ltr, maxLines: maxLines)
      ..layout(maxWidth: maxWidth ?? double.infinity);

double _base(TextPainter p) => p.computeDistanceToActualBaseline(TextBaseline.alphabetic);

Color _shelf(Tokens t, String sh) =>
    AppColors.shelfColor(depthShelves[sh]!.tone, dark: t.isDark) ?? t.fgSubtle;

// ─── the portrait plate's parts, in its world's pixels (420 × 640) ───────────

class _L {
  // the board
  static const ebSize = 10.5, ebGap = 10.0, ebRule = 24.0;
  // 04
  static const qx = 24.0, qy = 168.0, qw = 372.0, qh = 46.0, qPad = 13.0, qIcon = 17.0, qFs = 15.0;
  static const mmx = 26.0, mmy = 224.0, mmFs = 14.5;
  static const hitW = 372.0, hitFs = 14.0, hkFs = 8.5;
  // 05
  static const letX = 24.0, letW = 372.0, secGap = 14.0, secFs = 11.5, slFs = 8.5, backGap = 4.0, backFs = 11.0;
  static const envW = 200.0, envH = 124.0, sealD = 34.0;
  static const inbX = 24.0, inbY = 406.0, inbW = 372.0, inbHead = 30.0, rowH = 62.0;
  static const incY = 378.0, epcY = 166.0, incFs = 17.0;
  static const epX = 24.0, epY = 194.0, epW = 372.0, art = 46.0, trackH = 40.0, playD = 28.0;
  static const awFs = 11.5;
  // 02, 03
  static const slipW = 176.0, slipFs = 11.5;
  // 06
  static const lockFs = 16.0;
  static const ctaGap = 22.0;
}

// ─── what the plate measures ─────────────────────────────────────────────────

/// Every place on the stage that depends on type as it is set.
class _Measure {
  final DepthM m;
  final double room, rowBase, lineH;
  final List<double> rowW; // the answer's rows, as written
  final double byW, themW; // "by ", " them."
  final List<double> verbW; // each verb, with its .06em
  final Map<String, double> cyW; // 06's cycle words
  final List<double> hlLead, hlTail; // "Your ", " deserve" / "to be re-", "."
  final double lockW; // the lockup's width (room + wordmark)
  final double letH, letTop, secY0, secH, titleY, titleW, kickerY;
  final List<double> secHs;
  final Map<String, Size> slips;
  final List<Size> hitSizes;
  final List<Size> catSizes;
  final double epH;
  final List<(double, double, double)> snip; // each read-aloud word in the snippet: x, y (top), w
  final double snipTop;
  final Map<String, double> labW;
  const _Measure({
    required this.m,
    required this.room,
    required this.rowBase,
    required this.lineH,
    required this.rowW,
    required this.byW,
    required this.themW,
    required this.verbW,
    required this.cyW,
    required this.hlLead,
    required this.hlTail,
    required this.lockW,
    required this.letH,
    required this.letTop,
    required this.secY0,
    required this.secH,
    required this.titleY,
    required this.titleW,
    required this.kickerY,
    required this.secHs,
    required this.slips,
    required this.hitSizes,
    required this.catSizes,
    required this.epH,
    required this.snip,
    required this.snipTop,
    required this.labW,
  });
}

/// The styles every part is set in, for one theme.
class _Type {
  final Tokens t;
  final DepthGeo g;
  _Type(this.t, this.g);
  double get fs => g.fs;
  TextStyle get board => _serif(fs, t.fg, height: g.lh / fs, tracking: -0.012);
  TextStyle get boardAcc => _serif(fs, t.accent, height: g.lh / fs, tracking: -0.012, italic: true);
  TextStyle get verb => _serif(fs, t.fg, height: g.lh / fs, tracking: -0.012, italic: true, weight: FontWeight.w600);
  TextStyle get eb => _mono(_L.ebSize, .16, t.fg);
  TextStyle get ebN => _mono(_L.ebSize, .16, t.accentText);
  TextStyle get q => _serif(_L.qFs, t.fg, height: 1.45);
  TextStyle get mm => _serif(_L.mmFs, t.fgMuted, height: 1.42, italic: true);
  TextStyle get hk => _mono(_L.hkFs, .1, t.fgSubtle);
  TextStyle get hit => _serif(_L.hitFs, t.fg, height: 1.38);
  TextStyle get lab => _serif(g.labSize, t.fg, height: 1, italic: true);
  TextStyle get slipB => _mono(8.5, .1, t.accentText);
  TextStyle get slipP => _serif(_L.slipFs, t.fg, height: 1.3);
  TextStyle get lf => _mono(8, .14, t.fgSubtle);
  TextStyle get lk => _mono(8.5, .1, t.accentText);
  TextStyle get lt => _serif(22, t.fg, height: 1.15);
  TextStyle get sl => _mono(_L.slFs, .1, t.fgSubtle);
  TextStyle get slBack => _serif(_L.backFs, t.accentText, height: 1, italic: true);
  TextStyle get sec => _serif(_L.secFs, t.fg, height: 1.34);
  TextStyle get inc => _serif(_L.incFs, t.fg, height: 1.2, italic: true);
  TextStyle get ih => _mono(9.5, .1, t.fgSubtle);
  TextStyle get rowB => _sans(12.5, t.fg, weight: FontWeight.w600);
  TextStyle get rowS => _sans(12, t.fgMuted, height: 1.35);
  TextStyle get rowSn => _sans(_L.awFs, t.fgSubtle, height: 1.35);
  TextStyle get rowT => _mono(11, 0, t.fgSubtle, w: FontWeight.w400);
  TextStyle get ek => _mono(8.5, .1, t.fgSubtle);
  TextStyle get en => _serif(15, t.fg, height: 1.2);
  TextStyle get tm => _mono(11, 0, t.fgSubtle, w: FontWeight.w400);
  TextStyle get aw => _sans(_L.awFs, t.fg, height: 1.35);
  // `--brick-700`, a raw step: the page is paper in either theme (`.df-pg-k`)
  TextStyle get pgK => _mono(7, .12, AppColors.shelfColor('brick-700', dark: false)!);
  TextStyle get pgQ => _serif(10.5, AppColors.coverInk700, height: 1.36);
}

_Measure _measure(DepthScore score, _Type ty) {
  final g = score.g, fs = g.fs, lh = g.lh;
  final room = 1.07 * fs;
  final row = _tp(TextSpan(text: 'brings them back', style: ty.boardAcc));
  final rowBase = _base(row);
  final wm = _tp(_wordmark(fs * 0.8, ty.t.fg));
  final by = _tp(TextSpan(text: 'by ', style: ty.board)).width;
  final them = _tp(TextSpan(text: ' them.', style: ty.board)).width;
  final verbW = [for (final v in depthVerbs) _tp(TextSpan(text: v, style: ty.verb)).width + fs * 0.06];
  final rowW = [room + wm.width, row.width, by + verbW[0] + them];
  // each row as the quill writes it: from its start to its end, on its baseline
  final rr = [
    for (var r = 0; r < 3; r++) DRow(g.bx + (r == 0 ? room : 0), g.bx + rowW[r], g.by + r * lh + rowBase, rowW[r]),
  ];
  final vx = g.bx + by;
  // 06's headline and its cycle
  final cyW = <String, double>{};
  for (final c in depthCyc) {
    cyW[c.$1] = _tp(TextSpan(text: c.$1, style: ty.board)).width + fs * 0.05;
    cyW[c.$2] = _tp(TextSpan(text: c.$2, style: ty.boardAcc)).width + fs * 0.05;
  }
  final hlLead = [
    _tp(TextSpan(text: 'Your ', style: ty.board)).width,
    _tp(TextSpan(text: 'to be re-', style: ty.boardAcc)).width,
  ];
  final hlTail = [
    _tp(TextSpan(text: ' deserve', style: ty.board)).width,
    _tp(TextSpan(text: '.', style: ty.boardAcc)).width,
  ];
  final hw = [
    for (var r = 0; r < 2; r++)
      DRow(g.bx, 0, g.by + r * lh + rowBase, hlLead[r] + cyW[r == 0 ? depthCyc[0].$1 : depthCyc[0].$2]! + hlTail[r]),
  ];
  // the swash under "re-read"
  final h1x1 = g.bx + hlLead[1] + cyW[depthCyc.last.$2]! + hlTail[1];
  final sa = g.bx + (h1x1 - g.bx) * 0.42, sb = h1x1 + 4 * g.u, sy = hw[1].y + 15 * g.u;
  final sw = DepthCubic((sa, sy + 2 * g.u), (sa + (sb - sa) * 0.3, sy + 9 * g.u), (sb - (sb - sa) * 0.35, sy - 1 * g.u), (sb, sy - 7 * g.u));
  // 04: the question, and "meaning"
  final qt = _tp(TextSpan(text: depthQuery, style: ty.q));
  final qx0 = _L.qx + 1 + _L.qPad + _L.qIcon + 10;
  final q = (x0: qx0, w: qt.width, y: _L.qy + _L.qh / 2 + _L.qFs * 0.3);
  score.q = (qx0 + qt.width + 6 * g.u, _L.qy + _L.qh / 2);
  final mmLine = _tp(TextSpan(text: 'NoteLetter matches by ', style: ty.mm));
  final mean = _tp(TextSpan(text: 'meaning', style: ty.mm));
  final mbase = _L.mmy + _base(mmLine);
  final ux0 = _L.mmx + mmLine.width - 2, ux1 = _L.mmx + mmLine.width + mean.width + 3;
  final ul = DepthCubic((ux0, mbase + 5 * g.u), (ux0 + (ux1 - ux0) * 0.35, mbase + 8 * g.u), (ux1 - (ux1 - ux0) * 0.3, mbase + 5 * g.u), (ux1, mbase + 2 * g.u));
  // the answers
  final hitSizes = <Size>[];
  for (final h in depthHits) {
    final p = _tp(TextSpan(style: ty.hit, children: [TextSpan(text: h.pre), TextSpan(text: h.mk)]), maxWidth: _L.hitW - 30 - 2);
    hitSizes.add(Size(_L.hitW, 12 + _L.hkFs + 7 + p.height + 13 + 2));
  }
  // 02's passages in the air
  final slips = <String, Size>{};
  for (final id in depthPids) {
    final p = _tp(TextSpan(text: depthPasses[id]!.q, style: ty.slipP), maxWidth: _L.slipW - 20 - 4);
    slips[id] = Size(_L.slipW, 8 + 8.5 + 5 + p.height + 9 + 2);
  }
  // 05: the letter
  final secW = (_L.letW - 36 - _L.secGap) / 2;
  final secHs = <double>[];
  for (final s in depthSections) {
    final p = _tp(TextSpan(text: s.q, style: ty.sec), maxWidth: secW);
    secHs.add(8 + _L.slFs + (s.back == null ? 0 : _L.backGap + _L.backFs) + 5 + p.height);
  }
  final secH = math.max(math.max(secHs[0], secHs[1]), math.max(secHs[2], secHs[3]));
  final lt = _tp(TextSpan(text: 'Little and Often', style: ty.lt));
  const head = 16 + 26 + 9 + 1.5; // padding, seal row, its rule
  final kickerY = head + 11;
  final titleTop = kickerY + 8.5 + 4;
  final secY0 = titleTop + lt.height + 10;
  final letH = secY0 + 2 * secH + 10 + 14;
  final letTop = g.ltc.$2 - letH / 2;
  final title = DRow(_L.letX + 18, _L.letX + 18 + lt.width - 22 * 0.25, letTop + titleTop + _base(lt), lt.width);
  final catSizes = <Size>[];
  final cats = <({double x, double y, double w, double h})>[];
  for (var i = 0; i < 4; i++) {
    final x = _L.letX + 18 + (i % 2) * (secW + _L.secGap), y = letTop + secY0 + (i >> 1) * (secH + 10);
    final p = _tp(TextSpan(text: depthSections[i].q, style: ty.sec), maxWidth: secW);
    final back = depthSections[i].back == null ? 0 : _L.backGap + _L.backFs;
    // the card lands with its words on the section's: hairline, 14 in,
    // and the section's own 8 above its label
    final sz = Size(1 + 14 + secW + 13 + 1, 1 + 8 + _L.slFs + back + 5 + p.height + 10 + 1);
    catSizes.add(sz);
    cats.add((x: x - 15, y: y, w: sz.width, h: sz.height));
  }
  // 05: the inbox and the episode
  final icon = (_L.inbX + 14 + 13, _L.inbY + _L.inbHead + _L.rowH / 2);
  final b = _tp(TextSpan(text: 'NoteLetter', style: ty.rowB)), s = _tp(TextSpan(text: 'x', style: ty.rowS));
  final sn = _tp(TextSpan(text: 'x', style: ty.rowSn));
  final textTop = (_L.rowH - b.height - s.height - sn.height) / 2;
  final snipTop = textTop + b.height + s.height;
  final snipX = _L.inbX + 14 + 26 + 10;
  final snipY = _L.inbY + _L.inbHead + snipTop;
  final whole = '${depthAloud.join(' ')} unless it is reviewed.';
  final sp = _tp(TextSpan(text: whole, style: ty.rowSn));
  final snip = <(double, double, double)>[];
  var off = 0;
  for (final w in depthAloud) {
    final boxes = sp.getBoxesForSelection(TextSelection(baseOffset: off, extentOffset: off + w.length));
    final bx = boxes.first;
    snip.add((snipX + bx.left, snipY + bx.top, bx.right - bx.left));
    off += w.length + 1;
  }
  final base = snip.first.$2 + _base(sn) * 1.0;
  final epTop = _L.epY + 12 + _L.art + 12;
  final ep = (tx: _L.epX + 14, ty: epTop, tW: _L.epW - 28, tH: _L.trackH, aw: snip, base: base);
  final play = (_L.epX + 14 + _L.playD / 2, epTop + _L.trackH + 8 + _L.playD / 2);
  final epH = 12 + _L.art + 12 + _L.trackH + 8 + _L.playD + 12 + 2; // and its hairlines
  // the logo in 01's corner: the wordmark's last letter on the stage's right
  // margin (its trailing tracking left off), the middle of its capitals on
  // the eyebrow's
  final wl = room + wm.width, tr = fs * 0.8 * 0.12, cap = fs * 0.8 * 0.67;
  final lg = ((g.w - g.bx) - g.bx - (wl - tr) * lgS, g.ebMid - g.by - (rowBase - cap / 2) * lgS);
  final labW = {
    for (final sh in depthShk) sh: 7 + 6 + _tp(TextSpan(text: depthShelves[sh]!.n, style: ty.lab)).width,
  };
  final m = DepthM(
    fs: fs,
    lh: lh,
    room: room,
    qs: (fs * 0.86).roundToDouble(),
    r: rr,
    vw: verbW,
    vx: vx,
    title: title,
    icon: icon,
    sw: sw,
    ul: ul,
    sl: {for (final e in slips.entries) e.key: (e.value.width, e.value.height)},
    hits: [for (final h in hitSizes) (h.width, h.height)],
    ep: ep,
    cats: cats,
    q: q,
    play: play,
    hw: hw,
    lg: lg,
  );
  score.setM(m);
  final plan = score.sortPlan(vx, verbW[1], rr[2].y, (sh) => labW[sh]!);
  m.so = plan.so;
  m.soBack = plan.back;
  m.rd = score.readLine();
  m.ct = score.coverPlan(hw);
  return _Measure(
    m: m,
    room: room,
    rowBase: rowBase,
    lineH: lh * 1.19,
    rowW: rowW,
    byW: by,
    themW: them,
    verbW: verbW,
    cyW: cyW,
    hlLead: hlLead,
    hlTail: hlTail,
    lockW: room + wm.width,
    letH: letH,
    letTop: letTop,
    secY0: secY0,
    secH: secH,
    titleY: titleTop,
    titleW: lt.width,
    kickerY: kickerY,
    secHs: secHs,
    slips: slips,
    hitSizes: hitSizes,
    catSizes: catSizes,
    epH: epH,
    snip: snip,
    snipTop: snipTop,
    labW: labW,
  );
}

// ─── one frame ───────────────────────────────────────────────────────────────

/// What a frame works out once and every part reads: the score's time, the
/// field's place, each cover's pose, each point on screen, the quill.
class _Frame {
  final double t;
  final FieldC f;
  final List<CoverPose?> covers;
  final List<(double, double, double)> fp;
  final QuillPose quill;
  const _Frame(this.t, this.f, this.covers, this.fp, this.quill);
}

_Frame _frameAt(DepthScore s, double t) {
  final f = s.fc(t);
  return _Frame(
    t,
    f,
    [for (final o in s.items) s.coverAt(o, t)],
    [
      for (final pt in s.pts)
        () {
          final p = s.fieldAt(pt, t, f);
          return (p.$1, p.$2, p.$3);
        }(),
    ],
    s.quillPose(t),
  );
}

// ─── the plate ───────────────────────────────────────────────────────────────

/// Plate I in depth on a phone: the stage, its player and its caption.
/// [cta] is the landing's own way in; the film brings it in at its end.
class LandingDepth extends StatefulWidget {
  final Widget cta;
  final String fine;
  const LandingDepth({
    super.key,
    required this.cta,
    this.fine = 'Free to start · No card · Your library stays yours',
  });

  @override
  State<LandingDepth> createState() => _LandingDepthState();
}

class _LandingDepthState extends State<LandingDepth> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  final DepthScore _score = DepthScore(DepthGeo.tall);
  late final ValueNotifier<_Frame> _frame;
  final _sec = ValueNotifier<int>(0);
  final _clock = ValueNotifier<double>(0);
  _Measure? _m;
  Tokens? _mt;
  Widget? _cast;

  double _ft = 0;
  bool _playing = true;
  bool _visible = true;
  bool _scrubbing = false;
  bool _ready = false;
  int _chapter = 0;
  Duration? _last;
  ScrollableState? _scrollable;
  ScrollPosition? _pos;

  DepthGeo get _g => _score.g;
  double get _total => _score.total;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final t = Tokens.of(context);
    if (_m == null || !identical(t, _mt)) {
      _m = _measure(_score, _Type(t, _g));
      _mt = t;
      _cast = null;
    }
    if (!_ready) {
      _ready = true;
      // Reduced motion opens paused on 06's still: the line in color, the
      // headline signed and the way in. Play is the viewer's choice.
      if (MediaQuery.disableAnimationsOf(context)) {
        _playing = false;
        _ft = _total - 0.01;
      }
      _frame = ValueNotifier(_frameAt(_score, _score.scoreT(_ft)));
      _chapter = _score.chapterAt(_ft);
      _clock.value = _ft;
    }
    _scrollable = Scrollable.maybeOf(context);
    final pos = _scrollable?.position;
    if (pos != _pos) {
      _pos?.removeListener(_see);
      _pos = pos;
      _pos?.addListener(_see);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _see());
    _run();
  }

  @override
  void dispose() {
    _pos?.removeListener(_see);
    _ticker.dispose();
    _frame.dispose();
    _sec.dispose();
    _clock.dispose();
    super.dispose();
  }

  /// The clock: runs only while playing, seen and not being scrubbed.
  void _run() {
    final go = _playing && _visible && !_scrubbing;
    if (go && !_ticker.isActive) {
      _last = null;
      _ticker.start();
    } else if (!go && _ticker.isActive) {
      _ticker.stop();
    }
  }

  void _tick(Duration elapsed) {
    final last = _last;
    _last = elapsed;
    if (last == null) return;
    _ft += math.min(0.1, (elapsed - last).inMicroseconds / 1e6);
    if (_ft > _total + _hold) _ft = 0;
    _paint();
  }

  void _paint() {
    final ft = math.min(_ft, _total);
    _frame.value = _frameAt(_score, _score.scoreT(ft));
    _clock.value = ft;
    final s = ft.floor();
    if (s != _sec.value) _sec.value = s;
    final ch = _score.chapterAt(ft);
    if (ch != _chapter && mounted) setState(() => _chapter = ch);
  }

  void _seek(double t) {
    _ft = t.clamp(0, _total - 0.01);
    _paint();
  }

  void _goChapter(int i) => _seek(_playing ? _score.chapters[i].at : _score.chapters[i].key);

  void _toggle() {
    if (!_playing && _ft >= _total - 0.02) _seek(0);
    setState(() => _playing = !_playing);
    _run();
  }

  /// Off screen, the film holds its place and costs nothing.
  void _see() {
    if (!mounted) return;
    final box = context.findRenderObject();
    final vp = _scrollable?.context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return;
    var seen = true;
    if (vp is RenderBox && vp.attached && vp.hasSize) {
      final r = box.localToGlobal(Offset.zero) & box.size;
      final v = vp.localToGlobal(Offset.zero) & vp.size;
      final i = r.intersect(v);
      seen = i.width > 0 && i.height > 0 && (i.width * i.height) / (r.width * r.height) >= .04;
    }
    if (seen != _visible) {
      _visible = seen;
      _run();
    }
  }

  /// Scrub to the player's time [ft] — a widget test's handle on the film.
  @visibleForTesting
  void seekTo(double ft) => _seek(ft);

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final m = _m!;
    final cast = _cast ??= MediaQuery.withNoTextScaling(
      child: _Cast(score: _score, m: m, ty: _Type(t, _g), frame: _frame),
    );
    return Semantics(
      container: true,
      label: 'Your notes, forgotten and brought back: a film in six chapters',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(builder: (context, box) {
            final scale = box.maxWidth / _g.w;
            return SizedBox(
              height: _g.h * scale,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: t.bg,
                  border: Border.symmetric(horizontal: BorderSide(color: t.border)),
                ),
                child: ClipRect(
                  child: Stack(
                    children: [
                      Positioned.fill(child: KitGround(grain: false, child: const SizedBox.expand())),
                      Positioned(
                        left: 0,
                        top: 0,
                        child: IgnorePointer(
                          child: ExcludeSemantics(
                            child: Transform.scale(scale: scale, alignment: Alignment.topLeft, child: cast),
                          ),
                        ),
                      ),
                      _wayIn(t, scale),
                    ],
                  ),
                ),
              ),
            );
          }),
          const SizedBox(height: 14),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 18), child: _controls(t)),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 6, 18, 0),
            child: LayoutBuilder(builder: (context, box) {
              // the tallest caption's height, so the page never jumps
              final style = _serif(15, t.fgLede, height: 23 / 15, italic: true);
              final scaler = MediaQuery.textScalerOf(context);
              var h = 0.0;
              for (final c in _score.chapters) {
                final p = TextPainter(text: TextSpan(text: c.caption, style: style), textDirection: TextDirection.ltr, textScaler: scaler)
                  ..layout(maxWidth: box.maxWidth);
                h = math.max(h, p.height);
                p.dispose();
              }
              return SizedBox(
                height: h,
                child: Text(_score.chapters[_chapter].caption, style: style),
              );
            }),
          ),
        ],
      ),
    );
  }

  /// The way in: a real button at its own size over the stage, with its fine
  /// print. It cannot be reached until the film brings it in.
  Widget _wayIn(Tokens t, double scale) {
    final g = _g;
    final top = (g.by + 2 * g.lh + _L.ctaGap) * scale;
    return Positioned(
      left: g.bx * scale,
      top: top,
      right: g.bx * scale,
      child: ValueListenableBuilder<_Frame>(
        valueListenable: _frame,
        builder: (context, f, child) {
          final e = _score.e, a = dSG[1] + 0.3, tt = f.t;
          final c = e.quill(seg(tt, a, a + 0.6)), fi = e.quill(seg(tt, a + 0.25, a + 0.85));
          final oc = seg(tt, a, a + 0.4), of = seg(tt, a + 0.25, a + 0.65);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _reach(oc, Transform.translate(offset: Offset(0, (1 - c) * 14), child: widget.cta)),
              const SizedBox(height: 12),
              _reach(
                of,
                Transform.translate(
                  offset: Offset(0, (1 - fi) * 10),
                  child: Text(widget.fine, style: _mono(10.5, .04, t.fgSubtle, height: 1.5, w: FontWeight.w400)),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// Hidden, a part is not in the tab order and cannot be pressed.
  Widget _reach(double o, Widget child) {
    final v = o <= 0.002 ? 0.0 : clamp01(o);
    return Visibility(
      visible: v > 0,
      maintainSize: true,
      maintainAnimation: true,
      maintainState: true,
      child: Opacity(opacity: v, child: child),
    );
  }

  // ── the player ──

  Widget _controls(Tokens t) {
    final ch = _score.chapters;
    final tcStyle = _mono(10.5, .08, t.fgMuted, height: 24 / 10.5, w: FontWeight.w400)
        .copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
    final tcText = '00:00 / ${reelTimecode(_total)}';
    final tcW = _tp(TextSpan(text: tcText, style: tcStyle)).width;
    final play = Semantics(
      container: true,
      button: true,
      label: _playing ? 'Pause the film' : 'Play the film',
      excludeSemantics: true,
      child: GestureDetector(
        key: const ValueKey('depth-play'),
        behavior: HitTestBehavior.opaque,
        onTap: _toggle,
        child: Container(
          width: 34,
          height: 34,
          decoration: ShapeDecoration(
            color: t.surface,
            shape: CircleBorder(side: BorderSide(color: t.borderStrong)),
          ),
          child: Center(
            child: CustomPaint(size: const Size(14, 14), painter: _GlyphPainter(_playing ? 1 : 0, t.fg)),
          ),
        ),
      ),
    );
    final track = LayoutBuilder(builder: (context, box) {
      void from(double dx) => _seek(_seekAt(dx, box.maxWidth));
      return ValueListenableBuilder<int>(
        valueListenable: _sec,
        builder: (context, _, child) {
          final c = ch[_score.chapterAt(_ft)];
          return Semantics(
            container: true,
            slider: true,
            label: 'Film position',
            value: '${reelTimecode(_ft)}, chapter ${c.n}, ${c.name}',
            increasedValue: reelTimecode(math.min(_total - .01, _ft + 1)),
            decreasedValue: reelTimecode(math.max(0, _ft - 1)),
            onIncrease: () => _seek(_ft + 1),
            onDecrease: () => _seek(_ft - 1),
            child: child,
          );
        },
        child: GestureDetector(
          key: const ValueKey('depth-track'),
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => from(d.localPosition.dx),
          onHorizontalDragStart: (d) {
            _scrubbing = true;
            _run();
            from(d.localPosition.dx);
          },
          onHorizontalDragUpdate: (d) => from(d.localPosition.dx),
          onHorizontalDragEnd: (_) {
            _scrubbing = false;
            _run();
          },
          onHorizontalDragCancel: () {
            _scrubbing = false;
            _run();
          },
          child: SizedBox(
            height: 26,
            child: CustomPaint(
              painter: _TrackPainter(_segs, _clock, t.borderStrong, t.accent),
              size: Size.infinite,
            ),
          ),
        ),
      );
    });
    final chStyle = _mono(10.5, .1, t.fgMuted, height: 24 / 10.5);
    final chapters = Row(
      children: [
        for (var i = 0; i < ch.length; i++) ...[
          if (i > 0) const SizedBox(width: 4),
          Expanded(
            flex: ((_endOf(i) - ch[i].at) * 10).round(),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Semantics(
                container: true,
                button: true,
                selected: i == _chapter,
                label: 'Chapter ${ch[i].n}, ${ch[i].name}',
                excludeSemantics: true,
                child: GestureDetector(
                  key: ValueKey('depth-ch-$i'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _goChapter(i),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(ch[i].n, style: chStyle.copyWith(color: i == _chapter ? t.accentText : t.fgMuted)),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [
          play,
          const SizedBox(width: 10),
          Expanded(child: track),
          const SizedBox(width: 10),
          SizedBox(
            width: tcW,
            child: ValueListenableBuilder<int>(
              valueListenable: _sec,
              builder: (context, _, _) => Text('${reelTimecode(_ft)} / ${reelTimecode(_total)}', style: tcStyle, softWrap: false),
            ),
          ),
        ]),
        const SizedBox(height: 2),
        Row(children: [const SizedBox(width: 44), Expanded(child: chapters), SizedBox(width: 10 + tcW)]),
      ],
    );
  }

  double _endOf(int i) => i + 1 < _score.chapters.length ? _score.chapters[i + 1].at : _total;

  static const double _gap = 4;

  List<({double left, double width, double at, double end})> _segs(double width) {
    final ch = _score.chapters, n = ch.length;
    final w = width - _gap * (n - 1);
    var x = 0.0;
    return [
      for (var i = 0; i < n; i++)
        () {
          final sw = w * (_endOf(i) - ch[i].at) / _total;
          final s = (left: x, width: sw, at: ch[i].at, end: _endOf(i));
          x += sw + _gap;
          return s;
        }(),
    ];
  }

  double _seekAt(double dx, double width) {
    final segs = _segs(width);
    var i = segs.indexWhere((s) => dx < s.left + s.width);
    if (i < 0) i = segs.length - 1;
    final r = segs[i];
    return math.min(_total - 0.01, r.at + clamp01((dx - r.left) / r.width) * (r.end - r.at));
  }
}

class _TrackPainter extends CustomPainter {
  final List<({double left, double width, double at, double end})> Function(double) segs;
  final ValueListenable<double> clock;
  final Color rest, fill;
  _TrackPainter(this.segs, this.clock, this.rest, this.fill) : super(repaint: clock);

  @override
  void paint(Canvas canvas, Size size) {
    final y = (size.height - 3) / 2;
    for (final s in segs(size.width)) {
      final r = RRect.fromRectAndRadius(Rect.fromLTWH(s.left, y, s.width, 3), const Radius.circular(2));
      canvas.drawRRect(r, Paint()..color = rest);
      final p = clamp01((clock.value - s.at) / (s.end - s.at));
      if (p > 0) {
        canvas.save();
        canvas.clipRRect(r);
        canvas.drawRect(Rect.fromLTWH(s.left, y, s.width * p, 3), Paint()..color = fill);
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(_TrackPainter old) => old.rest != rest || old.fill != fill || old.clock != clock;
}

/// Play (0) or pause (1), on a 24 grid.
class _GlyphPainter extends CustomPainter {
  final int which;
  final Color c;
  const _GlyphPainter(this.which, this.c);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    final p = Paint()..color = c;
    if (which == 0) {
      canvas.drawPath(Path()..moveTo(7, 4.5)..lineTo(7, 19.5)..lineTo(19.5, 12)..close(), p);
    } else {
      canvas.drawRRect(RRect.fromLTRBR(6, 4.5, 10, 19.5, const Radius.circular(1)), p);
      canvas.drawRRect(RRect.fromLTRBR(14, 4.5, 18, 19.5, const Radius.circular(1)), p);
    }
  }

  @override
  bool shouldRepaint(_GlyphPainter old) => old.which != which || old.c != c;
}

// ─── the cast ────────────────────────────────────────────────────────────────

/// A part that moves: its child built once, its place and its opacity a
/// function of the frame.
class _Move extends StatelessWidget {
  final ValueListenable<_Frame> frame;
  final (Matrix4, double) Function(_Frame f) at;
  final Widget child;
  const _Move({required this.frame, required this.at, required this.child});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<_Frame>(
        valueListenable: frame,
        builder: (context, f, child) {
          final (m, o) = at(f);
          final v = o <= 0.003 ? 0.0 : clamp01(o);
          return Opacity(opacity: v, child: v == 0 ? const SizedBox.shrink() : Transform(transform: m, child: child));
        },
        child: child,
      );
}

Matrix4 _tr(double x, double y, [double s = 1]) => Matrix4.identity()
  ..translateByDouble(x, y, 0, 1)
  ..scaleByDouble(s, s, 1, 1);

/// Scale [s] about ([ox], [oy]) of the part, then move it by ([x], [y]).
Matrix4 _trAbout(double x, double y, double s, double ox, double oy) => Matrix4.identity()
  ..translateByDouble(x + ox, y + oy, 0, 1)
  ..scaleByDouble(s, s, 1, 1)
  ..translateByDouble(-ox, -oy, 0, 1);

/// A clip that opens from the left: [right] px are hidden at the right edge,
/// with [pad] of room above and below for ascenders and descenders.
class _OpenClip extends CustomClipper<Rect> {
  final double right, left;
  static const double pad = 0.4;
  const _OpenClip(this.right, {this.left = 4});

  @override
  Rect getClip(Size s) =>
      Rect.fromLTRB(-left, -s.height * pad, math.max(-left, s.width - right), s.height * (1 + pad));

  @override
  bool shouldReclip(_OpenClip old) => old.right != right || old.left != left;
}

class _Cast extends StatelessWidget {
  final DepthScore score;
  final _Measure m;
  final _Type ty;
  final ValueNotifier<_Frame> frame;
  const _Cast({required this.score, required this.m, required this.ty, required this.frame});

  DepthGeo get g => score.g;
  DepthEase get e => score.e;
  double get u => g.u;
  Tokens get t => ty.t;

  @override
  Widget build(BuildContext context) {
    final mm = m.m;
    return SizedBox(
      width: g.w,
      height: g.h,
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          // 01's line, 02's reading and 06's last shot: the covers in depth
          Positioned.fill(child: _Covers(score: score, frame: frame, t: t, ty: ty)),
          // the field
          Positioned.fill(
            child: RepaintBoundary(child: CustomPaint(painter: _FieldPainter(score, frame, t))),
          ),
          for (var n = 0; n < depthPids.length; n++) _slip(n),
          for (final sh in depthShk) _label(sh),
          for (var i = 0; i < 3; i++) _hit(i),
          _query(),
          _mm(),
          _letter(),
          _inbox(),
          _inc(false),
          _inc(true),
          _episode(),
          _envelope(),
          for (var i = 0; i < 4; i++) _cat(i),
          for (var i = 0; i < depthAloud.length; i++) _aloud(i),
          Positioned.fill(child: CustomPaint(painter: _StrokePainter(score, m, frame, t))),
          for (var i = 0; i < depthCh.length; i++) _eyebrow(i),
          _answer(),
          for (var j = 0; j < depthProblem.length; j++) _problem(j),
          for (var r = 0; r < 2; r++) _headline(r),
          _footLock(),
          _flyingLogo(),
          _quill(mm),
        ],
      ),
    );
  }

  Widget _at(Widget child) => Positioned(left: 0, top: 0, child: child);

  // ── the board ──

  Widget _eyebrow(int i) {
    final c = depthCh[i], chs = score.chapterTimes;
    return _at(_Move(
      frame: frame,
      at: (f) {
        final a = chs[i] + 0.05, nx = i + 1 < chs.length ? chs[i + 1] : 1e9;
        final inn = e.quill(seg(f.t, a, a + 0.6)), out = e.inOut(seg(f.t, nx, nx + 0.35));
        return (_tr(g.bx, g.ebMid - _L.ebSize / 2 + (1 - inn) * 14 * u - out * 8 * u), e.out(seg(f.t, a, a + 0.4)) * (1 - out));
      },
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Text(c.n, style: ty.ebN),
        const SizedBox(width: _L.ebGap),
        Container(width: _L.ebRule, height: 1, color: t.border),
        const SizedBox(width: _L.ebGap),
        Text(c.name.toUpperCase(), style: ty.eb),
      ]),
    ));
  }

  /// The logo: its quill in the room before the wordmark, on the board's
  /// baseline ([size] the board's type, [room] the room's width).
  Widget _lockup(double size, double room, {double? mark}) {
    final s = (mark ?? size) / 50;
    final wm = _tp(_wordmark(size * 0.8, t.fg));
    final row = _tp(TextSpan(text: 'x', style: _serif(size, t.fg, height: g.lh / g.fs)));
    final base = size == g.fs ? m.rowBase : _base(row);
    final h = mark == null ? m.lineH : base + 8;
    return SizedBox(
      width: room + wm.width,
      height: h,
      child: Stack(clipBehavior: Clip.none, children: [
        Positioned(
          left: 2.6 * s,
          top: base + 3.6 * s - 40.4 * s,
          child: KitQuill(size: 40.4 * s, color: t.fg),
        ),
        Positioned(
          left: room,
          top: base - _base(wm),
          child: Text.rich(_wordmark(size * 0.8, t.fg), softWrap: false),
        ),
      ]),
    );
  }

  /// A line of the board, clipped to its line box (`.df-ln`).
  Widget _line(Widget child, double w) => SizedBox(
        width: w + 0.3 * g.fs,
        height: m.lineH,
        child: ClipRect(child: OverflowBox(alignment: Alignment.topLeft, maxWidth: double.infinity, maxHeight: double.infinity, child: child)),
      );

  Widget _answer() {
    final rowStyle = [ty.board, ty.boardAcc, ty.board];
    return _at(SizedBox(
      width: g.w,
      height: g.by + 3 * g.lh + 20,
      child: Stack(clipBehavior: Clip.none, children: [
        for (var r = 0; r < 3; r++)
          Positioned(
            left: g.bx,
            top: g.by + r * g.lh,
            child: ValueListenableBuilder<_Frame>(
              valueListenable: frame,
              builder: (context, f, child) {
                final tt = f.t, sk = e.inOut(seg(tt, dB6 + r * 0.08, dB6 + r * 0.08 + 0.55));
                final dy = sk * g.lh * 0.82;
                if (r == 0) {
                  // the logo: here once it has landed from 01's corner
                  final o = (tt >= lgFly.$2 ? 1.0 : 0.0) * (1 - sk);
                  return Opacity(opacity: o, child: o == 0 ? const SizedBox.shrink() : Transform.translate(offset: Offset(0, dy), child: child));
                }
                final p = e.glide(seg(tt, dRows[r].$2, dRows[r].$3)), w = m.rowW[r];
                final o = (p > 0 ? 1.0 : 0.0) * (1 - sk);
                if (o == 0) return const SizedBox.shrink();
                final inner = r == 2 ? _verbRow(f) : Text('brings them back', style: rowStyle[r], softWrap: false);
                return Opacity(
                  opacity: o,
                  child: Transform.translate(
                    offset: Offset(0, dy),
                    child: _line(ClipRect(clipper: _OpenClip(w * (1 - p)), child: SizedBox(width: w, height: m.lineH, child: inner)), w),
                  ),
                );
              },
              child: r == 0 ? _line(_lockup(g.fs, m.room), m.lockW) : null,
            ),
          ),
      ]),
    ));
  }

  /// "by [verb] them.": the quill takes the verb back and writes the next at
  /// each seam, and the box it stands in follows it.
  Widget _verbRow(_Frame f) {
    final tt = f.t;
    final kk = dSeams.indexWhere((s) => tt >= s && tt < s + 1.2);
    var k = 0;
    while (k < 3 && tt >= dSeams[k] + 0.7) {
      k++;
    }
    var txt = depthVerbs[k];
    var clipR = 0.0, wd = m.verbW[k];
    if (kk >= 0) {
      final r = tt - dSeams[kk], wo = m.verbW[kk], wn = m.verbW[kk + 1];
      if (r < 0.7) {
        txt = depthVerbs[kk];
        clipR = wo * e.glide(seg(r, 0.3, 0.6));
        wd = lerp(wo, wn, e.glide(seg(r, 0.55, 0.75)));
      } else {
        txt = depthVerbs[kk + 1];
        clipR = wn * (1 - e.glide(seg(r, 0.7, 1.15)));
        wd = wn;
      }
    }
    return Stack(clipBehavior: Clip.none, children: [
      Positioned(left: 0, top: 0, child: Text('by ', style: ty.board, softWrap: false)),
      Positioned(
        left: m.byW,
        top: 0,
        child: ClipRect(
          clipper: _OpenClip(clipR, left: 6),
          child: SizedBox(width: m.verbW.reduce(math.max), height: m.lineH, child: Text(txt, style: ty.verb, softWrap: false)),
        ),
      ),
      Positioned(left: m.byW + wd, top: 0, child: Text(' them.', style: ty.board, softWrap: false)),
    ]);
  }

  Widget _problem(int j) {
    final (text, top, acc) = depthProblem[j];
    const pl = [0.35, 0.62, 9.15, 10.3];
    final w = _tp(TextSpan(text: text, style: acc ? ty.boardAcc : ty.board)).width;
    return Positioned(
      left: g.bx,
      top: g.by + top * g.lh,
      child: _line(
        _Move(
          frame: frame,
          at: (f) {
            final t1 = f.t + dO, a = pl[j];
            var dy = (1 - e.quill(seg(t1, a, a + 0.9))) * g.lh * 0.82;
            final rise = e.out(seg(t1, a, a + 0.5));
            final sk = e.inOut(seg(t1, 12.8 + 0.06 * j, 13.3 + 0.06 * j));
            if (sk > 0) dy = sk * g.lh * 0.82;
            final o = rise * (j < 2 ? lerp(1, 0.3, e.inOut(seg(t1, 8.9, 9.55))) : 1) * (1 - sk);
            return (_tr(0, dy), o);
          },
          child: Text(text, style: acc ? ty.boardAcc : ty.board, softWrap: false),
        ),
        w,
      ),
    );
  }

  Widget _flyingLogo() => Positioned(
        left: g.bx,
        top: g.by,
        child: _Move(
          frame: frame,
          at: (f) {
            final lg = m.m.lg, t1 = f.t + dO;
            if (f.t >= lgFly.$2) return (Matrix4.identity(), 0);
            final inn = seg(t1, lgIn, lgIn + 0.5), fe = e.glide(seg(f.t, lgFly.$1, lgFly.$2));
            final y0 = lg.$2 + (1 - e.quill(seg(t1, lgIn, lgIn + 0.7))) * 8 * u;
            final x = lerp(lg.$1, 0, fe), y = lerp(y0, 0, fe) + math.sin(math.pi * fe) * 46 * u;
            return (_tr(x, y, lerp(lgS, 1, fe)), e.out(inn));
          },
          child: _lockup(g.fs, m.room),
        ),
      );

  Widget _headline(int r) {
    return Positioned(
      left: g.bx,
      top: g.by + r * g.lh,
      child: ValueListenableBuilder<_Frame>(
        valueListenable: frame,
        builder: (context, f, _) {
          final tt = f.t, p = e.glide(seg(tt, dHW[r].$1, dHW[r].$2));
          if (p <= 0) return const SizedBox.shrink();
          final st = r == 0 ? ty.board : ty.boardAcc;
          var k = 0;
          for (var j = 1; j < depthCyc.length; j++) {
            if (tt >= dLC[j] - 0.3) k = j;
          }
          String w(int i) => r == 0 ? depthCyc[i].$1 : depthCyc[i].$2;
          final cur = w(k), prev = k > 0 ? w(k - 1) : cur, ch = prev != cur, lc = dLC[k];
          final words = <Widget>[];
          for (final x in {for (final c in depthCyc) r == 0 ? c.$1 : c.$2}) {
            var y = 0.0, o = 0.0;
            if (x == cur) {
              if (ch) {
                y = (1 - e.quill(seg(tt, lc - 0.22, lc + 0.2))) * 0.7 * g.lh;
                o = e.out(seg(tt, lc - 0.22, lc + 0.05));
              } else {
                o = 1;
              }
            } else if (ch && x == prev) {
              final uu = e.inOut(seg(tt, lc - 0.3, lc - 0.05));
              y = -uu * 0.55 * g.lh;
              o = 1 - uu;
            }
            if (o <= 0.003) continue;
            words.add(Positioned(
              left: m.hlLead[r],
              top: y,
              child: Opacity(opacity: clamp01(o), child: Text(x, style: st, softWrap: false)),
            ));
          }
          final cw = ch ? lerp(m.cyW[prev]!, m.cyW[cur]!, e.inOut(seg(tt, lc - 0.3, lc + 0.05))) : m.cyW[cur]!;
          final whole = m.hlLead[r] + m.cyW[depthCyc.last.$1]!.clamp(0, 999) + 200;
          final shown = m.hlLead[r] + m.cyW[w(0)]! + m.hlTail[r];
          return SizedBox(
            width: whole,
            height: m.lineH,
            child: ClipRect(
              clipper: _OpenClip(p < 1 ? whole - shown * p : 0),
              child: Stack(clipBehavior: Clip.none, children: [
                Positioned(left: 0, top: 0, child: Text(r == 0 ? 'Your ' : 'to be re-', style: st, softWrap: false)),
                ...words,
                Positioned(left: m.hlLead[r] + cw, top: 0, child: Text(r == 0 ? ' deserve' : '.', style: st, softWrap: false)),
              ]),
            ),
          );
        },
      ),
    );
  }

  Widget _footLock() {
    final room = 2 * _L.lockFs;
    return Positioned(
      left: g.lkl,
      top: g.lkt,
      child: _Move(
        frame: frame,
        at: (f) {
          final p = seg(f.t, dB6 + 0.75, dB6 + 1.55);
          return (_tr(0, (1 - e.quill(p)) * _L.lockFs * 0.82), e.out(seg(f.t, dB6 + 0.75, dB6 + 1.25)));
        },
        child: _lockup(_L.lockFs / 0.8, room, mark: g.fs),
      ),
    );
  }

  // ── the quill ──

  Widget _quill(DepthM mm) {
    final qs = mm.qs;
    return _at(ValueListenableBuilder<_Frame>(
      valueListenable: frame,
      builder: (context, f, _) {
        final q = f.quill;
        final o = q.o ?? 1;
        if (o <= 0.003) return const SizedBox.shrink();
        final c = q.c;
        final color = c >= 1 ? t.accentFg : (c > 0 ? Color.lerp(t.fg, t.accentFg, c)! : t.fg);
        final m4 = Matrix4.identity()
          ..translateByDouble(q.x - qs * 0.04, q.y - qs * 0.96, 0, 1)
          ..translateByDouble(qs * 0.04, qs * 0.96, 0, 1)
          ..rotateZ(q.r * math.pi / 180)
          ..scaleByDouble(q.s, q.s, 1, 1)
          ..translateByDouble(-qs * 0.04, -qs * 0.96, 0, 1);
        return Opacity(opacity: clamp01(o), child: Transform(transform: m4, child: KitQuill(size: qs, color: color)));
      },
    ));
  }

  // ── 02, 03: the passages in the air, the shelves' names ──

  Widget _slip(int n) {
    final id = depthPids[n], pass = depthPasses[id]!, sz = m.slips[id]!;
    final src = score.items.firstWhere((o) => o.src && o.o.ps.contains(id));
    final tl = src.c1 + 0.16 + 0.12 * src.o.ps.indexOf(id);
    final from = score.coverScreen(src, tl) ?? (m.m.rd.cx, m.m.rd.cy, m.m.rd.k);
    final pt = score.pid[id]!;
    return _at(_Move(
      frame: frame,
      at: (f) {
        final tt = f.t;
        if (tt < tl || tt > 13.4) return (Matrix4.identity(), 0);
        final p = f.fp[pt.id], fr = seg(tt, tl, tl + 1), ee = e.toss(fr);
        final uu = e.inOut(seg(tt, 12.3 + 0.05 * n, 12.9 + 0.05 * n));
        final x = lerp(from.$1, p.$1, ee), y = lerp(from.$2 + 18 * u, p.$2, ee) - math.sin(math.pi * fr) * 40 * u;
        final s = lerp(0.55 * from.$3, p.$3, ee) * (1 - 0.92 * uu);
        return (_tr(x - sz.width * s / 2, y - sz.height * s / 2, s), seg(fr, 0, 0.12) * (1 - uu));
      },
      child: _card(
        sh: pass.s,
        width: sz.width,
        pad: const EdgeInsets.fromLTRB(10, 8, 10, 9),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(pass.lab.toUpperCase(), style: ty.slipB, softWrap: false),
          const SizedBox(height: 5),
          Text(pass.q, style: ty.slipP),
        ]),
      ),
    ));
  }

  /// A slip: surface, hairline, the shelf's color down its left edge.
  Widget _card({required String sh, required double width, required EdgeInsets pad, required Widget child}) => Container(
        width: width,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: t.surface,
          borderRadius: AppRadius.xsR,
          border: Border.all(color: t.border),
          boxShadow: t.shadowLift,
        ),
        child: Stack(children: [
          Padding(padding: pad, child: child),
          Positioned(left: 0, top: 0, bottom: 0, width: 3, child: ColoredBox(color: _shelf(t, sh))),
        ]),
      );

  Widget _label(String sh) {
    final w = m.labW[sh]!;
    return _at(ValueListenableBuilder<_Frame>(
      valueListenable: frame,
      builder: (context, f, child) {
        final x = m.m.so.firstWhere((s) => s.sh == sh), tt = f.t;
        final on = f.f.a * (tt < dB6 ? 1 : 0), o = (tt >= x.h1 ? 1.0 : 0.0) * on;
        if (o <= 0.003) return const SizedBox.shrink();
        final p = e.glide(seg(tt, x.h1, x.w1)), l = score.labAt(sh, tt, f.f);
        final fogP = 1 - math.exp(-math.max(0, -l.wz) / (1500 * u)), lit = score.litOf(tt, l.cx, l.cy, sh);
        return Opacity(
          opacity: clamp01(o * f.f.dim * (1 - 0.7 * fogP) * lit.o),
          child: Transform.translate(
            offset: Offset(l.x, l.y),
            child: ClipRect(clipper: _OpenClip(p < 1 ? (1 - p) * w : 0), child: child),
          ),
        );
      },
      child: SizedBox(
        width: w + 2,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 7, height: 7, color: _shelf(t, sh)),
          const SizedBox(width: 6),
          Text(depthShelves[sh]!.n, style: ty.lab, softWrap: false),
        ]),
      ),
    ));
  }

  // ── 04: the question, the answers, why none of them needs your words ──

  Widget _query() {
    final q = m.m.q;
    return _at(ValueListenableBuilder<_Frame>(
      valueListenable: frame,
      builder: (context, f, child) {
        final tt = f.t, dn = e.inOut(seg(tt, 25.1, 25.6)), up = e.quill(seg(tt, 17.6, 18.2));
        final o = seg(tt, 17.6, 18.0) * (1 - dn);
        if (o <= 0.003) return const SizedBox.shrink();
        final qp = e.glide(seg(tt, dQW.$1, dQW.$2));
        final caret = tt > dQW.$2 && tt < dPK[0];
        return Opacity(
          opacity: clamp01(o),
          child: Transform.translate(
            offset: Offset(_L.qx, _L.qy + (1 - up) * 24 * u + dn * 18 * u),
            child: Container(
              width: _L.qw,
              height: _L.qh,
              padding: const EdgeInsets.symmetric(horizontal: _L.qPad),
              decoration: BoxDecoration(
                color: t.surface,
                border: Border.all(color: t.border),
                borderRadius: AppRadius.lgR,
                boxShadow: t.shadowLift,
              ),
              child: Row(children: [
                CustomPaint(size: const Size(_L.qIcon, _L.qIcon), painter: _SearchPainter(t.fgSubtle)),
                const SizedBox(width: 10),
                Expanded(
                  child: Stack(clipBehavior: Clip.none, alignment: Alignment.centerLeft, children: [
                    if (qp > 0)
                      ClipRect(
                        clipper: _OpenClip(qp < 1 ? (1 - qp) * q.w : 0),
                        child: Text(depthQuery, style: ty.q, softWrap: false, overflow: TextOverflow.visible),
                      ),
                    if (caret) Positioned(left: q.w + 2, child: Container(width: 2, height: 20, color: t.accent)),
                  ]),
                ),
              ]),
            ),
          ),
        );
      },
    ));
  }

  Widget _hit(int i) {
    final h = depthHits[i], sz = m.hitSizes[i];
    return _at(_Move(
      frame: frame,
      at: (f) {
        if (f.t < dEX[0] - 0.05 || f.t > 26.2) return (Matrix4.identity(), 0);
        final b = score.hitBox(i, f.t);
        if (b.v <= 0.002) return (Matrix4.identity(), 0);
        return (_tr(b.x, b.y, b.s), seg(b.v, 0, 0.25));
      },
      child: Container(
        width: sz.width,
        padding: const EdgeInsets.fromLTRB(15, 12, 15, 13),
        decoration: BoxDecoration(
          color: t.surface,
          border: Border.all(color: t.border),
          borderRadius: AppRadius.lgR,
          boxShadow: t.shadowLift,
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            Container(width: 6, height: 6, decoration: BoxDecoration(color: _shelf(t, depthPasses[h.pid]!.s), shape: BoxShape.circle)),
            const SizedBox(width: 7),
            Flexible(child: Text(h.hk.toUpperCase(), style: ty.hk, softWrap: false, overflow: TextOverflow.ellipsis)),
          ]),
          const SizedBox(height: 7),
          Text.rich(TextSpan(style: ty.hit, children: [
            TextSpan(text: h.pre),
            TextSpan(text: h.mk, style: TextStyle(backgroundColor: t.accentSoft)),
          ])),
        ]),
      ),
    ));
  }

  Widget _mm() => _at(_Move(
        frame: frame,
        at: (f) {
          final tt = f.t, dn = e.inOut(seg(tt, 25.1, 25.6));
          return (
            _tr(_L.mmx, _L.mmy + (1 - e.quill(seg(tt, 23.1, 23.7))) * 14 * u + dn * 18 * u),
            seg(tt, 23.1, 23.5) * (1 - dn),
          );
        },
        child: Text.rich(
          TextSpan(style: ty.mm, children: [
            const TextSpan(text: 'NoteLetter matches by '),
            TextSpan(text: 'meaning', style: TextStyle(color: t.accentText)),
            const TextSpan(text: ', not by words,\nso it finds them even when the words are different.'),
          ]),
          softWrap: false,
        ),
      ));

  // ── 05: the letter, what is caught into it, the envelope, the inbox, the episode ──

  Widget _letter() {
    final secW = (_L.letW - 36 - _L.secGap) / 2;
    return _at(ValueListenableBuilder<_Frame>(
      valueListenable: frame,
      builder: (context, f, _) {
        final tt = f.t, up = e.quill(seg(tt, 25.8, 26.4)), pk = e.inOut(seg(tt, 31.5, 32.2));
        final o = seg(tt, 25.8, 26.2) * (1 - seg(tt, 31.85, 32.2));
        if (o <= 0.003) return const SizedBox.shrink();
        final tw = e.glide(seg(tt, 27.0, 27.8));
        return Opacity(
          opacity: clamp01(o),
          child: Transform(
            transform: _trAbout(_L.letX, m.letTop + (1 - up) * 30 * u, lerp(1, 0.42, pk), _L.letW / 2, m.letH / 2),
            child: Container(
              width: _L.letW,
              height: m.letH,
              decoration: BoxDecoration(
                color: t.surface,
                border: Border.all(color: t.border),
                borderRadius: AppRadius.mdR,
                boxShadow: t.shadowLift,
              ),
              child: Stack(clipBehavior: Clip.none, children: [
                Positioned(
                  left: 18,
                  right: 18,
                  top: 16,
                  child: Container(
                    height: 26 + 9 + 1.5,
                    padding: const EdgeInsets.only(bottom: 9),
                    decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.fg, width: 1.5))),
                    child: Row(children: [
                      Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(color: t.accentSoft, shape: BoxShape.circle),
                        alignment: Alignment.center,
                        child: KitQuill(size: 13, color: t.seal),
                      ),
                      const SizedBox(width: 8),
                      Text.rich(_wordmark(11, t.fg)),
                      const Spacer(),
                      Text('VOL. I · NO. 31 · MONDAY', style: ty.lf),
                    ]),
                  ),
                ),
                Positioned(
                  left: 18,
                  top: m.kickerY,
                  child: Opacity(opacity: e.out(seg(tt, 27.7, 28.1)), child: Text('FOUR PASSAGES · TWO RETURNING', style: ty.lk)),
                ),
                Positioned(
                  left: 18,
                  top: m.titleY,
                  child: ClipRect(
                    clipper: _OpenClip(tw < 1 ? (1 - tw) * m.titleW : 0),
                    child: Text.rich(TextSpan(style: ty.lt, children: [
                      const TextSpan(text: 'Little and '),
                      TextSpan(text: 'Often', style: TextStyle(color: t.accent, fontStyle: FontStyle.italic)),
                    ])),
                  ),
                ),
                for (var i = 0; i < 4; i++)
                  Positioned(
                    left: 18 + (i % 2) * (secW + _L.secGap),
                    top: m.secY0 + (i >> 1) * (m.secH + 10),
                    width: secW,
                    child: Opacity(
                      opacity: tt >= dCatches[i] + dFL ? 1 : 0,
                      child: _section(depthSections[i], dot: true),
                    ),
                  ),
              ]),
            ),
          ),
        );
      },
    ));
  }

  /// A passage as a section of the letter, or as it flies to one.
  Widget _section(DepthSection s, {required bool dot, bool rule = true}) {
    final p = depthPasses[s.pid]!;
    return Container(
      padding: const EdgeInsets.only(top: 8),
      decoration: rule ? BoxDecoration(border: Border(top: BorderSide(color: t.rule))) : null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        SizedBox(
          height: _L.slFs,
          child: Row(children: [
            Container(width: 7, height: 7, decoration: BoxDecoration(color: dot ? _shelf(t, p.s) : Colors.transparent, shape: BoxShape.circle)),
            const SizedBox(width: 7),
            Flexible(child: Text(p.lab.toUpperCase(), style: ty.sl, softWrap: false, overflow: TextOverflow.clip)),
          ]),
        ),
        // a phone's column has no room beside the label: the return goes under it
        if (s.back != null) ...[const SizedBox(height: _L.backGap), Text(s.back!, style: ty.slBack, softWrap: false)],
        const SizedBox(height: 5),
        Text(s.q, style: ty.sec),
      ]),
    );
  }

  Widget _cat(int i) {
    final s = depthSections[i], sz = m.catSizes[i];
    return _at(_Move(
      frame: frame,
      at: (f) {
        final tt = f.t, tc = dCatches[i];
        if (tt < tc || tt > tc + dFL + 0.5) return (Matrix4.identity(), 0);
        final c = score.catAt(i, tt), land = tc + dFL;
        if (c.f <= 0.28 || tt > land + 0.45) return (Matrix4.identity(), 0);
        return (_tr(c.tl.$1, c.tl.$2, c.sc), seg(c.f, 0.28, 0.42) * (1 - seg(tt, land + 0.08, land + 0.45)));
      },
      child: _card(
        sh: depthPasses[s.pid]!.s,
        width: sz.width,
        pad: const EdgeInsets.fromLTRB(14, 0, 13, 10),
        child: _section(s, dot: true, rule: false),
      ),
    ));
  }

  Widget _envelope() {
    final l = (g.ltc.$1 - _L.envW / 2, g.ltc.$2 - _L.envH / 2);
    return _at(ValueListenableBuilder<_Frame>(
      valueListenable: frame,
      builder: (context, f, _) {
        final tt = f.t;
        if (tt < 31.5 || tt > 34.5) return const SizedBox.shrink();
        final ea = e.out(seg(tt, 31.6, 32.0)), en = score.envAt(tt);
        final o = ea * en.o;
        if (o <= 0.003) return const SizedBox.shrink();
        final flap = lerp(-1, 1, e.inOut(seg(tt, 32.2, 32.6))), seal = e.out(seg(tt, 32.5, 32.8));
        return Opacity(
          opacity: clamp01(o),
          child: Transform(
            transform: _trAbout(l.$1 + en.c.$1 - g.ltc.$1, l.$2 + en.c.$2 - g.ltc.$2 + (1 - ea) * 18 * u, en.s, _L.envW / 2, _L.envH / 2),
            child: SizedBox(
              width: _L.envW,
              height: _L.envH,
              child: Stack(clipBehavior: Clip.none, children: [
                Positioned.fill(
                  child: Container(
                    decoration: BoxDecoration(
                      color: t.surfaceRaised,
                      border: Border.all(color: t.border),
                      borderRadius: AppRadius.smR,
                      boxShadow: t.shadowLift,
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: _L.envH / 2,
                  child: Transform(
                    alignment: Alignment.topCenter,
                    transform: Matrix4.diagonal3Values(1, flap, 1),
                    child: CustomPaint(painter: _FlapPainter(t.surface, t.border)),
                  ),
                ),
                Positioned(
                  left: (_L.envW - _L.sealD) / 2,
                  top: (_L.envH - _L.sealD) / 2,
                  child: Transform.scale(
                    scale: seal,
                    child: Container(
                      width: _L.sealD,
                      height: _L.sealD,
                      decoration: BoxDecoration(color: t.accent, shape: BoxShape.circle, boxShadow: AppShadows.s2),
                    ),
                  ),
                ),
              ]),
            ),
          ),
        );
      },
    ));
  }

  double _gone(double tt) => e.inOut(seg(tt, dB6 + 0.1, dB6 + 0.9));

  Widget _inc(bool ep) => _at(_Move(
        frame: frame,
        at: (f) {
          final tt = f.t, a = ep ? 34.95 : 32.95;
          return (
            _tr(_L.inbX, (ep ? _L.epcY : _L.incY) + (1 - e.quill(seg(tt, a, a + 0.6))) * 16 * u),
            seg(tt, a, a + 0.4) * (1 - _gone(tt)),
          );
        },
        child: Text(ep ? 'Read aloud, as a podcast —' : 'In your inbox at 6:30 —', style: ty.inc, softWrap: false),
      ));

  Widget _inbox() {
    final rows = [
      ('№ 31 · Little and Often', null, '6:30', true),
      ('№ 30 · One Thing at a Time', 'Do the one thing that matters first, then the next.', 'Yesterday', false),
      ('№ 29 · Sleep on It', 'Sleep is when the day’s learning is filed away.', 'Sat', false),
    ];
    final h = _L.inbHead + 3 * _L.rowH + 2;
    return _at(ValueListenableBuilder<_Frame>(
      valueListenable: frame,
      builder: (context, f, _) {
        final tt = f.t, ib = e.quill(seg(tt, 32.8, 33.4)), gone = _gone(tt);
        final o = seg(tt, 32.8, 33.2) * (1 - gone);
        if (o <= 0.003) return const SizedBox.shrink();
        final sh = e.glide(seg(tt, 34.0, 34.4)), a0 = e.out(seg(tt, 34.15, 34.55));
        Widget row(int i) {
          final (subj, sn, time, isNew) = rows[i];
          return Container(
            height: _L.rowH,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(color: t.surface, border: Border(bottom: BorderSide(color: t.rule))),
            child: Row(children: [
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(color: t.accent, shape: BoxShape.circle),
                alignment: Alignment.center,
                child: KitQuill(size: 13, color: t.accentFg),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                  Row(children: [
                    if (isNew) ...[
                      Container(width: 6, height: 6, decoration: BoxDecoration(color: t.accent, shape: BoxShape.circle)),
                      const SizedBox(width: 6),
                    ],
                    Text('NoteLetter', style: ty.rowB),
                  ]),
                  Text(subj, style: ty.rowS, maxLines: 1, overflow: TextOverflow.ellipsis),
                  if (sn != null)
                    Text(sn, style: ty.rowSn, maxLines: 1, overflow: TextOverflow.ellipsis)
                  else
                    Text.rich(
                      TextSpan(style: ty.rowSn, children: [
                        for (var j = 0; j < depthAloud.length; j++)
                          TextSpan(
                            text: '${depthAloud[j]} ',
                            style: TextStyle(color: ty.rowSn.color!.withValues(alpha: 1 - 0.65 * seg(tt, dAL0 + dAG * j, dAL0 + dAG * j + 0.2))),
                          ),
                        const TextSpan(text: 'unless it is reviewed.'),
                      ]),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ]),
              ),
              const SizedBox(width: 10),
              Text(time, style: ty.rowT),
            ]),
          );
        }

        return Opacity(
          opacity: clamp01(o),
          child: Transform(
            transform: _trAbout(_L.inbX, _L.inbY + (1 - ib) * 24 * u, 1 - 0.08 * gone, _L.inbW / 2, h / 2),
            child: Container(
              width: _L.inbW,
              height: h,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: t.surface,
                border: Border.all(color: t.border),
                borderRadius: AppRadius.lgR,
                boxShadow: t.shadowLift,
              ),
              child: Column(children: [
                Container(
                  height: _L.inbHead,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.rule))),
                  child: Row(children: [Text('INBOX', style: ty.ih), const Spacer(), Text('MONDAY', style: ty.ih)]),
                ),
                SizedBox(
                  height: 3 * _L.rowH,
                  child: Stack(clipBehavior: Clip.hardEdge, children: [
                    for (var i = 2; i >= 1; i--)
                      Positioned(left: 0, right: 0, top: (i - 1 + sh) * _L.rowH, child: row(i)),
                    Positioned(
                      left: 0,
                      right: 0,
                      top: -8 * u * (1 - a0),
                      child: Opacity(opacity: a0, child: row(0)),
                    ),
                  ]),
                ),
              ]),
            ),
          ),
        );
      },
    ));
  }

  Widget _episode() {
    return _at(ValueListenableBuilder<_Frame>(
      valueListenable: frame,
      builder: (context, f, _) {
        final tt = f.t, eu = e.quill(seg(tt, 34.8, 35.4)), gone = _gone(tt);
        final o = seg(tt, 34.8, 35.2) * (1 - gone);
        if (o <= 0.003) return const SizedBox.shrink();
        final ph = clamp01((tt - dPLAY0) / 14);
        final played = tt >= dPLAY0;
        return Opacity(
          opacity: clamp01(o),
          child: Transform(
            transform: _trAbout(_L.epX, _L.epY + (1 - eu) * 24 * u, 1 - 0.08 * gone, _L.epW / 2, m.epH / 2),
            child: Container(
              width: _L.epW,
              height: m.epH,
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              decoration: BoxDecoration(
                color: t.surface,
                border: Border.all(color: t.border),
                borderRadius: AppRadius.lgR,
                boxShadow: t.shadowLift,
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SizedBox(
                  height: _L.art,
                  child: Row(children: [
                    // the episode's art is the app's icon: the quill on the
                    // seal, in either theme (`--brick-700`, `--paper-50`)
                    Container(
                      width: _L.art,
                      height: _L.art,
                      decoration: BoxDecoration(color: AppColors.shelfColor('brick-700', dark: false), borderRadius: AppRadius.controlR(_L.art)),
                      alignment: Alignment.center,
                      child: KitQuill(size: 26, color: AppColors.coverPaper50),
                    ),
                    const SizedBox(width: 10),
                    Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                      Text('READ ALOUD · PODCAST', style: ty.ek),
                      const SizedBox(height: 6),
                      Text('№ 31 · Little and Often', style: ty.en),
                    ]),
                  ]),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: _L.trackH,
                  child: CustomPaint(painter: _BarsPainter(tt, ph, played, t.accent, t.fgSubtle)),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: _L.playD,
                  child: Row(children: [
                    Container(
                      width: _L.playD,
                      height: _L.playD,
                      decoration: BoxDecoration(color: t.accent, shape: BoxShape.circle),
                      alignment: Alignment.center,
                      child: CustomPaint(size: const Size(13, 13), painter: _GlyphPainter(played ? 1 : 0, t.accentFg)),
                    ),
                    const SizedBox(width: 10),
                    Text('0:${math.max(0, (tt - dPLAY0).floor()).toString().padLeft(2, '0')}', style: ty.tm),
                    const Spacer(),
                    Text('6:40', style: ty.tm),
                  ]),
                ),
              ]),
            ),
          ),
        );
      },
    ));
  }

  Widget _aloud(int i) {
    final ep = m.m.ep;
    return _at(_Move(
      frame: frame,
      at: (f) {
        final tt = f.t, a = dAL0 + dAG * i, fr = seg(tt, a, a + 1.1);
        if (fr <= 0 || fr >= 1) return (Matrix4.identity(), 0);
        final (sx, sy, sw) = ep.aw[i];
        final tx = ep.tx + ep.tW * (i + 0.5) / depthAloud.length - sw * 0.3, tyy = ep.ty + ep.tH / 2 - 9 * u;
        final ee = e.toss(fr);
        final s = lerp(1, 0.6, ee);
        final x = lerp(sx, tx, ee), y = lerp(sy, tyy, ee) - math.sin(math.pi * fr) * 22 * u;
        return (_trAbout(x, y, s, 0, 8), seg(fr, 0, 0.06) * (1 - seg(fr, 0.72, 1)));
      },
      child: Text(depthAloud[i], style: ty.aw, softWrap: false),
    ));
  }
}

// ─── the covers ──────────────────────────────────────────────────────────────

Document _docOf(DepthThing o, {required bool words}) => Document(
      id: 'df-${o.id}',
      userId: '',
      title: words ? o.t : '\u200b',
      type: o.type,
      status: DocumentStatus.complete,
      author: words ? o.by : '\u200b',
      createdAt: o.on == null ? null : DateTime.utc(2026, o.on!.$1 + 1, o.on!.$2, 12).millisecondsSinceEpoch,
      viewCount: 1,
    );

/// The line of covers, drawn back to front every frame.
class _Covers extends StatelessWidget {
  final DepthScore score;
  final ValueListenable<_Frame> frame;
  final Tokens t;
  final _Type ty;
  const _Covers({required this.score, required this.frame, required this.t, required this.ty});

  @override
  Widget build(BuildContext context) {
    final g = score.g;
    final faces = [
      for (final it in score.items)
        (
          full: _CoverFace(o: it.o, words: true, t: t, g: g),
          bare: _CoverFace(o: it.o, words: false, t: t, g: g),
          page: it.src ? _Page(o: it.o, ty: ty, g: g) : null,
        ),
    ];
    return ValueListenableBuilder<_Frame>(
      valueListenable: frame,
      builder: (context, f, _) {
        final order = <int>[
          for (var n = 0; n < score.items.length; n++)
            if (f.covers[n] != null) n,
        ]..sort((a, b) => f.covers[a]!.z.compareTo(f.covers[b]!.z));
        return Stack(clipBehavior: Clip.none, children: [
          for (final n in order) _cover(n, f.covers[n]!, faces[n], f.t, g),
        ]);
      },
    );
  }

  Widget _cover(int n, CoverPose s, ({Widget full, Widget bare, Widget? page}) face, double tt, DepthGeo g) {
    final depth = math.max(0.0, -s.z);
    final fog = (1 - math.exp(-depth / s.fogLen)).clamp(0.0, 0.97) * (s.fk ?? (1 - 0.85 * s.rest));
    final o = s.vis * (1 - 0.94 * math.pow(fog, 1.6)) * (1 - s.dim);
    final key = ValueKey('cv-${score.items[n].o.id}');
    if (o <= 0.003) return SizedBox.shrink(key: key);
    final cw = g.cw, ch = g.chh;
    final m4 = Matrix4.identity()
      ..translateByDouble(g.o1.$1, g.o1.$2, 0, 1)
      ..multiply(Matrix4.identity()..setEntry(3, 2, -1 / g.p))
      ..translateByDouble(s.x - g.o1.$1, s.y - g.o1.$2, s.z, 1)
      ..rotateY(s.ry * math.pi / 180)
      ..scaleByDouble(s.sc, s.sc, 1, 1)
      ..translateByDouble(-cw / 2, -ch / 2, 0, 1);
    final sweeping = s.sweep > 0;
    final gray = sweeping ? 0.85 : 0.85 * (1 - s.rest);
    final wo = sweeping ? 1.0 : lerp(0.08, 1, s.rest);
    final rib = s.rib >= 0 ? s.rib : (tt < dB6 ? 1 - seg(s.rest, 0.7, 0.95) : 0.0);
    final split = sweeping ? s.sweep * cw : 0.0;
    Widget layer(Widget child, double g) => g <= 0.004 ? child : ColorFiltered(colorFilter: _desaturate(g), child: child);
    Widget withRibbon(Widget c) => Stack(children: [
          c,
          if (rib > 0.004)
            Positioned(
              top: 0,
              right: 0.12 * cw,
              width: 0.11 * cw,
              height: 0.17 * ch,
              child: Transform(
                alignment: Alignment.topCenter,
                transform: Matrix4.diagonal3Values(1, rib, 1),
                child: const ClipPath(clipper: _RibbonClip(), child: ColoredBox(color: AppColors.coverRibbon)),
              ),
            ),
        ]);
    return Positioned(
      key: key,
      left: 0,
      top: 0,
      child: Opacity(
        opacity: clamp01(o),
        child: Transform(
          transform: m4,
          child: SizedBox(
            width: cw,
            height: ch,
            child: Stack(children: [
              // the cloth, its words taken
              ClipRect(
                clipper: _Band(split, cw),
                child: layer(withRibbon(face.bare), gray),
              ),
              // the words, written back as the line reads them
              if (wo > 0.004)
                ClipRect(
                  clipper: _Band(0, sweeping ? split : cw),
                  child: layer(Opacity(opacity: clamp01(wo), child: withRibbon(face.full)), sweeping ? 0 : gray),
                ),
              if (fog * 0.75 > 0.004)
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: t.bg.withValues(alpha: clamp01(fog * 0.75)),
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(2),
                        bottomLeft: Radius.circular(2),
                        topRight: Radius.circular(5),
                        bottomRight: Radius.circular(5),
                      ),
                    ),
                  ),
                ),
              if (face.page != null && s.face >= 1) Positioned.fill(child: face.page!),
            ]),
          ),
        ),
      ),
    );
  }
}

/// A cover drawn by the kit (§33) at the line's size, words or none.
class _CoverFace extends StatelessWidget {
  final DepthThing o;
  final bool words;
  final Tokens t;
  final DepthGeo g;
  const _CoverFace({required this.o, required this.words, required this.t, required this.g});

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: SizedBox(
          width: g.cw,
          height: g.chh,
          child: KitCover(doc: _docOf(o, words: words), shelf: _shelf(t, o.s)),
        ),
      );
}

/// A source turned over to its page: paper, in either theme, as the kit's
/// paper objects are.
class _Page extends StatelessWidget {
  final DepthThing o;
  final _Type ty;
  final DepthGeo g;
  const _Page({required this.o, required this.ty, required this.g});

  @override
  Widget build(BuildContext context) {
    final bar = AppColors.coverInk700.withValues(alpha: 0.15);
    Widget b(double w) => FractionallySizedBox(
          widthFactor: w,
          alignment: Alignment.centerLeft,
          child: Container(height: 4, margin: const EdgeInsets.only(bottom: 5), decoration: BoxDecoration(color: bar, borderRadius: BorderRadius.circular(2))),
        );
    return RepaintBoundary(
      child: Container(
        padding: const EdgeInsets.fromLTRB(11, 12, 10, 8),
        decoration: const BoxDecoration(
          color: AppColors.coverPaper50,
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(2),
            bottomLeft: Radius.circular(2),
            topRight: Radius.circular(5),
            bottomRight: Radius.circular(5),
          ),
        ),
        child: ClipRect(
          child: OverflowBox(
            alignment: Alignment.topLeft,
            maxHeight: double.infinity,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text('${o.kind} · ${o.at}'.toUpperCase(), style: ty.pgK, maxLines: 1, overflow: TextOverflow.clip, softWrap: false),
            const SizedBox(height: 9),
            b(0.86),
            b(0.64),
            const SizedBox(height: 3),
            Text.rich(
              TextSpan(style: ty.pgQ, children: [
                TextSpan(text: o.pre),
                TextSpan(text: o.mk, style: TextStyle(backgroundColor: ty.t.highlight)),
              ]),
              maxLines: 6,
              overflow: TextOverflow.clip,
            ),
            const SizedBox(height: 6),
            b(0.78),
            b(0.52),
          ]),
          ),
        ),
      ),
    );
  }
}

/// `.cv-ribbon` — `polygon(0 0, 100% 0, 100% 100%, 50% 76%, 0 100%)`.
class _RibbonClip extends CustomClipper<Path> {
  const _RibbonClip();
  @override
  Path getClip(Size s) => Path()
    ..moveTo(0, 0)
    ..lineTo(s.width, 0)
    ..lineTo(s.width, s.height)
    ..lineTo(s.width / 2, s.height * 0.76)
    ..lineTo(0, s.height)
    ..close();
  @override
  bool shouldReclip(_RibbonClip old) => false;
}

/// The band of a cover from [a] to [b] px across.
class _Band extends CustomClipper<Rect> {
  final double a, b;
  const _Band(this.a, this.b);
  @override
  Rect getClip(Size s) => Rect.fromLTRB(a, -2, b, s.height + 2);
  @override
  bool shouldReclip(_Band old) => old.a != a || old.b != b;
}

/// Forgetting takes a cover's color: a saturation blend toward gray, [g] of
/// the way (`mix-blend-mode: saturation` over a neutral, at `g`).
ColorFilter _desaturate(double g) {
  final s = 1 - clamp01(g);
  const lr = 0.3, lg = 0.59, lb = 0.11;
  return ColorFilter.matrix([
    lr + (1 - lr) * s, lg - lg * s, lb - lb * s, 0, 0, //
    lr - lr * s, lg + (1 - lg) * s, lb - lb * s, 0, 0,
    lr - lr * s, lg - lg * s, lb + (1 - lb) * s, 0, 0,
    0, 0, 0, 1, 0,
  ]);
}

// ─── painters ────────────────────────────────────────────────────────────────

double _hashOf(int i, [int s = 1]) {
  final x = math.sin(i * 127.1 + s * 311.7) * 43758.5453;
  return x - x.floorToDouble();
}

/// The field: every passage a point, each shelf drawn together; 02's broken
/// covers tossed into the air; 04's ripple and the three chosen; 05's catches.
class _FieldPainter extends CustomPainter {
  final DepthScore s;
  final ValueListenable<_Frame> frame;
  final Tokens t;
  final Map<String, Color> _ink;
  final Map<DepthItem, P3> _from = {};
  _FieldPainter(this.s, this.frame, this.t)
      : _ink = {for (final sh in depthShk) sh: _shelf(t, sh)},
        super(repaint: frame);

  @override
  void paint(Canvas canvas, Size size) {
    final f = frame.value, tt = f.t, e = s.e, g = s.g, u = g.u, ff = f.f;
    if (ff.a <= 0 || tt >= dB6 || tt < 4) return;
    final fp = f.fp;
    // edges first: each shelf drawn together once the quill has named it
    final on = ff.a * (tt < dB6 ? 1 : 0);
    if (s.ga != null) {
      final fogP = 1 - math.exp(-math.max(0, -ff.z) / (1500 * u));
      for (final ed in s.edges) {
        final ga = s.ga![ed.$3]!;
        final wa = 0.5 * on * e.out(seg(tt, ga + 0.6, ga + 1.05));
        if (wa <= 0.003) continue;
        final a = fp[ed.$1.id], b = fp[ed.$2.id], l = s.litOf(tt, (a.$1 + b.$1) / 2, (a.$2 + b.$2) / 2, ed.$3);
        final op = wa * l.o * ff.dim * (1 - 0.8 * fogP);
        canvas.drawLine(
          Offset(a.$1, a.$2),
          Offset(b.$1, b.$2),
          Paint()
            ..color = _ink[ed.$3]!.withValues(alpha: clamp01(op))
            ..strokeWidth = 0.9 * a.$3
            ..strokeCap = StrokeCap.round,
        );
      }
    }
    for (final pt in s.pts) {
      var vis = 0.0, x = 0.0, y = 0.0, r = 0.0, sel = 0.0;
      final (fx, fy, k) = fp[pt.id];
      final wz = s.fieldAt(pt, tt, ff).$4;
      final fogP = 1 - math.exp(-math.max(0, -wz) / (1500 * u)), lit = s.litOf(tt, fx, fy, pt.sh);
      if (pt.pass != null) {
        final n = depthPids.indexOf(pt.pass!), uu = e.inOut(seg(tt, 12.3 + 0.05 * n, 12.9 + 0.05 * n));
        vis = seg(uu, 0.4, 1);
        x = fx;
        y = fy;
        r = 4 * k * lit.r;
        final hi = depthHits.indexWhere((h) => h.pid == pt.pass);
        if (hi >= 0) {
          final fr = e.glide(seg(tt, dEX[hi], dEX[hi] + dEXD)), gg = e.glide(seg(tt, 25.1 + 0.1 * hi, 25.9 + 0.1 * hi));
          vis *= 1 - seg(fr, 0, 0.15) * (1 - seg(gg, 0.85, 1));
          sel = e.out(seg(tt, dPK[hi] - 0.05, dPK[hi] + 0.25)) * (1 - seg(fr, 0, 0.15));
        }
        final ci = depthSections.indexWhere((sc) => sc.pid == pt.pass);
        if (ci >= 0 && tt >= dCatches[ci]) vis = 0;
      } else if (tt >= pt.tl) {
        final fr = seg(tt, pt.tl, pt.tl + _toss);
        r = 2.3 * k * lit.r;
        if (fr < 1) {
          final l = _from.putIfAbsent(pt.o!, () => s.coverScreen(pt.o!, pt.tl) ?? (fx, fy, 1));
          final jx = (_hashOf(pt.id, 7) - 0.5) * 70 * u * l.$3, jy = (_hashOf(pt.id, 8) - 0.5) * 90 * u * l.$3;
          final ee = e.toss(fr);
          x = lerp(l.$1 + jx, fx, ee);
          y = lerp(l.$2 + jy, fy, ee) - math.sin(math.pi * fr) * 34 * u;
          r = lerp(1.6, r, fr);
        } else {
          x = fx;
          y = fy;
        }
        vis = 1;
      }
      vis *= ff.a * (1 - 0.8 * fogP) * lit.o * ff.dim;
      if (sel > 0) {
        vis = lerp(vis, 1, sel);
        r = lerp(r, 6.5, sel);
      }
      if (vis <= 0.003) continue;
      final c = Offset(x, y), rr = math.max(0.8, r);
      canvas.drawCircle(c, rr, Paint()..color = _ink[pt.sh]!.withValues(alpha: clamp01(vis)));
      if (pt.pass != null) {
        canvas.drawCircle(
          c,
          rr,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6
            ..color = t.bg.withValues(alpha: clamp01(vis)),
        );
      }
    }
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..color = t.accent;
    // 05: the four caught at the fog's edge, their trails and the dot in flight
    if (s.measured) {
      for (var i = 0; i < 4; i++) {
        final tc = dCatches[i], sec = depthSections[i], pt = s.pid[sec.pid]!;
        final (px, py, k0) = fp[pt.id];
        final c = s.m.cats[i], cx = c.x + c.w / 2, cy = c.y + c.h / 2;
        P2 at(double fr) {
          final ee = e.glide(fr);
          return (lerp(px, cx, ee), lerp(py, cy, ee) - math.sin(math.pi * fr) * 70 * u);
        }

        final ink = _ink[depthPasses[sec.pid]!.s]!;
        final fr = seg(tt, tc, tc + dFL);
        for (var n = 0; n < 4; n++) {
          final gg = fr - 0.045 * (n + 1);
          if (fr <= 0 || fr >= 0.5 || gg <= 0) continue;
          final p = at(gg);
          canvas.drawCircle(Offset(p.$1, p.$2), 5.5 - 1.1 * n, Paint()..color = ink.withValues(alpha: clamp01((0.42 / (n + 1)) * (1 - seg(fr, 0.36, 0.5)))));
        }
        if (fr > 0 && fr < 1) {
          final p = at(fr), o = 1 - seg(fr, 0.36, 0.5);
          if (o > 0) canvas.drawCircle(Offset(p.$1, p.$2), lerp(4 * k0, 7, e.out(seg(fr, 0, 0.25))), Paint()..color = ink.withValues(alpha: clamp01(o)));
        }
        final rr = seg(tt, tc - 0.12, tc + 0.4);
        if (rr > 0 && rr < 1) {
          canvas.drawCircle(Offset(px, py), 5 + 24 * e.out(rr), ring
            ..strokeWidth = 2
            ..color = t.accent.withValues(alpha: 0.95 * (1 - rr)));
        }
      }
    }
    // 04: the ripple, and the three chosen
    final rad = 1100 * u * e.out(seg(tt, dR04, dR04 + 1.3));
    if (tt > dR04 && tt < dR04 + 1.4) {
      canvas.drawCircle(Offset(s.q.$1, s.q.$2), rad, ring
        ..strokeWidth = 1.5
        ..color = t.accent.withValues(alpha: clamp01(0.55 * (1 - rad / (1100 * u)))));
    }
    for (var i = 0; i < 3; i++) {
      final (px, py, _) = fp[s.pid[depthHits[i].pid]!.id];
      final a = e.out(seg(tt, dPK[i] - 0.04, dPK[i] + 0.3)), fr = seg(tt, dEX[i], dEX[i] + 0.32);
      if (a <= 0 || fr >= 1) continue;
      canvas.drawCircle(Offset(px, py), lerp(4, 12, a) + 12 * e.out(fr), ring
        ..strokeWidth = 1.8
        ..color = t.accent.withValues(alpha: clamp01(0.9 * a * (1 - fr))));
    }
  }

  @override
  bool shouldRepaint(_FieldPainter old) => old.t != t || old.s != s;
}

/// The strokes over the parts: 02's reading line hanging from the nib, the
/// underline under "meaning" and the signature under "re-read".
class _StrokePainter extends CustomPainter {
  final DepthScore s;
  final _Measure m;
  final ValueListenable<_Frame> frame;
  final Tokens t;
  late final Path _sw = _path(m.m.sw), _ul = _path(m.m.ul);
  late final PathMetric _swm = _sw.computeMetrics().first, _ulm = _ul.computeMetrics().first;
  _StrokePainter(this.s, this.m, this.frame, this.t) : super(repaint: frame);

  static Path _path(DepthCubic c) => Path()
    ..moveTo(c.p0.$1, c.p0.$2)
    ..cubicTo(c.p1.$1, c.p1.$2, c.p2.$1, c.p2.$2, c.p3.$1, c.p3.$2);

  @override
  void paint(Canvas canvas, Size size) {
    final tt = frame.value.t, e = s.e, rd = m.m.rd, u = s.g.u;
    final on = seg(tt, 3.9, 4.02) * (1 - seg(tt, s.rdEnd + 0.04, s.rdEnd + 0.16));
    if (on > 0.003) {
      final r = Rect.fromLTWH(rd.x, rd.t, 2, rd.b - rd.t);
      canvas.drawRect(
        r.inflate(1),
        Paint()
          ..color = t.accent.withValues(alpha: 0.3 * on)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      );
      canvas.drawRect(r, Paint()..color = t.accent.withValues(alpha: clamp01(on)));
    }
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 3.2 * math.max(u, 0.75);
    final dn = e.inOut(seg(tt, 25.1, 25.6)), d = e.glide(seg(tt, dUL.$1, dUL.$2));
    if (d > 0 && dn < 1) {
      canvas.drawPath(_ulm.extractPath(0, _ulm.length * d), stroke..color = t.accent.withValues(alpha: 1 - dn));
    }
    final sg = e.glide(seg(tt, dSG[0], dSG[1]));
    if (sg > 0) canvas.drawPath(_swm.extractPath(0, _swm.length * sg), stroke..color = t.accent);
  }

  @override
  bool shouldRepaint(_StrokePainter old) => old.t != t || old.m != m;
}

/// The episode's track: a bar per word read into it, the accent as it plays.
class _BarsPainter extends CustomPainter {
  final double tt, ph;
  final bool played;
  final Color accent, subtle;
  const _BarsPainter(this.tt, this.ph, this.played, this.accent, this.subtle);

  @override
  void paint(Canvas canvas, Size size) {
    const n = depthBars, gap = 2.0;
    final bw = (size.width - gap * (n - 1)) / n, k = size.height / 44;
    final e = DepthEase.tokens;
    for (var j = 0; j < n; j++) {
      final uu = j * depthAloud.length / n, i = uu.floor(), a = dAL0 + dAG * i;
      final r = e.out(seg(tt, a + 0.75, a + 1.1));
      final h = (2 + r * (4 + 24 * (0.3 + 0.7 * _hashOf(j, 13)) * (0.55 + 0.45 * math.sin(math.pi * (uu % 1))))) * k;
      final pl = played && j < n * ph;
      final x = j * (bw + gap);
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x, (size.height - h) / 2, bw, h), const Radius.circular(1)),
        Paint()..color = pl ? accent : subtle.withValues(alpha: subtle.a * 0.5),
      );
    }
    if (played) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(ph * size.width, 2, 2, size.height - 4), const Radius.circular(1)),
        Paint()..color = accent,
      );
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) => old.tt != tt || old.accent != accent;
}

/// The envelope's flap: `polygon(0 0, 100% 0, 50% 100%)`, edged.
class _FlapPainter extends CustomPainter {
  final Color fill, edge;
  const _FlapPainter(this.fill, this.edge);

  @override
  void paint(Canvas canvas, Size size) {
    final p = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(p.shift(const Offset(0, 1)), Paint()..color = edge);
    canvas.drawPath(p, Paint()..color = fill);
  }

  @override
  bool shouldRepaint(_FlapPainter old) => old.fill != fill || old.edge != edge;
}

/// The search glyph: a circle and its handle, on a 24 grid.
class _SearchPainter extends CustomPainter {
  final Color c;
  const _SearchPainter(this.c);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.75
      ..strokeCap = StrokeCap.round
      ..color = c;
    canvas.drawCircle(const Offset(11, 11), 6.5, p);
    canvas.drawLine(const Offset(20, 20), const Offset(15.8, 15.8), p);
  }

  @override
  bool shouldRepaint(_SearchPainter old) => old.c != c;
}
