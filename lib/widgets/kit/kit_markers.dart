import 'package:flutter/widgets.dart';
import 'package:flutter_html/flutter_html.dart';
import 'package:html/dom.dart' as dom;
import '../../shared/extraction_markers.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'kit_text.dart';

/// §17 · Extraction marker (4.52.0, ADR-089).
///
/// A marker is a statement ABOUT the document made by the extractor, not a
/// sentence in it. Drawn in the body type role the two are indistinguishable —
/// a 4.50.0 letter closed a quotation with *"[On screen: 10 habits that make
/// you ridiculously well spoken]."* and every gate was green.
///
/// Two shapes, chosen by what the marker sits in (the §14 split, for the same
/// reason): its own block is the **aside** ([KitMarkerAside], §17.1); inside a
/// run of text it is **inline** ([KitMarkerInline] / [KitMarkedText], §17.2).
/// Semantic tokens only, and **no ground fill** — `--fg-subtle` on
/// `--surface-sunken` is 4.12:1, under the small-text floor (ADR-073); a
/// leading rule on the parent's own ground never enters that pair.
///
/// Position is meaning: a marker is rendered where it sits in document order,
/// never hoisted, grouped or collapsed. Never stripped, either (§17).

/// §17.1 — a marker that is its own block (the transcript case).
///
/// Required parts, in order: the channel name as a label, then the body
/// as sans copy. No glyph, no action, no dismiss, no timestamp of its own.
/// Full-width inside the reading measure, 2px leading rule in `--rule` with
/// 12px after it, 10px above and below; the label at `--fg-subtle`, 3px
/// below it the body sans 14/21 at `--fg-muted`. Not a card: no radius, no
/// shadow, no raised surface.
class KitMarkerAside extends StatelessWidget {
  final String label;
  final String body;

  const KitMarkerAside({super.key, required this.label, required this.body});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 10),
      padding: const EdgeInsets.only(left: 12),
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: t.rule, width: 2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: KitText.label(context, color: t.fgSubtle)),
          const SizedBox(height: 3),
          Text(
            body,
            style: TextStyle(
              fontFamily: AppTheme.fontSans,
              fontSize: 14,
              height: 21 / 14,
              color: t.fgMuted,
            ),
          ),
        ],
      ),
    );
  }
}

/// §17.2 — a marker inside a run of text (a caption, a search snippet, an Ask
/// citation, any single-line surface).
///
/// Required parts, in order: the channel name as a label, then the body,
/// both at `--fg-subtle`, the whole run **quieter than the copy around it**.
/// No brackets — the label replaces them, and a rendered `[` is the defect.
/// Body sans at 0.88em of the host, 0.4em of space before and
/// after the run. No rule, no ground, no radius: a block treatment inside a
/// sentence breaks the line box, which is the whole reason this shape exists.
///
/// [hostFontSize] is the size of the copy this sits in — the `em` the metrics
/// are relative to. Inside a [KitMarkedText] it is supplied for you.
class KitMarkerInline extends StatelessWidget {
  final String label;
  final String body;
  final double hostFontSize;

  const KitMarkerInline({
    super.key,
    required this.label,
    required this.body,
    this.hostFontSize = 16,
  });

  /// The run as an [InlineSpan], so it sits in the line box of its host text.
  ///
  /// TEXT spans, not one [WidgetSpan]: a widget span is an atomic box, so a
  /// body too long for the rest of the line jumped whole onto its own line
  /// and took the width — a block inside the sentence, which is exactly what
  /// §17.2 exists not to be. Web's `.x-mark-inline` breaks across lines with
  /// its host.
  ///
  /// [hostLine] is the height of the host's line in pixels, which a line that
  /// holds nothing but the body keeps.
  static InlineSpan span(BuildContext context, MarkerPiece piece,
      {required double hostFontSize, double? hostLine}) {
    final t = Tokens.of(context);
    final size = 0.88 * hostFontSize;
    final label = KitText.label(context, color: t.fgSubtle);
    final body = AppTheme.sans(
      fontSize: size,
      height: hostLine == null ? null : hostLine / size,
      color: t.fgSubtle,
    );
    // 0.4em of the run it stands beside: Geist's space, .25 of an em, and the
    // rest. It holds to the word after it, so a label that opens a line keeps
    // the gap before it.
    InlineSpan gap(TextStyle run) => TextSpan(
          text: '\u00a0',
          style: run.copyWith(letterSpacing: 0.15 * run.fontSize!),
        );
    return TextSpan(children: [
      gap(label),
      TextSpan(text: piece.label, style: label),
      gap(label),
      if (piece.body.isNotEmpty) ...[
        TextSpan(text: piece.body, style: body),
        gap(body),
      ],
    ]);
  }

  @override
  Widget build(BuildContext context) => Text.rich(TextSpan(children: [
        span(context, MarkerPiece.mark(label, body),
            hostFontSize: hostFontSize),
      ]));
}

/// §17.2 inside stored html: what [markSanitizedHtml] wrote as
/// `.x-mark-inline`, drawn as [KitMarkerInline.span] in text of [size]. Every
/// `Html` handed a marked fragment passes it, beside [AppTheme.htmlExtensions]:
/// a style map can set the two parts' type, and cannot set 0.88 of the host's
/// size or keep the space between them.
HtmlExtension kitMarkInHtml(BuildContext context, {required double size}) =>
    MatcherExtension.inline(
      matcher: (run) => run.classes.contains('x-mark-inline'),
      builder: (run) {
        final words = [
          for (final part in run.element?.children ?? const <dom.Element>[])
            part.text,
        ];
        return KitMarkerInline.span(
          context,
          MarkerPiece.mark(
              words.isEmpty ? '' : words.first, words.skip(1).join(' ')),
          hostFontSize: size,
        );
      },
    );

/// `chunk.text` with its markers drawn as §17.2 — the mirror of the web's
/// `MarkedText.jsx`.
///
/// `text` is the representation that carries `[Image: {alt}]` (the derivation
/// writes it there and never into `html`), so a client that annotates only
/// the HTML path fixes the reader and leaves the search row, the reading pane,
/// Ask and the letter exactly as they were. This is the other half. Inline,
/// always: these surfaces draw a snippet or a single line.
class KitMarkedText extends StatelessWidget {
  final String text;

  /// The host copy's style — the run is measured against its `fontSize`.
  final TextStyle style;
  final int? maxLines;
  final TextOverflow? overflow;

  const KitMarkedText(
    this.text, {
    super.key,
    required this.style,
    this.maxLines,
    this.overflow,
  });

  /// White space as the reference's renders it: every web host of
  /// `MarkedText` is a normal-flow element (`.sresult-passage`, `.cite-
  /// excerpt`, `.sc-p-t`, the manuscript's `<p>`), so a run of spaces and
  /// newlines in `chunk.text` collapses to one space and the ends trim. A
  /// `\n` drawn as a line break broke Search snippets and Ask excerpts
  /// mid-sentence (F-78 (1)).
  static String collapse(String s) => s.replaceAll(RegExp(r'\s+'), ' ');

  @override
  Widget build(BuildContext context) {
    final host = style.fontSize ?? 16;
    final pieces = splitMarkers(collapse(text).trim());
    return Text.rich(
      TextSpan(
        style: style,
        children: [
          for (final p in pieces)
            p.isMark
                ? KitMarkerInline.span(context, p,
                    hostFontSize: host,
                    hostLine:
                        style.height == null ? null : style.height! * host)
                : TextSpan(text: p.text),
        ],
      ),
      maxLines: maxLines,
      overflow: overflow,
    );
  }
}
