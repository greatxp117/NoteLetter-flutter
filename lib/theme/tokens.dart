import 'package:flutter/material.dart' show Theme;
import 'package:flutter/widgets.dart';
import 'app_colors.dart';
import 'app_shadows.dart';

/// The semantic token layer, resolved for the current theme.
///
/// `Tokens.of(context)` hands back every semantic colour already switched for
/// light or dark, so a widget writes `t.fgMuted` instead of
/// `isDark ? AppColors.mutedForegroundDark : AppColors.mutedForeground`.
///
/// That is not only ergonomics. The inline-ternary style is how a widget ends
/// up reaching for a **raw** step when the pair it wants has no name yet —
/// and raw steps do not flip with the theme. Mixing the two shipped
/// white-on-white in dark mode while every element was individually correct.
/// Everything a screen may consume is on this object; if a token is missing
/// here, add it here rather than reaching past it.
///
/// **Chrome is deliberately not part of the pair.** `chrome`/`chromeFg` and the
/// alphas beside them are identical in both themes — the plum chrome "stays
/// warm either way" — so a foreground taken from `fg` instead of `chromeFg`
/// turns near-black in light mode and disappears.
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
    final scope =
        context.dependOnInheritedWidgetOfExactType<_TokenScope>();
    return scope?.tokens ??
        (Theme.of(context).brightness == Brightness.dark ? dark : light);
  }

  bool get isDark => brightness == Brightness.dark;

  T _p<T>(T lightValue, T darkValue) => isDark ? darkValue : lightValue;

  // ── Surfaces ─────────────────────────────────────────────────────────────
  Color get bg => _p(AppColors.backgroundLight, AppColors.backgroundDark);
  Color get surface => _p(AppColors.cardLight, AppColors.cardDark);
  Color get surfaceRaised =>
      _p(AppColors.surfaceRaisedLight, AppColors.surfaceRaisedDark);
  Color get surfaceSunken =>
      _p(AppColors.surfaceSunkenLight, AppColors.surfaceSunkenDark);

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

  /// `--lift-edge` — the 1px hairline in this theme's [border] that a ghost,
  /// a row and a plate show while they are up (component-kit §49).
  BoxShadow get liftEdge => AppShadows.liftEdge(border);

  // ── Primary CTA (brick) ──────────────────────────────────────────────────
  Color get accent => _p(AppColors.primary, AppColors.primaryDark);
  Color get accentHover =>
      _p(AppColors.accentHoverLight, AppColors.accentHoverDark);
  Color get accentFg =>
      _p(AppColors.primaryForeground, AppColors.primaryForegroundDark);
  Color get accentSoft =>
      _p(AppColors.accentSoftLight, AppColors.accentSoftDark);

  // ── Secondary CTA (plum on paper, a white wash on ink) ───────────────────
  Color get secondary =>
      _p(AppColors.secondaryFillLight, AppColors.secondaryFillDark);
  Color get secondaryFg => AppColors.secondaryFg;
  Color get secondaryHover =>
      _p(AppColors.secondaryHoverLight, AppColors.secondaryHoverDark);

  // ── Solid neutral control (inverts) ──────────────────────────────────────
  Color get solid => _p(AppColors.solidLight, AppColors.solidDark);
  Color get solidFg => _p(AppColors.solidFgLight, AppColors.solidFgDark);
  Color get solidHover =>
      _p(AppColors.solidHoverLight, AppColors.solidHoverDark);

  // ── Event-family tones (--tone-*, component-kit §4.2) ────────────────────
  // Two of the four are aliases and stay aliases: the accent tone IS the
  // accent and the ink tone IS --fg-muted, in the reference too. The other two
  // are their own pair, because a raw step does not flip and the feed is the
  // screen that proves it.
  /// The accent tone is the family's TEXT step, like the other three — not the
  /// fill. It was `accent` here and `var(--accent)` on the reference, which is
  /// 3.67:1 on --surface in dark: under the floor its siblings clear, on the
  /// one screen whose job is to be read (4.34.9).
  Color get toneAccent => accentText;
  Color get toneSage => _p(AppColors.toneSageLight, AppColors.toneSageDark);
  Color get tonePlum => _p(AppColors.tonePlumLight, AppColors.tonePlumDark);
  Color get toneInk => fgMuted;

  // ── Decorative ───────────────────────────────────────────────────────────
  Color get highlight =>
      _p(AppColors.highlightLight, AppColors.highlightDark);
  /// The stronger mark: the passage being read, not one being listed.
  Color get highlightStrong =>
      _p(AppColors.highlightStrongLight, AppColors.highlightStrongDark);
  Color get seal => _p(AppColors.sealLight, AppColors.sealDark);

  /// The family TEXT steps (ADR-069). [seal] is the wax seal and its siblings
  /// — decorative, floored at the 3:1 a graphic gets — and copy written in it
  /// is the misuse that ADR split out: 56 rules to 9 on the web. The gate's
  /// ROLE direction reads this client's WIDGETS for the same claim, so a
  /// `TextStyle(color: t.seal)` fails now instead of merely being wrong.
  Color get accentText =>
      _p(AppColors.accentTextLight, AppColors.accentTextDark);
  Color get positiveText =>
      _p(AppColors.positiveTextLight, AppColors.positiveTextDark);

  /// The positive chip triple (`--positive-chip-*`) — the shelf chip, the
  /// status pill. Three widgets drew this pair from hand-written literals, one
  /// of which (`0xFFA8B894`) is not any step in the palette.
  Color get positiveChipBg =>
      _p(AppColors.positiveChipBgLight, AppColors.positiveChipBgDark);
  Color get positiveChipFg =>
      _p(AppColors.positiveChipFgLight, AppColors.positiveChipFgDark);
  Color get positiveChipBorder =>
      _p(AppColors.positiveChipBorderLight, AppColors.positiveChipBorderDark);
  /// `--link` — near-black ink in light, paper in dark. It is deliberately
  /// NOT the accent: a link in this design is distinguished by its
  /// **underline** ([linkDecor]), which is why a control that drops the
  /// underline is invisible as a control (component-kit.md §13).
  Color get link => _p(AppColors.linkLight, AppColors.linkDark);
  Color get linkDecor =>
      _p(AppColors.linkDecorLight, AppColors.linkDecorDark);

  /// The accent chip triple (`--accent-chip-*`) — eyebrow chips, cite pills,
  /// the folio seal.
  Color get accentChipBg =>
      _p(AppColors.accentChipBgLight, AppColors.accentSoftDark);
  /// Its own step, not [seal]: the accent fill set as 12px copy inside its own
  /// tinted chip is 3.16:1 in dark, which is what ADR-067 split it for. A
  /// mirror that resolves the chip text to the seal is the shape of drift
  /// `token_contrast_check.py`'s MIRROR direction exists to name.
  Color get accentChipFg =>
      _p(AppColors.accentChipFgLight, AppColors.accentChipFgDark);
  Color get accentChipBorder => _p(
        const Color(0x389D352D), // rgba(157,53,45,.22)
        const Color(0x52D9482F), // rgba(217,72,47,.32)
      );

  // ── Status ───────────────────────────────────────────────────────────────
  // The three severities `level` carries (data-model.md /activity_events). All
  // three now FLIP (4.21.0, ADR-057): they used to be shared with light mode,
  // so an error node drew brick-500 on the near-black dark ground at about 2:1
  // — the severity a feed exists to surface was the least legible thing on it.
  Color get positive => _p(AppColors.positive, AppColors.positiveDark);

  /// `warning` had no token at all until 4.21.0. It has been a `level` value
  /// since 2.5.0 (ADR-014); the web asked for `var(--gold-600, var(--accent))`
  /// and every warning has been drawing in the accent colour ever since.
  Color get warning => _p(AppColors.warning, AppColors.warningDark);

  Color get critical => _p(AppColors.critical, AppColors.criticalDark);

  /// The severity when it is WORDS. [critical] is the fill of a destructive
  /// control, a 16–18px icon and a node ring; set as 11–14px copy it is under
  /// the small-text floor on a raised card and inside its own tint (4.35.0,
  /// ADR-072) — the same split [accentText] and [positiveText] already have.
  Color get criticalText =>
      _p(AppColors.criticalTextLight, AppColors.criticalTextDark);

  /// A filled destructive control needs the same fg/hover pair [accent] has.
  /// This was `paper-50` in BOTH themes, under a comment saying anything on
  /// critical is labelled paper-50 — true until 4.21.0 made `--critical` flip,
  /// after which the label measured 3.10:1 on the dark #E4695E fill (4.30.0,
  /// ADR-067). ink-800 on that fill is 5.99.
  Color get criticalFg =>
      _p(AppColors.criticalFgLight, AppColors.criticalFgDark);
  Color get criticalHover =>
      _p(AppColors.criticalHoverLight, AppColors.criticalHoverDark);

  // ── The landing's seven colors (ADR-317) ─────────────────────────────────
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
  Color get siteMarked =>
      _p(AppColors.siteMarkedLight, AppColors.siteMarkedDark);
  Color get siteSheet => _p(AppColors.siteSheetLight, AppColors.siteSheetDark);
  Color get siteSheetInk =>
      _p(AppColors.siteSheetInkLight, AppColors.siteSheetInkDark);

  /// How much of its ground is in a paper laid on a band, the rest white
  /// (`--site-leaf`, `--site-leaf-raised`).
  double get siteLeaf => _p(0.34, 0.94);
  double get siteLeafRaised => _p(0.60, 0.89);

  // ── Chrome — identical in both themes ────────────────────────────────────
  Color get chrome => AppColors.chrome;
  Color get chromeFg => AppColors.chromeForeground;
  Color get chromeMuted => AppColors.chromeMuted;
  Color get chromeControl => AppColors.chromeControl;
  Color get chromeTrack => AppColors.chromeTrack;
  Color get chromeSubtle => AppColors.chromeSubtle;
  Color get chromeHover => AppColors.chromeHover;
  Color get chromeActive => AppColors.chromeActive;
  Color get chromeBorder => AppColors.chromeBorder;

  /// Direction D's rail labels (.54) and the rail's unread numeral.
  Color get chromeLabel => AppColors.chromeLabel;
  Color get chromeUnread => AppColors.chromeUnread;
  Color get chromeCard => AppColors.chromeCard;
  Color get chromeRaised => AppColors.chromeRaised;
  Color get chromeEdge => AppColors.chromeEdge;
  Color get chromeGearHover => AppColors.chromeGearHover;
  Color get chromeStub => AppColors.chromeStub;
  Color get chromeSearch => AppColors.chromeSearch;
  Color get scrimPanel => AppColors.scrimPanel;
  Color get scrimSheet => AppColors.scrimSheet;

  /// The backdrop behind an overlay (§9's phone form, §15). Fixed, not paired.
  Color get scrim => AppColors.scrim;
  Color get chromeAccentBar => AppColors.chromeAccentBar;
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

class _TokenScope extends InheritedWidget {
  final Tokens tokens;

  const _TokenScope({required this.tokens, required super.child});

  @override
  bool updateShouldNotify(_TokenScope old) => !identical(old.tokens, tokens);
}
