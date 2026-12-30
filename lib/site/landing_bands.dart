// The landing's parts under the film (ADR-317): web's `pages/landing/Parts.jsx`
// and landing-page.css. [LandingMarks] keys what the page's line is laid by, so
// the line is drawn to where these stand and nothing about their layout is
// written twice.
//
// Each part is a page that is seen whole: a window tall, and what is in it takes
// its size from the window's height as much as from its width (Xavier 2026-12-30:
// "We might need to shrink each page so that you can view the whole thing on one
// screen"). A window too short for its words, or a reader's larger text, still gets
// all of them, and the part is then taller.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../state/theme_notifier.dart';
import '../theme/app_radius.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import '../widgets/kit/kit_lift.dart';
import '../widgets/kit/kit_shell.dart' show KitLogo;
import 'ink_line.dart';
import 'ink_page.dart';
import 'landing_copy.dart';
import 'landing_library.dart';
import 'landing_parts.dart';

/// A key on each thing the line goes to.
class LandingMarks {
  final bands = [for (var i = 0; i < 8; i++) GlobalKey()];
  final say = GlobalKey(), title = GlobalKey(), start = GlobalKey(), from = GlobalKey(), shelf = GlobalKey();
  final stands = [for (final _ in LandingLibrary.shelf) GlobalKey()];
  final things = [for (final _ in LandingLibrary.reads) GlobalKey()];
  final keys = [GlobalKey(), GlobalKey(), GlobalKey()];
  final letters = GlobalKey(), sheet = GlobalKey();
  final written = [for (final _ in letter) GlobalKey()];
  final hops = GlobalKey(), day = GlobalKey();
  final faq = GlobalKey(), close = GlobalKey(), lede = GlobalKey();

  /// The sample letter's paragraphs, in the order they are written.
  static final letter = [
    LandingLibrary.letterTitle,
    LandingLibrary.letterNote,
    for (final (said, from) in LandingLibrary.letterQuotes) ...[said, from],
  ];

  /// How much the pen turns on, but for the answers, which change.
  static final counts = {
    InkPass.stand: LandingLibrary.shelf.length,
    InkPass.read: LandingLibrary.reads.length,
    InkPass.word: letter.fold(0, (n, p) => n + InkWords.count(p)),
    InkPass.hop: inkDays.length,
    ...answers(0),
  };

  /// How many covers stand at the headline.
  static int stood(Lp lp) => lp.small ? 3 : 5;

  static const keyed = [InkPass.key0, InkPass.key1, InkPass.key2];
  static Map<InkPass, int> answers(int asked) => {
        for (final (i, k) in keyed.indexed) k: InkWords.count(LandingLibrary.asks[asked].found[i].key),
      };
}

/// A part: a window tall, or as tall as what is in it, which is spread down it.
/// Its last is at its foot, so one that stands in the middle has nothing after it.
class _Part extends StatelessWidget {
  final Lp lp;
  final Key? box;

  /// What is left under the last of it, over the phone's home bar.
  final double foot;

  /// Its children keep the page's margins themselves.
  final bool wide;
  final List<Widget> children;
  const _Part({required this.lp, this.box, required this.foot, this.wide = false, required this.children});

  @override
  Widget build(BuildContext context) => Container(
        key: box,
        constraints: BoxConstraints(minHeight: lp.h),
        padding: EdgeInsets.fromLTRB(wide ? 0 : lp.gut, lp.head + lp.air, wide ? 0 : lp.gut, foot + lp.safe.bottom),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: children),
      );
}

/// A part's heading, and at its foot what takes the rest of the window: no
/// shorter than [least] and, where there is room, no taller than [most].
class _Rest extends MultiChildRenderObjectWidget {
  final double least, most;
  _Rest({required this.least, required this.most, required Widget head, required Widget rest}) : super(children: [head, rest]);

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderRest(least, most);
  @override
  void updateRenderObject(BuildContext context, covariant RenderObject renderObject) => (renderObject as _RenderRest)
    ..least = least
    ..most = most;
}

class _RestData extends ContainerBoxParentData<RenderBox> {}

class _RenderRest extends RenderBox with ContainerRenderObjectMixin<RenderBox, _RestData>, RenderBoxContainerDefaultsMixin<RenderBox, _RestData> {
  double _least, _most;
  _RenderRest(this._least, this._most);
  set least(double v) {
    if (v == _least) return;
    _least = v;
    markNeedsLayout();
  }

  set most(double v) {
    if (v == _most) return;
    _most = v;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _RestData) child.parentData = _RestData();
  }

  @override
  void performLayout() {
    final head = firstChild!, rest = lastChild!, w = constraints.maxWidth;
    head.layout(BoxConstraints.tightFor(width: w), parentUsesSize: true);
    final h = math.min(_most, math.max(_least, constraints.minHeight - head.size.height));
    rest.layout(BoxConstraints.tightFor(width: w, height: h));
    size = constraints.constrain(Size(w, head.size.height + h));
    (rest.parentData! as _RestData).offset = Offset(0, size.height - h);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) => defaultHitTestChildren(result, position: position);
  @override
  void paint(PaintingContext context, Offset offset) => defaultPaint(context, offset);
}

/// A heading and its paragraph: side by side on a wide page, on one line.
/// [before] and [more] are said where there is room for them.
class _Two extends StatelessWidget {
  final Lp lp;
  final String head, lede;
  final String? before, more;
  const _Two(this.lp, this.head, this.lede, {this.before, this.more});

  @override
  Widget build(BuildContext context) {
    final h = LandingHeading(head, style: lp.h2(Tokens.of(context)));
    final p = LandingLede([if (!lp.small) ?before, lede, if (!lp.small) ?more].join(' '), lp: lp);
    if (lp.narrow) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [h, const SizedBox(height: 14), Align(alignment: Alignment.centerLeft, child: p)]);
    return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      Expanded(flex: 7, child: h),
      SizedBox(width: lp.vw(24, 5, 84)),
      Expanded(flex: 5, child: Align(alignment: Alignment.bottomLeft, heightFactor: 1, child: p)),
    ]);
  }
}

/// [children] in [cols] columns, each row as tall as its tallest and set at its
/// top, or at its [foot].
class _Grid extends StatelessWidget {
  final int cols;
  final double gap, rowGap;
  final bool foot;
  final List<Widget> children;
  const _Grid({required this.cols, required this.gap, required this.rowGap, this.foot = false, required this.children});

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var i = 0; i < children.length; i += cols) ...[
          if (i > 0) SizedBox(height: rowGap),
          Row(crossAxisAlignment: foot ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: [
            for (var k = i; k < i + cols; k++) ...[
              if (k > i) SizedBox(width: gap),
              Expanded(child: k < children.length ? children[k] : const SizedBox.shrink()),
            ],
          ]),
        ],
      ]);
}

// ─── the headline ────────────────────────────────────────────────────────────

class LandingSay extends StatelessWidget {
  final Lp lp;
  final InkPage ink;
  final LandingMarks marks;
  final VoidCallback onSignUp;
  const LandingSay({super.key, required this.lp, required this.ink, required this.marks, required this.onSignUp});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context), small = lp.small, narrow = lp.narrow;
    final size = small ? math.min(lp.w * .14, lp.sv(8.6)) : (narrow ? math.min(lp.w * .11, lp.sv(14)) : [lp.w * .086, lp.sv(15.4), 190.0].reduce(math.min));
    final start = LandingButton(key: marks.start, LandingCopy.start, lp: lp, onTap: onSignUp, size: 18, tall: small ? 50 : 54);
    final quiet = lp.sans(t, small ? 14.5 : 16, height: 1.4, color: t.fgMuted), scaler = MediaQuery.textScalerOf(context);
    final from = LayoutBuilder(
      builder: (context, box) => Align(
        alignment: Alignment.centerLeft,
        widthFactor: 1,
        heightFactor: 1,
        child: SizedBox(
          key: marks.from,
          width: balanced(LandingCopy.from, quiet, math.min(box.maxWidth, lp.ch(small ? 21 : 27, quiet)), scaler),
          child: Text(LandingCopy.from, style: quiet),
        ),
      ),
    );
    final act = small
        ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [start, const SizedBox(height: 12), from])
        : Row(children: [start, const SizedBox(width: 30), Flexible(child: from)]);
    final top = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ConstrainedBox(
        key: marks.title,
        constraints: BoxConstraints(maxWidth: size * 8.9),
        child: LandingHeading(LandingCopy.headline, style: lp.display(t, size, height: .95)),
      ),
      SizedBox(height: small ? 12 : math.min(lp.sv(2.8), 34)),
      LandingLede(LandingCopy.headlineLede, lp: lp, ch: 47),
      SizedBox(height: small ? 16 : math.min(lp.sv(2.8), 30)),
      act,
    ]);
    // the covers stand on the line, and the first big quill at the end of it, clear of the words over them
    final on = LandingLibrary.shelf.take(LandingMarks.stood(lp)).toList(), lights = ink.lights[InkPass.stand]!, gap = small ? 8.0 : lp.vw(8, 1.2, 24);
    final shelf = ExcludeSemantics(
      child: Row(key: marks.shelf, crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (final (i, of) in on.indexed) ...[
          if (i > 0) SizedBox(width: gap),
          Expanded(child: KeyedSubtree(key: marks.stands[i], child: InkStands(light: lights[i], child: LandingCover(of)))),
        ],
      ]),
    );
    return _Part(
      lp: lp,
      box: marks.say,
      foot: small ? lp.svh(30, 6, 56) : lp.svh(44, 8.4, 120),
      children: [
        top,
        Align(
          alignment: Alignment.bottomLeft,
          child: Padding(
            padding: EdgeInsets.only(top: small ? 14 : 22),
            child: SizedBox(width: small ? math.min(lp.w * .47, lp.sv(30)) : math.min(lp.w * .4, lp.sv(70)), child: shelf),
          ),
        ),
      ],
    );
  }
}

// ─── what it reads ───────────────────────────────────────────────────────────

class LandingReads extends StatelessWidget {
  final Lp lp;
  final InkPage ink;
  final LandingMarks marks;
  const LandingReads({super.key, required this.lp, required this.ink, required this.marks});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context), small = lp.small, two = lp.w <= 1259, lights = ink.lights[InkPass.read]!;
    final h3 = lp.heading(t, small ? (lp.w <= 359 ? 15.5 : 17.5) : lp.fit(19, 1.6, 3, 34), height: 1.06), p = lp.sans(t, lp.fit(15, 1.08, 2, 21), height: 1.36);
    final cover = small ? lp.svh(34, 6, 50) : (two ? math.min(lp.w * .09, lp.sv(6.4)) : math.min(lp.w * .066, lp.sv(12.8)));
    return _Part(
      lp: lp,
      foot: 0,
      children: [
        _Two(lp, LandingCopy.reads, LandingCopy.readsLede, more: LandingCopy.readsMore),
        // each kind on the shelf the line makes, its name beside it
        Padding(
          padding: EdgeInsets.fromLTRB(0, small ? 14 : (two ? 18 : 28), lp.clear, small ? 26 : (two ? lp.svh(26, 3.8, 34) : 44)),
          child: _Grid(
            cols: two ? 2 : 5,
            gap: small ? 20 : (two ? lp.vw(26, 5, 64) : lp.vw(18, 2.2, 56)),
            rowGap: small ? lp.svh(18, 3, 30) : (two ? lp.svh(26, 4.4, 56) : lp.svh(48, 9, 130)),
            foot: true,
            children: [
              for (final (i, (of, kind, how)) in LandingLibrary.reads.indexed)
                Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  SizedBox(key: marks.things[i], width: cover, child: InkColors(light: lights[i], child: LandingCover(of))),
                  SizedBox(width: small ? 10 : (two ? lp.vw(14, 2, 24) : lp.vw(12, 1.1, 26))),
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(bottom: small ? 4 : 7),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                        LandingWhole(kind, style: h3),
                        if (!small) ...[const SizedBox(height: 6), Text(how, style: p)],
                      ]),
                    ),
                  ),
                ]),
            ],
          ),
        ),
        const SizedBox.shrink(),
      ],
    );
  }
}

// ─── asking ──────────────────────────────────────────────────────────────────

class LandingAsk extends StatefulWidget {
  final Lp lp;
  final InkPage ink;
  final LandingMarks marks;
  const LandingAsk({super.key, required this.lp, required this.ink, required this.marks});

  @override
  State<LandingAsk> createState() => LandingAskState();
}

class LandingAskState extends State<LandingAsk> {
  int asked = 0;

  @override
  void didUpdateWidget(LandingAsk oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.ink != widget.ink) LandingMarks.answers(asked).forEach(widget.ink.relight);
  }

  void _press(int i) {
    if (i == asked) return;
    LandingMarks.answers(i).forEach(widget.ink.relight);
    setState(() => asked = i);
    widget.ink.asked();
  }

  /// The three key lines share one size: the largest at which the widest still
  /// fits its column.
  double _keySize(Tokens t, double column) {
    final style = widget.lp.display(t, 100, height: 1.16);
    final widest = LandingLibrary.asks[asked].found.map((f) => textWidth(f.key, style)).reduce(math.max);
    return column / widest * 100 * .985;
  }

  @override
  Widget build(BuildContext context) {
    final lp = widget.lp, t = Tokens.of(context), small = lp.small, q = LandingLibrary.asks[asked];
    final cover = small ? lp.svh(32, 5.3, 50) : math.min(lp.w * .056, lp.sv(9)), gap = small ? 16.0 : lp.vw(20, 4, 64), full = lp.w - 2 * lp.gut;
    final size = math.min(small ? 30.0 : math.max(26.0, math.min(76.0, lp.sv(6.4))), _keySize(t, small ? full : full - cover - gap));
    final key = lp.display(t, size, height: 1.16), said = lp.sans(t, small ? 15.5 : lp.fit(16.5, 1.3, 2.3, 22), height: 1.4);
    final why = lp.sans(t, small ? 15.5 : lp.fit(16, 1.2, 2.1, 20), height: 1.45);
    Widget sides(Widget child) => Padding(padding: EdgeInsets.symmetric(horizontal: lp.gut), child: child);

    Widget words(int i) => InkWords(
          q.found[i].key,
          lights: widget.ink.lights[LandingMarks.keyed[i]]!,
          style: key,
          off: t.fg,
          on: t.siteMarked,
          para: widget.marks.keys[i],
          scaler: TextScaler.noScaling,
          wrap: false,
        );
    Widget more(LandingAnswer f) => Text.rich(TextSpan(style: said, children: [
          TextSpan(text: '${f.more} '),
          // web's is an inline box: it goes to the next line whole
          TextSpan(text: f.from.replaceAll(' ', '\u00a0'), semanticsLabel: f.from, style: const TextStyle(fontWeight: FontWeight.w700)),
        ]));
    Widget thing(LandingAnswer f) => SizedBox(width: cover, child: LandingCover(f.of, read: true));

    Widget answer(int i) {
      final f = q.found[i];
      if (small) {
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          words(i),
          const SizedBox(height: 8),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: more(f)), SizedBox(width: gap), thing(f)]),
        ]);
      }
      return Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [words(i), SizedBox(height: lp.svh(7, 1.2, 16)), more(f)])),
        SizedBox(width: gap),
        thing(f),
      ]);
    }

    final questions = [
      for (final (i, a) in LandingLibrary.asks.indexed) _Question(a.q, key: ValueKey('ask-$i'), lp: lp, on: i == asked, onTap: () => _press(i)),
    ];
    return _Part(
      lp: lp,
      foot: lp.svh(14, 2.4, 44),
      wide: true,
      children: [
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          sides(_Two(lp, LandingCopy.ask, LandingCopy.askLede, before: LandingCopy.askMore)),
          SizedBox(height: lp.svh(14, 2.6, 34)),
          Semantics(
            container: true,
            explicitChildNodes: true,
            label: LandingCopy.askSamples,
            // one row on a phone, that a finger moves: three rows of questions would push the answers off its one window
            child: small
                ? SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    primary: false,
                    clipBehavior: Clip.none,
                    padding: EdgeInsets.symmetric(horizontal: lp.gut, vertical: 4),
                    child: Row(children: [for (final (i, q) in questions.indexed) ...[if (i > 0) const SizedBox(width: 12), q]]),
                  )
                : sides(Wrap(spacing: 12, runSpacing: 10, children: questions)),
          ),
        ]),
        Padding(
          padding: EdgeInsets.fromLTRB(lp.gut, small ? 14 : lp.svh(16, 2.9, 48), lp.gut, small ? 10 : lp.svh(8, 1.5, 34)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (var i = 0; i < 3; i++) ...[if (i > 0) SizedBox(height: small ? lp.svh(16, 3, 30) : lp.svh(18, 3.4, 64)), answer(i)],
          ]),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: EdgeInsets.only(left: lp.gut, right: lp.gut + lp.clear),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: lp.ch(86, why)),
              child: Text('${LandingCopy.askSaid}${q.word}${LandingCopy.askWhy}${small ? '' : ' ${LandingCopy.askWhyMore}'}', style: why),
            ),
          ),
        ),
      ],
    );
  }
}

/// `.lp-q`.
class _Question extends StatelessWidget {
  final Lp lp;
  final String text;
  final bool on;
  final VoidCallback onTap;
  const _Question(this.text, {super.key, required this.lp, required this.on, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context), r = BorderRadius.circular(AppRadius.control(52));
    return Semantics(
      selected: on,
      child: LandingTap(
        onTap: onTap,
        face: KitLiftFace.ground,
        radius: r,
        child: Container(
          constraints: BoxConstraints(minHeight: lp.small ? 44 : lp.svh(44, 5.9, 52)),
          padding: EdgeInsets.symmetric(horizontal: lp.small ? 17 : 20, vertical: 6),
          decoration: BoxDecoration(color: on ? t.fg : null, borderRadius: r, border: Border.all(color: t.fg, width: 2)),
          child: Align(
            alignment: Alignment.centerLeft,
            widthFactor: 1,
            heightFactor: 1,
            child: Text(text, style: lp.sans(t, lp.small ? 15.5 : 17, height: 1.2, weight: FontWeight.w600, color: on ? t.bg : t.fg)),
          ),
        ),
      ),
    );
  }
}

// ─── the letter ──────────────────────────────────────────────────────────────

class LandingLetter extends StatelessWidget {
  final Lp lp;
  final InkPage ink;
  final LandingMarks marks;
  const LandingLetter({super.key, required this.lp, required this.ink, required this.marks});

  static const _days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
  static const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  static String today(DateTime d) => '${_days[d.weekday - 1]}, ${_months[d.month - 1]} ${d.day}';

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context), small = lp.small, under = lp.w <= 860;
    final dt = lp.heading(t, small ? (lp.w <= 360 ? 14.5 : (lp.w <= 380 ? 15 : 16)) : lp.fit(20, 1.75, 3.1, 32), height: small ? 1.15 : 1.1), dd = lp.sans(t, lp.fit(16, 1.18, 2.1, 20), height: 1.42);
    final name = LandingHeading(LandingCopy.letter, style: lp.h2(t)), row = lp.svh(10, small ? 2 : 2.2, 26);
    Widget facts(int from, int to) => Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          for (final (i, (what, how)) in LandingCopy.letterFacts.sublist(from, to).indexed)
            if (small)
              Padding(padding: EdgeInsets.only(top: i == 0 ? 0 : 5), child: Text(what, style: dt))
            else ...[
              SizedBox(height: lp.svh(10, 2, 28)),
              Text(what, style: dt),
              const SizedBox(height: 4),
              ConstrainedBox(constraints: BoxConstraints(maxWidth: lp.ch(42, dd)), child: Text(how, style: dd)),
            ],
        ]);
    // what is said of it, and the letter under that or beside it
    final says = small
        ? Wrap(spacing: lp.w <= 380 ? 12 : 22, runSpacing: 5, children: [facts(0, 2), facts(2, 4)])
        : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: facts(0, 2)), SizedBox(width: lp.vw(18, 4, 40)), Expanded(child: facts(2, 4))]);
    final sheet = _sheet(t);
    return _Part(
      lp: lp,
      box: marks.letters,
      foot: small ? lp.svh(42, 6.7, 52) : lp.svh(56, 9.4, 110),
      children: [
        const SizedBox.shrink(),
        under
            ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [name, SizedBox(height: row), says, SizedBox(height: row), small ? _Wider(by: 6, child: sheet) : sheet])
            : Row(children: [
                Expanded(flex: 7, child: sheet),
                SizedBox(width: lp.vw(36, 6, 100)),
                Expanded(flex: 5, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [name, SizedBox(height: lp.svh(8, 2, 26)), facts(0, 4)])),
              ]),
        const SizedBox.shrink(),
      ],
    );
  }

  Widget _sheet(Tokens t) {
    final small = lp.small, ink_ = t.siteSheetInk, unwritten = ink_.withValues(alpha: 0), lights = ink.lights[InkPass.word]!;
    final hd = lp.sans(t, small ? 14 : 15.5, weight: FontWeight.w600, color: ink_);
    final title = lp.display(t, small ? lp.fit(25, 8.4, 4.4, 34) : lp.fit(30, 4, 7, 78), height: 1.02, color: ink_);
    final note = lp.sans(t, small ? 15.5 : lp.fit(16, 1.3, 2.35, 22), height: small ? 1.38 : 1.45, color: ink_);
    final said = lp.serif(SerifRole.reading, t, small ? lp.svh(16, 2.5, 18.5) : lp.fit(17.5, 1.6, 2.9, 29), height: small ? 1.34 : 1.38, color: ink_);
    final from = lp.sans(t, small ? 13.5 : lp.vw(14.5, 1.05, 18), weight: FontWeight.w700, color: ink_);
    // each paragraph's own words, of all the letter's in a row
    var n = 0;
    final mine = [for (final text in LandingMarks.letter) lights.sublist(n, n += InkWords.count(text))];
    Widget words(int i, TextStyle style, {bool window = false}) => InkWords(
          LandingMarks.letter[i],
          lights: mine[i],
          style: style,
          off: unwritten,
          on: ink_,
          para: marks.written[i],
          scaler: window ? TextScaler.noScaling : lp.scaler,
        );

    return Semantics(
      container: true,
      label: LandingCopy.letterSample,
      child: Container(
        key: marks.sheet,
        padding: small ? EdgeInsets.symmetric(horizontal: 18, vertical: lp.svh(12, 2.15, 16)) : EdgeInsets.all(lp.fit(18, 2.7, 4.2, 60)),
        decoration: BoxDecoration(color: t.siteSheet, borderRadius: AppRadius.xsR, boxShadow: t.shadowLift),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            padding: EdgeInsets.only(bottom: small ? 7 : lp.svh(8, 1.5, 16)),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: ink_, width: 2))),
            child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 14, runSpacing: 2, children: [
              KitLogo(size: small ? 15.5 : 19, color: ink_),
              Text(today(DateTime.now()), softWrap: false, style: hd),
            ]),
          ),
          SizedBox(height: small ? 11 : lp.svh(12, 2.6, 34)),
          LayoutBuilder(
            builder: (context, box) => Align(
              alignment: Alignment.topLeft,
              heightFactor: 1,
              child: SizedBox(width: balanced(LandingMarks.letter[0], title, box.maxWidth), child: Semantics(header: true, child: words(0, title, window: true))),
            ),
          ),
          SizedBox(height: small ? 5 : lp.svh(6, 1.2, 14)),
          Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(constraints: BoxConstraints(maxWidth: lp.ch(44, note)), child: words(1, note)),
          ),
          for (var i = 2; i < LandingMarks.letter.length; i += 2) ...[
            SizedBox(height: small ? lp.svh(8, 1.42, 11) : lp.svh(11, 2.4, 30)),
            words(i, said),
            SizedBox(height: small ? 2 : 4),
            words(i + 1, from),
          ],
        ]),
      ),
    );
  }
}

/// [by] wider than its place on either side (`margin-inline: -6px`).
class _Wider extends StatelessWidget {
  final double by;
  final Widget child;
  const _Wider({required this.by, required this.child});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) => Transform.translate(
          offset: Offset(-by, 0),
          child: OverflowBox(
            alignment: Alignment.topLeft,
            minWidth: box.maxWidth + 2 * by,
            maxWidth: box.maxWidth + 2 * by,
            fit: OverflowBoxFit.deferToChild,
            child: child,
          ),
        ),
      );
}

// ─── study ───────────────────────────────────────────────────────────────────

class LandingStudy extends StatelessWidget {
  final Lp lp;
  final InkPage ink;
  final LandingMarks marks;
  const LandingStudy({super.key, required this.lp, required this.ink, required this.marks});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context), small = lp.small, places = hopPlaces(w: lp.w, gut: lp.gut, x: lp.gut), lights = ink.lights[InkPass.hop]!;
    final word = lp.sans(t, lp.vw(15, 1.25, 20), height: 1.4, weight: FontWeight.w600), number = lp.display(t, small ? lp.vw(30, 9.6, 44) : lp.fit(36, 5.6, 10, 110), height: 1);
    final faint = Color.lerp(t.bg, t.fg, .34)!;
    Widget day(int i) => Column(key: i == 0 ? marks.day : null, mainAxisSize: MainAxisSize.min, children: [
          Text(LandingCopy.day, textScaler: TextScaler.noScaling, style: word),
          ListenableBuilder(
            listenable: lights[i],
            builder: (context, _) => Text('${inkDays[i]}', textScaler: TextScaler.noScaling, style: number.copyWith(color: Color.lerp(faint, t.fg, Curves.ease.transform(lights[i].value)))),
          ),
        ]);

    return Container(
      constraints: BoxConstraints(minHeight: lp.h),
      padding: EdgeInsets.fromLTRB(lp.gut, lp.head + lp.air, lp.gut, lp.svh(20, 4.4, 60) + lp.safe.bottom),
      child: _Rest(
        least: small ? 220 : lp.svh(220, 42, 620),
        most: small ? math.min(330, lp.w * .58) : lp.w * .58,
        head: _Two(lp, LandingCopy.study, LandingCopy.studyLede),
        // each day stands under the end of its hop
        rest: Semantics(
          container: true,
          label: LandingCopy.days,
          child: Stack(key: marks.hops, clipBehavior: Clip.none, fit: StackFit.expand, children: [
            for (final (i, left) in places.indexed)
              Positioned(left: left, bottom: 0, child: FractionalTranslation(translation: Offset(i == places.length - 1 ? -1 : -.5, 0), child: day(i))),
          ]),
        ),
      ),
    );
  }
}

// ─── questions ───────────────────────────────────────────────────────────────

/// All six are answered on a page with room for them. A phone has room for the
/// questions and one answer: pressed, another opens in its place.
class LandingQuestions extends StatefulWidget {
  final Lp lp;
  final LandingMarks marks;
  const LandingQuestions({super.key, required this.lp, required this.marks});

  @override
  State<LandingQuestions> createState() => _LandingQuestionsState();
}

class _LandingQuestionsState extends State<LandingQuestions> {
  int _open = 0;

  @override
  Widget build(BuildContext context) {
    final lp = widget.lp, t = Tokens.of(context), small = lp.small, q = lp.heading(t, small ? 18.5 : lp.fit(21, 1.9, 3.4, 36), height: 1.12);
    final a = lp.sans(t, small ? 15.5 : lp.fit(16, 1.2, 2.2, 22), height: 1.45);
    Widget folded(int i, String ask, String say) {
      final open = i == _open;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Semantics(
          header: true,
          expanded: open,
          child: LandingTap(
            onTap: () => setState(() => _open = open ? -1 : i),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Row(children: [Expanded(child: Text(ask, style: q)), const SizedBox(width: 12), LandingChevron(down: open, size: 18, color: t.fg)]),
            ),
          ),
        ),
        if (open) Padding(padding: const EdgeInsets.only(right: 34, bottom: 10), child: Text(say, style: a)),
      ]);
    }

    return _Part(
      lp: lp,
      foot: lp.svh(24, 5, 64),
      children: [
        LandingHeading(LandingCopy.questions, words: widget.marks.faq, style: lp.h2(t)),
        Padding(
          padding: EdgeInsets.only(top: small ? 34 : lp.svh(64, 11, 130), right: lp.clear),
          child: _Grid(
            cols: small ? 1 : (lp.narrow ? 2 : 3),
            gap: lp.vw(28, 4.4, 88),
            rowGap: small ? 0 : lp.svh(26, 6, 90),
            children: [
              for (final (i, (ask, say)) in LandingCopy.answers.indexed)
                small
                    ? folded(i, ask, say)
                    : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [LandingWhole(ask, style: q), const SizedBox(height: 8), Text(say, style: a)]),
            ],
          ),
        ),
        const SizedBox.shrink(),
      ],
    );
  }
}

// ─── the close, and the foot in its color ────────────────────────────────────

class LandingClose extends StatelessWidget {
  final Lp lp;
  final LandingMarks marks;
  final VoidCallback onSignUp;
  const LandingClose({super.key, required this.lp, required this.marks, required this.onSignUp});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context), small = lp.small;
    final size = small ? math.min(lp.w * .14, lp.sv(8.8)) : [lp.w * .0945, lp.sv(14.4), 200.0].reduce(math.min), style = lp.display(t, size, height: .95);
    return Container(
      key: marks.close,
      // It and the foot are one window. The page always comes to rest there, and the band's edge must not rest in the menu: 8 more, and
      // it is just out of the window.
      constraints: BoxConstraints(minHeight: math.max(lp.h - lp.foot + 8, 470)),
      padding: EdgeInsets.fromLTRB(lp.gut, lp.head + lp.air, lp.gut, 0),
      alignment: Alignment.topLeft,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Semantics(
          header: true,
          label: LandingCopy.close.join(' '),
          excludeSemantics: true,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final s in LandingCopy.close) Text(s, softWrap: false, overflow: TextOverflow.visible, textScaler: TextScaler.noScaling, style: style),
          ]),
        ),
        SizedBox(height: lp.svh(14, 3, 34)),
        LandingLede(LandingCopy.closeLede, key: marks.lede, lp: lp, ch: lp.w > 620 && lp.w <= 860 ? 32 : 42), // on two lines there, clear of the last quill
        SizedBox(height: lp.svh(16, 2.8, 28)),
        LandingButton(LandingCopy.start, lp: lp, onTap: onSignUp),
      ]),
    );
  }
}

class LandingFooter extends StatelessWidget {
  final Lp lp;
  final VoidCallback onTop;
  const LandingFooter({super.key, required this.lp, required this.onTop});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context), small = lp.small, gap = lp.vw(14, 4, 28);
    Widget link(String s, VoidCallback onTap) => LandingTap(
          link: true,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Center(widthFactor: 1, heightFactor: 1, child: Text(s, softWrap: false, style: lp.sans(t, lp.w <= 380 ? 14.5 : 16, height: 1.2, weight: FontWeight.w600))),
          ),
        );
    final mark = LandingTap(
      label: LandingCopy.backToTop,
      onTap: onTop,
      child: SizedBox(height: 44, child: Center(widthFactor: 1, child: KitLogo(size: small ? (lp.w <= 380 ? 14 : 15.5) : 19, color: t.fg))),
    );
    final links = Wrap(spacing: gap, children: [
      // The one link to /signin: the addressable page, and a page nothing links
      // to is a page nobody reaches.
      link(LandingCopy.signIn, () => context.go('/signin')),
      link(LandingCopy.privacy, () => launchUrl(Uri.parse('https://noteletter.com/privacy'), mode: LaunchMode.externalApplication)),
    ]);
    final year = Text('© ${DateTime.now().year} NoteLetter', softWrap: false, style: lp.sans(t, 15, color: t.fgMuted));
    return Padding(
      padding: EdgeInsets.fromLTRB(lp.gut, 22, lp.gut, 22 + lp.safe.bottom),
      child: lp.w < 744
          ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final row in [[mark, links], [year, const _ThemeToggle()]])
                Padding(
                  padding: EdgeInsets.only(top: row.first == year ? 6 : 0),
                  child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: gap, runSpacing: 6, children: row),
                ),
            ])
          : Row(children: [mark, const Spacer(), links, SizedBox(width: gap), year, SizedBox(width: gap), const _ThemeToggle()]),
    );
  }
}

/// `.mk-theme`: the visitor's choice is the app's own, carried into the library
/// after they sign in.
class _ThemeToggle extends StatelessWidget {
  const _ThemeToggle();

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context), theme = context.watch<ThemeNotifier>();
    Widget b(IconData icon, String label, bool on, ThemeMode mode) => Semantics(
          button: true,
          selected: on,
          label: label,
          child: LandingKeys(
            onTap: () => theme.setMode(mode),
            radius: AppRadius.pillR(30),
            child: Container(
              width: 34,
              height: 30,
              decoration: BoxDecoration(color: on ? t.surfaceSunken : null, borderRadius: AppRadius.pillR(30)),
              child: Icon(icon, size: 16, color: on ? t.fg : t.fgMuted),
            ),
          ),
        );
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: 'Theme',
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: t.surface, border: Border.all(color: t.border), borderRadius: AppRadius.pillR(38)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          b(Icons.light_mode_outlined, 'Light', !t.isDark, ThemeMode.light),
          const SizedBox(width: 2),
          b(Icons.dark_mode_outlined, 'Dark', t.isDark, ThemeMode.dark),
        ]),
      ),
    );
  }
}
