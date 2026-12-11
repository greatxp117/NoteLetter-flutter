import 'package:flutter/widgets.dart';
import '../../theme/app_shadows.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'kit_controls.dart' show KitCloudScope;

/// The named type roles (`spec/design-tokens.md` §Type, `component-kit.md`).
///
/// These are the app's `.h1` / `.eyebrow` / `.lede` / `.meta` / `.caps-label`
/// — semantic roles, not sizes. A screen picks a **role**, never a font size:
/// `KitText.eyebrow` rather than "mono 11 caps at 0.16em", because the second
/// form is what drifts when it is retyped on the next screen.
///
/// Material's `TextTheme` (app_theme.dart) covers display/headline/title/body.
/// It has no name for the four devices that actually carry this brand — the
/// eyebrow, the italic serif lede, the mono caps label and the reading measure
/// — which is why they appeared on five Flutter screens and eleven web ones
/// (ADR-041). They live here so a screen cannot forget them by accident.
class KitText {
  KitText._();

  // ── Display / headings — serif, letterpressed, tight ─────────────────────

  /// `.h1` — 48/56, the largest heading a screen uses.
  static TextStyle h1(BuildContext context) => AppTheme.serif(
        fontSize: 48,
        height: 56 / 48,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.02 * 48,
        color: Tokens.of(context).fg,
      ).copyWith(shadows: AppShadows.letterpress);

  /// `.h2` — 36/44.
  static TextStyle h2(BuildContext context) => AppTheme.serif(
        fontSize: 36,
        height: 44 / 36,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.015 * 36,
        color: Tokens.of(context).fg,
      );

  /// `.h3` — 28/36.
  static TextStyle h3(BuildContext context) => AppTheme.serif(
        fontSize: 28,
        height: 36 / 28,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.01 * 28,
        color: Tokens.of(context).fg,
      );

  /// `.h4` — 18/28.
  static TextStyle h4(BuildContext context) => AppTheme.serif(
        fontSize: 18,
        height: 28 / 18,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.005 * 18,
        color: Tokens.of(context).fg,
      );

  // ── The four editorial devices ───────────────────────────────────────────

  /// `.eyebrow` — 11px / 600 / 0.16em caps in the UI sans.
  ///
  /// Opens a section. **The most commonly dropped required part in the whole
  /// kit**, and the one whose absence most changes how a screen reads: without
  /// it a stack of sections becomes an undifferentiated list.
  static TextStyle eyebrow(BuildContext context, {Color? color}) => TextStyle(
        fontFamily: AppTheme.fontSans,
        fontSize: 11,
        height: 16 / 11,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.16 * 11,
        color: color ?? Tokens.of(context).fgMuted,
      );

  /// `.lede` — italic serif 18/30 at `--fg-lede`. The standfirst under a page
  /// title. **Italic serif, never the UI sans**: rendering a standfirst in the
  /// body face is the second-most-common way a header stops looking like this
  /// app while every colour in it stays correct.
  ///
  /// [color] is for the same italic voice set quieter — a remark about a state
  /// at `--fg-subtle` (`.rd-empty`, `.cohesive-note`, `.sc-vtext.none`, the
  /// search field's placeholder), never a second standfirst.
  ///
  /// [opsz] is for a role whose reference names its optical size
  /// (`font-variation-settings: "opsz" 18`); the default is the size's own,
  /// as the browser's `font-optical-sizing: auto` picks it.
  static TextStyle lede(BuildContext context,
          {double fontSize = 18, double? height, Color? color, double? opsz}) =>
      AppTheme.serif(
        fontSize: fontSize,
        height: (height ?? 30) / fontSize,
        fontWeight: FontWeight.w400,
        fontStyle: FontStyle.italic,
        color: color ?? Tokens.of(context).fgLede,
        opsz: opsz,
      );

  /// CSS's `ch` in [style]: the advance of `0`, at the reader's text scale.
  ///
  /// A measure the reference writes in `ch` follows its face, its optical
  /// size and its size; a point constant written for one of them is wrong for
  /// the next (§7's standfirst was 420 against web's 44ch, 366).
  static double ch(BuildContext context, TextStyle style) {
    final tp = TextPainter(
      text: TextSpan(text: '0', style: style),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final w = tp.width;
    tp.dispose();
    return w;
  }

  /// `.meta` — sans 14/20 at `--fg-subtle`.
  static TextStyle meta(BuildContext context) => TextStyle(
        fontFamily: AppTheme.fontSans,
        fontSize: 14,
        height: 20 / 14,
        color: Tokens.of(context).fgSubtle,
      );

  /// `.caps-label` — mono 11 / 500 / 0.08em caps. Stat labels, folio lines,
  /// group labels, timeline chips.
  /// `.cfg-label .l`: a setting's name, mono 10 at .12em in `--fg-muted`.
  static TextStyle cfgLabel(BuildContext context) => AppTheme.mono(
      fontSize: 10, letterSpacing: 1.2, color: Tokens.of(context).fgMuted);

  /// `.cfg-label .v`: what a setting means, beside its name, mono 11 in
  /// `--accent-text`.
  static TextStyle cfgValue(BuildContext context) =>
      AppTheme.mono(fontSize: 11, color: Tokens.of(context).accentText);

  static TextStyle capsLabel(BuildContext context,
          {Color? color, double fontSize = 11, double letterSpacing = 0.08}) =>
      AppTheme.mono(
        fontSize: fontSize,
        height: 14 / 11,
        fontWeight: FontWeight.w500,
        letterSpacing: letterSpacing * fontSize,
        color: color ?? Tokens.of(context).fgMuted,
      );

  /// `.bf-lede` — UPRIGHT serif 17/1.4 at `--fg`: the sentence a review
  /// answers with ("1 of your 4 sources look like they belong on Pasta.").
  /// Not [lede]: that is the italic standfirst under a page title, and drawing
  /// the answer in it set the whole sentence italic and muted. Only the
  /// figures and the shelf name are emphasised — [reviewEm].
  static TextStyle reviewLede(BuildContext context) => AppTheme.serif(
        fontSize: 17,
        height: 1.4,
        color: Tokens.of(context).fg,
      );

  /// `.bf-lede em` — italic at `--accent-text`, inside a [reviewLede].
  static TextStyle reviewEm(BuildContext context) => reviewLede(context)
      .copyWith(fontStyle: FontStyle.italic, color: Tokens.of(context).accentText);

  // ── Body ─────────────────────────────────────────────────────────────────

  /// `.body` — sans 16/24, the UI default.
  static TextStyle body(BuildContext context) => TextStyle(
        fontFamily: AppTheme.fontSans,
        fontSize: 16,
        height: 24 / 16,
        color: Tokens.of(context).fg,
      );

  /// `.src-toggle .nm` — a switch's name, sans 14 in `--fg`; the switch
  /// follows it, 10 after, rather than standing at the row's end.
  static TextStyle toggleName(BuildContext context) => TextStyle(
        fontFamily: AppTheme.fontSans,
        fontSize: 14,
        color: Tokens.of(context).fg,
      );

  // ── UI sans below the body — the working sizes of panels, rows and sheets ─
  //
  // The reference sets these per element (`.reader-author` 13, `.ssub` 12, a
  // chip label 12) rather than as named classes, so they were spelled inline
  // on fifteen Flutter pages until F-17. One spelling each, here. No line
  // height: the sites they replace had none, so adopting the role moves no
  // pixel — pass [height] where the reference sets one.

  /// Sans 13 at `--fg` — a panel sentence, a row label, a sheet control.
  static TextStyle ui(BuildContext context,
          {Color? color, FontWeight? weight, double? height}) =>
      TextStyle(
        fontFamily: AppTheme.fontSans,
        fontSize: 13,
        height: height == null ? null : height / 13,
        fontWeight: weight,
        color: color ?? Tokens.of(context).fg,
      );

  /// Sans 12 (ramp `xs`) at `--fg-muted` — a row's secondary line, a
  /// timestamp in the sans, a small chip label.
  static TextStyle small(BuildContext context,
          {Color? color, FontWeight? weight, double? height}) =>
      TextStyle(
        fontFamily: AppTheme.fontSans,
        fontSize: 12,
        height: height == null ? null : height / 12,
        fontWeight: weight,
        color: color ?? Tokens.of(context).fgMuted,
      );

  /// Sans 12.5/18 at `--fg-muted` — one quiet line under a control saying
  /// what it does (`.doc-priority-note`, the reader's Priority row).
  static TextStyle note(BuildContext context, {Color? color}) => TextStyle(
        fontFamily: AppTheme.fontSans,
        fontSize: 12.5,
        height: 18 / 12.5,
        color: color ?? Tokens.of(context).fgMuted,
      );

  /// Sans 11 at `--fg-muted` — a count or hint beside a control.
  static TextStyle fine(BuildContext context,
          {Color? color, FontWeight? weight}) =>
      TextStyle(
        fontFamily: AppTheme.fontSans,
        fontSize: 11,
        fontWeight: weight,
        color: color ?? Tokens.of(context).fgMuted,
      );

  /// Sans 14 at `--fg` — a row's or a step's own label (`.history-label`,
  /// `.ob-step-label`), a section title inside a sheet.
  static TextStyle label(BuildContext context,
          {Color? color, FontWeight? weight, double? height}) =>
      TextStyle(
        fontFamily: AppTheme.fontSans,
        fontSize: 14,
        height: height,
        fontWeight: weight,
        color: color ?? Tokens.of(context).fg,
      );

  /// Sans 15/22 at `--fg` — a sentence the reader wrote, set in the UI face
  /// because it is theirs and not the app's (`.ask-msg.you .text`).
  static TextStyle message(BuildContext context) => TextStyle(
        fontFamily: AppTheme.fontSans,
        fontSize: 15,
        height: 22 / 15,
        color: Tokens.of(context).fg,
      );

  /// Sans 12.5 at `--fg-muted` — the label inside a small chip or a parse
  /// echo (`.sc-par-chip`, `.qs-parse-meta`, `.lect-ref`).
  static TextStyle chipLabel(BuildContext context, {Color? color}) =>
      TextStyle(
        fontFamily: AppTheme.fontSans,
        fontSize: 12.5,
        color: color ?? Tokens.of(context).fgMuted,
      );

  /// `.body-reading` — serif 18/30. Prose. Pair with [readingMeasure].
  ///
  /// The reading face at the other steps the reference sets prose in passes
  /// [fontSize] and [height] (the leading in px): `.sresult-passage` 17/28,
  /// `.rd-body p` 17/30, `.sc-p-t` 15/25, `.rsvp-para` 15/26, the manuscript
  /// sheet 19/32. Upright serif, the author's voice — never the UI sans.
  ///
  /// [sans] is the reader's own choice and nobody else's: the manuscript's
  /// Typeface preference (`--ms-family`, F-74). No screen picks it.
  ///
  /// [opsz] is web's: every reading role sets `"opsz" 18` whatever its size
  /// (`.ms-body`, `.rd-body p`, `.sresult-passage`); a site whose reference
  /// sets another passes it.
  static TextStyle bodyReading(BuildContext context,
      {double fontSize = 18,
      double? height,
      Color? color,
      FontWeight weight = FontWeight.w400,
      bool sans = false,
      double opsz = 18}) {
    final style = AppTheme.serif(
      fontSize: fontSize,
      height: (height ?? 30) / fontSize,
      fontWeight: weight,
      opsz: opsz,
      color: color ?? Tokens.of(context).fg,
    );
    return sans
        ? style.copyWith(fontFamily: AppTheme.fontSans, fontVariations: const [])
        : style;
  }

  /// A serif title between the ramp's steps — the title a card, a row, a
  /// panel or a result carries (`.srctitle` 15/1.2/500, `.rd-title` 19/600,
  /// `.player-title` 21/1.15/600, `.cohesive-title` 22/1.15/500, `.sc-ref`
  /// 30/1.05/600 letterpressed). [h1]–[h4] are a page's headings; this is the
  /// heading of a thing ON the page. [height] is a multiple, as the reference
  /// writes it; [tracking] is in em.
  static TextStyle title(BuildContext context,
          {required double fontSize,
          double? height,
          FontWeight weight = FontWeight.w600,
          double tracking = 0,
          Color? color,
          bool letterpress = false}) =>
      AppTheme.serif(
        fontSize: fontSize,
        height: height,
        fontWeight: weight,
        letterSpacing: tracking == 0 ? null : tracking * fontSize,
        color: color ?? Tokens.of(context).fg,
      ).copyWith(shadows: letterpress ? AppShadows.letterpress : null);

  // ── Mono below the caps label ────────────────────────────────────────────

  /// Mono 11 / 0.04em at `--fg-subtle` — a count, a time, a reference or an
  /// attribution set beside the content it describes, in its own case
  /// (`.search-result-count`, `.player-times`, `.history-when`,
  /// `.rsvp-readout`, `.ms-chunk-words`, `.ms-foot`, `.sc-vno`, `.sc-p-h .r`,
  /// `.ob-step-sub`). Not [capsLabel]: that is a LABEL, set in caps at 500.
  static TextStyle monoMeta(BuildContext context,
          {Color? color,
          double fontSize = 11,
          double letterSpacing = 0.04,
          double? height,
          FontWeight? weight}) =>
      AppTheme.mono(
        fontSize: fontSize,
        height: height,
        fontWeight: weight,
        letterSpacing: letterSpacing * fontSize,
        color: color ?? Tokens.of(context).fgSubtle,
      );

  /// Mono 13 at `--fg`, untracked — a figure or a typed value read as one: a
  /// score (`.score .val`, 10 at `--fg-muted`), a percentage, a step number,
  /// a priority, a glob pattern in its field.
  static TextStyle monoFigure(BuildContext context,
          {Color? color, double fontSize = 13, FontWeight? weight}) =>
      AppTheme.mono(
        fontSize: fontSize,
        fontWeight: weight,
        color: color ?? Tokens.of(context).fg,
      );

  /// Mono 10 / 0.1em caps at `--fg-subtle`, regular weight — the label of a
  /// control or of one part of a panel (`.pf-label`, `.player-eyebrow` and
  /// `.rsvp-stamp` at 0.14em, `.ms-editbadge` 0.08em, `.ms-merge` and
  /// `.ms-split-label` 0.06em, `.sc-trans` 0.12em, `.sc-par-rel`). Smaller and
  /// lighter than [capsLabel]; the CALLER uppercases, as for every caps role.
  static TextStyle monoCaps(BuildContext context,
          {Color? color, double letterSpacing = 0.1}) =>
      AppTheme.mono(
        fontSize: 10,
        letterSpacing: letterSpacing * 10,
        color: color ?? Tokens.of(context).fgSubtle,
      );

  /// `.or-name` — sans 14.5/600 at `--fg`: the name on an item the connect
  /// page offers (a folder, a file, a database), between [label]'s 14 and a
  /// title (F-191; it was a page's `copyWith(fontSize: 14.5)`).
  static TextStyle offerName(BuildContext context) =>
      label(context, weight: FontWeight.w600).copyWith(fontSize: 14.5);

  /// `.pull-quote` — italic serif 22/32 at `--fg-muted`.
  static TextStyle pullQuote(BuildContext context) => AppTheme.serif(
        fontSize: 22,
        height: 32 / 22,
        fontStyle: FontStyle.italic,
        color: Tokens.of(context).fgMuted,
      );

  /// Constrains prose to `--measure`. The frame ceiling and the measure are
  /// **two different constraints** and a reading screen obeys both.
  static Widget readingMeasure({required Widget child}) => ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppSpacing.measure),
        child: child,
      );
}

/// The **process note** (web `.proc-note`) — an italic serif remark at 13 in
/// `--fg-subtle`, about a state rather than in the app's own voice: the
/// imported copy that outlived its original, auto-sync switched on with no
/// folders chosen.
///
/// One spelling, in the kit, because there were two (TODO 2026-09-08 → F-09).
/// The reference draws both of those states as a bare sentence with **no
/// glyph**; this client drew the reader's as a hand-rolled `copyWith` and the
/// sync panel's as a warning triangle beside sans meta text. Neither was wrong
/// on its own token — which is the 4.5.0 shape exactly: a screen can be
/// token-perfect and still be a different design (ADR-041).
///
/// **No icon is a required part, not an omission.** A triangle says something
/// failed; nothing has. The sentence is the whole pattern.
class KitProcNote extends StatelessWidget {
  final String text;

  /// The reference sets this per site (`6px 0 0` in the sync panel, `10px 0 0`
  /// on the reader) — placement is the screen's business, the metric is not.
  final EdgeInsetsGeometry padding;

  const KitProcNote(this.text,
      {super.key, this.padding = const EdgeInsets.only(top: 8)});

  @override
  Widget build(BuildContext context) => Padding(
        padding: padding,
        child: Text(
          text,
          style: KitText.lede(context, fontSize: 13, height: 20)
              .copyWith(color: Tokens.of(context).fgSubtle),
        ),
      );
}

/// The process note with its key words set bold — the reorganize sheet's
/// "Each section can be **split** (…) or **copied** (…)" (web
/// `ReorganizeSheet.jsx`, `.proc-note` with `<strong>`; F-235). [text] marks
/// each bold run with `*…*`, as [KitFormLede] marks its clause. The line is
/// the sheet's own 24 (`.proc-note` sets none and inherits `--lh-base`), not
/// [KitProcNote]'s 20; [padding] is the site's, as there.
class KitProcNoteMarked extends StatelessWidget {
  final String text;
  final EdgeInsetsGeometry padding;

  const KitProcNoteMarked(this.text,
      {super.key, this.padding = EdgeInsets.zero});

  @override
  Widget build(BuildContext context) {
    final base = KitText.lede(context, fontSize: 13, height: 24)
        .copyWith(color: Tokens.of(context).fgSubtle);
    // `<strong>` is `bolder`: 700 over the note's 400, on the serif's own
    // weight axis (a fontWeight alone leaves the variable face at 400).
    final strong = base.copyWith(
      fontWeight: FontWeight.w700,
      fontVariations: AppTheme.serifAxes(FontWeight.w700, 13),
    );
    final parts = text.split('*');
    return Padding(
      padding: padding,
      child: Text.rich(TextSpan(style: base, children: [
        for (var i = 0; i < parts.length; i++)
          if (parts[i].isNotEmpty)
            TextSpan(text: parts[i], style: i.isOdd ? strong : null),
      ])),
    );
  }
}

/// An eyebrow, as a widget. Sections take this rather than styling a [Text]
/// themselves.
class Eyebrow extends StatelessWidget {
  final String text;
  final Color? color;

  const Eyebrow(this.text, {super.key, this.color});

  @override
  Widget build(BuildContext context) => Text(
        text.toUpperCase(),
        // `.lx-cloud .eyebrow` (web `app-library.css`): inside a connected
        // service's scope every eyebrow is mono 11/500 at .16em in `--fg`.
        style: KitCloudScope.maybeOf(context) != null
            ? KitText.capsLabel(context,
                letterSpacing: 0.16, color: color ?? Tokens.of(context).fg)
            : KitText.eyebrow(context, color: color),
      );
}

/// The italic serif standfirst under a page title, capped at the 56ch the
/// reference uses for every header form.
class Lede extends StatelessWidget {
  final String text;
  final double fontSize;
  final double? height;
  final double maxWidth;

  const Lede(
    this.text, {
    super.key,
    this.fontSize = 18,
    this.height,
    this.maxWidth = 540,
  });

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Text(text,
            style: KitText.lede(context, fontSize: fontSize, height: height)),
      );
}

/// A display title with the signature **italic accent clause**.
///
/// Splits on a single pair of `*asterisks*`: `Good evening, *Xavier*` renders
/// the second half italic in `--accent`. That clause is the app's signature and
/// is a required part of the greeting and chapter-opening headers — not
/// decoration to drop.
class AccentTitle extends StatelessWidget {
  final String text;
  final TextStyle style;
  final TextAlign? textAlign;

  /// The clause's colour, where the page's `--accent` is not it: **on a chrome
  /// field the accent is `--brick-400`**, not the brick-500 `--accent` carries
  /// on paper, which against plum is a muddy near-match rather than a clause
  /// (`spec/screens/onboarding.md` §Composition). Null is the page accent.
  final Color? accent;

  const AccentTitle(this.text,
      {super.key, required this.style, this.textAlign, this.accent});

  @override
  Widget build(BuildContext context) {
    final accent = this.accent ?? Tokens.of(context).accent;
    final parts = text.split('*');
    if (parts.length < 3) {
      return Text(text, style: style, textAlign: textAlign);
    }
    return Text.rich(
      TextSpan(
        style: style,
        children: [
          for (var i = 0; i < parts.length; i++)
            TextSpan(
              text: parts[i],
              style: i.isOdd
                  ? style.copyWith(
                      fontStyle: FontStyle.italic, color: accent)
                  : null,
            ),
        ],
      ),
      textAlign: textAlign,
    );
  }
}
