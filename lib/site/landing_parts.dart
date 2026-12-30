// What the landing's parts share (ADR-317): the page's measures and type, words
// the pen writes, a source it colors in, the page's button and its press target.
// The numbers are web's landing-page.css.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../theme/app_motion.dart';
import '../theme/app_radius.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import '../widgets/kit/kit_d_covers.dart' show KitCover;
import '../widgets/kit/kit_lift.dart';
import 'bands.dart';
import 'ink_page.dart';
import 'landing_library.dart';

/// The page's measures in a window, and its type.
class Lp {
  final double w, h;
  final EdgeInsets safe;
  final TextScaler scaler;
  const Lp({required this.w, required this.h, this.safe = EdgeInsets.zero, this.scaler = TextScaler.noScaling});

  Lp.of(BuildContext context)
      : w = MediaQuery.sizeOf(context).width,
        h = MediaQuery.sizeOf(context).height,
        safe = MediaQuery.viewPaddingOf(context), // a keyboard over the sign-in sheet is no reason to lay the page out again
        scaler = MediaQuery.textScalerOf(context);

  bool get small => w <= 620;
  bool get narrow => w <= 1000;

  /// The menu has room for the five names, or for one beside the mark.
  bool get named => w >= 1080;

  /// The margins: the film's own, 64 of its 1200. On its side a phone's camera
  /// stands in one of them, so there they are wider.
  double get gut => math.max(math.max(22, w * .05334), math.max(safe.left, safe.right) + 8);

  /// What running text leaves at its right for the quill, which stands in the
  /// margin.
  double get clear => small ? 18 : (w * .01).clamp(10, 18);

  /// The menu's own height, how much of it the tab of the part you are in takes, and all of the window's top that it covers: the
  /// phone's clock stands on its ground too.
  double get bar => h <= 480 ? 52 : (small ? 60 : 74);
  double get tab => h <= 480 ? 44 : (small ? 46 : 54);
  double get head => safe.top + bar;

  /// A band's padding at its top, never less than keeps its heading out from
  /// under the menu when the menu brought you to it.
  double top(double by) => math.max(by, head + 20);

  /// The foot's own height: on two rows where one does not hold it.
  double get foot => (w < 744 ? 134 : 88) + safe.bottom;

  double vw(double lo, double pct, double hi) => (w * pct / 100).clamp(lo, hi);
  double get text => small ? 17.5 : 18;

  // ── type ──

  /// The page's own text: Geist at 500, in the band's words.
  TextStyle sans(Tokens t, double size, {double height = 1.55, FontWeight weight = FontWeight.w500, Color? color}) => TextStyle(
        fontFamily: AppTheme.fontSans, fontSize: size, fontWeight: weight, height: height, color: color ?? t.fg,
        leadingDistribution: TextLeadingDistribution.even,
      );

  TextStyle serif(SerifRole role, Tokens t, double size, {required double height, Color? color}) =>
      AppTheme.serif(role, t, fontSize: size, height: height, color: color ?? t.fg).copyWith(leadingDistribution: TextLeadingDistribution.even);

  TextStyle display(Tokens t, double size, {double height = .97, Color? color}) => serif(SerifRole.display, t, size, height: height, color: color);
  TextStyle heading(Tokens t, double size, {double height = 1.1}) => serif(SerifRole.heading, t, size, height: height);

  /// `.lac h2`, and `.lp-lede`.
  TextStyle h2(Tokens t) => display(t, vw(44, 6.4, 101));
  TextStyle lede(Tokens t) => sans(t, vw(18, 1.45, 21), height: 1.5);

  /// [n] of the face's figures: CSS's `ch`.
  double ch(double n, TextStyle style) => n * textWidth('0', style, scaler);
}

TextPainter _painter(String s, TextStyle style, TextScaler scaler) =>
    TextPainter(text: TextSpan(text: s, style: style), textDirection: TextDirection.ltr, textScaler: scaler);

double textWidth(String s, TextStyle style, [TextScaler scaler = TextScaler.noScaling]) {
  final p = _painter(s, style, scaler)..layout();
  final w = p.width;
  p.dispose();
  return w;
}

/// How tall the face itself is, whatever the line it is set in: the box a browser
/// gives a word.
double faceHeight(TextStyle style, [TextScaler scaler = TextScaler.noScaling]) {
  final p = _painter('x', style.copyWith(height: kTextHeightNone), scaler)..layout();
  final h = p.height;
  p.dispose();
  return h;
}

/// CSS's `text-wrap: balance`: the narrowest measure [s] keeps its lines in, so
/// they come out near one length.
double balanced(String s, TextStyle style, double max, [TextScaler scaler = TextScaler.noScaling]) {
  final p = _painter(s, style, scaler)..layout(maxWidth: max);
  final n = p.computeLineMetrics().length;
  var lo = p.minIntrinsicWidth.clamp(0.0, max), hi = math.min(max, p.width.ceilToDouble());
  if (n > 1) {
    lo = math.max(lo, hi / 2);
    for (var i = 0; i < 9; i++) {
      final mid = (lo + hi) / 2;
      p.layout(maxWidth: mid);
      if (p.computeLineMetrics().length > n) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
  }
  p.dispose();
  return n > 1 ? math.min(max, hi.ceilToDouble()) : max;
}

/// A heading of the page's, balanced. Its size is the window's, so a reader's
/// larger text does not break it over more lines.
class LandingHeading extends StatelessWidget {
  final String text;
  final TextStyle style;
  final Key? words;
  const LandingHeading(this.text, {super.key, required this.style, this.words});

  @override
  Widget build(BuildContext context) => Semantics(
        header: true,
        child: LayoutBuilder(
          builder: (context, box) => Align(
            alignment: Alignment.topLeft,
            heightFactor: 1,
            child: SizedBox(
              width: balanced(text, style, box.maxWidth),
              child: RichText(key: words, text: TextSpan(text: text, style: style)),
            ),
          ),
        ),
      );
}

/// A small heading, in a column that can be narrower than its longest word when a
/// reader has larger text. Words are never broken: it is set smaller instead.
class LandingWhole extends StatelessWidget {
  final String text;
  final TextStyle style;
  const LandingWhole(this.text, {super.key, required this.style});

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context), widest = text.split(' ').map((w) => textWidth(w, style, scaler)).reduce(math.max);
    return Semantics(
      header: true,
      child: LayoutBuilder(
        builder: (context, box) => Text(text, style: style.copyWith(fontSize: style.fontSize! * math.min(1, (box.maxWidth - 1) / widest))),
      ),
    );
  }
}

/// `.lp-lede`: the paragraph under a heading, clear of the quill.
class LandingLede extends StatelessWidget {
  final Lp lp;
  final String text;

  /// How wide a line of it may be, in figures.
  final double ch;
  const LandingLede(this.text, {super.key, required this.lp, this.ch = 42});

  @override
  Widget build(BuildContext context) {
    final style = lp.lede(Tokens.of(context));
    return Padding(
      padding: EdgeInsets.only(right: lp.clear),
      child: ConstrainedBox(constraints: BoxConstraints(maxWidth: lp.ch(ch, style)), child: Text(text, style: style)),
    );
  }
}

// ─── what the pen turns on ───────────────────────────────────────────────────

/// Words the pen writes, or marks, one at a time: [off] until it has gone by,
/// [on] after. They stand where they will stand from the start.
class InkWords extends StatefulWidget {
  final String text;
  final List<InkLight> lights;
  final TextStyle style;
  final Color off, on;

  /// On the paragraph, for [inkWordsAt].
  final GlobalKey para;
  final TextScaler scaler;
  final bool wrap;
  const InkWords(this.text, {super.key, required this.lights, required this.style, required this.off, required this.on, required this.para, required this.scaler, this.wrap = true});

  static int count(String text) => ' '.allMatches(text).length + 1;

  @override
  State<InkWords> createState() => _InkWordsState();
}

class _InkWordsState extends State<InkWords> {
  late Listenable _all = Listenable.merge(widget.lights);

  @override
  void didUpdateWidget(InkWords old) {
    super.didUpdateWidget(old);
    if (!identical(old.lights, widget.lights)) _all = Listenable.merge(widget.lights);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _all,
        builder: (context, _) {
          final words = widget.text.split(' ');
          return RichText(
            key: widget.para,
            textScaler: widget.scaler,
            softWrap: widget.wrap,
            overflow: TextOverflow.visible,
            text: TextSpan(style: widget.style, children: [
              for (final (i, w) in words.indexed)
                TextSpan(
                  text: i == 0 ? w : ' $w',
                  style: TextStyle(color: Color.lerp(widget.off, widget.on, Curves.ease.transform(widget.lights[i].value))),
                ),
            ]),
          );
        },
      );
}

/// Where each word of [text] stands on [page]: a box as tall as the face, as a
/// browser measures one, whose last fifth is under the baseline.
List<({double x, double y, double r, double h})> inkWordsAt(GlobalKey para, String text, RenderBox page) {
  final p = para.currentContext!.findRenderObject()! as RenderParagraph, at = p.localToGlobal(Offset.zero, ancestor: page);
  final face = faceHeight(p.text.style!, p.textScaler);
  final out = <({double x, double y, double r, double h})>[];
  var from = 0;
  for (final w in text.split(' ')) {
    final b = p.getBoxesForSelection(TextSelection(baseOffset: from, extentOffset: from + w.length)).first;
    out.add((x: at.dx + b.left, y: at.dy + (b.top + b.bottom - face) / 2, r: at.dx + b.right, h: face));
    from += w.length + 1;
  }
  return out;
}

/// A source of the sample library, as the object the app draws it as
/// (component-kit §33).
class LandingCover extends StatelessWidget {
  final LandingSource of;
  final bool read;
  const LandingCover(this.of, {super.key, this.read = false});

  @override
  Widget build(BuildContext context) =>
      RepaintBoundary(child: KitCover(doc: of.doc(read: read), shelf: of.cloth));
}

/// `.lp-shelf .lp-cv`: a cover lies flat until the shelf has been drawn under it,
/// and then stands up on it.
class InkStands extends StatelessWidget {
  final InkLight light;
  final Widget child;
  const InkStands({super.key, required this.light, required this.child});

  static const _springs = Cubic(.2, 1.5, .4, 1);

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: light,
        child: child,
        builder: (context, child) {
          final v = light.value, down = v >= 1 ? 0.0 : -86 * (1 - _springs.transform(v)) * math.pi / 180;
          return Opacity(
            opacity: light.on ? 1 : 0,
            child: Transform(
              alignment: Alignment.bottomCenter,
              transform: Matrix4.identity()
                ..setEntry(3, 2, -1 / 900)
                ..rotateX(down),
              child: child,
            ),
          );
        },
      );
}

/// `.lp-row .lp-thing`: gray and faint until the pen has gone under it.
class InkColors extends SingleChildRenderObjectWidget {
  final InkLight light;
  const InkColors({super.key, required this.light, required Widget super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderColors(light);
  @override
  void updateRenderObject(BuildContext context, covariant RenderObject renderObject) => (renderObject as _RenderColors).light = light;
}

class _RenderColors extends RenderProxyBox {
  InkLight _light;
  _RenderColors(this._light);
  set light(InkLight v) {
    if (identical(v, _light)) return;
    if (attached) _light.removeListener(_turned);
    _light = v;
    if (attached) v.addListener(_turned);
    _turned();
  }

  void _turned() {
    markNeedsPaint();
    if (alwaysNeedsCompositing != _was) {
      _was = alwaysNeedsCompositing;
      markNeedsCompositingBitsUpdate();
    }
  }

  late bool _was = alwaysNeedsCompositing;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _light.addListener(_turned);
  }

  @override
  void detach() {
    _light.removeListener(_turned);
    super.detach();
  }

  @override
  bool get alwaysNeedsCompositing => child != null && _light.value < 1;

  /// CSS's `grayscale(1 - v) opacity(.34 + .66v)`.
  static ColorFilter filter(double v) {
    double c(double own, double part, bool mine) => mine ? own + (1 - own) * v : part - part * v;
    const r = .2126, g = .7152, b = .0722;
    return ColorFilter.matrix([
      c(r, r, true), c(g, g, false), c(b, b, false), 0, 0, //
      c(r, r, false), c(g, g, true), c(b, b, false), 0, 0, //
      c(r, r, false), c(g, g, false), c(b, b, true), 0, 0, //
      0, 0, 0, .34 + .66 * v, 0,
    ]);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final v = Curves.ease.transform(_light.value);
    if (v >= 1) {
      layer = null;
      super.paint(context, offset);
    } else {
      layer = context.pushColorFilter(offset, filter(v), super.paint, oldLayer: layer as ColorFilterLayer?);
    }
  }
}

// ─── the page's controls ─────────────────────────────────────────────────────

/// What a keyboard can come to and press (an iPad's), with a ring round it while
/// it is there (`.lac :focus-visible`).
class LandingKeys extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final BorderRadius radius;
  final FocusNode? node;

  /// How far out from it the ring runs: inside it, where what is round it is cut off.
  final double ring;
  const LandingKeys({super.key, required this.child, required this.onTap, this.radius = BorderRadius.zero, this.node, this.ring = 5.5});

  @override
  State<LandingKeys> createState() => _LandingKeysState();
}

class _LandingKeysState extends State<LandingKeys> {
  bool _here = false;

  @override
  Widget build(BuildContext context) => FocusableActionDetector(
        enabled: widget.onTap != null,
        focusNode: widget.node,
        onShowFocusHighlight: (here) => setState(() => _here = here),
        actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onTap?.call())},
        child: CustomPaint(
          foregroundPainter: _here ? LandingRing(Tokens.of(context).fg, widget.radius, widget.ring) : null,
          child: GestureDetector(onTap: widget.onTap, behavior: HitTestBehavior.opaque, child: widget.child),
        ),
      );
}

/// 3 of the band's own words, 4 clear of what it is round.
class LandingRing extends CustomPainter {
  final Color color;
  final BorderRadius radius;
  final double out;
  const LandingRing(this.color, [this.radius = BorderRadius.zero, this.out = 5.5]);

  @override
  void paint(Canvas canvas, Size size) => canvas.drawRRect(
        radius.toRRect(Offset.zero & size).inflate(out),
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      );

  @override
  bool shouldRepaint(LandingRing oldDelegate) => oldDelegate.color != color || oldDelegate.radius != radius || oldDelegate.out != out;
}

/// A press target of the page's own: §49's answer to a hand, and a button's
/// (or a link's) name.
class LandingTap extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final String? label;
  final KitLiftFace face;
  final BorderRadius radius;
  final bool link;
  final FocusNode? node;

  /// A tab of the menu: it rises, but does not turn, and has nothing under it to cast on.
  final bool level;
  const LandingTap({super.key, required this.child, required this.onTap, this.label, this.face = KitLiftFace.type, this.radius = BorderRadius.zero, this.link = false, this.node, this.level = false});

  @override
  Widget build(BuildContext context) => Semantics(
        button: !link,
        link: link,
        label: label,
        excludeSemantics: label != null,
        onTap: label != null ? onTap : null,
        child: level
            ? KitLift.builder(
                moves: false,
                enabled: onTap != null,
                builder: (context, v, child) => Transform.translate(offset: Offset(0, MediaQuery.disableAnimationsOf(context) ? 0 : -AppMotion.liftRise * v), child: child),
                child: LandingKeys(onTap: onTap, radius: radius, node: node, ring: -6.5, child: child),
              )
            : KitLift(
                face: face,
                radius: radius,
                enabled: onTap != null,
                child: LandingKeys(onTap: onTap, radius: radius, node: node, child: child),
              ),
      );
}

/// The page's one button: its words, in its ground's color. [small] is the
/// menu's own.
class LandingButton extends StatelessWidget {
  final String text;
  final VoidCallback onTap;
  final Lp lp;
  final bool small;

  /// How large its words are, where that is not the page's own 17.5.
  final double? size;
  const LandingButton(this.text, {super.key, required this.lp, required this.onTap, this.small = false, this.size});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context), tight = lp.w <= 380;
    final (high, pad, size, round) = small ? (lp.small ? 40.0 : 42.0, lp.small ? (tight ? 12.0 : 14.0) : 18.0, lp.small ? (tight ? 14.5 : 15.0) : 16.0, 44.0) : (54.0, 25.0, 17.5, 52.0);
    final r = BorderRadius.circular(AppRadius.control(round));
    return LandingTap(
      onTap: onTap,
      face: KitLiftFace.ground,
      radius: r,
      child: Container(
        constraints: BoxConstraints(minHeight: high),
        padding: EdgeInsets.symmetric(horizontal: pad, vertical: 6),
        decoration: BoxDecoration(color: t.fg, borderRadius: r),
        child: Center(widthFactor: 1, heightFactor: 1, child: Text(text, softWrap: false, style: lp.sans(t, this.size ?? size, height: 1.1, weight: FontWeight.w600, color: t.bg))),
      ),
    );
  }
}

/// A band of the page: its ground, the part of the line that crosses it, its
/// words, and the quill over them. The ground goes a pixel under the next one, so
/// no seam shows where two meet between pixels.
class LandingBand extends StatelessWidget {
  final InkPage ink;
  final int at;
  final Band band;
  final bool dark;
  final Widget child;
  const LandingBand({super.key, required this.ink, required this.at, required this.band, required this.dark, required this.child});

  @override
  Widget build(BuildContext context) {
    final t = BandTokens.of(band, dark: dark);
    return TokenScope.over(
      t,
      child: CustomPaint(
        painter: LandingGround(t.bg),
        child: Stack(children: [
          Positioned.fill(child: ExcludeSemantics(child: RepaintBoundary(child: CustomPaint(painter: InkUnder(ink, at, line: t.accent, ground: t.bg))))),
          child,
          Positioned.fill(child: IgnorePointer(child: ExcludeSemantics(child: RepaintBoundary(child: CustomPaint(painter: InkOver(ink, at, line: t.accent)))))),
        ]),
      ),
    );
  }
}

class LandingGround extends CustomPainter {
  final Color color;
  const LandingGround(this.color);
  @override
  void paint(Canvas canvas, Size size) => canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height + 1), Paint()..color = color);
  @override
  bool shouldRepaint(LandingGround old) => old.color != color;
}

/// The scroll a link of the page makes: long ones take longer, none lingers.
void landingScrollTo(ScrollPosition p, double offset, {required bool still}) {
  final to = offset.clamp(p.minScrollExtent, p.maxScrollExtent);
  if (still) {
    p.jumpTo(to);
    return;
  }
  final screens = (to - p.pixels).abs() / math.max(1, p.viewportDimension);
  p.animateTo(to, duration: Duration(milliseconds: (420 + 160 * screens).clamp(420, 1500).round()), curve: Curves.easeInOutCubic);
}
