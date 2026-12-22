// A morning — the letter, coming out of its envelope as it is read (ADR-313;
// web `pages/landing/Morning.jsx`).
//
// The envelope is held at the foot of the window while the letter scrolls up
// from behind its pocket, so the page's own scroll is the hand that draws it
// out; at the letter's end the pocket stays with it. The hour over it goes on
// from the night's (day_score `dayMorningAt`).
//
// The letter is the product's (component-kit §11). The margin says how it was
// made; where there is no margin to write in, a remark stands under what it is
// about.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../theme/app_colors.dart';
import '../theme/app_motion.dart';
import '../theme/app_radius.dart';
import '../theme/app_shadows.dart';
import '../widgets/kit/kit_d_covers.dart' show KitCoverLead, KitCoverLeadSize, kitMixOklab;
import '../widgets/kit/kit_ground.dart';
import '../widgets/kit/kit_reading.dart' show KitDropCap;
import '../widgets/kit/kit_shell.dart' show KitQuill, KitWordmark;
import 'day_score.dart';
import 'landing_bits.dart' show landingTop, svgPath;
import 'landing_copy.dart';
import 'landing_parts.dart';

/// How far down the window [context]'s box stands: 0 at the top, 1 at the foot.
double? landingDown(BuildContext context) {
  final top = landingTop(context);
  return top == null ? null : top / math.max(1, Scrollable.of(context).position.viewportDimension);
}

class LandingMorning extends StatelessWidget {
  final Lt lt;
  final ScrollController scroll;
  const LandingMorning({super.key, required this.lt, required this.scroll});

  bool get _phone => lt.w <= 640;

  /// Wide enough to write in the margins.
  bool get _margins => lt.w > 1240;

  @override
  Widget build(BuildContext context) {
    final side = _phone ? 10.0 : lt.gut, env = math.min(_margins ? 760.0 : 720.0, lt.w - 2 * side);
    return Padding(
      padding: EdgeInsets.fromLTRB(side, lt.vh(56, 10, 120), side, 0),
      child: Column(children: [
        Align(
          alignment: _phone ? Alignment.centerLeft : Alignment.center,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: _phone ? 10 : 0),
            child: LandingHead(
              lt: lt,
              center: !_phone,
              eyebrow: LandingEyebrow(lt: lt, name: LandingCopy.morning, hour: (st) => _Hour(style: st, scroll: scroll)),
              head: LandingCopy.morningHead,
              text: LandingCopy.morningText,
            ),
          ),
        ),
        SizedBox(height: lt.vh(56, 9, 110)),
        SizedBox(width: env, child: _envelope()),
      ]),
    );
  }

  Widget _envelope() {
    final pocket = _phone ? 116.0 : 168.0, flap = _phone ? 84.0 : 132.0;
    return LayoutBuilder(
      builder: (context, box) => Stack(clipBehavior: Clip.none, children: [
        // the open flap behind the letter
        Positioned.fill(child: ExcludeSemantics(child: _Held(height: flap, foot: pocket, inset: pocket, child: CustomPaint(painter: _FlapPainter(kitMixOklab(lt.t.surfaceRaised, lt.t.fg, .86)))))),
        Padding(padding: EdgeInsets.symmetric(horizontal: _phone ? 12 : 34), child: _letter()),
        // the pocket before it
        Positioned.fill(
          child: IgnorePointer(
            child: ExcludeSemantics(child: _Held(height: pocket, foot: 0, inset: 0, child: _Pocket(lt: lt, wax: _phone ? 50 : 56, top: _phone ? 50 : 92))),
          ),
        ),
      ]),
    );
  }

  Widget _letter() {
    final t = lt.t, px = _phone ? 22.0 : 58.0;
    final folio = _phone ? lt.mono(10.5, .06, t.fgSubtle, height: 16 / 10.5, w: FontWeight.w400) : lt.mono(11, .12, t.fgSubtle, height: 16 / 11, w: FontWeight.w400);
    final title = lt.vw(34, 4, 48);
    return Container(
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
        boxShadow: landingSheetShadow(t),
        image: KitGround.grainImageAt(.6),
      ),
      padding: EdgeInsets.fromLTRB(px, _phone ? 38 : 58, px, _phone ? 170 : 210),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.only(bottom: 20),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.fg, width: 2))),
          child: Column(children: [
            Container(
              width: 54,
              height: 54,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: t.accentSoft, borderRadius: AppRadius.pillR(54)),
              child: KitQuill(size: 27, color: t.seal),
            ),
            const SizedBox(height: 16),
            KitWordmark(fontSize: 22, color: t.fg),
            const SizedBox(height: 12),
            Text(LandingCopy.folio.toUpperCase(), semanticsLabel: LandingCopy.folio, style: folio, textAlign: TextAlign.center),
          ]),
        ),
        _noted(
          px,
          LandingCopy.letterWhy,
          left: true,
          top: 40,
          bottom: 34,
          child: Column(children: [
            Semantics(header: true, child: Text(LandingCopy.letterTitle, textAlign: TextAlign.center, style: lt.serif(title, t.fg, line: title * 1.05, w: FontWeight.w600, tracking: -.024, opsz: 60))),
            const SizedBox(height: 24),
            SizedBox(width: 84, height: 6, child: CustomPaint(painter: _RulePainter(t.fg, t.accent))),
          ]),
        ),
        Text(LandingCopy.librarian.toUpperCase(), semanticsLabel: LandingCopy.librarian, style: lt.mono(11, .12, t.accentText, height: 1.4, w: FontWeight.w400)),
        const SizedBox(height: 10),
        Text(LandingCopy.librarianText, style: lt.serif(20, t.fgLede, line: 31, italic: true)),
        const SizedBox(height: 30),
        for (final (i, p) in LandingCopy.letter.indexed)
          DecoratedBox(
            decoration: BoxDecoration(border: Border(top: BorderSide(color: t.rule))),
            child: _noted(px, p.note, left: p.left, top: 28, bottom: 30, child: _section(i, p)),
          ),
        const SizedBox(height: 34),
        Text(LandingCopy.letterEnd, textAlign: TextAlign.center, style: lt.serif(18, t.fgLede, italic: true)),
      ]),
    );
  }

  Widget _section(int i, LetterPart p) {
    final t = lt.t, body = lt.serif(18, t.fg, line: 29, opsz: 18);
    final meta = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('§ 0${i + 1}', style: lt.mono(11.5, .14, t.accentText, height: 1.4, w: FontWeight.w400)),
      const SizedBox(height: 8),
      Semantics(header: true, child: Text(p.t, style: lt.serif(20, t.fg, line: 24, w: FontWeight.w600, tracking: -.01))),
    ]);
    final said = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      i == 0
          ? KitDropCap(p.q, style: body, cap: lt.serif(62, t.accent, line: 50, w: FontWeight.w600, opsz: 60))
          : Text(p.q, style: body),
      const SizedBox(height: 15),
      Row(children: [
        KitCoverLead(id: 'mo-$i', type: p.type, shelf: landingShelf(p.s, dark: t.isDark), size: KitCoverLeadSize.small),
        const SizedBox(width: 9),
        Flexible(
          child: Text.rich(TextSpan(style: lt.sans(13, t.fgMuted, height: 18 / 13), children: [
            TextSpan(text: p.src, style: lt.serif(15, t.fgMuted, italic: true)),
            TextSpan(text: ' · ${p.at}'),
          ])),
        ),
      ]),
    ]);
    if (_phone) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [meta, const SizedBox(height: 12), said]);
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [SizedBox(width: 128, child: meta), const SizedBox(width: 26), Expanded(child: said)]);
  }

  /// A part of the letter with its remark: out in the margin where there is
  /// one, under it where there is not.
  Widget _noted(double px, Two note, {required bool left, required double top, required double bottom, required Widget child}) {
    if (!_margins) {
      return Padding(
        padding: EdgeInsets.only(top: top, bottom: bottom),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          child,
          const SizedBox(height: 18),
          _Remark(lt: lt, scroll: scroll, note: note, stroke: _Stroke.under),
        ]),
      );
    }
    final w = ((lt.w - 760) / 2 - lt.gut - 24).clamp(170.0, 270.0), off = -(px + 46 + w);
    return Stack(clipBehavior: Clip.none, children: [
      Padding(padding: EdgeInsets.only(top: top, bottom: bottom), child: SizedBox(width: double.infinity, child: child)),
      Positioned(
        top: 26,
        width: w,
        left: left ? off : null,
        right: left ? null : off,
        child: _Remark(lt: lt, scroll: scroll, note: note, stroke: left ? _Stroke.left : _Stroke.right),
      ),
    ]);
  }
}

/// A part of the envelope: [foot] above the letter's foot at rest, and never
/// nearer the window's than [inset].
class _Held extends StatelessWidget {
  final double height, foot, inset;
  final Widget child;
  const _Held({required this.height, required this.foot, required this.inset, required this.child});
  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) => LandingStick(height: height, rest: math.max(0, box.maxHeight - foot - height), inset: inset, top: false, child: child),
      );
}

/// The morning's hour, still running as the heading comes up; eased as the
/// scene over it is, so the two tick alike.
class _Hour extends StatefulWidget {
  final TextStyle style;
  final ScrollController scroll;
  const _Hour({required this.style, required this.scroll});
  @override
  State<_Hour> createState() => _HourState();
}

class _HourState extends State<_Hour> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_step);
  late final _said = ValueNotifier<String>(dayClock(dayMorningAt(1)));
  double? _p;
  Duration? _last;
  bool _still = false;

  @override
  void initState() {
    super.initState();
    widget.scroll.addListener(_wake);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
    WidgetsBinding.instance.addPostFrameCallback((_) => _wake());
  }

  @override
  void dispose() {
    widget.scroll.removeListener(_wake);
    _ticker.dispose();
    _said.dispose();
    super.dispose();
  }

  void _wake() {
    if (!mounted || _still || _ticker.isActive) return;
    _last = null;
    _ticker.start();
  }

  void _step(Duration at) {
    final down = landingDown(context);
    if (down == null) return;
    final last = _last, goal = 1 - down, p = _p ?? goal, d = goal - p;
    _last = at;
    final dt = last == null ? 0.016 : math.min(0.064, (at - last).inMicroseconds / 1e6);
    _p = d.abs() < 0.0006 || d.abs() > 1 ? goal : p + d * (1 - math.exp(-dt / 0.085));
    _said.value = dayClock(dayMorningAt(_p!));
    if (_p == goal) _ticker.stop();
  }

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<String>(valueListenable: _said, builder: (context, v, _) => Text(v, style: widget.style, softWrap: false));
}

enum _Stroke { left, right, under }

/// A remark, joined to what it is about by a stroke of the quill, which is
/// drawn when it comes up the window.
class _Remark extends StatefulWidget {
  final Lt lt;
  final ScrollController scroll;
  final Two note;
  final _Stroke stroke;
  const _Remark({required this.lt, required this.scroll, required this.note, required this.stroke});
  @override
  State<_Remark> createState() => _RemarkState();
}

class _RemarkState extends State<_Remark> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1150));
  late final _draw = CurvedAnimation(parent: _c, curve: const Interval(0, 600 / 1150, curve: AppMotion.easeGlide));
  late final _say = CurvedAnimation(parent: _c, curve: const Interval(450 / 1150, 1, curve: AppMotion.easeOut));

  @override
  void initState() {
    super.initState();
    widget.scroll.addListener(_see);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) _c.value = 1;
    WidgetsBinding.instance.addPostFrameCallback((_) => _see());
  }

  @override
  void dispose() {
    widget.scroll.removeListener(_see);
    _draw.dispose();
    _say.dispose();
    _c.dispose();
    super.dispose();
  }

  void _see() {
    if (!mounted || _c.value > 0 || _c.isAnimating) return;
    final down = landingDown(context);
    if (down != null && down < .74) _c.forward();
  }

  @override
  Widget build(BuildContext context) {
    final lt = widget.lt, t = lt.t, under = widget.stroke == _Stroke.under;
    final words = FadeTransition(
      opacity: _say,
      alwaysIncludeSemantics: true,
      child: Text.rich(TextSpan(style: lt.serif(17, t.fgMuted, line: 25, italic: true), children: [
        TextSpan(text: widget.note.$1, style: lt.serif(17, t.accentText, line: 25, italic: true, w: FontWeight.w500)),
        TextSpan(text: ' ${widget.note.$2}'),
      ])),
    );
    final stroke = CustomPaint(
      size: under ? const Size(36, 24) : const Size(62, 24),
      painter: _StrokePainter(_draw, t.accent, flip: widget.stroke != _Stroke.right),
    );
    return Stack(clipBehavior: Clip.none, children: [
      Padding(padding: EdgeInsets.only(left: under ? 46 : 0), child: words),
      Positioned(left: under ? 0 : (widget.stroke == _Stroke.right ? -72 : null), right: widget.stroke == _Stroke.left ? -72 : null, top: under ? 0 : 1, child: stroke),
    ]);
  }
}

class _StrokePainter extends CustomPainter {
  final Animation<double> k;
  final Color c;
  final bool flip;
  _StrokePainter(this.k, this.c, {required this.flip}) : super(repaint: k);
  static final _m = svgPath('M62 6 C 44 1, 26 22, 3 14').computeMetrics().single;

  @override
  void paint(Canvas canvas, Size size) {
    if (k.value <= 0) return;
    final s = math.min(size.width / 64, size.height / 24);
    canvas.translate((size.width - 64 * s) / 2, (size.height - 24 * s) / 2);
    canvas.scale(s);
    if (flip) {
      canvas.translate(64, 0);
      canvas.scale(-1, 1);
    }
    canvas.drawPath(
      _m.extractPath(0, _m.length * k.value),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round
        ..color = c,
    );
  }

  @override
  bool shouldRepaint(_StrokePainter old) => old.c != c || old.flip != flip;
}

/// The rule under the letter's title, broken for its dot.
class _RulePainter extends CustomPainter {
  final Color ink, dot;
  const _RulePainter(this.ink, this.dot);
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = ink, w = size.width;
    canvas.drawRect(Rect.fromLTWH(0, 2.5, w * .4, 1), p);
    canvas.drawRect(Rect.fromLTWH(w * .6, 2.5, w * .4, 1), p);
    canvas.drawCircle(Offset(w / 2, 3), 3, Paint()..color = dot);
  }

  @override
  bool shouldRepaint(_RulePainter old) => old.ink != ink || old.dot != dot;
}

class _FlapPainter extends CustomPainter {
  final Color c;
  const _FlapPainter(this.c);
  @override
  void paint(Canvas canvas, Size s) => canvas.drawPath(Path()..moveTo(s.width / 2, 0)..lineTo(s.width, s.height)..lineTo(0, s.height)..close(), Paint()..color = c);
  @override
  bool shouldRepaint(_FlapPainter old) => old.c != c;
}

/// The envelope's pocket, folded and sealed.
class _Pocket extends StatelessWidget {
  final Lt lt;
  final double wax, top;
  const _Pocket({required this.lt, required this.wax, required this.top});

  @override
  Widget build(BuildContext context) {
    final t = lt.t;
    const foot = BorderRadius.vertical(bottom: Radius.circular(AppRadius.md));
    return Stack(clipBehavior: Clip.none, children: [
      Positioned.fill(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: t.surfaceRaised,
            borderRadius: foot,
            boxShadow: [
              BoxShadow(color: AppColors.coverInk800.withValues(alpha: .55), offset: const Offset(0, -14), blurRadius: 30, spreadRadius: -18),
              BoxShadow(color: t.border, spreadRadius: 1),
            ],
          ),
        ),
      ),
      Positioned.fill(
        child: ClipRRect(
          borderRadius: foot,
          child: ColoredBox(color: t.surfaceRaised, child: CustomPaint(painter: _FoldsPainter(kitMixOklab(t.surfaceRaised, t.fg, .94), t.borderStrong))),
        ),
      ),
      Positioned(
        left: 0,
        right: 0,
        top: top,
        child: Center(
          child: SizedBox(
            width: wax,
            height: wax,
            child: CustomPaint(painter: const _WaxPainter(), child: const Center(child: KitQuill(size: 27, color: AppColors.coverPaper50))),
          ),
        ),
      ),
    ]);
  }
}

class _FoldsPainter extends CustomPainter {
  final Color c, edge;
  const _FoldsPainter(this.c, this.edge);
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()..color = c, mid = Offset(s.width / 2, s.height * .74);
    canvas.drawPath(Path()..moveTo(0, 0)..lineTo(mid.dx, mid.dy)..lineTo(0, s.height)..close(), p);
    final right = Path()..moveTo(s.width, 0)..lineTo(mid.dx, mid.dy)..lineTo(s.width, s.height)..close();
    canvas.drawPath(right, Paint()..color = edge..maskFilter = const MaskFilter.blur(BlurStyle.outer, .6));
    canvas.drawPath(right, p);
  }

  @override
  bool shouldRepaint(_FoldsPainter old) => old.c != c || old.edge != edge;
}

/// The wax: a disc pressed a little out of round, lit from above. Its light
/// and its shade lie inside its edge, as web's inset shadows do.
class _WaxPainter extends CustomPainter {
  const _WaxPainter();
  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    final shape = Path()
      ..addRRect(RRect.fromRectAndCorners(
        Offset.zero & s,
        topLeft: Radius.elliptical(w * .47, h * .52),
        topRight: Radius.elliptical(w * .53, h * .48),
        bottomRight: Radius.elliptical(w * .51, h * .53),
        bottomLeft: Radius.elliptical(w * .49, h * .47),
      ));
    for (final b in AppShadows.s2) {
      canvas.drawPath(shape.shift(b.offset), Paint()..color = b.color..maskFilter = b.blurRadius == 0 ? null : MaskFilter.blur(BlurStyle.normal, b.blurSigma));
    }
    canvas.drawPath(shape, Paint()..color = AppColors.primary); // pair-ok: --brick-500, sealing wax in either theme
    canvas.save();
    canvas.clipPath(shape);
    void inset(double dy, double blur, Color c) => canvas.drawPath(
          Path.combine(PathOperation.difference, Path()..addRect((Offset.zero & s).inflate(20)), shape.shift(Offset(0, dy))),
          Paint()..color = c..maskFilter = MaskFilter.blur(BlurStyle.normal, blur / 2),
        );
    inset(2, 3, AppColors.coverPaper50.withValues(alpha: .26));
    inset(-3, 5, AppColors.coverInk800.withValues(alpha: .32));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_WaxPainter old) => false;
}
