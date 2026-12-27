import 'package:flutter/material.dart';
import 'package:flutter_html/flutter_html.dart';
import 'package:flutter_html_table/flutter_html_table.dart';
import 'tokens.dart';
import 'app_colors.dart';
import 'app_page_transitions.dart';
import 'app_radius.dart';

/// The serif's seven roles (`spec/design-tokens.md` §Type, ADR-316).
///
/// What a line of `Source Serif 4` is FOR decides its weight, its optical size
/// and its tracking; the screen decides only its size. Before them a screen
/// picked its own numbers, and headlines were set at an optical size as large
/// as themselves, where this face draws its thin strokes finest: the type read
/// as too thin at any weight (Xavier, 2026-12-24). Dark steps every weight
/// down, because light type on a dark ground looks heavier than it is.
enum SerifRole {
  /// A page's title and its section heads, 28 and up.
  display(700, 680, 36, -0.024),

  /// A head inside a page, 20 to 28.
  heading(680, 660, 28, -0.016),

  /// What a card, a row or a panel is called, and the **selected** row of a
  /// list of [reading] or [name] rows.
  title(650, 630, 18, -0.008),

  /// The name of one row among many.
  name(550, 530, 18),

  /// A large numeral, upright.
  figure(600, 580, 36),

  /// Text that is read.
  reading(430, 410, 18),

  /// Italic: another voice beside ours. An author's name, where a passage came
  /// from, a quotation, a muted excerpt. What NoteLetter itself says to the
  /// reader is the sans, upright ([AppTheme.said]).
  aside(450, 430, 18);

  const SerifRole(this.light, this.dark, this.opsz, [this.track]);

  /// The weight on a light ground and on a dark one.
  final int light, dark;
  final double opsz;

  /// In ems of the line's own size; null is none.
  final double? track;

  FontWeight weight(Tokens t) => FontWeight(t.isDark ? dark : light);

  /// The optical size alone. The weight is the style's `fontWeight`, which the
  /// engine turns into the face's own `wght`: named here as well, it would pin
  /// every bolder run INSIDE the line at this weight, and the engine then
  /// smears the thin outlines to look bold. Stored text did exactly that until
  /// F-260 (a `<strong>` measured 28,993 of ink where the real bold is 33,717).
  List<FontVariation> get axes => [FontVariation('opsz', opsz)];
}

class AppTheme {
  /// The style map every `Html()` in the app passes.
  ///
  /// It exists for `<hr>`. The section break has been in the extraction
  /// vocabulary since 1.1.0 and reached a stored chunk for the first time at
  /// contract 4.26.0 (ADR-063) — and flutter_html's default for it is
  /// `border: Border.all()`, a **black box on all four sides**: a hard
  /// rectangle in light mode where the web draws a 6%-ink hairline, and on the
  /// dark `--surface` a black line on near-black, invisible. A package default
  /// is a raw literal like any other, and it does not flip.
  ///
  /// Body text is left to `DefaultTextStyle`, which resolves through the
  /// ThemeData — the two call sites that pass nothing are correct about that
  /// and were only ever wrong about the rule.
  static Map<String, Style> htmlStyles(Tokens t, {Style? body}) => {
        if (body != null) 'body': body,
        'hr': Style(
          border: Border(top: BorderSide(color: t.rule)),
          margin: Margins.symmetric(vertical: 18),
        ),
        // A stored table (INV-11 keeps them). With the extension alone the
        // cells had no padding and no rules, so `Quarter` and `Invoice total`
        // ran together as one word (F-55). The reference (`.ms-body table`,
        // `.orig-render table`) rules every cell in `--border` with
        // `border-collapse`. Collapse is drawn as a half-width rule on every
        // side of every cell — two neighbours make one 1px line. Not as the
        // table's own top/left edge: the table box is full width, so that
        // edge ran on past the last column.
        'table': Style(
          margin: Margins.only(top: 6, bottom: 14),
          lineHeight: LineHeight(1.5),
        ),
        'td': _cell(t),
        'th': _cell(t).merge(Style(
          backgroundColor: t.surfaceSunken,
          fontWeight: FontWeight.w600,
        )),
        // §17 (4.52.0, ADR-089) — the classes `markSanitizedHtml` adds to a
        // read-only chunk render. They are here rather than at each call site
        // for the same reason the `<hr>` rule is: a marker drawn in the body
        // type role is indistinguishable from a sentence of the document, and
        // the screen that forgets the style is the screen nobody notices.
        //
        // A fragment that was never annotated carries none of these, so this
        // costs nothing where it does not apply.
        //
        // Each names its weight, or it would take the 430 of the serif around it.
        '.x-mark-aside': Style(
          margin: Margins.symmetric(vertical: 10),
          padding: HtmlPaddings.only(left: 12),
          border: Border(left: BorderSide(color: t.rule, width: 2)),
          display: Display.block,
        ),
        '.x-mark-aside .x-mark-label': Style(
          display: Display.block,
          color: t.fgSubtle,
          fontFamily: fontSans,
          fontWeight: const FontWeight(550),
          fontSize: FontSize(13.5),
          lineHeight: LineHeight(1.35),
        ),
        '.x-mark-aside .x-mark-body': Style(
          margin: Margins.only(top: 3),
          fontFamily: fontSans,
          fontWeight: FontWeight.w400,
          fontSize: FontSize(14),
          lineHeight: LineHeight(21 / 14),
          color: t.fgMuted,
        ),
        // 4.58.0, ADR-095 — the carousel slide the link was copied from. The
        // backend marks exactly one block per document with `data-shared`;
        // `_markShared` turns that into this class, because flutter_html
        // resolves tag and class selectors and has no attribute selector.
        //
        // Same shape as `.x-mark-aside` above and deliberately NOT the same
        // colour: a marker is an aside in `--rule`, this is the reader's own
        // place in `--accent`. It is a standing state, not the `?p=` flash —
        // that answers "which passage did the letter quote" and expires; this
        // answers "which slide were you looking at when you saved this".
        '.x-shared': Style(
          padding: HtmlPaddings.only(left: 12),
          border: Border(left: BorderSide(color: t.accent, width: 2)),
          display: Display.block,
        ),
        '.x-mark-inline': Style(color: t.fgSubtle),
        '.x-mark-inline .x-mark-label': Style(
          color: t.fgSubtle,
          fontFamily: fontSans,
          fontWeight: const FontWeight(550),
          fontSize: FontSize(13.5),
          margin: Margins.symmetric(horizontal: 4),
        ),
        // 0.88em and `--fg-subtle`, not the host's size at `--fg-muted`:
        // inside the reading serif that is a sans run one shade off the body,
        // which reads as a font change mid-sentence rather than an annotation
        // — the pattern's own failure, inside the pattern. Found by rendering
        // it, not by a gate.
        '.x-mark-inline .x-mark-body': Style(
          fontFamily: fontSans,
          fontWeight: FontWeight.w400,
          fontSize: FontSize(12.5),
          margin: Margins.only(right: 4),
        ),
      };

  /// The extensions every `Html()` in the app passes, beside [htmlStyles].
  ///
  /// **`<table>` is dropped entirely without this.** flutter_html renders no
  /// table of its own and the extension is declared PER CALL SITE, so a screen
  /// that forgets it shows a hole where a table was — no error, no fallback
  /// text, nothing. INV-11's text derivation covers linearized tables in as
  /// many words, so stored chunk `html` really does contain them: every PDF or
  /// DOCX table in the library had been rendering as nothing on the reader, the
  /// study player and cohesive search since each of them shipped.
  ///
  /// It lives here rather than at each call site for the same reason the style
  /// map does, and `html_section_rule_test.dart` reads the source for both.
  static const List<HtmlExtension> htmlExtensions = [TableHtmlExtension()];

  /// One table cell: `padding: 6px 10px; text-align: left; vertical-align:
  /// top`, ruled half-width on all four sides (collapse; see `'table'`).
  static Style _cell(Tokens t) => Style(
        padding: HtmlPaddings.symmetric(vertical: 6, horizontal: 10),
        border: Border.all(color: t.border, width: 0.5),
        textAlign: TextAlign.left,
        verticalAlign: VerticalAlign.top,
      );

  AppTheme._();

  // Per design-tokens.md: serif `Source Serif 4` for display/headings/reading,
  // sans `Geist` for the app's own words and labels, mono `Geist Mono` for code
  // and a cover's small print. All three are bundled as OFL assets (see pubspec
  // `fonts:` + assets/fonts/) and referenced by family name — nothing is
  // fetched at runtime.
  static const String fontSans = 'Geist';
  static const String fontMono = 'Geist Mono';
  static const String fontSerif = 'Source Serif 4';

  /// The letter spacing is named: Material's own text styles carry 0.25 px and
  /// more, and every line that said nothing about it took that, about 4% wider
  /// than web's.
  static TextStyle _geist(double size, FontWeight weight, Color color) =>
      TextStyle(
        fontFamily: fontSans,
        fontSize: size,
        fontWeight: weight,
        letterSpacing: 0,
        color: color,
      );

  /// Serif (`Source Serif 4`) — display, headings and reading text, in one of
  /// its seven roles ([SerifRole]). A call names the role, the theme it is
  /// drawn in and its size; never a weight or an optical size
  /// (`test/contract/type_roles_test.dart`).
  ///
  /// Use this, never `GoogleFonts.sourceSerif4`. The font is bundled, so this
  /// resolves from the app package with no network and no silent fallback to
  /// the platform serif — which is exactly what the google_fonts path did when
  /// a fetch failed, invisibly, on every heading in the app.
  ///
  /// It is a VARIABLE font: one asset covers the weight and optical-size axes
  /// ([SerifRole.axes]).
  ///
  /// A `display` and a `heading` always carry their role's tracking. A `title`
  /// carries it where the reference writes it ([tracked]: web does in five
  /// rules, `.h4` and `.rx-d-t` among them) and inherits none elsewhere. A line
  /// that states its own ([letterSpacing], in pixels) keeps it.
  static TextStyle serif(
    SerifRole role,
    Tokens t, {
    double? fontSize,
    Color? color,
    double? height,
    FontStyle? fontStyle,
    double? letterSpacing,
    bool tracked = false,
  }) {
    final track = tracked || role != SerifRole.title ? role.track : null;
    return TextStyle(
      fontFamily: fontSerif,
      fontSize: fontSize,
      fontWeight: role.weight(t),
      fontVariations: role.axes,
      color: color,
      height: height,
      fontStyle: fontStyle,
      letterSpacing: letterSpacing ??
          (track == null || fontSize == null ? null : track * fontSize),
    );
  }

  /// Wraps a serif `Html()` body in the `reading` role. flutter_html's `Style`
  /// carries no font variations, but every span it builds is a `Text.rich`
  /// that inherits them from [DefaultTextStyle], so the body, its headings and
  /// its emphasis take the optical size here (`.ms-body`), and each takes its
  /// weight from its own `fontWeight` ([SerifRole.axes]).
  static Widget htmlSerif(Tokens t, {required Widget child}) =>
      DefaultTextStyle.merge(
        style: TextStyle(
            fontWeight: SerifRole.reading.weight(t),
            fontVariations: SerifRole.reading.axes),
        child: child,
      );

  /// A heading inside a serif `Html()` body (`.ms-body h1`–`h4`,
  /// `.orig-render h1`–`h4`): the `heading` role at [size], 1.25 leaded.
  static Style htmlHeading(Tokens t, double size,
          {required double top, required double bottom}) =>
      Style(
        fontFamily: fontSerif,
        fontSize: FontSize(size),
        fontWeight: SerifRole.heading.weight(t),
        letterSpacing: SerifRole.heading.track! * size,
        lineHeight: LineHeight(1.25),
        margin: Margins.only(top: top, bottom: bottom),
        color: t.fg,
      );

  /// The `label` role (§Type, 5.126.0): what a figure counts, what a field is,
  /// a row's state, a group's name. The sans at 550, in sentence case, untracked.
  /// It was spaced monospace capitals until ADR-319.
  static TextStyle label(Color color, {double fontSize = 13.5}) => TextStyle(
      fontFamily: fontSans,
      fontSize: fontSize,
      height: 1.35,
      fontWeight: const FontWeight(550),
      color: color);

  /// `label small`: 500 at 12, a mark on something. A count, a date or a figure
  /// beside a label is this with [tabular].
  static TextStyle labelSmall(Color color, {bool tabular = false}) => TextStyle(
      fontFamily: fontSans,
      fontSize: 12,
      height: 1.35,
      fontWeight: FontWeight.w500,
      fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
      color: color);

  /// What NoteLetter says to the reader (§Type, *Whose words they are decides
  /// the face*): a standfirst, a line under a heading, a hint, an empty state, a
  /// refusal's detail. The sans, upright, at 450. What somebody WROTE is the
  /// serif.
  static TextStyle said(Color color, {double fontSize = 15, double height = 1.5}) =>
      TextStyle(
          fontFamily: fontSans,
          fontSize: fontSize,
          height: height,
          fontWeight: const FontWeight(450),
          color: color);

  /// The sans at a size a rule states: a control's words, a row's name.
  static TextStyle sans({
    double? fontSize,
    FontWeight? fontWeight,
    Color? color,
    double? height,
    double? letterSpacing,
    List<FontFeature>? features,
  }) =>
      TextStyle(
        fontFamily: fontSans,
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
        height: height,
        letterSpacing: letterSpacing,
        fontFeatures: features,
      );

  /// Mono (`Geist Mono`) — code, a reference a reader copies, and what is
  /// printed on a cover.
  static TextStyle mono({
    double? fontSize,
    FontWeight? fontWeight,
    Color? color,
    double? height,
    double? letterSpacing,
  }) =>
      TextStyle(
        fontFamily: fontMono,
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
        height: height,
        letterSpacing: letterSpacing,
      );

  static TextTheme _buildTextTheme(Tokens t, Color bodyColor, Color displayColor) {
    TextStyle head(double size) => serif(
        size >= 28 ? SerifRole.display : SerifRole.heading, t,
        fontSize: size, color: displayColor);
    return TextTheme(
      displayLarge: head(56),
      displayMedium: head(48),
      displaySmall: head(40),
      headlineLarge: head(32),
      headlineMedium: head(24),
      headlineSmall: head(20),
      titleLarge: _geist(18, FontWeight.w500, bodyColor),
      titleMedium: _geist(16, FontWeight.w500, bodyColor),
      titleSmall: _geist(14, FontWeight.w500, bodyColor),
      bodyLarge: _geist(16, FontWeight.w400, bodyColor),
      bodyMedium: _geist(14, FontWeight.w400, bodyColor),
      bodySmall: _geist(12, FontWeight.w400, bodyColor),
      labelLarge: _geist(14, FontWeight.w700, bodyColor),
      labelMedium: _geist(12, FontWeight.w500, bodyColor),
      labelSmall: _geist(11, FontWeight.w300, bodyColor),
    );
  }

  /// The light scheme, **written out from the semantic tokens** rather than
  /// generated.
  ///
  /// This app once built its live scheme with
  /// `ColorScheme.fromSeed(seedColor: brick-500)`, which derives a whole tonal
  /// palette from one token, so almost every Material surface, chip and button
  /// drew a color that appears nowhere in `design-tokens.md`. Nothing failed,
  /// because a generated palette is always self-consistent; it was simply a
  /// different design. Every role below names the token it carries.
  ///
  /// Material's `primary` is a filled control and a caret, so it is `--solid`,
  /// the ink. A page's bright color is its part's ([Tokens.accent]), which a
  /// scheme for the whole app cannot know.
  static const ColorScheme lightScheme = ColorScheme(
    brightness: Brightness.light,
    primary: AppColors.foregroundLight, // --solid
    onPrimary: AppColors.backgroundLight, // --solid-fg
    primaryContainer: AppColors.hoverStrongLight, // --hover-strong
    onPrimaryContainer: AppColors.foregroundLight,
    secondary: AppColors.hoverStrongLight, // --secondary
    onSecondary: AppColors.foregroundLight, // --secondary-fg
    secondaryContainer: AppColors.surfaceRaisedLight, // --surface-raised
    onSecondaryContainer: AppColors.foregroundLight,
    tertiary: AppColors.positiveLight, // --positive
    onTertiary: AppColors.backgroundLight,
    error: AppColors.criticalLight, // --critical
    onError: AppColors.criticalFgLight, // --critical-fg
    surface: AppColors.cardLight, // --surface (the sheet, not the page)
    onSurface: AppColors.foregroundLight, // --fg
    surfaceContainerLowest: AppColors.cardLight,
    surfaceContainerLow: AppColors.backgroundLight, // --bg
    surfaceContainer: AppColors.surfaceRaisedLight,
    surfaceContainerHigh: AppColors.surfaceRaisedLight,
    surfaceContainerHighest: AppColors.surfaceSunkenLight, // --surface-sunken
    onSurfaceVariant: AppColors.mutedForeground, // --fg-muted
    outline: AppColors.borderStrongLight, // --border-strong
    outlineVariant: AppColors.borderLight, // --border
    inverseSurface: AppColors.foregroundLight,
    onInverseSurface: AppColors.backgroundLight,
    inversePrimary: AppColors.foregroundDark,
    // M3 tints every elevated surface with `surfaceTint` (primary by default).
    // The design has no elevation tint: a card is a clean sheet on the page.
    surfaceTint: Colors.transparent,
  );

  /// The dark scheme — the SAME semantic layer resolved for dark, never a
  /// second palette.
  static const ColorScheme darkScheme = ColorScheme(
    brightness: Brightness.dark,
    primary: AppColors.foregroundDark, // --solid (dark)
    onPrimary: AppColors.backgroundDark, // --solid-fg (dark)
    primaryContainer: AppColors.hoverStrongDark, // --hover-strong (dark)
    onPrimaryContainer: AppColors.foregroundDark,
    secondary: AppColors.hoverStrongDark, // --secondary (dark)
    onSecondary: AppColors.foregroundDark, // --secondary-fg (dark)
    secondaryContainer: AppColors.surfaceRaisedDark, // --surface-raised (dark)
    onSecondaryContainer: AppColors.foregroundDark,
    tertiary: AppColors.positiveDark, // --positive (dark)
    onTertiary: AppColors.backgroundDark,
    error: AppColors.criticalDark, // --critical (dark)
    onError: AppColors.criticalFgDark, // --critical-fg (dark)
    surface: AppColors.cardDark, // --surface (dark)
    onSurface: AppColors.foregroundDark, // --fg (dark)
    surfaceContainerLowest: AppColors.surfaceSunkenDark,
    surfaceContainerLow: AppColors.backgroundDark, // --bg (dark)
    surfaceContainer: AppColors.cardDark,
    surfaceContainerHigh: AppColors.surfaceRaisedDark,
    surfaceContainerHighest: AppColors.surfaceRaisedDark,
    onSurfaceVariant: AppColors.mutedForegroundDark, // --fg-muted (dark)
    outline: AppColors.borderStrongDark, // --border-strong (dark)
    outlineVariant: AppColors.borderDark, // --border (dark)
    inverseSurface: AppColors.foregroundDark,
    onInverseSurface: AppColors.backgroundDark,
    inversePrimary: AppColors.foregroundLight,
    surfaceTint: Colors.transparent,
  );

  static ThemeData get light => _theme(Tokens.light, lightScheme);
  static ThemeData get dark => _theme(Tokens.dark, darkScheme);

  static ThemeData _theme(Tokens t, ColorScheme cs) {
    OutlineInputBorder field(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: AppRadius.controlR(56),
          borderSide: BorderSide(color: color, width: width),
        );
    return ThemeData(
      colorScheme: cs,
      fontFamily: fontSans,
      textTheme: _buildTextTheme(t, t.fg, t.fg),
      scaffoldBackgroundColor: t.bg,
      pageTransitionsTheme: plainPageTransitions,
      cardTheme: CardThemeData(
        color: t.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.mdR,
          side: BorderSide(color: t.border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: t.surface,
        border: field(t.border),
        enabledBorder: field(t.border),
        focusedBorder: field(t.fg, 2),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: t.bg,
        elevation: 0,
        titleTextStyle: serif(SerifRole.title, t, fontSize: 18, color: t.fg),
        iconTheme: IconThemeData(color: t.fg),
      ),
      dividerColor: t.border,
      hoverColor: t.hover, // --hover
      filledButtonTheme: _filled(cs),
      outlinedButtonTheme: _outlined(cs),
      textButtonTheme: _text(cs),
      chipTheme: _chip(cs),
      useMaterial3: true,
    );
  }

  // ── Component themes ──────────────────────────────────────────────────────
  // Controls take `radius = 0.25 x height` from their own height (AppRadius),
  // never a named step picked by eye. Material's default heights are the ones
  // used here: 40 for buttons, 32 for chips.

  static FilledButtonThemeData _filled(ColorScheme cs) => FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: cs.primary,
          foregroundColor: cs.onPrimary,
          shape: RoundedRectangleBorder(borderRadius: AppRadius.controlR(40)),
          textStyle: _geist(14, FontWeight.w600, cs.onPrimary),
        ),
      );

  static OutlinedButtonThemeData _outlined(ColorScheme cs) =>
      OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: cs.onSurface,
          side: BorderSide(color: cs.outlineVariant),
          shape: RoundedRectangleBorder(borderRadius: AppRadius.controlR(40)),
          textStyle: _geist(14, FontWeight.w500, cs.onSurface),
        ),
      );

  static TextButtonThemeData _text(ColorScheme cs) => TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: cs.primary,
          shape: RoundedRectangleBorder(borderRadius: AppRadius.controlR(40)),
          textStyle: _geist(14, FontWeight.w500, cs.primary),
        ),
      );

  static ChipThemeData _chip(ColorScheme cs) => ChipThemeData(
        backgroundColor: cs.surfaceContainerHigh,
        selectedColor: cs.primaryContainer,
        checkmarkColor: cs.primary,
        side: BorderSide(color: cs.outlineVariant),
        labelStyle: _geist(12, FontWeight.w500, cs.onSurface),
        shape: RoundedRectangleBorder(borderRadius: AppRadius.controlR(32)),
      );
}
