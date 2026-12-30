// `/landing`, the signed-out home (ADR-317): eight bands of color, and one line of
// ink down all of them. Web's `LandingActual.jsx` is the reference; site furniture
// with its own sheet, as `site_sheet.dart` records.
//
//   the film                          landing_film.dart, on the app's own paper
//   the headline · what NoteLetter reads · asking · the letter · Study · questions · the close
//
// Each band is a color of its own (`bands.dart`) and the line is another. The
// words are in landing_copy.dart, the sample library in landing_library.dart. The
// line is laid by where things stand (`ink_line.dart`, `ink_page.dart`), so
// nothing about the layout is written twice, and the menu is landing_menu.dart.
// Each part is one window tall, so all of it is in front of you when you stop at
// it (Xavier 2026-12-30).
//
// Not here, each because a phone has no such thing: the cursor's trail; the line
// waiting for type that arrives late; a part's own address (`#ask`).
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;

import '../theme/tokens.dart';
import '../widgets/kit/kit_d_parts.dart' show KitD;
import 'auth_modal.dart';
import 'bands.dart';
import 'ink_line.dart' show InkPlaces;
import 'ink_page.dart';
import 'landing_bands.dart';
import 'landing_copy.dart';
import 'landing_film.dart';
import 'landing_menu.dart';
import 'landing_parts.dart';

class LandingPage extends StatefulWidget {
  const LandingPage({super.key});

  @override
  State<LandingPage> createState() => LandingPageState();
}

class LandingPageState extends State<LandingPage> with TickerProviderStateMixin {
  final scroll = ScrollController(), marks = LandingMarks();
  InkPage? _ink;
  late Lp _lp;

  /// The page has moved, or has been laid out again. It may be while it is being
  /// laid out: only what paints listens.
  final _moved = _Moved();
  final _place = ValueNotifier<LandingPlace>((band: 0, next: false, top: true, past: false));

  /// The band behind the phone's own clock, and whether the page is nearer its
  /// foot than its top.
  final _clock = ValueNotifier(0);
  final _low = ValueNotifier(false);

  /// Where the headline's own button is out of sight, under the menu.
  double _past = double.infinity;
  bool _due = false;

  InkPage get ink => _ink!;

  @override
  void initState() {
    super.initState();
    scroll.addListener(_move);
    FocusManager.instance.addListener(_reached);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _lp = Lp.of(context);
    final calm = MediaQuery.disableAnimationsOf(context), was = _ink;
    if (was?.calm == calm) return;
    _ink = InkPage(vsync: this, calm: calm, bands: landingBands.length, counts: LandingMarks.counts);
    if (was != null) WidgetsBinding.instance.addPostFrameCallback((_) => was.dispose());
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_reached);
    scroll.dispose();
    _ink?.dispose();
    for (final n in [_moved, _place, _clock, _low]) {
      n.dispose();
    }
    super.dispose();
  }

  // ── where things stand ──

  /// Lays the line by what is on the page, in the frame it is laid out in.
  void _laid(RenderBox page) {
    RenderBox of(GlobalKey k) => k.currentContext!.findRenderObject()! as RenderBox;
    Rect at(GlobalKey k) => inkBox(of(k), page);
    final lp = _lp, was = ink.bands, y = scroll.hasClients ? scroll.offset : 0.0;
    final say = at(marks.say), shelf = at(marks.shelf), sheet = at(marks.sheet), hops = at(marks.hops), faq = at(marks.faq), close = at(marks.close);
    final heading = of(marks.faq) as RenderParagraph;
    final bands = [for (final k in marks.bands) () { final b = at(k); return (top: b.top, foot: b.bottom); }()];
    ink.lay(
      InkPlaces(
        w: lp.w,
        h: lp.h,
        gut: lp.gut,
        end: page.size.height - lp.h,
        menu: lp.head,
        bands: [for (final b in bands) (y: b.top, h: b.foot - b.top)],
        say: (y: say.top, h: say.height),
        h1: at(marks.title).top,
        shelf: (b: shelf.bottom, clear: at(marks.from).bottom),
        stands: [for (final k in marks.stands) if (k.currentContext != null) at(k).center.dx],
        row: [for (final k in marks.things) () { final b = at(k); return (x: b.center.dx, b: b.bottom); }()],
        keys: [
          for (final (i, k) in marks.keys.indexed)
            () {
              final b = at(k), text = (of(k) as RenderParagraph).text.toPlainText();
              return (y: b.top, h: b.height, words: [for (final w in inkWordsAt(marks.keys[i], text, page)) (w.x + w.r) / 2]);
            }(),
        ],
        band: at(marks.letters).top,
        page: sheet.bottom,
        words: [for (final (i, text) in LandingMarks.letter.indexed) ...inkWordsAt(marks.written[i], text, page)],
        hops: (x: hops.left, h: hops.height, b: hops.bottom, lab: at(marks.day).height),
        faqHead: (
          x: faq.left,
          b: faq.bottom,
          r: faq.left + heading.getBoxesForSelection(const TextSelection(baseOffset: 0, extentOffset: LandingCopy.questions.length)).map((b) => b.right).reduce(math.max),
        ),
        close: (y: close.top, h: close.height, b: close.bottom, lede: at(marks.lede).bottom),
      ),
      bands,
      y,
    );
    _past = at(marks.start).bottom - lp.head;
    _moved.go();
    if (_due) return;
    _due = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _due = false;
      if (!mounted) return;
      _keep(was);
      _mark();
    });
  }

  /// A window turned on its side is another page: the reader is kept at the same
  /// place in the part they are in.
  double _w = 0;
  void _keep(List<InkBand> was) {
    final turned = _w != 0 && _w != _lp.w;
    _w = _lp.w;
    if (!turned || was.isEmpty || !scroll.hasClients || scroll.offset <= 0) return;
    final i = _at(was, scroll.offset), k = (scroll.offset - was[i].top) / (was[i].foot - was[i].top), now = ink.bands[i];
    scroll.jumpTo((now.top + (now.foot - now.top) * k).clamp(0, scroll.position.maxScrollExtent));
  }

  static int _at(List<InkBand> bands, double y) {
    final i = bands.indexWhere((b) => b.foot > y + 1);
    return i < 0 ? bands.length - 1 : i;
  }

  void _move() {
    ink.scrolled(scroll.offset);
    _moved.go();
    _mark();
  }

  /// Which parts of the page are at the top of the window.
  void _mark() {
    final bands = ink.bands;
    if (bands.isEmpty || !scroll.hasClients) return;
    final y = scroll.offset, i = _at(bands, y);
    _place.value = (band: i, next: bands[i].foot < y + _lp.head + landingRule, top: y < 2, past: y > _past);
    _clock.value = _at(bands, y + _lp.safe.top / 2);
    _low.value = y > scroll.position.maxScrollExtent / 2;
  }

  /// What a keyboard comes to on the page is never under the menu, and coming to
  /// the menu does not move the page. The framework scrolls to what is next, but
  /// not from the first thing round to the last, and it knows of no menu.
  void _reached() {
    if (FocusManager.instance.highlightMode == FocusHighlightMode.traditional) WidgetsBinding.instance.addPostFrameCallback((_) => _clear());
  }

  void _clear() {
    final node = FocusManager.instance.primaryFocus, on = node?.context;
    if (!mounted || on == null || !scroll.hasClients || Scrollable.maybeOf(on, axis: Axis.vertical)?.position != scroll.position) return;
    const clear = 12.0;
    final at = node!.rect, over = at.top - (_lp.head + landingRule + clear), under = at.bottom - (_lp.h - _lp.safe.bottom - clear);
    final by = over < 0 ? over : math.max(0.0, under);
    if (by != 0) scroll.jumpTo((scroll.offset + by).clamp(0, scroll.position.maxScrollExtent));
  }

  void go(int band) {
    if (ink.bands.isNotEmpty) landingScrollTo(scroll.position, ink.bands[band].top, still: ink.calm);
  }

  void _signUp() => showAuthModal(context, AuthMode.signup);
  void _signIn() => showAuthModal(context, AuthMode.signin);

  // ── the page ──

  @override
  Widget build(BuildContext context) {
    final lp = _lp, ink = this.ink, dark = Tokens.of(context).isDark;
    final parts = <List<Widget>>[
      [
        Padding(padding: EdgeInsets.only(top: lp.head), child: LandingFilm(lp: lp, onSignUp: _signUp)),
      ],
      [LandingSay(lp: lp, ink: ink, marks: marks, onSignUp: _signUp)],
      [LandingReads(lp: lp, ink: ink, marks: marks)],
      [LandingAsk(lp: lp, ink: ink, marks: marks)],
      [LandingLetter(lp: lp, ink: ink, marks: marks)],
      [LandingStudy(lp: lp, ink: ink, marks: marks)],
      [LandingQuestions(lp: lp, marks: marks)],
      [LandingClose(lp: lp, marks: marks, onSignUp: _signUp), LandingFooter(lp: lp, onTop: () => go(0))],
    ];
    final page = InkLaid(
      onLaid: (page) => _laid(page),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (i, band) in landingBands.indexed)
          RepaintBoundary(
            key: marks.bands[i],
            child: LandingBand(
              ink: ink,
              at: i,
              band: band,
              dark: dark,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: parts[i]),
            ),
          ),
      ]),
    );
    Color ground(int i) => BandTokens.of(landingBands[i], dark: dark).bg;
    return ValueListenableBuilder(
      valueListenable: _clock,
      builder: (context, i, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: KitD.statusBarOnGround(BandTokens.of(landingBands[i], dark: dark).deep ? Brightness.dark : Brightness.light),
        child: child!,
      ),
      // a tap on the phone's clock goes to the top of what is primary
      child: PrimaryScrollController(
        controller: scroll,
        child: Scaffold(
          backgroundColor: ground(0),
          resizeToAvoidBottomInset: false,
          // what the page says of its type is all of it: Material's own adds a quarter of a pixel between letters
          body: DefaultTextStyle(
            style: const TextStyle(),
            child: FocusTraversalGroup(
              policy: OrderedTraversalPolicy(),
              child: Stack(children: [
                // what shows past the end of the page is the last band's own color
                Positioned.fill(
                  child: ValueListenableBuilder(
                    valueListenable: _low,
                    builder: (context, low, _) => ColoredBox(color: ground(low ? landingBands.length - 1 : 0)),
                  ),
                ),
                // A sliver, not a SingleChildScrollView: that one puts a pull past
                // the top back to 0 whenever its content is laid out. All of the
                // page is laid out as it is, and a screen reader is given all of
                // it: its list of headings is every part's.
                _After(
                  1,
                  child: CustomScrollView(
                    controller: scroll,
                    scrollCacheExtent: const ScrollCacheExtent.pixels(1e5),
                    slivers: [SliverToBoxAdapter(child: page)],
                  ),
                ),
                Positioned.fill(
                  child: _After(
                    0,
                    child: ValueListenableBuilder(
                      valueListenable: _place,
                      builder: (context, at, _) => LandingMenu(
                        lp: lp,
                        at: at,
                        dark: dark,
                        calm: ink.calm,
                        scroll: scroll,
                        moved: _moved,
                        bands: () => ink.bands,
                        onBand: go,
                        onSignIn: _signIn,
                        onSignUp: _signUp,
                      ),
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Its place among what is drawn over the rest, to a screen reader and to a
/// keyboard: the menu is drawn last and comes first.
class _After extends StatelessWidget {
  final double place;
  final Widget child;
  const _After(this.place, {required this.child});

  @override
  Widget build(BuildContext context) => Semantics(
        container: true,
        explicitChildNodes: true,
        sortKey: OrdinalSortKey(place),
        child: FocusTraversalOrder(order: NumericFocusOrder(place), child: child),
      );
}

class _Moved extends ChangeNotifier {
  void go() => notifyListeners();
}
