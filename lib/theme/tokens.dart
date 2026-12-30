import 'package:flutter/material.dart' show Theme;
import 'package:flutter/widgets.dart';

import 'app_colors.dart';
import 'app_part.dart';
import 'app_shadows.dart';
import 'oklab.dart';

export 'app_part.dart' show AppPart;

/// The two sheets of solid color: the letter, and what Study asks for today.
/// One to a page, and no other card is filled.
enum AppGround {
  letter(AppPart.letters),
  study(AppPart.study);

  const AppGround(this.part);
  final AppPart part;
}

/// The semantic token layer, resolved for the theme and for the part of the app
/// it is read in.
///
/// `Tokens.of(context)` hands back every semantic color already switched, so a
/// widget writes `t.fgMuted` and `t.accentText` and never asks which theme or
/// which page it is on. Everything a screen may consume is on this object; if a
/// token is missing here, add it here rather than reaching past it. A raw step
/// does not flip with the theme, and mixing the two shipped white-on-white in
/// dark mode while every element was individually correct.
///
/// **One bright color to a page.** [accent] and its family are the page's part,
/// worked out from [part] as `theme.css`'s `[data-part]` rows work them out: on
/// a page of no part they are the ink. A section that belongs to another part
/// stands in a [PartScope], and what stands on a sheet of solid color in a
/// [GroundScope].
///
/// **Chrome is not part of the pair.** The plum is one value in both themes, so
/// a foreground taken from [fg] instead of [chromeFg] turns near-black by day
/// and disappears.
@immutable
class Tokens {
  final Brightness brightness;

  const Tokens._(this.brightness);

  /// For a surface with colors of its own: a subclass names those again and
  /// takes the app's for everything else (`site/bands.dart`).
  const Tokens.over(this.brightness);

  static const Tokens light = Tokens._(Brightness.light);
  static const Tokens dark = Tokens._(Brightness.dark);

  /// Resolve against the **app's** brightness, never the platform's: the app
  /// owns a theme toggle, and once the user has chosen, following the OS would
  /// render a screen in the theme they just turned off.
  static Tokens of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<_TokenScope>();
    return scope?.tokens ??
        (Theme.of(context).brightness == Brightness.dark ? dark : light);
  }

  /// The app's tokens on a page of [part] (null: of no part).
  static Tokens forPart(AppPart? part, {required bool dark}) => part == null
      ? (dark ? Tokens.dark : light)
      : (dark ? _PartTokens._dark : _PartTokens._light)[part.index];

  /// The app's tokens on a sheet of [ground].
  static Tokens forGround(AppGround ground, {required bool dark}) =>
      (dark ? _GroundTokens._dark : _GroundTokens._light)[ground.index];

  /// These tokens in the other theme, or themselves in their own.
  Tokens inTheme(Brightness b) => b == Brightness.dark ? dark : light;

  bool get isDark => brightness == Brightness.dark;

  /// Which part this is, for what the app opens from here. Null on ink.
  AppPart? get partName => null;

  T _p<T>(T lightValue, T darkValue) => isDark ? darkValue : lightValue;

  // ── Surfaces ─────────────────────────────────────────────────────────────
  Color get bg => _p(AppColors.backgroundLight, AppColors.backgroundDark);
  Color get surface => _p(AppColors.cardLight, AppColors.cardDark);
  Color get surfaceRaised =>
      _p(AppColors.surfaceRaisedLight, AppColors.surfaceRaisedDark);
  Color get surfaceSunken =>
      _p(AppColors.surfaceSunkenLight, AppColors.surfaceSunkenDark);

  /// What stands over the page and is not part of it: the sheet dropped from
  /// the bar, the settings panel, a docked composer, the list beside a column
  /// (kit §1.7). A ground of its own, so it is told from the page at night.
  Color get surfaceOver =>
      _p(AppColors.surfaceOverLight, AppColors.surfaceOverDark);

  /// A plum mark standing on a page or a card: the chrome by day. At night the
  /// chrome is the card's own color, so it is a step lighter there.
  Color get plate => _p(AppColors.chrome, AppColors.plateDark);

  /// What is under the ink here: the page, or the sheet of color it stands on.
  Color get ground => bg;

  // ── Text ─────────────────────────────────────────────────────────────────
  Color get fg => _p(AppColors.foregroundLight, AppColors.foregroundDark);
  Color get fgMuted =>
      _p(AppColors.mutedForeground, AppColors.mutedForegroundDark);
  Color get fgSubtle =>
      _p(AppColors.subtleForegroundLight, AppColors.subtleForegroundDark);
  Color get fgLede => _p(AppColors.fgLedeLight, AppColors.fgLedeDark);

  // ── Lines ────────────────────────────────────────────────────────────────
  Color get border => _p(AppColors.borderLight, AppColors.borderDark);
  Color get borderStrong =>
      _p(AppColors.borderStrongLight, AppColors.borderStrongDark);
  Color get rule => _p(AppColors.ruleLight, AppColors.ruleDark);

  // ── Interaction ──────────────────────────────────────────────────────────
  Color get hover => _p(AppColors.hoverLight, AppColors.hoverDark);
  Color get hoverStrong =>
      _p(AppColors.hoverStrongLight, AppColors.hoverStrongDark);

  /// §49 — what a press target casts while it is up (`--shadow-lift`) and
  /// what a words-or-icon control's glyphs cast (`--lift-type`). On the chrome
  /// the kit reads [AppShadows.liftChrome] / [AppShadows.liftTypeChrome]
  /// instead, the same in both themes.
  List<BoxShadow> get shadowLift =>
      _p(AppShadows.liftLight, AppShadows.liftDark);
  Shadow get liftType => _p(AppShadows.liftTypeLight, AppShadows.liftTypeDark);

  /// `--shadow-over` (kit §1.7): a hairline round it and a shadow below.
  List<BoxShadow> get shadowOver =>
      _p(AppShadows.overLight, AppShadows.overDark);

  /// `--lift-edge` — the 1px hairline in this theme's [border] that a ghost,
  /// a row and a plate show while they are up (component-kit §49).
  BoxShadow get liftEdge => AppShadows.liftEdge(border);

  // ── The page's part, and the accent worked out from it (§1.6) ────────────
  /// The page's one bright color, the words on a fill of it, its line (which may
  /// be livelier than words can be) and its color on the plum.
  Color get part => fg;
  Color get partFg => bg;
  Color get partLine => part;
  Color get partLit => chromeFg;

  Color get accent => part;
  Color get accentHover => mixOklab(part, fg, .86);
  Color get accentFg => partFg;
  Color get accentText => part;
  Color get accentSoft => tint(part, .14);
  Color get accentChipBg => tint(part, .12);
  Color get accentChipFg => part;

  /// A chip is its tint and has no edge. The line keeps its place, so a chip
  /// and a bordered control beside it are one height.
  Color get accentChipBorder => const Color(0x00000000);

  /// A mark in a passage, and the mark on the one being read.
  Color get highlight => tint(part, .22);
  Color get highlightStrong => tint(part, .34);
  Color get seal => part;

  /// A link is ink: the **underline** is what says it is one, which is why a
  /// control that drops it is invisible as a control (component-kit §13).
  Color get link => fg;
  Color get linkDecor => part;

  // ── Buttons: a filled control is ink, never the part's color ─────────────
  Color get solid => fg;
  Color get solidFg => bg;
  Color get solidHover => mixOklab(fg, bg, .88);
  Color get secondary => hoverStrong;
  Color get secondaryFg => fg;
  Color get secondaryHover =>
      _p(AppColors.secondaryHoverLight, AppColors.secondaryHoverDark);

  // ── Event-family tones (--tone-*, component-kit §4.2) ────────────────────
  Color get toneAccent => part;
  Color get toneSage => _p(AppColors.toneSageLight, AppColors.toneSageDark);
  Color get tonePlum => _p(AppColors.tonePlumLight, AppColors.tonePlumDark);
  Color get toneInk => fgMuted;

  // ── Status ───────────────────────────────────────────────────────────────
  // The three severities `level` carries (data-model.md /activity_events). A
  // fill and its words are two steps (ADR-069, ADR-072): one sized to be a dot
  // or a button is under the floor as 12px copy.
  Color get positive => _p(AppColors.positiveLight, AppColors.positiveDark);
  Color get positiveText =>
      _p(AppColors.positiveTextLight, AppColors.positiveTextDark);
  Color get positiveChipBg =>
      _p(AppColors.positiveChipBgLight, AppColors.positiveChipBgDark);
  Color get positiveChipFg =>
      _p(AppColors.positiveChipFgLight, AppColors.positiveChipFgDark);
  Color get positiveChipBorder =>
      _p(AppColors.positiveChipBorderLight, AppColors.positiveChipBorderDark);
  Color get warning => _p(AppColors.warningLight, AppColors.warningDark);
  Color get critical => _p(AppColors.criticalLight, AppColors.criticalDark);
  Color get criticalText =>
      _p(AppColors.criticalTextLight, AppColors.criticalTextDark);
  Color get criticalFg =>
      _p(AppColors.criticalFgLight, AppColors.criticalFgDark);
  Color get criticalHover =>
      _p(AppColors.criticalHoverLight, AppColors.criticalHoverDark);

  // ── The six parts and the two sheets, by name ────────────────────────────
  // For the scopes below and nothing else: a section drawn in another part's
  // token is the second color that made the first round of this look restless.
  Color get partHome => _p(AppColors.partHomeLight, AppColors.partHomeLit);
  Color get partHomeFg => _p(AppColors.backgroundLight, AppColors.partHomeFgDark);
  Color get partHomeLit => AppColors.partHomeLit;
  Color get partLibrary =>
      _p(AppColors.partLibraryLight, AppColors.partLibraryLit);
  Color get partLibraryFg =>
      _p(AppColors.backgroundLight, AppColors.partLibraryFgDark);
  Color get partLibraryLit => AppColors.partLibraryLit;
  Color get partShelves =>
      _p(AppColors.partShelvesLight, AppColors.partShelvesLit);
  Color get partShelvesFg =>
      _p(AppColors.backgroundLight, AppColors.partShelvesFgDark);
  Color get partShelvesLit => AppColors.partShelvesLit;
  Color get partShelvesLine =>
      _p(AppColors.partShelvesLineLight, AppColors.partShelvesLit);
  Color get partAsk => _p(AppColors.partAskLight, AppColors.partAskLit);
  Color get partAskFg => _p(AppColors.backgroundLight, AppColors.partAskFgDark);
  Color get partAskLit => AppColors.partAskLit;
  Color get partLetters =>
      _p(AppColors.partLettersLight, AppColors.partLettersLit);
  Color get partLettersFg =>
      _p(AppColors.backgroundLight, AppColors.partLettersFgDark);
  Color get partLettersLit => AppColors.partLettersLit;
  Color get partStudy => _p(AppColors.partStudyLight, AppColors.partStudyLit);
  Color get partStudyFg =>
      _p(AppColors.backgroundLight, AppColors.partStudyFgDark);
  Color get partStudyLit => AppColors.partStudyLit;
  Color get groundLetter =>
      _p(AppColors.groundLetterLight, AppColors.groundLetterDark);
  Color get groundLetterFg =>
      _p(AppColors.groundLetterFgLight, AppColors.groundLetterFgDark);
  Color get groundStudy =>
      _p(AppColors.groundStudyLight, AppColors.groundStudyDark);
  Color get groundStudyFg =>
      _p(AppColors.groundStudyFgLight, AppColors.groundStudyFgDark);

  // ── Covers (§33): one cloth to a source on no shelf, one dark print ──────
  Color get clothNone => AppColors.clothNone;
  Color get clothDark => AppColors.clothDark;

  // ── The landing's eight colors (ADR-317) ─────────────────────────────────
  // Read by `site/bands.dart` alone, which makes each band's tokens from them.
  Color get siteMarigold =>
      _p(AppColors.siteMarigoldLight, AppColors.siteMarigoldDark);
  Color get siteMarigoldInk =>
      _p(AppColors.siteMarigoldInkLight, AppColors.siteMarigoldInkDark);
  Color get siteMarigoldLine =>
      _p(AppColors.siteMarigoldLineLight, AppColors.siteMarigoldLineDark);
  Color get siteMint => _p(AppColors.siteMintLight, AppColors.siteMintDark);
  Color get siteMintInk =>
      _p(AppColors.siteMintInkLight, AppColors.siteMintInkDark);
  Color get siteMintLine =>
      _p(AppColors.siteMintLineLight, AppColors.siteMintLineDark);
  Color get siteCobalt =>
      _p(AppColors.siteCobaltLight, AppColors.siteCobaltDark);
  Color get siteCobaltInk =>
      _p(AppColors.siteCobaltInkLight, AppColors.siteCobaltInkDark);
  Color get siteCobaltLine =>
      _p(AppColors.siteCobaltLineLight, AppColors.siteCobaltLineDark);
  Color get siteCoral => _p(AppColors.siteCoralLight, AppColors.siteCoralDark);
  Color get siteCoralInk =>
      _p(AppColors.siteCoralInkLight, AppColors.siteCoralInkDark);
  Color get siteCoralLine =>
      _p(AppColors.siteCoralLineLight, AppColors.siteCoralLineDark);
  Color get sitePlum => _p(AppColors.sitePlumLight, AppColors.sitePlumDark);
  Color get sitePlumInk =>
      _p(AppColors.sitePlumInkLight, AppColors.sitePlumInkDark);
  Color get sitePlumLine =>
      _p(AppColors.sitePlumLineLight, AppColors.sitePlumLineDark);
  Color get siteIce => _p(AppColors.siteIceLight, AppColors.siteIceDark);
  Color get siteIceInk =>
      _p(AppColors.siteIceInkLight, AppColors.siteIceInkDark);
  Color get siteIceLine =>
      _p(AppColors.siteIceLineLight, AppColors.siteIceLineDark);
  Color get sitePink => _p(AppColors.sitePinkLight, AppColors.sitePinkDark);
  Color get sitePinkInk =>
      _p(AppColors.sitePinkInkLight, AppColors.sitePinkInkDark);
  Color get sitePinkLine =>
      _p(AppColors.sitePinkLineLight, AppColors.sitePinkLineDark);
  Color get sitePaper => _p(AppColors.sitePaperLight, AppColors.sitePaperDark);
  Color get sitePaperInk =>
      _p(AppColors.sitePaperInkLight, AppColors.sitePaperInkDark);
  Color get sitePaperLine =>
      _p(AppColors.sitePaperLineLight, AppColors.sitePaperLineDark);
  Color get siteMarked =>
      _p(AppColors.siteMarkedLight, AppColors.siteMarkedDark);
  Color get siteSheet => _p(AppColors.siteSheetLight, AppColors.siteSheetDark);
  Color get siteSheetInk =>
      _p(AppColors.siteSheetInkLight, AppColors.siteSheetInkDark);

  /// How much of its ground is in a paper laid on a band, the rest white
  /// (`--site-leaf`, `--site-leaf-raised`).
  double get siteLeaf => _p(0.34, 0.94);
  double get siteLeafRaised => _p(0.60, 0.89);

  /// The same of a part's tab in the landing's menu, while another part is up
  /// (`--site-tab`).
  double get siteTab => _p(1.0, 0.88);

  // ── Chrome — identical in both themes (§1.2) ─────────────────────────────
  Color get chrome => AppColors.chrome;
  Color get chromeFg => AppColors.chromeForeground;

  /// A row at rest; a label, a count or an age.
  Color get chromeMuted => AppColors.chromeMuted;
  Color get chromeSubtle => AppColors.chromeSubtle;

  /// What stands on it: a card or the row under the hand, the open one, an
  /// edge, and the disc a count or an initial stands in.
  Color get chromeHover => AppColors.chromeHover;
  Color get chromeHoverStrong => AppColors.chromeHoverStrong;
  Color get chromeLine => AppColors.chromeLine;
  Color get chromeFill => AppColors.chromeFill;

  /// Behind an overlay; behind a panel read beside the page; behind a picture.
  Color get scrim => AppColors.scrim;
  Color get scrimSoft => AppColors.scrimSoft;
  Color get scrimDeep => AppColors.scrimDeep;
}

/// A page of a part: the four values its part is, and what is mixed from them
/// kept, since a page asks for them on every build.
class _PartTokens extends Tokens {
  _PartTokens(this.partName, super.brightness) : super.over();

  static final _light = [
    for (final p in AppPart.values) _PartTokens(p, Brightness.light)
  ];
  static final _dark = [
    for (final p in AppPart.values) _PartTokens(p, Brightness.dark)
  ];

  @override
  final AppPart partName;

  @override
  Tokens inTheme(Brightness b) =>
      Tokens.forPart(partName, dark: b == Brightness.dark);

  @override
  Color get part => switch (partName) {
        AppPart.home => partHome,
        AppPart.library => partLibrary,
        AppPart.shelves => partShelves,
        AppPart.ask => partAsk,
        AppPart.letters => partLetters,
        AppPart.study => partStudy,
      };

  @override
  Color get partFg => switch (partName) {
        AppPart.home => partHomeFg,
        AppPart.library => partLibraryFg,
        AppPart.shelves => partShelvesFg,
        AppPart.ask => partAskFg,
        AppPart.letters => partLettersFg,
        AppPart.study => partStudyFg,
      };

  @override
  Color get partLine =>
      partName == AppPart.shelves ? partShelvesLine : part;

  @override
  Color get partLit => switch (partName) {
        AppPart.home => partHomeLit,
        AppPart.library => partLibraryLit,
        AppPart.shelves => partShelvesLit,
        AppPart.ask => partAskLit,
        AppPart.letters => partLettersLit,
        AppPart.study => partStudyLit,
      };

  @override
  late final Color accentHover = super.accentHover;
  @override
  Color get solidHover => _solidHover;
  late final Color _solidHover = mixedSolidHover();

  /// The filled button's hover, worked out once.
  Color mixedSolidHover() => super.solidHover;
}

/// On a sheet of solid color (`[data-ground]`): the words, the hairlines, the
/// tints and the button are the sheet's, worked out from its ground and the
/// words on it, so a component on one is the same component.
class _GroundTokens extends _PartTokens {
  _GroundTokens(this.sheet, Brightness b) : super(sheet.part, b);

  static final _light = [
    for (final g in AppGround.values) _GroundTokens(g, Brightness.light)
  ];
  static final _dark = [
    for (final g in AppGround.values) _GroundTokens(g, Brightness.dark)
  ];

  final AppGround sheet;

  @override
  Tokens inTheme(Brightness b) =>
      Tokens.forGround(sheet, dark: b == Brightness.dark);

  @override
  Color get ground =>
      sheet == AppGround.letter ? groundLetter : groundStudy;
  @override
  Color get fg => sheet == AppGround.letter ? groundLetterFg : groundStudyFg;
  @override
  Color get fgLede => fg;
  @override
  late final Color fgMuted = mixOklab(fg, ground, .86);
  @override
  Color get fgSubtle => fgMuted;
  @override
  Color get border => tint(fg, .24);
  @override
  Color get borderStrong => tint(fg, .40);
  @override
  Color get rule => border;
  @override
  Color get hover => tint(fg, .08);
  @override
  Color get hoverStrong => tint(fg, .14);
  @override
  Color get accent => fg;
  @override
  Color get accentFg => ground;
  @override
  Color get accentText => fg;
  @override
  Color get linkDecor => fg;
  @override
  Color get solidFg => ground;
  @override
  Color mixedSolidHover() => mixOklab(fg, ground, .88);
  @override
  Color get secondaryHover => tint(fg, .20);
}

/// Publishes the app's chosen brightness to [Tokens.of], so token resolution
/// follows the in-app theme toggle rather than the OS. [TokenScope.over] gives
/// what is under it a surface's own tokens ([Tokens.over]).
class TokenScope extends StatelessWidget {
  final Tokens tokens;
  final Widget child;

  const TokenScope({super.key, required Brightness brightness, required this.child})
      : tokens = brightness == Brightness.dark ? Tokens.dark : Tokens.light;

  const TokenScope.over(this.tokens, {super.key, required this.child});

  @override
  Widget build(BuildContext context) =>
      _TokenScope(tokens: tokens, child: child);
}

/// Everything under it is of [part]: the web's `data-part`. The router puts one
/// round each page; a section of another part puts one round itself, and what
/// goes by it (the page's line) takes its color too.
class PartScope extends StatelessWidget {
  final AppPart? part;
  final Widget child;

  const PartScope({super.key, required this.part, required this.child});

  @override
  Widget build(BuildContext context) => _TokenScope(
        tokens: Tokens.forPart(part, dark: Tokens.of(context).isDark),
        // The page's line takes the block's color going by (§54).
        child: PagePart(part: part, child: child),
      );
}

/// Everything under it stands on [ground]: the web's `data-ground`. It names
/// the sheet's colors; the card itself paints [Tokens.ground].
class GroundScope extends StatelessWidget {
  final AppGround ground;
  final Widget child;

  const GroundScope({super.key, required this.ground, required this.child});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.forGround(ground, dark: Tokens.of(context).isDark);
    return _TokenScope(
      tokens: t,
      child: DefaultTextStyle.merge(
        style: TextStyle(color: t.fg),
        child: IconTheme.merge(
          data: IconThemeData(color: t.fg),
          child: child,
        ),
      ),
    );
  }
}

/// An [InheritedTheme], so a sheet or a dialog opened from a page is of that
/// page's part though it stands on the root's stack. It is carried by name and
/// resolved again where it lands: a sheet that is open when the phone turns
/// dark at sunset turns dark with it.
class _TokenScope extends InheritedTheme {
  final Tokens tokens;

  const _TokenScope({required this.tokens, required super.child});

  @override
  bool updateShouldNotify(_TokenScope old) => !identical(old.tokens, tokens);

  @override
  Widget wrap(BuildContext context, Widget child) => _TokenScope(
        tokens: tokens.inTheme(Tokens.of(context).brightness),
        child: child,
      );
}
