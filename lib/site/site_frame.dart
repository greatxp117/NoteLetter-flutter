// The frame of a page you meet before the app: sign in, setup, and its end
// (contracts screens/account.md, ADR-323; web's `pages/start/SiteFrame.jsx` and
// `styles/site-pages.css`). It is a page of the landing's: one window, one of
// the landing's colors, its menu's row at the top with the same line under it,
// and one quill. So nothing changes hands between the landing and the app.
//
// [SiteFrame.steps] puts setup's steps where the landing has the names of its
// parts: the line is written as far as the step you are on, with the quill at
// the end of it. [SiteFrame.quill] has the line go on round the page and become
// the big one, clear of what [SiteFrame.clear] is on.
import 'dart:math' as math;

import 'package:flutter/material.dart' show Icons, Scaffold, TextSelectionTheme, TextSelectionThemeData;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter/widgets.dart';

import '../theme/app_motion.dart';
import '../theme/tokens.dart';
import '../widgets/kit/kit.dart';
import '../widgets/kit/pen.dart' show inkCap;
import 'bands.dart';
import 'home_line.dart';
import 'landing_menu.dart' show landingRule;
import 'landing_parts.dart';
import 'site_controls.dart';

class SiteFrame extends StatefulWidget {
  final Band color;

  /// Back to the site: the logo's press.
  final VoidCallback? onLeave;

  /// The device's own way back: off the page, or a step back in setup. Null is
  /// the app's own, which leaves.
  final VoidCallback? onBack;

  /// A way back is drawn before the logo: a page with no *Back* of its own.
  final bool back;

  /// At the right of the row.
  final Widget? act;

  /// Setup's steps by name; which one this is, and which one it was come to from.
  final List<String> steps;
  final int at, from;
  final ValueChanged<int>? onStep;

  /// The line goes on round the page and is the quill.
  final bool quill;

  /// What the quill stands under, on a phone.
  final GlobalKey? clear;

  /// Under the page, and in reach whatever is scrolled.
  final Widget? foot;

  /// The page itself. It is given how tall it has to be, at least.
  final Widget Function(BuildContext context, Lp lp, double least) page;

  const SiteFrame({
    super.key,
    required this.color,
    required this.page,
    this.onLeave,
    this.onBack,
    this.back = false,
    this.act,
    this.steps = const [],
    this.at = 0,
    int? from,
    this.onStep,
    this.quill = false,
    this.clear,
    this.foot,
  }) : from = from ?? at;

  @override
  State<SiteFrame> createState() => _SiteFrameState();
}

class _SiteFrameState extends State<SiteFrame> with SingleTickerProviderStateMixin {
  late final _run = AnimationController(vsync: this, duration: const Duration(milliseconds: 560), value: widget.from == widget.at ? 1 : 0);
  final _head = GlobalKey(), _page = GlobalKey(), _scroll = ScrollController();
  late final _names = [for (final _ in widget.steps) GlobalKey()];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_run.value == 1) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _run.value = 1;
    } else if (!_run.isAnimating) {
      _run.forward();
    }
  }

  @override
  void dispose() {
    _run.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lp = Lp.of(context), t = BandTokens.page(widget.color, dark: Tokens.of(context).isDark);
    // over a keyboard on a short screen there is room for what is being typed, and not for a foot as well
    final keys = MediaQuery.viewInsetsOf(context).bottom, foot = keys > 0 && lp.h - keys < 460 ? null : widget.foot;
    final Widget page = LayoutBuilder(builder: (context, box) {
      // the page keeps its height while a keyboard is up, and is scrolled under it
      final least = box.maxHeight + (keys > 0 ? keys - (widget.foot == null ? 0 : lp.safe.bottom) : 0);
      final body = widget.page(context, lp, least);
      return SingleChildScrollView(
        controller: _scroll,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        child: ConstrainedBox(
          key: _page,
          constraints: BoxConstraints(minHeight: least, minWidth: box.maxWidth),
          child: widget.quill ? CustomPaint(painter: _HomePainter(lp, t.accent, widget.clear, _page), child: body) : body,
        ),
      );
    });

    return PopScope(
      canPop: widget.onBack == null,
      onPopInvokedWithResult: (gone, _) {
        if (!gone) widget.onBack?.call();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: KitD.statusBarOnGround(t.deep ? Brightness.dark : Brightness.light),
        child: TokenScope.over(
          t,
          child: TextSelectionTheme(
            data: TextSelectionThemeData(cursorColor: t.fg, selectionColor: t.accent.withValues(alpha: .34), selectionHandleColor: t.accent),
            child: PrimaryScrollController(
              controller: _scroll,
              child: Scaffold(
                backgroundColor: t.bg,
                body: DefaultTextStyle(
                  style: const TextStyle(),
                  child: Stack(fit: StackFit.expand, children: [
                    Padding(
                      padding: EdgeInsets.only(top: lp.head),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Expanded(child: page),
                        if (foot != null) Padding(padding: EdgeInsets.only(bottom: keys > 0 ? 0 : lp.safe.bottom), child: _oneLine(lp, foot)),
                      ]),
                    ),
                    Positioned(left: 0, right: 0, top: 0, height: lp.head, child: _oneLine(lp, _row(lp, t))),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The row and the foot are a line each, so large type is held there. On the
  /// page it is as large as it is asked to be.
  static Widget _oneLine(Lp lp, Widget child) => MediaQuery.withClampedTextScaling(maxScaleFactor: lp.w < 340 ? 1.05 : 1.2, child: child);

  Widget _row(Lp lp, Tokens t) {
    final logo = Row(mainAxisSize: MainAxisSize.min, children: [
      if (widget.back) ...[KitIcon(Icons.chevron_left, size: 20, color: t.fg), const SizedBox(width: 4)],
      KitLogo(size: lp.small ? (lp.w <= 380 ? 14.5 : 16.5) : 19, color: t.fg),
    ]);
    final left = widget.back ? lp.gut - 6 : lp.gut;
    return CustomPaint(
      key: _head,
      foregroundPainter: _RowPainter(
        lp: lp,
        color: t.accent,
        run: widget.steps.isEmpty ? null : CurvedAnimation(parent: _run, curve: AppMotion.easeQuill),
        ends: () => (_end(lp, widget.from), _end(lp, widget.at)),
      ),
      child: ColoredBox(
        color: t.bg,
        child: Padding(
          padding: EdgeInsets.only(top: lp.safe.top, right: lp.gut),
          child: Row(children: [
            if (widget.onLeave == null)
              Padding(padding: EdgeInsets.only(left: left), child: logo)
            else
              LandingTap(
                label: 'NoteLetter, back to the site',
                onTap: widget.onLeave,
                child: Container(height: 44, padding: EdgeInsets.only(left: left), alignment: Alignment.centerLeft, child: logo),
              ),
            Expanded(child: lp.named && widget.steps.isNotEmpty ? _steps(lp, t) : const SizedBox.shrink()),
            if (widget.act != null) ...[const SizedBox(width: 12), widget.act!],
          ]),
        ),
      ),
    );
  }

  /// A step behind you is a way back to it; the one you are on, and what is
  /// ahead, are only named.
  Widget _steps(Lp lp, Tokens t) => Padding(
        padding: EdgeInsets.only(left: 26 + lp.vw(4, 1.2, 22)),
        child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Row(children: [
          for (final (i, name) in widget.steps.indexed) ...[
            if (i > 0) SizedBox(width: lp.vw(24, 2.7, 48)),
            () {
              final word = SizedBox(
                key: _names[i],
                height: 44,
                child: Center(widthFactor: 1, child: Text(name, softWrap: false, style: lp.heading(t, 18, height: 1.2).copyWith(color: i > widget.at ? t.fgMuted : t.fg))),
              );
              return i < widget.at ? LandingTap(onTap: () => widget.onStep?.call(i), child: word) : Semantics(selected: i == widget.at, child: word);
            }(),
          ],
        ])),
      );

  /// How far along the row the line is written at step [i]: to the end of its
  /// name, or where the names have no room its share of the way.
  double _end(Lp lp, int i) {
    final width = lp.w - (lp.gut * .5 - 5) - (lp.gut - 3);
    var right = (width - 30) * (i + 1) / widget.steps.length;
    final name = _names[i].currentContext?.findRenderObject(), row = _head.currentContext?.findRenderObject();
    if (name is RenderBox && row is RenderBox && name.hasSize) right = name.localToGlobal(Offset(name.size.width, 0), ancestor: row).dx - (lp.gut - 3) + 4;
    return math.min(right, width - 26);
  }
}

/// The rule under the row, and over it, thick, as much as has been written, with
/// the quill at the end of it.
class _RowPainter extends CustomPainter {
  final Lp lp;
  final Color color;
  final Animation<double>? run;
  final (double, double) Function() ends;
  _RowPainter({required this.lp, required this.color, required this.run, required this.ends}) : super(repaint: run);

  @override
  void paint(Canvas canvas, Size size) {
    final ink = Paint()..color = color, y = size.height;
    canvas.drawRRect(RRect.fromLTRBR(lp.gut, y, size.width - lp.gut * .5 + 5, y + landingRule, const Radius.circular(landingRule / 2)), ink);
    final at = run;
    if (at == null) return;
    final (from, to) = ends();
    final x = lp.gut - 3, far = from + (to - from) * at.value, q = lp.small || lp.bar < 60 ? 19.0 : 27.0; // a low row's quill would stand on its logo
    canvas.drawRRect(RRect.fromLTRBR(x, y - 2, x + far, y + 6, const Radius.circular(4)), ink);
    canvas.translate(x - 1 + far, y + 5 - q);
    canvas.scale(q / 512);
    canvas.drawPath(KitQuill.path, ink);
  }

  @override
  bool shouldRepaint(_RowPainter oldDelegate) => true;
}

/// The line that goes round the page. It is laid as it is drawn, from where the
/// words end then: nothing is measured a frame late.
class _HomePainter extends CustomPainter {
  final Lp lp;
  final Color color;
  final GlobalKey? clear, page;
  const _HomePainter(this.lp, this.color, this.clear, this.page);

  @override
  void paint(Canvas canvas, Size size) {
    final words = clear?.currentContext?.findRenderObject(), box = page?.currentContext?.findRenderObject(), top = lp.head;
    // over the phone's own bar, which would cross it
    final h = top + size.height - lp.safe.bottom * .6;
    var end = h;
    if (words is RenderBox && box is RenderBox && words.hasSize) end = top + words.localToGlobal(Offset(0, words.size.height), ancestor: box).dy;
    final ink = homeLine(w: size.width, h: h, top: top, m: lp.gut, small: size.width <= 760, clear: end);
    if (ink == null) return;
    final paint = Paint()..color = color, k = ink.q / 512;
    canvas.translate(0, -top);
    canvas.drawPath(ink.path, paint);
    canvas.translate(ink.nib.dx - inkCap.dx * k, ink.nib.dy - inkCap.dy * k);
    canvas.scale(k);
    canvas.drawPath(KitQuill.path, paint);
  }

  @override
  bool shouldRepaint(_HomePainter oldDelegate) => true;
}

/// A page with one thing on it: sign in, the end of setup. Its words stand over
/// what they are about, in one column at the left.
class SiteOne extends StatelessWidget {
  final Lp lp;
  final double least;
  final String title, lede;
  final List<Widget> children;
  const SiteOne({super.key, required this.lp, required this.least, required this.title, required this.lede, required this.children});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context), tall = lp.w > 760, width = tall ? math.min(460.0, lp.w - 2 * lp.gut) : lp.w - 2 * lp.gut;
    final top = lp.svh(20, 5, 56), foot = tall ? lp.svh(20, 8, 88) : 28.0;
    return Padding(
      padding: EdgeInsets.fromLTRB(lp.gut, top, lp.gut, foot + lp.safe.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: math.max(0, least - top - foot - lp.safe.bottom)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: tall ? MainAxisAlignment.center : MainAxisAlignment.start,
          children: [
            LandingHeading(title, style: lp.siteTitle(t)),
            SizedBox(height: lp.small ? 10 : lp.svh(12, 2.4, 26)),
            SizedBox(width: width, child: Text(lede, style: lp.siteLede(t))),
            for (final c in children) SizedBox(width: width, child: c),
          ],
        ),
      ),
    );
  }
}

/// A step of setup: its question, and what answers it. Side by side where there
/// is room, and what is held stands at the foot of the question's side.
class SiteStep extends StatelessWidget {
  final Lp lp;
  final double least;
  final String title, lede;

  /// Under the question.
  final Widget? more;
  final List<Widget> children;
  final Widget? held;

  /// Between the answers, where that is not the page's own.
  final double? apart;
  const SiteStep({super.key, required this.lp, required this.least, required this.title, required this.lede, this.more, required this.children, this.held, this.apart});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context), small = lp.small, gap = apart ?? (small ? (lp.sv(4.5) - 18).clamp(12.0, 22.0) : lp.svh(14, 2.4, 24));
    final top = small ? (lp.sv(10) - 50).clamp(16.0, 48.0) : lp.svh(22, 8.5, 104), foot = small ? 10.0 : lp.svh(16, 3, 32);
    Widget inset(Widget child) => child is SiteBleed ? child : Padding(padding: EdgeInsets.symmetric(horizontal: lp.narrow ? lp.gut : 0), child: child);
    final say = inset(Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      LandingHeading(title, style: lp.siteTitle(t)),
      SizedBox(height: small ? 10 : lp.svh(12, 2.4, 26)),
      Builder(builder: (context) {
        final style = lp.siteLede(t);
        return ConstrainedBox(constraints: BoxConstraints(maxWidth: lp.ch(lp.narrow ? 46 : 34, style)), child: Text(lede, style: style));
      }),
      ?more,
    ]));
    final answers = Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      for (final (i, c) in children.indexed) ...[if (i > 0) SizedBox(height: gap), inset(c)],
    ]);
    final apartRows = small ? (lp.sv(6) - 26).clamp(14.0, 28.0) : lp.svh(18, 3, 32);
    if (lp.narrow) {
      return Padding(
        padding: EdgeInsets.only(top: top, bottom: foot),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          say,
          SizedBox(height: apartRows),
          answers,
          if (held != null) ...[SizedBox(height: apartRows), inset(held!)],
        ]),
      );
    }
    return Padding(
      padding: EdgeInsets.fromLTRB(lp.gut, top, lp.gut, foot),
      child: _Sides(gap: lp.vw(32, 5, 90), row: apartRows, least: math.max(0, least - top - foot), children: [say, answers, held ?? const SizedBox.shrink()]),
    );
  }
}

/// Goes to the edges of a phone's page: a row that is scrolled sideways.
class SiteBleed extends StatelessWidget {
  final Widget child;
  const SiteBleed({super.key, required this.child});

  @override
  Widget build(BuildContext context) => child;
}

/// The question at the left, the answers at the right, and what is held at the
/// foot of the left.
class _Sides extends MultiChildRenderObjectWidget {
  final double gap, row, least;
  const _Sides({required this.gap, required this.row, required this.least, required super.children});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderSides(gap, row, least);

  @override
  void updateRenderObject(BuildContext context, covariant RenderObject renderObject) => (renderObject as _RenderSides).set(gap, row, least);
}

class _SideData extends ContainerBoxParentData<RenderBox> {}

class _RenderSides extends RenderBox with ContainerRenderObjectMixin<RenderBox, _SideData>, RenderBoxContainerDefaultsMixin<RenderBox, _SideData> {
  double _gap, _row, _least;
  _RenderSides(this._gap, this._row, this._least);

  void set(double gap, double row, double least) {
    if (gap == _gap && row == _row && least == _least) return;
    _gap = gap;
    _row = row;
    _least = least;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _SideData) child.parentData = _SideData();
  }

  @override
  void performLayout() {
    final side = (constraints.maxWidth - _gap) / 2, box = BoxConstraints(minWidth: side, maxWidth: side);
    final say = firstChild!, does = childAfter(say)!, held = childAfter(does)!;
    for (final c in [say, does, held]) {
      c.layout(box, parentUsesSize: true);
    }
    final under = held.size.height == 0 ? 0.0 : _row + held.size.height;
    final height = math.max(_least, math.max(say.size.height + under, does.size.height));
    size = constraints.constrain(Size(constraints.maxWidth, height));
    (does.parentData! as _SideData).offset = Offset(side + _gap, 0);
    (held.parentData! as _SideData).offset = Offset(0, size.height - held.size.height);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) => defaultHitTestChildren(result, position: position);

  @override
  void paint(PaintingContext context, Offset offset) => defaultPaint(context, offset);
}

/// The next step comes up from the foot of the window, and the one before it
/// comes down from the top, as the landing's parts do. Asked for less motion, the
/// step is there at once.
class SiteTurn extends StatefulWidget {
  final bool back;

  /// Each step has a key of its own.
  final Widget child;
  const SiteTurn({super.key, required this.back, required this.child});

  @override
  State<SiteTurn> createState() => _SiteTurnState();
}

class _SiteTurnState extends State<SiteTurn> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 520), value: 1)
    ..addStatusListener((s) {
      if (s.isCompleted && _left != null) setState(() => _left = null);
    });
  Widget? _left;
  bool _back = false;

  @override
  void didUpdateWidget(SiteTurn old) {
    super.didUpdateWidget(old);
    if (old.child.key == widget.child.key) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _left = null;
      return;
    }
    // gone back to while it was still leaving: it is the one that comes
    _left = old.child;
    _back = widget.back;
    _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget at(Widget child, double from, double to, {bool leaving = false}) => SlideTransition(
          key: ValueKey(child.key),
          position: _left == null
              ? const AlwaysStoppedAnimation(Offset.zero)
              : _c.drive(CurveTween(curve: _back ? AppMotion.easeInOut : AppMotion.easeQuill)).drive(Tween(begin: Offset(0, from), end: Offset(0, to))),
          child: IgnorePointer(ignoring: leaving, child: ExcludeSemantics(excluding: leaving, child: child)),
        );
    final left = _left, here = at(widget.child, _back ? -.24 : 1, 0);
    return ClipRect(
      child: Stack(fit: StackFit.expand, children: [
        if (left == null) here else ...(_back ? [here, at(left, 0, 1, leaving: true)] : [at(left, 0, -.24, leaving: true), here]),
      ]),
    );
  }
}
