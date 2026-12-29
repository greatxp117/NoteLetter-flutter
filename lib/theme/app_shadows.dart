import 'package:flutter/widgets.dart';

/// Shadow tokens (`spec/design-tokens.md` §Shadows, source `theme.css`).
///
/// Soft, in the ink's own plum, never harsh black. A `Colors.black26` anywhere in
/// a screen is a token violation even though it looks approximately right in
/// isolation.
class AppShadows {
  AppShadows._();

  /// `--shadow-1` — a hairline lift. Resting state for primary buttons and
  /// timeline nodes; the hover state for a passage card.
  static const List<BoxShadow> s1 = [
    BoxShadow(color: Color(0x0A1F151E), offset: Offset(0, 1), blurRadius: 0),
    BoxShadow(color: Color(0x0F1F151E), offset: Offset(0, 1), blurRadius: 2),
  ];

  /// `--shadow-2` — the **hover** elevation for cards, and the resting state
  /// for the letter sheet and the empty-state mark.
  static const List<BoxShadow> s2 = [
    BoxShadow(color: Color(0x0A1F151E), offset: Offset(0, 1), blurRadius: 0),
    BoxShadow(
        color: Color(0x1A1F151E),
        offset: Offset(0, 4),
        blurRadius: 14,
        spreadRadius: -4),
  ];

  /// `--shadow-3` — reserved for what floats over the page: the composer dock.
  static const List<BoxShadow> s3 = [
    BoxShadow(color: Color(0x0A1F151E), offset: Offset(0, 1), blurRadius: 0),
    BoxShadow(
        color: Color(0x2E1F151E),
        offset: Offset(0, 12),
        blurRadius: 32,
        spreadRadius: -8),
  ];

  // ── §1.7 Over the page (UI-only at 5.127.0) ───────────────────────────────
  // `--shadow-over`. Read through the theme's pair (`Tokens.shadowOver`). CSS
  // paints a list's first shadow on top and Flutter its last, so these are
  // web's in reverse: the hairline last.

  /// `0 0 0 1px rgba(31,21,30,.08), 0 2px 5px rgba(31,21,30,.07), 0 18px 40px
  /// -12px rgba(31,21,30,.3)`.
  static const List<BoxShadow> overLight = [
    BoxShadow(
        color: Color(0x4D1F151E),
        offset: Offset(0, 18),
        blurRadius: 40,
        spreadRadius: -12),
    BoxShadow(color: Color(0x121F151E), offset: Offset(0, 2), blurRadius: 5),
    BoxShadow(color: Color(0x141F151E), spreadRadius: 1),
  ];

  /// `0 0 0 1px rgba(255,249,244,.1), 0 3px 8px rgba(0,0,0,.4), 0 22px 48px
  /// -10px rgba(0,0,0,.8)`.
  static const List<BoxShadow> overDark = [
    BoxShadow(
        color: Color(0xCC000000),
        offset: Offset(0, 22),
        blurRadius: 48,
        spreadRadius: -10),
    BoxShadow(color: Color(0x66000000), offset: Offset(0, 3), blurRadius: 8),
    BoxShadow(color: Color(0x1AFFF9F4), spreadRadius: 1),
  ];

  // ── §49 Lift (UI-only at 5.110.0) ─────────────────────────────────────────
  // What a press target casts while it is up — hovered, focused, or held under
  // a finger. Read through the theme's pair (`Tokens.shadowLift`, `liftType`)
  // or, on the plum chrome, the chrome pair; the kit's `KitLift` is the only
  // consumer. These boxes cast OUTSIDE their shape only, as a CSS box-shadow
  // does (`KitLiftShadowPainter`), so a box with no fill shows no shadow in it.

  /// `--shadow-lift`, light: `0 1px 1px rgba(31,21,30,.06), 0 18px 26px -14px
  /// rgba(31,21,30,.34)`.
  static const List<BoxShadow> liftLight = [
    BoxShadow(color: Color(0x0F1F151E), offset: Offset(0, 1), blurRadius: 1),
    BoxShadow(
        color: Color(0x571F151E),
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
  /// `drop-shadow(0 4px 5px rgba(31,21,30,.3))`, dark `drop-shadow(0 4px 6px
  /// rgba(0,0,0,.7))`.
  static const Shadow liftTypeLight =
      Shadow(color: Color(0x4D1F151E), offset: Offset(0, 4), blurRadius: 5);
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
}
