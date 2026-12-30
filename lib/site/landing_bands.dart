// The landing's parts under the film (ADR-317): web's `pages/landing/Parts.jsx`
// and landing-page.css. [LandingMarks] keys what the page's line is laid by, so
// the line is drawn to where these stand and nothing about their layout is
// written twice.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show OverflowBoxFit;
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
  final say = GlobalKey(), title = GlobalKey(), start = GlobalKey(), shelf = GlobalKey();
  final stands = [for (final _ in LandingLibrary.shelf) GlobalKey()];
  final things = [for (final _ in LandingLibrary.reads) GlobalKey()];
  final keys = [GlobalKey(), GlobalKey(), GlobalKey()];
  final letters = GlobalKey(), sheet = GlobalKey();
  final written = [for (final _ in letter) GlobalKey()];
  final hops = GlobalKey(), day = GlobalKey();
  final faq = GlobalKey(), faqs = GlobalKey(), close = GlobalKey();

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

  static const keyed = [InkPass.key0, InkPass.key1, InkPass.key2];
  static Map<InkPass, int> answers(int asked) => {
        for (final (i, k) in keyed.indexed) k: InkWords.count(LandingLibrary.asks[asked].found[i].key),
      };
}

/// A heading and its paragraph: side by side on a wide page, on one line.
class _Two extends StatelessWidget {
  final Lp lp;
  final String head, lede;
  const _Two(this.lp, this.head, this.lede);

  @override
  Widget build(BuildContext context) {
    final h = LandingHeading(head, style: lp.h2(Tokens.of(context))), p = LandingLede(lede, lp: lp);
    if (lp.narrow) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [h, const SizedBox(height: 22), Align(alignment: Alignment.centerLeft, child: p)]);
    return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      Expanded(flex: 7, child: h),
      SizedBox(width: lp.vw(24, 5, 84)),
      Expanded(flex: 5, child: Align(alignment: Alignment.bottomLeft, heightFactor: 1, child: p)),
    ]);
  }
}

/// [children] in [cols] columns, each row as tall as its tallest.
class _Grid extends StatelessWidget {
  final int cols;
  final double gap, rowGap;
  final List<Widget> children;
  const _Grid({required this.cols, required this.gap, required this.rowGap, required this.children});

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var i = 0; i < children.length; i += cols) ...[
          if (i > 0) SizedBox(height: rowGap),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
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
    final size = small ? lp.w * .14 : [lp.w * .0924, lp.h * .17, 150.0].reduce(math.min);
    final start = LandingButton(key: marks.start, LandingCopy.start, lp: lp, onTap: onSignUp, size: 18);
    final quiet = lp.sans(t, 16, height: 1.4, color: t.fgMuted), scaler = MediaQuery.textScalerOf(context);
    final from = LayoutBuilder(
      builder: (context, box) => Align(
        alignment: Alignment.centerLeft,
        widthFactor: 1,
        heightFactor: 1,
        child: SizedBox(
          width: balanced(LandingCopy.from, quiet, math.min(box.maxWidth, lp.ch(27, quiet)), scaler),
          child: Text(LandingCopy.from, style: quiet),
        ),
      ),
    );
    final act = narrow
        ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [start, SizedBox(height: small ? 20 : 18), from])
        : Row(children: [start, const SizedBox(width: 30), Flexible(child: from)]);
    final top = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ConstrainedBox(
        key: marks.title,
        constraints: BoxConstraints(maxWidth: size * 8.9),
        child: LandingHeading(LandingCopy.headline, style: lp.display(t, size, height: .95)),
      ),
      SizedBox(height: math.min(lp.h * .036, 34)),
      LandingLede(LandingCopy.headlineLede, lp: lp, ch: 47),
      SizedBox(height: small ? 24 : math.min(lp.h * .032, 28)),
      act,
      SizedBox(height: small ? 0 : lp.vw(110, 9.4, 150)),
    ]);
    // the covers stand on the line: they are what it is laid under
    final on = LandingLibrary.shelf.take(small ? 4 : 5).toList(), lights = ink.lights[InkPass.stand]!;
    final gap = small ? 11.0 : lp.vw(10, 1.35, 20);
    final shelf = ExcludeSemantics(
      child: Row(key: marks.shelf, crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (final (i, of) in on.indexed) ...[
          if (i > 0) SizedBox(width: gap),
          Expanded(child: KeyedSubtree(key: marks.stands[i], child: InkStands(light: lights[i], child: LandingCover(of)))),
        ],
      ]),
    );
    return Container(
      key: marks.say,
      padding: EdgeInsets.only(left: lp.gut, top: small ? 96 : lp.vw(92, 8.4, 132)),
      constraints: BoxConstraints(minHeight: narrow ? 0 : math.max(640, math.min(lp.h, lp.w * .64))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Padding(padding: EdgeInsets.only(right: lp.gut), child: top),
          Padding(
            padding: small
                ? EdgeInsets.fromLTRB(0, math.max(290, lp.w * .74), lp.gut + 18, 58)
                : EdgeInsets.fromLTRB(0, narrow ? lp.w * .52 : 0, narrow ? lp.gut + lp.w * .04 : 0, math.min(lp.h * .115, 108)),
            child: SizedBox(width: narrow ? null : math.min(lp.w * .44, 650), child: shelf),
          ),
        ],
      ),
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
    final t = Tokens.of(context), small = lp.small, lights = ink.lights[InkPass.read]!;
    final h3 = lp.heading(t, small ? 23 : lp.vw(24, 2.05, 30.5), height: 1.08), p = lp.sans(t, 16.5, height: 1.48);
    return Padding(
      padding: EdgeInsets.fromLTRB(lp.gut, lp.top(lp.vw(84, 9, 140)), lp.gut, lp.vw(70, 8, 120)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _Two(lp, LandingCopy.reads, LandingCopy.readsLede),
        SizedBox(height: small ? 0 : lp.vw(52, 6, 92)),
        Padding(
          padding: EdgeInsets.only(right: lp.clear),
          child: _Grid(
            cols: small ? 2 : (lp.narrow ? 3 : 5),
            gap: small ? 26 : lp.vw(20, 3, 48),
            rowGap: small ? 0 : (lp.narrow ? 56 : lp.vw(56, 6, 92)),
            children: [
              for (final (i, (of, kind, how)) in LandingLibrary.reads.indexed)
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (small) const SizedBox(height: 46),
                  ConstrainedBox(
                    key: marks.things[i],
                    constraints: BoxConstraints(maxWidth: small ? 118 : 172),
                    child: InkColors(light: lights[i], child: LandingCover(of)),
                  ),
                  SizedBox(height: small ? 30 : lp.vw(36, 3.1, 46)),
                  LandingWhole(kind, style: h3),
                  const SizedBox(height: 8),
                  Text(how, style: p),
                ]),
            ],
          ),
        ),
      ]),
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
    final body = lp.sans(t, lp.text), cover = small ? 84.0 : lp.vw(96, 9.4, 140), gap = small ? 18.0 : lp.vw(20, 4, 64), full = lp.w - 2 * lp.gut;
    final size = math.min(small ? 30.0 : 68.0, _keySize(t, small ? full : full - cover - gap));
    final key = lp.display(t, size, height: 1.16), said = lp.sans(t, lp.vw(17.5, 1.45, 20), height: 1.45);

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
          const SizedBox(height: 20),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: more(f)), SizedBox(width: gap), thing(f)]),
        ]);
      }
      final text = Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [words(i), SizedBox(height: lp.vw(20, 2, 30)), more(f)]));
      return Row(children: i == 1 ? [thing(f), SizedBox(width: gap), text] : [text, SizedBox(width: gap), thing(f)]);
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(lp.gut, lp.top(lp.vw(84, 9, 140)), lp.gut, lp.vw(84, 9, 140)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: double.infinity, child: _Two(lp, LandingCopy.ask, LandingCopy.askLede)),
        SizedBox(height: lp.vw(30, 3.4, 50)),
        Semantics(
          container: true,
          explicitChildNodes: true,
          label: LandingCopy.askSamples,
          child: Wrap(spacing: 12, runSpacing: 12, children: [
            for (final (i, a) in LandingLibrary.asks.indexed) _Question(a.q, key: ValueKey('ask-$i'), lp: lp, on: i == asked, onTap: () => _press(i)),
          ]),
        ),
        SizedBox(height: lp.vw(92, 10, 160)),
        for (var i = 0; i < 3; i++) ...[if (i > 0) SizedBox(height: lp.vw(44, 4.8, 72)), answer(i)],
        SizedBox(height: lp.vw(48, 5, 76)),
        Padding(
          padding: EdgeInsets.only(right: lp.clear),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: lp.ch(62, body)),
            child: Text('${LandingCopy.askSaid}${q.word}${LandingCopy.askWhy}', style: body),
          ),
        ),
      ]),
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
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
          decoration: BoxDecoration(color: on ? t.fg : null, borderRadius: r, border: Border.all(color: t.fg, width: 2)),
          child: Align(
            alignment: Alignment.centerLeft,
            widthFactor: 1,
            heightFactor: 1,
            child: Text(text, style: lp.sans(t, 17.5, height: 1.2, weight: FontWeight.w600, color: on ? t.bg : t.fg)),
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
    final t = Tokens.of(context), small = lp.small, narrow = lp.narrow;
    final sheet = _sheet(t);
    final dt = lp.heading(t, lp.vw(23, 2, 29.5)), dd = lp.sans(t, 17);
    final facts = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      LandingHeading(LandingCopy.letter, style: lp.h2(t)),
      SizedBox(height: lp.vw(28, 3, 42)),
      for (final (i, (what, how)) in LandingCopy.letterFacts.indexed) ...[
        if (i > 0) const SizedBox(height: 24),
        Text(what, style: dt),
        const SizedBox(height: 6),
        Align(alignment: Alignment.centerLeft, child: ConstrainedBox(constraints: BoxConstraints(maxWidth: lp.ch(42, dd)), child: Text(how, style: dd))),
      ],
    ]);
    return Padding(
      key: marks.letters,
      padding: EdgeInsets.fromLTRB(lp.gut, lp.top(lp.vw(84, 9, 140)), lp.gut, lp.vw(84, 9, 140)),
      child: narrow
          ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              small ? _Wider(by: 6, child: sheet) : sheet,
              const SizedBox(height: 112),
              facts,
            ])
          : Row(children: [Expanded(flex: 7, child: sheet), SizedBox(width: lp.vw(36, 6, 100)), Expanded(flex: 5, child: facts)]),
    );
  }

  Widget _sheet(Tokens t) {
    final small = lp.small, ink_ = t.siteSheetInk, unwritten = ink_.withValues(alpha: 0), lights = ink.lights[InkPass.word]!;
    final hd = lp.sans(t, small ? 14.5 : 15.5, weight: FontWeight.w600, color: ink_);
    final title = lp.display(t, lp.vw(36, 4.1, 61), height: 1.02, color: ink_), note = lp.sans(t, lp.text, color: ink_);
    final said = lp.serif(SerifRole.reading, t, lp.vw(20, 1.62, 23.5), height: 1.42, color: ink_);
    final from = lp.sans(t, 15.5, weight: FontWeight.w700, color: ink_);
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
        padding: EdgeInsets.all(lp.vw(26, 3.8, 56)),
        decoration: BoxDecoration(color: t.siteSheet, borderRadius: AppRadius.xsR, boxShadow: t.shadowLift),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            padding: const EdgeInsets.only(bottom: 16),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: ink_, width: 2))),
            child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 14, runSpacing: 2, children: [
              KitLogo(size: small ? 15.5 : 19, color: ink_),
              Text(today(DateTime.now()), softWrap: false, style: hd),
            ]),
          ),
          SizedBox(height: lp.vw(24, 2.6, 36)),
          LayoutBuilder(
            builder: (context, box) => Align(
              alignment: Alignment.topLeft,
              heightFactor: 1,
              child: SizedBox(width: balanced(LandingMarks.letter[0], title, box.maxWidth), child: Semantics(header: true, child: words(0, title, window: true))),
            ),
          ),
          const SizedBox(height: 14),
          Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(constraints: BoxConstraints(maxWidth: lp.ch(44, note)), child: words(1, note)),
          ),
          for (var i = 2; i < LandingMarks.letter.length; i += 2) ...[
            const SizedBox(height: 28),
            words(i, said),
            const SizedBox(height: 8),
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
    final t = Tokens.of(context), small = lp.small, high = small ? 640.0 : lp.vw(400, 42, 600);
    final places = hopPlaces(w: lp.w, gut: lp.gut, x: lp.gut, h: high), lights = ink.lights[InkPass.hop]!;
    final word = lp.sans(t, lp.text, weight: FontWeight.w600), number = lp.display(t, small ? 52 : lp.vw(48, 5.9, 90), height: 1);
    final faint = Color.lerp(t.bg, t.fg, .34)!;
    Widget day(int i) {
      final n = ListenableBuilder(
        listenable: lights[i],
        builder: (context, _) => Text('${inkDays[i]}', textScaler: TextScaler.noScaling, style: number.copyWith(color: Color.lerp(faint, t.fg, Curves.ease.transform(lights[i].value)))),
      );
      final d = Text(LandingCopy.day, textScaler: TextScaler.noScaling, style: word);
      return KeyedSubtree(
        key: i == 0 ? marks.day : null,
        child: small
            ? Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [d, const SizedBox(width: 10), n])
            : Column(mainAxisSize: MainAxisSize.min, children: [d, n]),
      );
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(lp.gut, lp.top(lp.vw(84, 9, 140)), lp.gut, lp.vw(70, 8, 120)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _Two(lp, LandingCopy.study, LandingCopy.studyLede),
        SizedBox(height: small ? 44 : 20),
        // each day stands under the end of its hop
        Semantics(
          container: true,
          label: LandingCopy.days,
          child: SizedBox(
            key: marks.hops,
            height: high,
            child: Stack(clipBehavior: Clip.none, children: [
              for (final (i, p) in places.indexed)
                Positioned(
                  left: p.left,
                  top: p.top,
                  bottom: small ? null : 0,
                  child: FractionalTranslation(
                    translation: small ? const Offset(0, -.5) : Offset(i == places.length - 1 ? -1 : -.5, 0),
                    child: day(i),
                  ),
                ),
            ]),
          ),
        ),
      ]),
    );
  }
}

// ─── questions ───────────────────────────────────────────────────────────────

class LandingQuestions extends StatelessWidget {
  final Lp lp;
  final LandingMarks marks;
  const LandingQuestions({super.key, required this.lp, required this.marks});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context), small = lp.small, q = lp.heading(t, lp.vw(23, 1.95, 28.5), height: 1.12), a = lp.sans(t, 17);
    return Padding(
      padding: EdgeInsets.fromLTRB(lp.gut, lp.top(lp.vw(84, 9, 132)), lp.gut, lp.vw(84, 9, 132)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        LandingHeading(LandingCopy.questions, words: marks.faq, style: lp.h2(t)),
        SizedBox(height: small ? 104 : lp.vw(96, 8, 120)),
        Padding(
          key: marks.faqs,
          padding: EdgeInsets.only(right: lp.clear),
          child: _Grid(
            cols: small ? 1 : (lp.narrow ? 2 : 3),
            gap: lp.vw(28, 4.4, 72),
            rowGap: small ? 34 : lp.vw(48, 5, 76),
            children: [
              for (final (ask, say) in LandingCopy.answers)
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  LandingWhole(ask, style: q),
                  const SizedBox(height: 10),
                  Text(say, style: a),
                ]),
            ],
          ),
        ),
      ]),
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
    final size = [lp.w * .1785, lp.w * .0945 + 21, lp.h * .184, 164.0].reduce(math.min), style = lp.display(t, size, height: .95);
    // The page always comes to rest at its foot, and the band's edge must not come to rest in the menu, half of one part's
    // and half of the next: where it would, the band is `full`, which ends the page with the edge just out of the window.
    final own = math.max(720.0, math.min(lp.h, lp.w * .7)), full = math.max(0.0, lp.h - lp.foot + 8);
    return Container(
      key: marks.close,
      height: small ? null : (full > own && full < own + lp.head + 16 ? full : own),
      constraints: small ? BoxConstraints(minHeight: full) : null,
      padding: EdgeInsets.fromLTRB(lp.gut, lp.top(small ? 120 : (lp.h * .16).clamp(118, 160)), lp.gut, small ? 320 : 0),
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
        SizedBox(height: lp.vw(20, 2.4, 34)),
        LandingLede(LandingCopy.closeLede, lp: lp, ch: lp.w > 620 && lp.w <= 860 ? 32 : 42), // on two lines there, clear of the last quill
        const SizedBox(height: 26),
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
            child: Center(widthFactor: 1, heightFactor: 1, child: Text(s, softWrap: false, style: lp.sans(t, 16, height: 1.2, weight: FontWeight.w600))),
          ),
        );
    final mark = LandingTap(
      label: LandingCopy.backToTop,
      onTap: onTop,
      child: SizedBox(height: 44, child: Center(widthFactor: 1, child: KitLogo(size: small ? 15.5 : 19, color: t.fg))),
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
