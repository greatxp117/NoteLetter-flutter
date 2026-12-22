// `/landing` — the page under the film is a day (ADR-313): the reference's
// LandingActual.jsx + landing-actual.css + landing-acts.css. Site furniture
// with its own sheet, as `site_sheet.dart` records (Xavier, 2026-09-26: the web
// reference binds for the signed-out pages; tokens still bind).
//
// The film's rule is that distance is time and fog is forgetting. The page
// under it keeps the rule and hands over the clock: what the film plays in a
// minute the reader walks through by scrolling.
//
//   an afternoon  what you save, and how each kind is read   landing_day.dart
//   a night       finding it again by meaning                landing_day.dart
//   a morning     the letter, out of its envelope            landing_morning.dart
//   a year        Study's spacing, to try                    landing_year.dart
//
// The ground is flat, with no lattice on it (Xavier 2026-12-22): what a pull
// past the top uncovers is the page's own color, so nothing parts from it.
//
// Recorded departures, each because the reference's mechanism does not exist
// here rather than by taste:
//  * On a phone the hero is the film's portrait cut (`landing_depth.dart`,
//    F-192); a tablet keeps the reel until the film's wide stage is ported.
//  * The footer's `rgba(255,255,255,.72)` is the chrome token nearest it
//    (`--chrome-control`).
//  * No cursor trail: a finger leaves none.
//
// Every sentence is in landing_copy.dart.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;

import '../theme/app_motion.dart';
import '../theme/app_radius.dart';
import '../theme/app_shadows.dart';
import '../theme/tokens.dart';
import '../widgets/kit/kit_d_parts.dart' show KitD;
import '../widgets/kit/kit_lift.dart';
import '../widgets/kit/kit_shell.dart' show KitQuill, KitWordmark;
import 'auth_modal.dart';
import 'day_score.dart';
import 'landing_close.dart';
import 'landing_bits.dart' show landingTop;
import 'landing_copy.dart';
import 'landing_day.dart';
import 'landing_depth.dart';
import 'landing_morning.dart';
import 'landing_parts.dart';
import 'landing_reel.dart';
import 'landing_year.dart';

const double _barH = 64;

class LandingPage extends StatefulWidget {
  const LandingPage({super.key});

  @override
  State<LandingPage> createState() => _LandingPageState();
}

class _LandingPageState extends State<LandingPage> {
  final _scroll = ScrollController();
  final _scaffold = GlobalKey<ScaffoldState>();
  final _hero = GlobalKey(), _letter = GlobalKey(), _year = GlobalKey();
  final _day = GlobalKey<LandingDayState>();

  /// `past`: the film is behind you. While it is up it carries the name
  /// itself, so on a wide window the bar's own waits until then. `down`: the
  /// page has moved, so things pass under the bar.
  final _bar = ValueNotifier<({bool past, bool down, LandingSky sky})>((past: false, down: false, sky: LandingSky.page));

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_mark);
  }

  @override
  void dispose() {
    _scroll.dispose();
    _bar.dispose();
    super.dispose();
  }

  void _mark() {
    final hero = _hero.currentContext, box = hero?.findRenderObject(), top = hero == null ? null : landingTop(hero);
    final past = top != null && top + (box! as RenderBox).size.height < _barH + 8 + MediaQuery.paddingOf(context).top;
    _bar.value = (past: past, down: _scroll.offset > 4, sky: _bar.value.sky);
  }

  void _onSky(LandingSky sky) {
    final v = _bar.value;
    _bar.value = (past: v.past, down: v.down, sky: sky);
  }

  void _to(double? at) {
    if (at != null) landingScrollTo(_scroll, at, still: MediaQuery.disableAnimationsOf(context));
  }

  double? _topOf(GlobalKey k) {
    final box = k.currentContext?.findRenderObject();
    return box is RenderBox ? RenderAbstractViewport.of(box).getOffsetToReveal(box, 0).offset : null;
  }

  void _go(LandingPart p) => _to(switch (p) {
        LandingPart.reads => _day.currentState?.offsetOf(dayStills.first),
        LandingPart.finds => _day.currentState?.offsetOf(dayStills.last),
        LandingPart.letter => _topOf(_letter),
        LandingPart.year => _topOf(_year),
      });

  void _signUp() => showAuthModal(context, AuthMode.signup);
  void _signIn() => showAuthModal(context, AuthMode.signin);

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context), size = MediaQuery.sizeOf(context), lt = Lt(t, size.width, size.height);
    final top = MediaQuery.paddingOf(context).top;
    void close(VoidCallback then) {
      Navigator.of(context).pop();
      then();
    }

    return ValueListenableBuilder(
      valueListenable: _bar,
      builder: (context, bar, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: bar.sky == LandingSky.night ? KitD.statusBarOnChrome : KitD.statusBarOnGround(t.brightness),
        child: child!,
      ),
      child: Scaffold(
        key: _scaffold,
        backgroundColor: t.bg,
        // the scene is a window tall: a keyboard over the sign-in sheet must not shorten it
        resizeToAvoidBottomInset: false,
        endDrawer: _Drawer(
          onLink: (p) => close(() => _go(p)),
          onSignUp: () => close(_signUp),
          onSignIn: () => close(_signIn),
        ),
        body: Stack(children: [
          // A sliver, not a SingleChildScrollView: that one puts a pull past the
          // top back to 0 whenever its content is laid out, and the film above
          // lays its own out as it plays, so an iPhone's pull was held shut.
          CustomScrollView(controller: _scroll, slivers: [
            SliverToBoxAdapter(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Padding(key: _hero, padding: EdgeInsets.only(top: _barH + top), child: _Hero(lt: lt, onSignUp: _signUp)),
                _Thesis(lt: lt, onLink: _go),
                LandingDay(key: _day, scroll: _scroll, onSky: _onSky),
                KeyedSubtree(key: _letter, child: LandingMorning(lt: lt, scroll: _scroll)),
                KeyedSubtree(key: _year, child: LandingYear(lt: lt, scroll: _scroll)),
                _Facts(lt: lt),
                _Close(lt: lt, onSignUp: _signUp),
                LandingShelf(lt: lt),
                LandingFooter(lt: lt, onLink: _go, onSignUp: _signUp),
              ]),
            ),
          ]),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: ValueListenableBuilder(
              valueListenable: _bar,
              builder: (context, bar, _) => TokenScope(
                brightness: bar.sky == LandingSky.night ? Brightness.dark : t.brightness,
                child: _Bar(
                  w: size.width,
                  top: top,
                  past: bar.past,
                  ground: bar.down && bar.sky == LandingSky.page,
                  onTop: () => _to(0),
                  onLink: _go,
                  onSignIn: _signIn,
                  onSignUp: _signUp,
                  onMenu: () => _scaffold.currentState?.openEndDrawer(),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

// ─── the bar ─────────────────────────────────────────────────────────────────

/// Held at the top, on the page's own ground. It has no ground of its own
/// while the film is up or a scene is pinned under it, because nothing passes
/// beneath it then.
class _Bar extends StatelessWidget {
  final double w, top;
  final bool past, ground;
  final VoidCallback onTop, onSignIn, onSignUp, onMenu;
  final ValueChanged<LandingPart> onLink;
  const _Bar({
    required this.w, required this.top, required this.past, required this.ground, required this.onTop,
    required this.onLink, required this.onSignIn, required this.onSignUp, required this.onMenu,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context), lt = Lt(t, w, 0), wide = w > 940, named = past || !wide;
    final slow = MediaQuery.disableAnimationsOf(context) ? Duration.zero : AppMotion.durSlow;
    final brand = LandingTap(
      label: 'NoteLetter',
      onTap: named ? onTop : null,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        KitQuill(size: 26, color: t.fg),
        const SizedBox(width: 10),
        KitWordmark(fontSize: w <= 560 ? 15 : 17, color: t.fg, tracking: .11, opsz: 24),
      ]),
    );
    Widget word(String s, VoidCallback onTap, {double v = 6, bool link = false}) => LandingTap(
          link: link,
          onTap: onTap,
          face: KitLiftFace.ghost,
          radius: AppRadius.smR,
          child: Padding(padding: EdgeInsets.symmetric(horizontal: 12, vertical: v), child: Text(s, softWrap: false, style: lt.sans(14, t.fgMuted, height: 1.4))),
        );
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.2,
      child: Stack(clipBehavior: Clip.none, children: [
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          bottom: -20,
          child: IgnorePointer(
            child: AnimatedOpacity(
              opacity: ground ? 1 : 0,
              duration: slow,
              curve: AppMotion.easeOut,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [t.bg, t.bg, t.bg.withValues(alpha: 0)],
                    stops: [0, (top + .58 * (_barH + 20)) / (top + _barH + 20), 1],
                  ),
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(lt.gut, top, lt.gut, 0),
          child: SizedBox(
            height: _barH,
            child: Row(children: [
              if (wide) ...[
                AnimatedOpacity(opacity: named ? 1 : 0, duration: slow, curve: AppMotion.easeOut, child: ExcludeSemantics(excluding: !named, child: brand)),
                const SizedBox(width: 32),
                AnimatedSlide(
                  // the links stand in the name's place until it comes
                  offset: Offset(named ? 0 : -211 / 420, 0),
                  duration: slow,
                  curve: AppMotion.easeQuill,
                  child: SizedBox(
                    width: 420,
                    child: Row(children: [
                      for (final (i, (s, p)) in LandingCopy.nav.indexed) ...[if (i > 0) const SizedBox(width: 4), word(s, () => onLink(p), link: true)],
                    ]),
                  ),
                ),
                const Spacer(),
              ] else
                // the name takes what the act and the menu leave, and scales down rather than clip
                Expanded(child: Align(alignment: Alignment.centerLeft, child: FittedBox(fit: BoxFit.scaleDown, child: brand))),
              if (w > 720) word(LandingCopy.signIn, onSignIn, v: 8),
              if (w >= 360) ...[SizedBox(width: w <= 560 ? 2 : 8), LandingCta(lt: lt, onTap: onSignUp, compact: true)],
              if (!wide) ...[
                SizedBox(width: w <= 560 ? 2 : 8),
                LandingTap(
                  onTap: onMenu,
                  label: 'Menu',
                  face: KitLiftFace.ghost,
                  radius: AppRadius.smR,
                  child: SizedBox(width: 38, height: 38, child: Icon(Icons.menu, size: 22, color: t.fg)),
                ),
              ],
            ]),
          ),
        ),
      ]),
    );
  }
}

/// `.cta-primary` — and, [compact], the bar's `.nav-cta`.
class LandingCta extends StatelessWidget {
  final Lt lt;
  final VoidCallback onTap;
  final bool compact;
  const LandingCta({super.key, required this.lt, required this.onTap, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final t = lt.t, h = compact ? 34.0 : 46.0, r = AppRadius.controlR(h);
    final size = !compact ? 15.0 : (lt.w <= 400 ? 12.5 : (lt.w <= 560 ? 13.0 : 14.0));
    return LandingTap(
      onTap: onTap,
      face: KitLiftFace.ground,
      radius: r,
      child: Container(
        height: h,
        padding: EdgeInsets.symmetric(horizontal: compact ? (lt.w <= 400 ? 10 : (lt.w <= 560 ? 12 : 14)) : 22),
        decoration: BoxDecoration(color: t.accent, borderRadius: r, boxShadow: compact ? null : AppShadows.s2),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(LandingCopy.start, softWrap: false, style: lt.sans(size, t.accentFg, w: FontWeight.w500)),
          if (!compact) ...[const SizedBox(width: 8), Icon(Icons.arrow_forward, size: 16, color: t.accentFg)],
        ]),
      ),
    );
  }
}

class _Drawer extends StatelessWidget {
  final ValueChanged<LandingPart> onLink;
  final VoidCallback onSignUp, onSignIn;
  const _Drawer({required this.onLink, required this.onSignUp, required this.onSignIn});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context), w = MediaQuery.sizeOf(context).width, lt = Lt(t, w, 0);
    Widget row(String s, VoidCallback onTap) => LandingTap(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.rule))),
            child: Text(s, style: lt.serif(19, t.fg, opsz: 20)),
          ),
        );
    return Drawer(
      width: math.min(280, w * .84),
      backgroundColor: t.surface,
      shape: const RoundedRectangleBorder(),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Align(
              alignment: Alignment.centerRight,
              child: LandingTap(
                onTap: () => Navigator.of(context).pop(),
                label: 'Close',
                face: KitLiftFace.ghost,
                radius: AppRadius.smR,
                child: Padding(padding: const EdgeInsets.all(6), child: Icon(Icons.close, size: 22, color: t.fgMuted)),
              ),
            ),
            for (final (s, p) in LandingCopy.nav) row(s, () => onLink(p)),
            const SizedBox(height: 14),
            Center(child: LandingCta(lt: lt, onTap: onSignUp)),
            row(LandingCopy.signIn, onSignIn),
          ]),
        ),
      ),
    );
  }
}

// ─── the page ────────────────────────────────────────────────────────────────

/// The film is the hero. Its headline is still the page's first heading for a
/// screen reader; the film's captions and chapters carry it.
class _Hero extends StatelessWidget {
  final Lt lt;
  final VoidCallback onSignUp;
  const _Hero({required this.lt, required this.onSignUp});

  static const _days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Semantics(header: true, label: LandingCopy.headline, child: const SizedBox(height: 1)),
        lt.w <= 640
            ? LandingDepth(cta: LandingCta(lt: lt, onTap: onSignUp))
            : Padding(padding: EdgeInsets.symmetric(horizontal: lt.gut), child: LandingReel(day: _days[DateTime.now().weekday - 1], phone: false)),
      ]);
}

/// What it is, in one sentence, and the four parts of the page.
class _Thesis extends StatelessWidget {
  final Lt lt;
  final ValueChanged<LandingPart> onLink;
  const _Thesis({required this.lt, required this.onLink});

  @override
  Widget build(BuildContext context) {
    final t = lt.t, s = lt.vw(36, 6.1, 96), cols = lt.w <= 640 ? 1 : (lt.w <= 900 ? 2 : 4), a = lt.vw(23, 2.1, 32);
    final gap = cols == 4 ? lt.vw(20, 3, 48) : 28.0;
    Widget part((String, String, String, LandingPart) p) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(p.$1.toUpperCase(), semanticsLabel: p.$1, style: lt.mono(12, .14, t.accentText)),
          const SizedBox(height: 8),
          Transform.translate(
            offset: const Offset(-10, 0),
            child: LandingTap(
              link: true,
              onTap: () => onLink(p.$4),
              face: KitLiftFace.ghost,
              radius: AppRadius.smR,
              child: Padding(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), child: Text(p.$2, style: lt.serif(a, t.fg, line: a * 1.2, tracking: -.01))),
            ),
          ),
          const SizedBox(height: 4),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: cols == 1 ? double.infinity : 16.5 * .507 * 26),
            child: Text(p.$3, style: lt.serif(16.5, t.fgMuted, line: 16.5 * 1.5)),
          ),
        ]);
    return Padding(
      padding: EdgeInsets.fromLTRB(lt.gut, lt.vh(96, 15, 180), lt.gut, lt.vh(80, 12, 150)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: s * .507 * 21),
          child: Semantics(
            header: true,
            child: Text.rich(TextSpan(style: lt.serif(s, t.fg, line: s * 1.07, tracking: -.024, opsz: 60), children: [
              const TextSpan(text: '${LandingCopy.thesis} '),
              TextSpan(text: LandingCopy.thesisEnd, style: TextStyle(fontStyle: FontStyle.italic, color: t.accent)),
            ])),
          ),
        ),
        SizedBox(height: lt.vh(56, 9, 104)),
        for (var i = 0; i < LandingCopy.parts.length; i += cols) ...[
          if (i > 0) SizedBox(height: cols == 1 ? 30 : 40),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (var k = i; k < i + cols; k++) ...[if (k > i) SizedBox(width: gap), Expanded(child: part(LandingCopy.parts[k]))],
          ]),
        ],
      ]),
    );
  }
}

/// The plain answers.
class _Facts extends StatelessWidget {
  final Lt lt;
  const _Facts({required this.lt});

  @override
  Widget build(BuildContext context) {
    final t = lt.t, q = lt.vw(24, 2.4, 36), phone = lt.w <= 640;
    final dt = lt.serif(q, t.fg, line: q * 1.18, tracking: -.014), dd = phone ? lt.serif(17, t.fgMuted, line: 27) : lt.serif(18, t.fgMuted, line: 29);
    return Padding(
      padding: EdgeInsets.fromLTRB(lt.gut, lt.vh(40, 7, 90), lt.gut, lt.vh(60, 10, 130)),
      child: Column(children: [
        for (final (i, (ask, say)) in LandingCopy.facts.indexed)
          Container(
            width: double.infinity,
            padding: EdgeInsets.symmetric(vertical: phone ? 22 : 26),
            decoration: BoxDecoration(border: Border(top: i == 0 ? BorderSide(color: t.fg, width: 2) : BorderSide(color: t.border))),
            child: phone
                ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(ask, style: dt), const SizedBox(height: 8), Text(say, style: dd)])
                : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(flex: 5, child: Text(ask, style: dt)),
                    SizedBox(width: lt.w * .04),
                    Expanded(flex: 7, child: Align(alignment: Alignment.topLeft, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 18 * .507 * 60), child: Text(say, style: dd)))),
                  ]),
          ),
      ]),
    );
  }
}

class _Close extends StatelessWidget {
  final Lt lt;
  final VoidCallback onSignUp;
  const _Close({required this.lt, required this.onSignUp});

  @override
  Widget build(BuildContext context) {
    final t = lt.t, s = lt.vw(40, 6.6, 104);
    return Padding(
      padding: EdgeInsets.fromLTRB(lt.gut, lt.vh(80, 15, 190), lt.gut, lt.vh(64, 11, 130)),
      child: Column(children: [
        Semantics(header: true, child: Text.rich(lt.two(LandingCopy.close, lt.serif(s, t.fg, line: s * 1.05, tracking: -.024, opsz: 60)), textAlign: TextAlign.center)),
        const SizedBox(height: 34),
        LandingCta(lt: lt, onTap: onSignUp),
        const SizedBox(height: 18),
        Text(LandingCopy.closeText, textAlign: TextAlign.center, style: lt.serif(17, t.fgMuted, line: 26)),
      ]),
    );
  }
}
