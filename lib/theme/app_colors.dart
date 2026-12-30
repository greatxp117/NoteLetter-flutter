import 'package:flutter/material.dart';

/// Values from `NoteLetter-contracts/spec/design-tokens.md`, source of truth
/// `NoteLetter-web/src/styles/theme.css`. A widget reads [Tokens]
/// (`tokens.dart`), which has each of these already switched for the theme and
/// for the part of the app it is in; the pairs here are what it switches
/// between.
class AppColors {
  AppColors._();

  // ── Raw palette ──────────────────────────────────────────────────────────
  // Paper — near white, with a breath of the plum in it.
  static const _paper50 = Color(0xFFFCFBFA); // the page
  static const _paper100 = Color(0xFFF5F3F2); // raised
  static const _paper200 = Color(0xFFEDEAE9); // sunken
  // Ink — the dark, and the dark is plum (5.126.0, ADR-319; a cool slate until
  // then). By day it is the words; at night it is the page and its surfaces.
  static const _ink300 = Color(0xFF857E83); // dots and dashes, never text
  static const _ink350 = Color(0xFF60575E); // the quietest text
  static const _ink400 = Color(0xFF453C44); // the second tier, and ledes
  static const _ink500 = Color(0xFF352935); // night: raised
  static const _ink600 = Color(0xFF281E27); // night: surface
  static const _ink700 = Color(0xFF1F151E); // the words by day, the page by night
  static const _ink800 = Color(0xFF160D16); // night: sunken
  // Plum — the chrome, and nothing on a page.
  static const _plum500 = Color(0xFF3F2C3E);
  static const _plum600 = Color(0xFF2D1F2E);
  // Brick — critical, and nothing else in the app's own hand. It was the accent
  // until 5.126.0; a page's bright color is its part's now.
  static const _brick300 = Color(0xFFEE7B62); // the Vermilion shelf at night
  static const _brick400 = Color(0xFFD9482F); // the Vermilion shelf by day
  static const _brick500 = Color(0xFF9D352D); // the critical fill by day
  static const _brick700 = Color(0xFF6E1F18); // its pressed step
  // Ochre — warning, and nothing else: drawn from brick it sat beside critical
  // and read as a dimmer error (ADR-066).
  static const _ochre400 = Color(0xFFF2A63B); // night
  static const _ochre600 = Color(0xFF8A5A12); // day
  // Sage — shelves, and positive.
  static const _sage100 = Color(0xFFE2E8DC);
  static const _sage300 = Color(0xFFA8BC8F);
  static const _sage400 = Color(0xFF93A87A);
  static const _sage500 = Color(0xFF6F8159);
  static const _sage700 = Color(0xFF495936);

  // ── Surfaces ─────────────────────────────────────────────────────────────
  static const backgroundLight = _paper50; // --bg
  static const backgroundDark = _ink700;
  static const cardLight = Colors.white; // --surface
  static const cardDark = _ink600;
  static const surfaceRaisedLight = _paper100; // --surface-raised
  static const surfaceRaisedDark = _ink500;
  static const surfaceOverLight = cardLight; // --surface-over (kit §1.7)
  static const surfaceOverDark = _ink500; // two steps up from the night page
  static const plateDark = _ink400; // --plate (the chrome by day)
  static const surfaceSunkenLight = _paper200; // --surface-sunken
  static const surfaceSunkenDark = _ink800;

  // ── Text ─────────────────────────────────────────────────────────────────
  // At night cream, not paper: a warm white reads kinder on plum. The quieter
  // tiers are solid in both themes (ADR-196): an alpha has one contrast per
  // ground it lands on, weakest on the lightest.
  static const foregroundLight = _ink700; // --fg
  static const foregroundDark = Color(0xFFFFF9F4);
  static const mutedForeground = _ink400; // --fg-muted
  static const mutedForegroundDark = Color(0xFFC6BEBD);
  static const subtleForegroundLight = _ink350; // --fg-subtle
  static const subtleForegroundDark = Color(0xFFABA3A4);
  static const fgLedeLight = _ink400; // --fg-lede
  static const fgLedeDark = Color(0xFFD2CBC9);

  // ── Lines, and what is under the hand ────────────────────────────────────
  // The theme's own ink, thinned. Every rule on a page is a hairline: the one
  // strong line is the pen's (component-kit §54).
  static const ruleLight = Color(0x141F151E); // --rule .08
  static const ruleDark = Color(0x14FFF9F4);
  static const borderLight = Color(0x1C1F151E); // --border .11
  static const borderDark = Color(0x1CFFF9F4);
  static const borderStrongLight = Color(0x381F151E); // --border-strong .22
  static const borderStrongDark = Color(0x38FFF9F4);
  static const hoverLight = Color(0x0D1F151E); // --hover .05
  static const hoverDark = Color(0x0DFFF9F4);
  static const hoverStrongLight = Color(0x171F151E); // --hover-strong .09
  static const hoverStrongDark = Color(0x17FFF9F4);
  static const secondaryHoverLight = Color(0x241F151E); // --secondary-hover .14
  static const secondaryHoverDark = Color(0x24FFF9F4);

  // ── Status — the three severities ────────────────────────────────────────
  // `--critical` is a fill, an icon and a border; words in it take
  // `--critical-text` (ADR-072), as positive words take `--positive-text`.
  static const positiveLight = _sage500; // --positive
  static const positiveDark = _sage400;
  static const positiveTextLight = _sage700; // --positive-text
  static const positiveTextDark = _sage300;
  static const positiveChipBgLight = _sage100; // --positive-chip-*
  static const positiveChipBgDark = Color(0x2993A87A);
  static const positiveChipFgLight = _sage700;
  static const positiveChipFgDark = _sage300;
  static const positiveChipBorderLight = Color(0x386F8159);
  static const positiveChipBorderDark = Color(0x5293A87A);
  static const warningLight = _ochre600; // --warning
  static const warningDark = _ochre400;
  static const criticalLight = _brick500; // --critical
  static const criticalDark = Color(0xFFF37469);
  static const criticalFgLight = _paper50; // --critical-fg
  static const criticalFgDark = _ink800;
  static const criticalHoverLight = _brick700; // --critical-hover
  static const criticalHoverDark = Color(0xFFEF8478);
  static const criticalTextLight = _brick500; // --critical-text
  static const criticalTextDark = Color(0xFFF08C7E);

  // Event-family tones (`--tone-*`, component-kit §4.2). The other two are the
  // page's accent and `--fg-muted`.
  static const toneSageLight = _sage700; // --tone-sage
  static const toneSageDark = _sage400;
  static const tonePlumLight = _plum600; // --tone-plum
  static const tonePlumDark = Color(0xFFC9A6C6);

  // ── Chrome — the plum of the menu, one value in both themes ──────────────
  // Three solid colors for its words and four tints for what stands on it
  // (component-kit §1.2). Until 5.126.0 its words were white under an alpha and
  // its one bright thing was vermilion.
  static const chrome = _plum600; // --chrome
  static const chromeForeground = Color(0xFFFFF6F0); // --chrome-fg
  static const chromeMuted = Color(0xFFCCC1C1); // --chrome-muted: a row at rest
  static const chromeSubtle = Color(0xFFBAAFB1); // --chrome-subtle: a label, a count
  static const chromeHover = Color(0x12FFF6F0); // --chrome-hover .07
  static const chromeHoverStrong = Color(0x1CFFF6F0); // --chrome-hover-strong .11
  static const chromeLine = Color(0x21FFF6F0); // --chrome-line .13
  static const chromeFill = Color(0x2BFFF6F0); // --chrome-fill .17

  // What stands between a page and something opened over it: the night page's
  // own dark, in both themes. Soft is behind what is read beside the page, deep
  // is behind a picture.
  static const scrim = Color(0x80160D16); // --scrim .50
  static const scrimSoft = Color(0x47160D16); // --scrim-soft .28
  static const scrimDeep = Color(0xDB160D16); // --scrim-deep .86

  // ── The parts of the app (5.126.0, ADR-319) ──────────────────────────────
  // A page is one background and ONE bright color, which says which part of the
  // app it is. Its color by day; its color on a dark ground, which is the night
  // page and the chrome in both themes; and the words on a fill of it.
  static const partHomeLight = Color(0xFFB43F02);
  static const partHomeLit = Color(0xFFFF8F52);
  static const partHomeFgDark = Color(0xFF331002);
  static const partLibraryLight = Color(0xFF0B6646);
  static const partLibraryLit = Color(0xFF63D89F);
  static const partLibraryFgDark = Color(0xFF06281A);
  static const partShelvesLight = Color(0xFF875F00);
  static const partShelvesLit = Color(0xFFFBCA43);
  static const partShelvesFgDark = Color(0xFF2B1C00);
  // A line may be livelier than words can be, 3:1 and not 4.5. Only gold needs
  // it: as brown ink it stopped being gold.
  static const partShelvesLineLight = Color(0xFFBC8300);
  static const partAskLight = Color(0xFF2539A6);
  static const partAskLit = Color(0xFF7BA6FF);
  static const partAskFgDark = Color(0xFF081A4A);
  static const partLettersLight = Color(0xFFA3161F);
  static const partLettersLit = Color(0xFFFD85AA);
  static const partLettersFgDark = Color(0xFF3D0A1E);
  static const partStudyLight = Color(0xFF7430A0);
  static const partStudyLit = Color(0xFFC893F5);
  static const partStudyFgDark = Color(0xFF2B0F42);

  // The two sheets of solid color: the letter, and what Study asks for today.
  // A ground, and the words on it.
  static const groundLetterLight = Color(0xFFFFBFCA);
  static const groundLetterDark = Color(0xFF6A1A36);
  static const groundLetterFgLight = Color(0xFF3A1319);
  static const groundLetterFgDark = Color(0xFFFFE9EF);
  static const groundStudyLight = Color(0xFFDDB8F5);
  static const groundStudyDark = Color(0xFF4A2468);
  static const groundStudyFgLight = Color(0xFF35104F);
  static const groundStudyFgDark = Color(0xFFF6EBFF);

  // ── What a cover is printed with (component-kit §33) ─────────────────────
  // A cover is a thing that was bound, so none of its colors flip.
  static const coverPaper50 = _paper50;
  static const coverPaper100 = _paper100;
  static const coverPaper200 = _paper200;
  static const coverInk300 = _ink300;
  static const coverInk400 = _ink400;
  static const coverInk600 = _ink600;
  static const coverInk700 = _ink700;
  static const coverInk800 = _ink800;
  static const coverRibbon = _brick400; // the unread ribbon

  // `.ask-msg .avatar.you`: the reader's own disc on Ask, a raw step in both
  // themes as the reference pins it.
  static const askAvatarYou = _sage700;

  // ── The landing's eight colors (ADR-317) ─────────────────────────────────
  // A ground, the words on it and the line of ink down it, light and dark
  // (design-tokens.md §The landing's colors). Nothing behind sign-in uses them.
  // `site/bands.dart` makes a band's tokens from its three.
  static const sitePaperLight = Color(0xFFFCFBFA);
  static const sitePaperDark = Color(0xFF1F151E);
  static const sitePaperInkLight = Color(0xFF1F151E);
  static const sitePaperInkDark = Color(0xFFFFF9F4);
  static const sitePaperLineLight = Color(0xFFA3161F);
  static const sitePaperLineDark = Color(0xFFFF9FB0);
  static const siteMarigoldLight = Color(0xFFFFCB52);
  static const siteMarigoldDark = Color(0xFF33183F);
  static const siteMarigoldInkLight = Color(0xFF231B33);
  static const siteMarigoldInkDark = Color(0xFFFFF1DC);
  static const siteMarigoldLineLight = Color(0xFF2539A6);
  static const siteMarigoldLineDark = Color(0xFFFFC84D);
  static const siteMintLight = Color(0xFFC6E6D0);
  static const siteMintDark = Color(0xFF0D3529);
  static const siteMintInkLight = Color(0xFF142C25);
  static const siteMintInkDark = Color(0xFFE3F8EC);
  static const siteMintLineLight = Color(0xFF13604F);
  static const siteMintLineDark = Color(0xFF8FDCB6);
  static const siteCobaltLight = Color(0xFF2539A6);
  static const siteCobaltDark = Color(0xFF161F66);
  static const siteCobaltInkLight = Color(0xFFFFF5E4);
  static const siteCobaltInkDark = Color(0xFFF5F1FF);
  static const siteCobaltLineLight = Color(0xFFFFCB52);
  static const siteCobaltLineDark = Color(0xFFFFC84D);
  static const siteCoralLight = Color(0xFFF37A5F);
  static const siteCoralDark = Color(0xFF6A2013);
  static const siteCoralInkLight = Color(0xFF2A0F12);
  static const siteCoralInkDark = Color(0xFFFFECE4);
  static const siteCoralLineLight = Color(0xFF701132);
  static const siteCoralLineDark = Color(0xFFFFAB8F);
  static const sitePlumLight = Color(0xFF2D1F2E);
  static const sitePlumDark = Color(0xFF24152B);
  static const sitePlumInkLight = Color(0xFFFFF1E4);
  static const sitePlumInkDark = Color(0xFFFDEEF4);
  static const sitePlumLineLight = Color(0xFFFFA9B8);
  static const sitePlumLineDark = Color(0xFFFFA3B4);
  static const siteIceLight = Color(0xFFE1E9F9);
  static const siteIceDark = Color(0xFF12193C);
  static const siteIceInkLight = Color(0xFF1B2247);
  static const siteIceInkDark = Color(0xFFE9EDFD);
  static const siteIceLineLight = Color(0xFF2539A6);
  static const siteIceLineDark = Color(0xFF93A6FF);
  static const sitePinkLight = Color(0xFFFFBFCA);
  static const sitePinkDark = Color(0xFF561A2C);
  static const sitePinkInkLight = Color(0xFF3A1319);
  static const sitePinkInkDark = Color(0xFFFFE8EC);
  static const sitePinkLineLight = Color(0xFFA3161F);
  static const sitePinkLineDark = Color(0xFFFF9FB0);
  static const siteMarkedLight = Color(0xFF1B2247); // --site-marked: words the marker has gone over
  static const siteMarkedDark = Color(0xFF161F66);
  static const siteSheetLight = Color(0xFFFFFFFF); // --site-sheet: the sample letter
  static const siteSheetDark = Color(0xFF832E1E);
  static const siteSheetInkLight = Color(0xFF2A0F12);
  static const siteSheetInkDark = Color(0xFFFFF2EC);

  // ── Shelf colors (2.15.0, ADR-022) ───────────────────────────────────────
  // `/tags.color` stores a design-token NAME, not a colour value — the one
  // place a token name crosses the wire as data. A hex literal cannot be
  // themed by a client that renders light and dark, and a CSS `var()` string
  // means nothing off the web; what every client can act on is WHICH token.
  //
  // Never a role token: `--seal` means something else. Seven names are raw steps
  // of the palette above (ADR-022); the rest (5.41.0, ADR-196) are literals no
  // raw step has. Slate, Deep slate and Graphite were ink's steps until the ink
  // went plum (5.126.0): a stored name keeps the color the reader chose. Listed
  // in the picker's wheel order.
  //
  // CLOSED FOR WRITING, TOLERANT ON READING. Legacy 6-digit hex stays valid
  // forever (every auto-created tag holds the `#6B7280` default and there is no
  // backfill), and an unrecognised value renders muted rather than failing.
  static const shelfColors = <String, Color>{
    'sage-500': _sage500,
    'sage-700': _sage700,
    'olive-500': Color(0xFF74773A),
    'teal-500': Color(0xFF2E7774),
    'teal-700': Color(0xFF1E5452),
    'indigo-500': Color(0xFF4C5C9C),
    'indigo-700': Color(0xFF2D3A6A),
    'plum-500': _plum500,
    'plum-600': _plum600,
    'rose-500': Color(0xFFA65A6C),
    'rose-700': Color(0xFF7E3448),
    'brick-400': _brick400,
    'brick-500': _brick500,
    'brick-700': _brick700,
    'ochre-500': Color(0xFFA47A2C),
    'ochre-700': Color(0xFF7A5634),
    'sand-500': Color(0xFF9A8466),
    'ink-300': Color(0xFF848B9E),
    'ink-400': Color(0xFF4E5566),
    'ink-500': Color(0xFF2C3142),
  };

  // 4.117.0 (ADR-154): the same names, resolved for the dark theme — web's
  // `--shelf-{name}` in its dark blocks. The stored value never changes; what a
  // name PAINTS does. Each is ≥3.76:1 on the dark surface and ≥3.10 on the
  // raised one; every light value is ≥3.15 on white (ADR-196's cloths ≥3.19 on
  // the light raised ground). `token_contrast_check`
  // SHELF reads this map beside [shelfColors].
  static const shelfColorsDark = <String, Color>{
    'sage-500': _sage300,
    'sage-700': Color(0xFF779158),
    'olive-500': Color(0xFFAEB16F),
    'teal-500': Color(0xFF6DB0AB),
    'teal-700': Color(0xFF4F9894),
    'indigo-500': Color(0xFF8D9BD8),
    'indigo-700': Color(0xFF7C8ACB),
    'plum-500': Color(0xFFC9A6C6),
    'plum-600': Color(0xFFA279A4),
    'rose-500': Color(0xFFD48F9F),
    'rose-700': Color(0xFFC77A8E),
    'brick-400': _brick300,
    'brick-500': Color(0xFFCF7871),
    'brick-700': Color(0xFFCB584E),
    'ochre-500': Color(0xFFD3A85E),
    'ochre-700': Color(0xFFB78F6A),
    'sand-500': Color(0xFFC7B293),
    'ink-300': Color(0xFFB5BAC6),
    'ink-400': Color(0xFF939BAD),
    'ink-500': Color(0xFF737C98),
  };

  // The cloth a cover is bound in (5.126.0, ADR-319; component-kit §33): the
  // same twenty names, one strong color each, the same in both themes. What is
  // printed on it is paper, and [clothDark] on the two pale ones.
  static const coverCloths = <String, Color>{
    'sage-500': Color(0xFF296D40),
    'sage-700': Color(0xFF1F5733),
    'olive-500': Color(0xFF576C2B),
    'teal-500': Color(0xFF007176),
    'teal-700': Color(0xFF02585F),
    'indigo-500': Color(0xFF3C59C0),
    'indigo-700': Color(0xFF2A42A0),
    'plum-500': Color(0xFF824694),
    'plum-600': Color(0xFF63347D),
    'rose-500': Color(0xFFB73462),
    'rose-700': Color(0xFFA0254E),
    'brick-400': Color(0xFFBA401C),
    'brick-500': Color(0xFFB52C22),
    'brick-700': Color(0xFF8E221D),
    'ochre-500': Color(0xFFEFB740),
    'ochre-700': Color(0xFF90502C),
    'sand-500': Color(0xFFDCD0B5),
    'ink-300': Color(0xFF546480),
    'ink-400': Color(0xFF43536F),
    'ink-500': Color(0xFF35435B),
  };
  static const clothNone = Color(0xFF4D5B75); // a source on no shelf
  static const clothDark = Color(0xFF2A1D05); // the words on ochre and sand
  static const paleCloths = {'ochre-500', 'sand-500'};

  /// The reader-facing NAME of each of the twenty (`screens/library.md` §Shelf
  /// color). The token name is the wire value and the label is what a person
  /// is offered — a swatch announced as `plum-600` names a variable, not a
  /// colour, and the closed set is a vocabulary in **both** directions: a
  /// token here with no label is an unnamed swatch, a label with no token is a
  /// swatch that paints nothing. `test/contract/shelf_colors_test.dart` reads
  /// the two together, in the spec's order.
  static const shelfColorLabels = <String, String>{
    'sage-500': 'Moss',
    'sage-700': 'Deep moss',
    'olive-500': 'Olive',
    'teal-500': 'Teal',
    'teal-700': 'Deep teal',
    'indigo-500': 'Cornflower',
    'indigo-700': 'Navy',
    'plum-500': 'Plum',
    'plum-600': 'Deep plum',
    'rose-500': 'Rose',
    'rose-700': 'Madder',
    'brick-400': 'Vermilion',
    'brick-500': 'Brick',
    'brick-700': 'Oxblood',
    'ochre-500': 'Ochre',
    'ochre-700': 'Umber',
    'sand-500': 'Sand',
    'ink-300': 'Slate',
    'ink-400': 'Deep slate',
    'ink-500': 'Graphite',
  };

  /// Resolve a `/tags.color` value. Returns null for anything unrecognised so
  /// the caller can fall back to its own muted colour — never an error.
  ///
  /// [dark] is required, not defaulted: a site that forgot it would paint the
  /// light values on a dark surface and nothing would say so (ADR-154). A legacy
  /// hex paints the same in both themes.
  static Color? shelfColor(String? value, {required bool dark}) {
    if (value == null) return null;
    final v = value.trim();
    return (dark ? shelfColorsDark : shelfColors)[v] ?? legacyHex(v);
  }

  /// A `/tags.color` written before the names: a hex, permanently valid.
  static Color? legacyHex(String value) {
    var h = value.trim().replaceFirst('#', '');
    if (h.length == 6) h = 'FF$h';
    if (h.length != 8) return null;
    final n = int.tryParse(h, radix: 16);
    return n == null ? null : Color(n);
  }
}
