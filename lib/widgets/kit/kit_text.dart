import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

// Beside the styles that take it, so a page that names a role needs no theme.
export '../../theme/app_theme.dart' show SerifRole;

/// The named type roles (`spec/design-tokens.md` §Type, `component-kit.md`).
///
/// Semantic roles, not sizes: a screen picks a **role**, never a font size,
/// because a size is what drifts when it is retyped on the next screen.
///
/// **Whose words they are decides the face** (5.126.0, ADR-319). What somebody
/// wrote is the serif ([title], [bodyReading]). What NoteLetter says to the
/// reader is the sans, upright ([said]). What a figure counts, what a field is
/// and the state a row is in is a [label]: the sans again, in sentence case.
class KitText {
  KitText._();

  // ── Display / headings — serif, tight ────────────────────────────────────

  /// `.h1` — 48/56, the largest heading a screen uses.
  static TextStyle h1(BuildContext context) => AppTheme.serif(
        SerifRole.display,
        Tokens.of(context),
        fontSize: 48,
        height: 56 / 48,
        color: Tokens.of(context).fg,
      );

  /// `.h2` — 36/44.
  static TextStyle h2(BuildContext context) => AppTheme.serif(
        SerifRole.display,
        Tokens.of(context),
        fontSize: 36,
        height: 44 / 36,
        color: Tokens.of(context).fg,
      );

  /// `.h3` — 28/36.
  static TextStyle h3(BuildContext context) => AppTheme.serif(
        SerifRole.heading,
        Tokens.of(context),
        fontSize: 28,
        height: 36 / 28,
        color: Tokens.of(context).fg,
      );

  /// `.h4` — 18/28.
  static TextStyle h4(BuildContext context) => AppTheme.serif(
        SerifRole.title,
        Tokens.of(context),
        tracked: true,
        fontSize: 18,
        height: 28 / 18,
        color: Tokens.of(context).fg,
      );

  // ── The app's own words ──────────────────────────────────────────────────

  /// `label` — sans 550 13.5/1.35 at `--fg-muted`: a page's folio, a group's
  /// name, what a figure counts, what a field is. Sentence case: the words are
  /// written as they are said, never upper-cased.
  static TextStyle label(BuildContext context, {Color? color}) =>
      AppTheme.label(color ?? Tokens.of(context).fgMuted);

  /// `label small` — sans 500 12/1.35: a mark on something, a row's stage, and
  /// with [tabular] the count, date or figure beside a label.
  static TextStyle labelSmall(BuildContext context,
          {Color? color, bool tabular = false}) =>
      AppTheme.labelSmall(color ?? Tokens.of(context).fgMuted,
          tabular: tabular);

  /// A count, a time, a date or a reference set beside the content it
  /// describes: sans 12 at `--fg-subtle`, its figures tabular.
  static TextStyle count(BuildContext context,
          {Color? color, double fontSize = 12, double? height, FontWeight? weight}) =>
      TextStyle(
        fontFamily: AppTheme.fontSans,
        fontSize: fontSize,
        height: height,
        fontWeight: weight ?? FontWeight.w400,
        fontFeatures: const [FontFeature.tabularFigures()],
        color: color ?? Tokens.of(context).fgSubtle,
      );

  /// What NoteLetter says to the reader — a standfirst, a line under a heading,
  /// a hint, an empty state, a refusal's detail: the sans at 450, upright.
  /// 17/1.55 under a page's title, 13 to 16 elsewhere. [height] is the multiple
  /// the reference writes.
  static TextStyle said(BuildContext context,
          {double fontSize = 17, double height = 1.55, Color? color}) =>
      AppTheme.said(color ?? Tokens.of(context).fgLede,
          fontSize: fontSize, height: height);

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

  /// Another voice than the app's (`aside`): italic serif, and never the app's
  /// own words.
  static TextStyle aside(BuildContext context,
          {double fontSize = 14.5, double height = 1.5, Color? color}) =>
      AppTheme.serif(
        SerifRole.aside,
        Tokens.of(context),
        fontSize: fontSize,
        height: height,
        fontStyle: FontStyle.italic,
        color: color ?? Tokens.of(context).fgMuted,
      );

  /// `.meta` — sans 14/20 at `--fg-subtle`.
  static TextStyle meta(BuildContext context) => TextStyle(
        fontFamily: AppTheme.fontSans,
        fontSize: 14,
        height: 20 / 14,
        color: Tokens.of(context).fgSubtle,
      );

  /// `.bf-lede` — serif 17/1.4 at `--fg`: the sentence a review answers with
  /// ("1 of your 4 sources look like they belong on Pasta."). Not [said]: the
  /// answer is not a standfirst. Only the figures and the shelf name are
  /// emphasised — [reviewEm].
  static TextStyle reviewLede(BuildContext context) => AppTheme.serif(
        SerifRole.reading,
        Tokens.of(context),
        fontSize: 17,
        height: 1.4,
        color: Tokens.of(context).fg,
      );

  /// `.bf-lede em` — the `title` weight, inside a [reviewLede].
  static TextStyle reviewEm(BuildContext context) => reviewLede(context)
      .copyWith(fontWeight: SerifRole.title.weight(Tokens.of(context)));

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

  /// A link inside a line of text, in the line's own face: the link's ink over
  /// the link's line.
  static TextStyle inlineLink(BuildContext context) {
    final t = Tokens.of(context);
    return TextStyle(
      color: t.link,
      decoration: TextDecoration.underline,
      decorationColor: t.linkDecor,
    );
  }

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
  static TextStyle rowLabel(BuildContext context,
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
  /// [role] is for a row of a list set in it: the selected one takes `title`'s
  /// weight.
  static TextStyle bodyReading(BuildContext context,
      {double fontSize = 18,
      double? height,
      Color? color,
      SerifRole role = SerifRole.reading,
      bool sans = false}) {
    final style = AppTheme.serif(
      role,
      Tokens.of(context),
      fontSize: fontSize,
      height: (height ?? 30) / fontSize,
      color: color ?? Tokens.of(context).fg,
    );
    return sans
        ? style.copyWith(
            fontFamily: AppTheme.fontSans,
            fontWeight: FontWeight.w400,
            fontVariations: const [])
        : style;
  }

  /// A serif title between the ramp's steps — the title a card, a row, a
  /// panel or a result carries (`.srctitle` 14 `name`, `.rd-title` 19 `title`,
  /// `.player-title` 21/1.15 `heading`, `.sc-ref` 30/1.05 `display`). [h1]–[h4] are a page's headings; this is the heading of a
  /// thing ON the page. [height] is a multiple, as the reference writes it;
  /// [tracking], in em, is for the line that states its own.
  static TextStyle title(BuildContext context,
          {required double fontSize,
          double? height,
          SerifRole role = SerifRole.title,
          double? tracking,
          Color? color}) =>
      AppTheme.serif(
        role,
        Tokens.of(context),
        fontSize: fontSize,
        height: height,
        letterSpacing: tracking == null ? null : tracking * fontSize,
        color: color ?? Tokens.of(context).fg,
      );

  /// A figure read as one: sans 550 tabular at `--fg` — a score, a percentage,
  /// a step number, a priority.
  static TextStyle figure(BuildContext context,
          {Color? color, double fontSize = 13, FontWeight? weight}) =>
      TextStyle(
        fontFamily: AppTheme.fontSans,
        fontSize: fontSize,
        fontWeight: weight ?? const FontWeight(550),
        fontFeatures: const [FontFeature.tabularFigures()],
        color: color ?? Tokens.of(context).fg,
      );

  /// Code, and a reference a reader copies: Geist Mono at `--fg-muted`.
  static TextStyle code(BuildContext context,
          {Color? color, double fontSize = 12, double? height}) =>
      AppTheme.mono(
        fontSize: fontSize,
        height: height,
        color: color ?? Tokens.of(context).fgMuted,
      );

  /// `.or-name` — sans 14.5/600 at `--fg`: the name on an item the connect
  /// page offers (a folder, a file, a database), between [label]'s 14 and a
  /// title (F-191; it was a page's `copyWith(fontSize: 14.5)`).
  static TextStyle offerName(BuildContext context) =>
      rowLabel(context, weight: FontWeight.w600).copyWith(fontSize: 14.5);

  /// Constrains prose to `--measure`. The frame ceiling and the measure are
  /// **two different constraints** and a reading screen obeys both.
  static Widget readingMeasure({required Widget child}) => ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppSpacing.measure),
        child: child,
      );
}

/// The **process note** (web `.proc-note`) — one quiet sentence about a state,
/// in the app's own voice at 13 in `--fg-subtle`: the imported copy that
/// outlived its original, auto-sync switched on with no folders chosen.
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
        child: Text(text, style: _procNote(context)),
      );
}

TextStyle _procNote(BuildContext context) => KitText.said(context,
    fontSize: 13, height: 1.5, color: Tokens.of(context).fgSubtle);

/// The process note with its key words set bold — the reorganize sheet's
/// "Each section can be **split** (…) or **copied** (…)" (web
/// `ReorganizeSheet.jsx`, `.proc-note` with `<strong>`; F-235). [text] marks
/// each bold run with `*…*`.
class KitProcNoteMarked extends StatelessWidget {
  final String text;
  final EdgeInsetsGeometry padding;

  const KitProcNoteMarked(this.text,
      {super.key, this.padding = EdgeInsets.zero});

  @override
  Widget build(BuildContext context) {
    final base = _procNote(context);
    final strong = base.copyWith(fontWeight: FontWeight.w700);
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

/// A group's name over what it heads, as a widget: the `label` role.
class KitLabel extends StatelessWidget {
  final String text;
  final Color? color;

  const KitLabel(this.text, {super.key, this.color});

  @override
  Widget build(BuildContext context) =>
      Text(text, style: KitText.label(context, color: color));
}

/// The standfirst under a title: the app's own words in the sans, capped at the
/// 56ch the reference uses for every header form.
class Lede extends StatelessWidget {
  final String text;
  final double fontSize;
  final double height;
  final double maxWidth;

  const Lede(
    this.text, {
    super.key,
    this.fontSize = 17,
    this.height = 1.55,
    this.maxWidth = 540,
  });

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Text(text,
            style: KitText.said(context, fontSize: fontSize, height: height)),
      );
}

/// Lines of about one length (web's `text-wrap: balance`): [child], which is
/// text, as narrow as it can be set without taking one more line or breaking a
/// word that fits.
class KitBalance extends SingleChildRenderObjectWidget {
  const KitBalance({super.key, required Widget super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderBalance();
}

class _RenderBalance extends RenderProxyBox {
  /// The narrowest width from [least] up that keeps the full width's height.
  double _width(BoxConstraints c, double least, double Function(double w) heightAt) {
    final full = heightAt(c.maxWidth);
    var lo = math.max(c.maxWidth / 2, least), hi = c.maxWidth;
    while (hi - lo > 1) {
      final mid = (lo + hi) / 2;
      heightAt(mid) > full + 0.5 ? lo = mid : hi = mid;
    }
    return hi;
  }

  @override
  void performLayout() {
    final text = child!, c = constraints;
    text.layout(c, parentUsesSize: true);
    // One line has nothing to even out, and a text cut short needs its width.
    final line = text.getMinIntrinsicHeight(double.infinity);
    final cut = text is RenderParagraph && text.didExceedMaxLines;
    if (c.hasBoundedWidth && text.size.height > line * 1.5 && !cut) {
      // Its longest word: any narrower and the word itself is broken.
      final word = text.getMinIntrinsicWidth(double.infinity);
      final w = _width(c, word, (w) {
        text.layout(c.copyWith(minWidth: 0, maxWidth: w), parentUsesSize: true);
        return text.size.height;
      });
      text.layout(c.copyWith(minWidth: 0, maxWidth: w), parentUsesSize: true);
    }
    size = c.constrain(text.size);
  }
}

/// Running text without a stray last word (web's `text-wrap: pretty`):
/// [child], which is text, broken a little sooner where its last line would be
/// one word, shorter than a third of the width. It takes no more lines, so
/// nothing under it moves. A last line of two words stays as it falls, and so
/// does everything above the last four lines.
class KitPretty extends SingleChildRenderObjectWidget {
  const KitPretty({super.key, required Widget super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderPretty();
}

class _RenderPretty extends RenderProxyBox {
  /// The text under [box], through what only wraps it (a semantics node).
  static RenderParagraph? _textIn(RenderObject? box) {
    while (box is RenderProxyBox) {
      box = box.child;
    }
    return box is RenderParagraph ? box : null;
  }

  /// The width that sets [text] best, or null where it is well set as it fell.
  static double? _width(RenderParagraph text) {
    final full = text.constraints.maxWidth;
    if (!full.isFinite || text.maxLines != null) return null;
    final painter = TextPainter(
      text: text.text,
      textAlign: text.textAlign,
      textDirection: text.textDirection,
      textScaler: text.textScaler,
      locale: text.locale,
      strutStyle: text.strutStyle,
      textHeightBehavior: text.textHeightBehavior,
    );
    // What stands in the text as a box (a citation's number, a step's timer)
    // keeps its width.
    final words = text.text.toPlainText(includeSemanticsLabels: false);
    PlaceholderDimensions hold(int i) {
      final boxes = text.getBoxesForSelection(
          TextSelection(baseOffset: i, extentOffset: i + 1));
      if (boxes.isEmpty) return PlaceholderDimensions.empty;
      final box = boxes.first.toRect();
      return PlaceholderDimensions(
          size: box.size,
          alignment: PlaceholderAlignment.baseline,
          baseline: TextBaseline.alphabetic,
          baselineOffset: box.height);
    }

    final held = [
      for (var i = words.indexOf('\uFFFC');
          i >= 0;
          i = words.indexOf('\uFFFC', i + 1))
        hold(i),
    ];
    if (held.isNotEmpty) painter.setPlaceholderDimensions(held);
    List<LineMetrics> set(double width) {
      painter.layout(maxWidth: width);
      return painter.computeLineMetrics();
    }

    // Whether the last line, as it is set, is a single word.
    bool stray() {
      final last = painter
          .getLineBoundary(TextPosition(
              offset: words.length, affinity: TextAffinity.upstream))
          .textInside(words)
          .trim();
      return !last.contains(RegExp('[ \u200b\u2013\u2014-]'));
    }

    try {
      final fell = set(full);
      final n = fell.length;
      if (n < 2 || fell.last.width >= full / 3 || !stray()) return null;
      if (fell.take(n - 1).any((line) => line.hardBreak)) return null;
      final from = math.max(0, n - 4);
      // The closest to full lines, and a last one that is not too short.
      double cost(List<LineMetrics> lines) {
        var sum = 10 * math.pow(math.max(0, full / 3 - lines.last.width), 2);
        for (final line in lines.skip(from).take(n - 1 - from)) {
          sum += math.pow(full - line.width, 2);
        }
        return sum.toDouble();
      }

      var least = double.infinity;
      var lines = fell;
      double? best;
      for (var tries = 0; tries < 8; tries++) {
        // Just too narrow for the widest line above the last.
        final width =
            lines.take(n - 1).map((line) => line.width).reduce(math.max) - .5;
        lines = set(width);
        if (lines.length != n) break;
        if ([for (var i = 0; i < from; i++) lines[i].width - fell[i].width]
            .any((moved) => moved.abs() > .01)) {
          break;
        }
        final c = cost(lines);
        if (c < least && !stray()) {
          least = c;
          best = width;
        }
        if (lines.last.width >= full / 3) break;
      }
      return best;
    } finally {
      painter.dispose();
    }
  }

  @override
  void performLayout() {
    final c = constraints;
    child!.layout(c, parentUsesSize: true);
    final text = _textIn(child);
    if (text != null && c.hasBoundedWidth) {
      final width = _width(text);
      if (width != null) {
        child!.layout(c.copyWith(minWidth: 0, maxWidth: width),
            parentUsesSize: true);
      }
    }
    size = c.constrain(child!.size);
  }
}
