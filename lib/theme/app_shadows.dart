import 'package:flutter/widgets.dart';

/// Shadow tokens (`spec/design-tokens.md` §Shadows, source `theme.css`).
///
/// **Warm-tinted, never harsh black.** Every shadow here is cast in ink-700 at
/// low alpha, which is what keeps the app reading as paper rather than as
/// material. A `Colors.black26` anywhere in a screen is a token violation even
/// though it looks approximately right in isolation.
class AppShadows {
  AppShadows._();

  static const Color _ink = Color(0xFF14171F);

  /// `--shadow-1` — a hairline lift. Resting state for primary buttons and
  /// timeline nodes; the hover state for a passage card.
  static const List<BoxShadow> s1 = [
    BoxShadow(color: Color(0x0A14171F), offset: Offset(0, 1), blurRadius: 0),
    BoxShadow(color: Color(0x0F14171F), offset: Offset(0, 1), blurRadius: 2),
  ];

  /// `--shadow-2` — the **hover** elevation for cards, and the resting state
  /// for the letter sheet and the empty-state mark.
  static const List<BoxShadow> s2 = [
    BoxShadow(color: Color(0x0A14171F), offset: Offset(0, 1), blurRadius: 0),
    BoxShadow(
        color: Color(0x1A14171F),
        offset: Offset(0, 4),
        blurRadius: 14,
        spreadRadius: -4),
  ];

  /// `--shadow-3` — reserved for what floats over the page: the composer dock.
  static const List<BoxShadow> s3 = [
    BoxShadow(color: Color(0x0A14171F), offset: Offset(0, 1), blurRadius: 0),
    BoxShadow(
        color: Color(0x2E14171F),
        offset: Offset(0, 12),
        blurRadius: 32,
        spreadRadius: -8),
  ];

  /// `--letterpress` — the 1px white edge under display type that makes it read
  /// as pressed into the paper. Applied in **both** themes, as on the web
  /// reference; it is not redefined in the `.dark` block.
  static const List<Shadow> letterpress = [
    Shadow(color: Color(0x80FFFFFF), offset: Offset(0, 1), blurRadius: 0),
  ];

  /// `--shadow-inset` — the pressed well behind the utility rail's search
  /// field. Flutter cannot cast an inner box-shadow, so this is drawn as a
  /// hairline top border by the widgets that need it; see [KitSearchField].
  /// Recorded as a documented deviation in CLAUDE.md.
  static const Color insetTop = Color(0x99FFFFFF);
  static const Color insetBottom = Color(0x0F14171F);

  // ── §49 Lift (UI-only at 5.110.0) ─────────────────────────────────────────
  // What a press target casts while it is up — hovered, focused, or held under
  // a finger. Read through the theme's pair (`Tokens.shadowLift`, `liftType`)
  // or, on the plum chrome, the chrome pair; the kit's `KitLift` is the only
  // consumer. These boxes cast OUTSIDE their shape only, as a CSS box-shadow
  // does (`KitLiftShadowPainter`), so a box with no fill shows no shadow in it.

  /// `--shadow-lift`, light: `0 1px 1px rgba(20,23,31,.06), 0 18px 26px -14px
  /// rgba(20,23,31,.34)`.
  static const List<BoxShadow> liftLight = [
    BoxShadow(color: Color(0x0F14171F), offset: Offset(0, 1), blurRadius: 1),
    BoxShadow(
        color: Color(0x5714171F),
        offset: Offset(0, 18),
        blurRadius: 26,
        spreadRadius: -14),
  ];

  /// `--shadow-lift`, dark: a faint light edge and black — `0 0 0 1px
  /// rgba(255,255,255,.06), 0 18px 28px -14px rgba(0,0,0,.7)`. The page's ink
  /// does not read on the dark page.
  static const List<BoxShadow> liftDark = [
    BoxShadow(color: Color(0x0FFFFFFF), spreadRadius: 1),
    BoxShadow(
        color: Color(0xB3000000),
        offset: Offset(0, 18),
        blurRadius: 28,
        spreadRadius: -14),
  ];

  /// `--shadow-lift-chrome` on the rail and the phone header, both themes:
  /// black and deeper, since at the paper's weight black on plum barely
  /// reads. Its `inset 0 1px 0 rgba(255,255,255,.08)` is [liftChromeInset].
  static const List<BoxShadow> liftChrome = [
    BoxShadow(color: Color(0x4D000000), offset: Offset(0, 3), blurRadius: 4),
    BoxShadow(
        color: Color(0xD9000000),
        offset: Offset(0, 20),
        blurRadius: 28,
        spreadRadius: -12),
  ];

  /// The inner top light of [liftChrome] (`inset 0 1px 0`), drawn by the
  /// painter as a 1px band inside the box's top edge.
  static const Color liftChromeInset = Color(0x14FFFFFF);

  /// `--lift-type` — the glyph shadow a words-or-icon control casts:
  /// `drop-shadow(0 4px 5px rgba(20,23,31,.3))`, dark `drop-shadow(0 4px 6px
  /// rgba(0,0,0,.7))`.
  static const Shadow liftTypeLight =
      Shadow(color: Color(0x4D14171F), offset: Offset(0, 4), blurRadius: 5);
  static const Shadow liftTypeDark =
      Shadow(color: Color(0xB3000000), offset: Offset(0, 4), blurRadius: 6);

  /// `--lift-type-chrome`: `drop-shadow(0 4px 6px rgba(0,0,0,.75))`.
  static const Shadow liftTypeChrome =
      Shadow(color: Color(0xBF000000), offset: Offset(0, 4), blurRadius: 6);

  /// `--lift-edge`: `0 0 0 1px var(--border)` — the hairline of every box a
  /// lift SHOWS (F-227): the ghost face (a control that draws nothing at rest
  /// shows its hitbox while it is up), the row face and §36's plate. It reads
  /// the theme's `--border`, which flips, so it is built from the pair
  /// (`Tokens.liftEdge`), never spelled here. Drawn ahead of the lift shadow.
  static BoxShadow liftEdge(Color border) =>
      BoxShadow(color: border, spreadRadius: 1);

  static Color ink(double opacity) => _ink.withValues(alpha: opacity);
}
