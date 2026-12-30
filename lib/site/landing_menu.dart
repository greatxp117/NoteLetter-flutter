// The landing's menu (ADR-317), pinned to the top of the window: web's
// `pages/landing/Parts.jsx` `Menu` and `Down`, and landing-page.css.
//
// One bar of the opening's paper, with the page's parts on it as the tabs of a
// file, each in its part's own color. The tab of the part you are in stands taller
// and runs into its page (Xavier 2026-12-30: "The header needs to be changed to
// look better. I don't just like the simple fade").
//
// Every band has one, with its own tab up, all in the same place and each cut off
// where its band is. So as the page goes by, the menu changes where the page does,
// at the very edge, as the line does. Only the ones in the window's top are built:
// the band there, and the next one as it comes up.
//
// In a window with no room for five names the tab of the part you are in stands by
// the mark and, pressed, lets the names down, each a strip of its part's color.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_motion.dart';
import '../theme/app_radius.dart';
import '../theme/app_shadows.dart';
import '../theme/tokens.dart';
import '../widgets/kit/kit_shell.dart' show KitLogo, KitLogoPart;
import 'bands.dart';
import 'ink_page.dart' show InkBand;
import 'landing_bits.dart' show svgPath;
import 'landing_copy.dart';
import 'landing_parts.dart';

/// The page's bands from the top: the film's, the headline's, the ones with a name, the foot's.
final List<Band> landingBands = [Band.paper, Band.pink, for (final p in LandingCopy.parts) p.band, Band.marigold];

/// The band the first part with a name is.
const landingNamed = 2;

/// The name of the part in band [at]; the first two bands and the last have none,
/// and say the app's.
String? _nameOf(int at) => at >= landingNamed && at < landingNamed + LandingCopy.parts.length ? LandingCopy.parts[at - landingNamed].name : null;

/// Over the film, whose ground is the menu's own, the page's rule stays under the
/// menu, this thick, as the page moves. Every other part's color is edge enough.
const double landingRule = 4;

/// A tab goes on this far below the menu's edge, where it is cut off, so that it
/// can rise and still stand on it.
const double _under = 8;

/// Where the page is, as far as the menu goes: the band at the window's top and
/// whether the next one is coming in under it; whether the page is at its top,
/// where nothing goes by underneath; whether the headline's own button has gone
/// by, which is when a phone's menu takes it over.
typedef LandingPlace = ({int band, bool next, bool top, bool past});

class LandingMenu extends StatefulWidget {
  final Lp lp;
  final LandingPlace at;
  final bool dark, calm;
  final ScrollController scroll;

  /// The page has moved, or has been laid out again; and where its bands are then.
  final Listenable moved;
  final List<InkBand> Function() bands;
  final ValueChanged<int> onBand;
  final VoidCallback onSignIn, onSignUp;
  const LandingMenu({
    super.key, required this.lp, required this.at, required this.dark, required this.calm, required this.scroll, required this.moved, //
    required this.bands, required this.onBand, required this.onSignIn, required this.onSignUp,
  });

  @override
  State<LandingMenu> createState() => LandingMenuState();
}

class LandingMenuState extends State<LandingMenu> with SingleTickerProviderStateMixin {
  late final _slide = AnimationController(vsync: this);

  /// To a keyboard: the button that lets the names down, all of the names, and
  /// the one it starts on, the part you are in.
  final _button = FocusNode(), _all = FocusNode(canRequestFocus: false, skipTraversal: true), _here = FocusNode();

  /// The names are down, asked for in this part and from this far down the page.
  /// The part is still marked while they go back up.
  bool _down = false;
  int _from = 0;
  double _y = 0;

  bool get down => _down;

  @override
  void didUpdateWidget(LandingMenu oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_down && widget.lp.named) _up();
  }

  @override
  void dispose() {
    _quit();
    _slide.dispose();
    for (final n in [_button, _all, _here]) {
      n.dispose();
    }
    super.dispose();
  }

  void _press(int from) {
    if (_down) return _up();
    setState(() {
      _down = true;
      _from = from;
    });
    _y = widget.scroll.offset;
    widget.scroll.addListener(_gone);
    HardwareKeyboard.instance.addHandler(_escape);
    _slide.animateTo(1, duration: widget.calm ? Duration.zero : AppMotion.durSlow, curve: AppMotion.easeQuill);
    if (_button.hasFocus) WidgetsBinding.instance.addPostFrameCallback((_) => _here.requestFocus());
  }

  void _quit() {
    widget.scroll.removeListener(_gone);
    HardwareKeyboard.instance.removeHandler(_escape);
  }

  void _up() {
    if (!_down) return;
    _quit();
    if (_all.hasFocus) _button.requestFocus();
    setState(() => _down = false);
    _slide.animateBack(0, duration: widget.calm ? Duration.zero : AppMotion.durBase, curve: AppMotion.easeOut);
  }

  bool _escape(KeyEvent e) {
    if (e is! KeyDownEvent || e.logicalKey != LogicalKeyboardKey.escape) return false;
    _up();
    return true;
  }

  /// The page has been moved: a reader going on.
  void _gone() {
    if ((widget.scroll.offset - _y).abs() > 24) _up();
  }

  @override
  Widget build(BuildContext context) {
    final lp = widget.lp, at = widget.at, last = landingBands.length - 1;
    Widget menu(int i) => Positioned(
          // the one at the top is the same menu to a finger and to a screen reader, whichever part it is in
          key: ValueKey(i == at.band ? 'menu' : 'menu-next'),
          left: 0,
          right: 0,
          top: 0,
          height: lp.head + landingRule,
          child: ClipRect(
            clipper: _Within(i, last, widget.scroll, widget.bands, widget.moved),
            child: TokenScope.over(
              BandTokens.of(landingBands.first, dark: widget.dark),
              child: ExcludeSemantics(
                excluding: i != at.band,
                child: ExcludeFocus(
                  excluding: i != at.band,
                  child: _Head(menu: widget, band: i, down: _down, onPress: () => _press(i), group: this, node: i == at.band ? _button : null),
                ),
              ),
            ),
          ),
        );
    return PopScope(
      canPop: !_down,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _up();
      },
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.2,
        // a page pulled down past its top takes its menu with it
        child: Flow(delegate: _Pulled(widget.scroll, widget.moved), children: [
          Stack(children: [
            if (at.next && at.band < last) menu(at.band + 1),
            menu(at.band),
            if (!lp.named) _names(lp),
          ]),
        ]),
      ),
    );
  }

  /// The names, let down from under the menu.
  Widget _names(Lp lp) {
    final r = Radius.circular(lp.small ? 0 : AppRadius.control(44));
    return Positioned(
      left: 0,
      right: 0,
      top: lp.head,
      bottom: 0,
      child: AnimatedBuilder(
        animation: _slide,
        builder: (context, names) => _slide.value == 0 && !_down
            ? const SizedBox.shrink()
            : ClipRect(
                child: Align(
                  alignment: Alignment.topLeft,
                  child: FractionalTranslation(translation: Offset(0, _slide.value - 1), child: names),
                ),
              ),
        child: Padding(
          padding: EdgeInsets.only(left: lp.small ? 0 : lp.gut - 24),
          child: TapRegion(
            groupId: this,
            onTapOutside: (_) => _up(),
            child: Container(
              width: lp.small ? double.infinity : 380,
              constraints: BoxConstraints(maxHeight: math.max(0, lp.h - lp.head)),
              decoration: BoxDecoration(borderRadius: BorderRadius.vertical(bottom: r), boxShadow: AppShadows.s3),
              clipBehavior: Clip.antiAlias,
              child: Semantics(
                container: true,
                explicitChildNodes: true,
                label: LandingCopy.partsLabel,
                child: Focus(
                  focusNode: _all,
                  onFocusChange: (has) {
                    if (!has) _up();
                  },
                  child: SingleChildScrollView(
                    primary: false,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      for (final (i, part) in LandingCopy.parts.indexed)
                        TokenScope.over(
                          BandTokens.of(part.band, dark: widget.dark),
                          // after the menu's own, and in their order: one that is lifted laps over the next
                          child: FocusTraversalOrder(
                            order: NumericFocusOrder((i + 1) / 10),
                            child: _Strip(part.name, lp: lp, here: i + landingNamed == _from, node: i == (_nameOf(_from) == null ? 0 : _from - landingNamed) ? _here : null, onTap: () {
                              _up();
                              widget.onBand(i + landingNamed);
                            }),
                          ),
                        ),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Pulled extends FlowDelegate {
  final ScrollController scroll;
  _Pulled(this.scroll, Listenable moved) : super(repaint: moved);

  @override
  void paintChildren(FlowPaintingContext context) =>
      context.paintChild(0, transform: Matrix4.translationValues(0, scroll.hasClients ? math.max(0, -scroll.offset) : 0, 0));

  @override
  bool shouldRepaint(_Pulled oldDelegate) => oldDelegate.scroll != scroll;
}

/// Cuts a band's menu off where the band is.
class _Within extends CustomClipper<Rect> {
  final int band, last;
  final ScrollController scroll;
  final List<InkBand> Function() bands;
  const _Within(this.band, this.last, this.scroll, this.bands, Listenable moved) : super(reclip: moved);

  @override
  Rect getClip(Size size) {
    final at = bands();
    if (at.isEmpty || !scroll.hasClients) return band == 0 ? Offset.zero & size : Rect.zero;
    // over the first there is only the pull of a finger, and under the last the end of the page
    final top = band == 0 ? 0.0 : math.max(0.0, at[band].top - scroll.offset);
    final foot = band == last ? size.height : math.min(size.height, at[band].foot - scroll.offset);
    return Rect.fromLTRB(0, top, size.width, math.max(top, foot));
  }

  @override
  bool shouldReclip(_Within oldClipper) => oldClipper.band != band || oldClipper.scroll != scroll;
}

// ─── one band's menu ─────────────────────────────────────────────────────────

class _Head extends StatelessWidget {
  final LandingMenu menu;
  final int band;
  final bool down;
  final VoidCallback onPress;

  /// What the names and the button that lets them down have in common: a press
  /// on either is not a press somewhere else.
  final Object group;
  final FocusNode? node;
  const _Head({required this.menu, required this.band, required this.down, required this.onPress, required this.group, this.node});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context), lp = menu.lp, gap = lp.named ? 26.0 : 8.0;
    // At the top of the page the button beside the mark is the name: the logo in its two halves, which meet.
    final whole = !lp.named && _nameOf(band) == null;
    return Stack(children: [
      // at the page's top the line itself begins here
      if (band == 0 && !menu.at.top)
        Positioned(
          left: lp.gut,
          right: lp.gut * .5 - 5,
          top: lp.head,
          height: landingRule,
          child: IgnorePointer(child: DecoratedBox(decoration: BoxDecoration(color: t.accent, borderRadius: BorderRadius.circular(landingRule / 2)))),
        ),
      Positioned(
        left: 0,
        right: 0,
        top: 0,
        height: lp.head,
        child: ClipRect(
          child: ColoredBox(
          color: t.bg,
          child: Padding(
            padding: EdgeInsets.only(top: lp.safe.top, right: lp.gut),
            child: Row(children: [
              LandingTap(
                link: true,
                label: LandingCopy.toTop,
                onTap: () => menu.onBand(0),
                // a finger has the margin beside it as well
                child: Container(
                  height: 44,
                  padding: EdgeInsets.only(left: lp.gut),
                  alignment: Alignment.centerLeft,
                  child: KitLogo(size: _logo, color: t.fg, part: lp.named ? KitLogoPart.whole : KitLogoPart.quill),
                ),
              ),
              SizedBox(width: whole ? 0 : gap),
              Expanded(
                child: Align(
                  // tabs stand on the menu's edge
                  alignment: whole ? Alignment.centerLeft : Alignment.bottomLeft,
                  // a reader's larger text is drawn smaller again rather than cut
                  child: FittedBox(fit: BoxFit.scaleDown, alignment: whole ? Alignment.centerLeft : Alignment.bottomLeft, child: lp.named ? _names() : _here(t)),
                ),
              ),
              SizedBox(width: gap),
              _acts(t),
            ]),
          ),
          ),
        ),
      ),
    ]);
  }

  /// The logo's size, as the name's: web's `--lp-logo`.
  double get _logo => menu.lp.small ? (menu.lp.w <= 380 ? 14.5 : 16.5) : 19;

  /// The colors of the part in band [i].
  BandTokens _of(int i) => BandTokens.of(landingBands[i], dark: menu.dark);

  Widget _names() => Padding(
        padding: EdgeInsets.only(left: menu.lp.vw(4, 1.2, 22)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (final (i, part) in LandingCopy.parts.indexed) ...[
            if (i > 0) const SizedBox(width: 5),
            () {
              final at = i + landingNamed, up = at == band, t = _of(at);
              return Semantics(
                selected: up,
                child: LandingTap(
                  link: true,
                  level: true,
                  radius: _tabRound,
                  onTap: () => menu.onBand(at),
                  child: _Tab(
                    high: menu.lp.tab,
                    shows: up ? menu.lp.tab : menu.lp.tab - 14,
                    color: up ? t.bg : t.tab,
                    padding: const EdgeInsets.symmetric(horizontal: 17),
                    child: Text(part.name, softWrap: false, style: menu.lp.heading(t, up ? 18.5 : 17, height: 1.2)),
                  ),
                ),
              );
            }(),
          ],
        ]),
      );

  /// The button that lets the names down: the tab of the part you are in, or at either end of the page the app's own name.
  Widget _here(Tokens paper) {
    final lp = menu.lp, name = _nameOf(band), t = name == null ? paper : _of(band), tight = lp.w <= 359;
    final row = Row(mainAxisSize: MainAxisSize.min, children: [
      name == null ? KitLogo(size: _logo, color: t.fg, part: KitLogoPart.name) : Text(name, softWrap: false, style: lp.heading(t, 18, height: 1.2)),
      const SizedBox(width: 5),
      AnimatedRotation(
        turns: down ? .5 : 0,
        duration: menu.calm ? Duration.zero : AppMotion.durBase,
        curve: AppMotion.easeOut,
        child: SizedBox.square(dimension: 16, child: CustomPaint(painter: _Chevron(t.fg))),
      ),
    ]);
    return TapRegion(
      groupId: group,
      child: Semantics(
        expanded: down,
        child: Padding(
          padding: EdgeInsets.only(left: name == null ? 0 : (tight ? 2 : 8)),
          child: LandingTap(
            label: '${name ?? 'NoteLetter'}${LandingCopy.partsMore}',
            node: node,
            onTap: onPress,
            level: name != null,
            radius: name == null ? BorderRadius.zero : _tabRound,
            child: name == null
                ? SizedBox(height: 44, child: row)
                : _Tab(high: lp.tab, shows: lp.tab, color: t.bg, padding: tight ? const EdgeInsets.only(left: 9, right: 7) : const EdgeInsets.only(left: 15, right: 12), child: row),
          ),
        ),
      ),
    );
  }

  Widget _acts(Tokens t) {
    final lp = menu.lp, past = menu.at.past;
    final signIn = LandingTap(
      onTap: menu.onSignIn,
      child: SizedBox(
        height: 44,
        child: Center(widthFactor: 1, child: Text(LandingCopy.signIn, softWrap: false, style: lp.sans(t, 16, height: 1.2, weight: FontWeight.w600))),
      ),
    );
    if (lp.w <= 359) return signIn;
    final start = LandingButton(LandingCopy.start, lp: lp, onTap: menu.onSignUp, small: true);
    if (!lp.small) return Row(mainAxisSize: MainAxisSize.min, children: [signIn, const SizedBox(width: 22), start]);
    // there is room for one: Sign in, until the headline's own button has gone by, and that one from then on
    Widget only(bool on, Widget child) => Visibility(visible: on, maintainSize: true, maintainAnimation: true, maintainState: true, child: child);
    return Stack(alignment: Alignment.centerRight, children: [only(!past, signIn), only(past, start)]);
  }
}

// ─── a name ──────────────────────────────────────────────────────────────────

final _tabRound = BorderRadius.vertical(top: Radius.circular(AppRadius.control(44)));

/// A tab, [shows] tall at the foot of its press target, which is [high].
class _Tab extends StatelessWidget {
  final double high, shows;
  final Color color;
  final EdgeInsets padding;
  final Widget child;
  const _Tab({required this.high, required this.shows, required this.color, required this.padding, required this.child});

  @override
  Widget build(BuildContext context) => SizedBox(
        height: high,
        child: Align(
          alignment: Alignment.bottomCenter,
          widthFactor: 1,
          child: CustomPaint(
            painter: _TabGround(color),
            child: SizedBox(height: shows, child: Padding(padding: padding, child: Center(widthFactor: 1, child: child))),
          ),
        ),
      );
}

class _TabGround extends CustomPainter {
  final Color color;
  const _TabGround(this.color);

  @override
  void paint(Canvas canvas, Size size) => canvas.drawRRect(_tabRound.toRRect(Offset.zero & Size(size.width, size.height + _under)), Paint()..color = color);

  @override
  bool shouldRepaint(_TabGround oldDelegate) => oldDelegate.color != color;
}

/// A strip of a part's own color, with its name.
class _Strip extends StatelessWidget {
  final String name;
  final Lp lp;
  final bool here;
  final VoidCallback onTap;
  final FocusNode? node;
  const _Strip(this.name, {required this.lp, required this.here, required this.onTap, this.node});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return ColoredBox(
      color: t.bg,
      child: Semantics(
        selected: here,
        child: LandingTap(
          link: true,
          node: node,
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: lp.small ? lp.gut : 24),
            child: _Name(name, lp: lp, size: 25, here: here, high: 60, color: t.fg),
          ),
        ),
      ),
    );
  }
}

/// A part's name, set as the page's own headings are, with a stroke of the pen
/// under it where that is the part being read.
class _Name extends StatelessWidget {
  final String text;
  final Lp lp;
  final double size, high;
  final bool here;
  final Color color;
  const _Name(this.text, {required this.lp, required this.size, required this.here, required this.high, required this.color});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context), style = lp.heading(t, size, height: 1.2).copyWith(color: color), word = Text(text, softWrap: false, style: style);
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: high),
      child: Align(
        alignment: Alignment.centerLeft,
        widthFactor: 1,
        child: here ? CustomPaint(foregroundPainter: _Swash(t.accent, faceHeight(style, MediaQuery.textScalerOf(context))), child: word) : word,
      ),
    );
  }
}

/// `.lp-swash`: 4 past the name at either side, and 8 under the face's own foot.
class _Swash extends CustomPainter {
  final Color color;
  final double face;
  const _Swash(this.color, this.face);

  static final _path = svgPath('M1 6.5C30 10.5 66 3 99 1.8');

  @override
  void paint(Canvas canvas, Size size) {
    final foot = (size.height + face) / 2 + 8, to = Matrix4.translationValues(-4, foot - 9, 0)..scaleByDouble((size.width + 8) / 100, .9, 1, 1);
    canvas.drawPath(
      _path.transform(to.storage),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_Swash oldDelegate) => oldDelegate.color != color || oldDelegate.face != face;
}

class _Chevron extends CustomPainter {
  final Color color;
  const _Chevron(this.color);

  static final _path = svgPath('M6 9L12 15L18 9');

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    canvas.drawPath(
      _path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.75
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_Chevron oldDelegate) => oldDelegate.color != color;
}
