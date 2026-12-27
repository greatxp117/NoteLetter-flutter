import 'package:flutter/material.dart';
import 'package:flutter_html/flutter_html.dart';

import '../../models/cohesive_reading.dart';
import '../../shared/extraction_markers.dart' show markSanitizedHtml;
import '../../theme/app_radius.dart';
import '../../theme/app_shadows.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/kit/kit.dart';
import 'score_explainer.dart';

/// **Cohesive body** (`spec/screens/search.md` §Composition, 4.40.0, ADR-078).
///
/// A single reading column in place of the results register: per section a serif
/// heading, the bridge in the app's own voice, then one passage card per
/// passage. Sections are separated by a rule — 36 above, 28 below.
///
/// **Nothing here rewrites what came back.** The passages are the reader's own
/// words, placed by the server; the arrangement is the whole feature. So this
/// widget renders `html` verbatim, prints the server's `link` rather than
/// building one, and does not re-sort, cap or deduplicate anything.
///
/// Three states, each its own (§States):
///
/// * **failure** — the §14.1 Failure block, in the column. A cohesive failure
///   is not an empty library, and `kept: 0` is not a failure.
/// * **no results** — `kept: 0`, the empty rendering.
/// * **reading** — the sections, under a quiet line when `note` is set.
class CohesiveColumn extends StatelessWidget {
  final CohesiveReading? reading;
  final String? error;
  final String? requestId;
  final VoidCallback onRetry;

  /// Opens the passage in the reader, scrolled to it — the server's own
  /// `link`, taken apart into the route this app already has. INV-21: the ids
  /// are the server's, never re-derived from anything else on screen.
  final void Function(CohesivePassage passage) onOpenInContext;
  final void Function(String documentId) onOpenSource;

  const CohesiveColumn({
    super.key,
    required this.reading,
    required this.error,
    required this.requestId,
    required this.onRetry,
    required this.onOpenInContext,
    required this.onOpenSource,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);

    Widget column(Widget child) => Align(
          // A reading column at the D column's start (web `.search-cohesive
          // { max-width: 720px }`), not centred in it.
          alignment: Alignment.topLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: child,
          ),
        );

    if (error != null) {
      return column(KitFailureBlock(
        sentence: 'The cohesive reading could not be built.',
        detail: error!,
        requestId: requestId,
        onRetry: onRetry,
      ));
    }

    final r = reading;
    if (r == null || r.kept == 0) {
      // `kept: 0` is the no-results rendering, never the failure one (web
      // `CohesiveReading`'s `.browse-none`).
      return column(Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 28),
        child: SizedBox(
          width: double.infinity,
          child: Text(
            'No passages found.',
            textAlign: TextAlign.center,
            style: KitText.said(context,
                fontSize: 14.5, height: 1.5, color: t.fgSubtle),
          ),
        ),
      ));
    }

    return column(Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // A reading with `note` is COMPLETE — every kept passage is in it. One
        // line whether a single number was re-placed or the whole arrangement
        // fell back to one section: both are true of both, and the reader
        // cannot act on the difference. A notice, never the failure block.
        if (r.note != null) ...[
          Text(
            'The arrangement needed adjusting; every passage is here.',
            // `.cohesive-note`
            style: KitText.said(context,
                fontSize: 13.5, height: 1.45, color: t.fgSubtle),
          ),
          const SizedBox(height: 18),
        ],
        for (var i = 0; i < r.sections.length; i++) ...[
          if (i > 0) ...[
            const SizedBox(height: 36),
            Container(height: 1, color: t.rule),
            const SizedBox(height: 28),
          ],
          _Section(
            section: r.sections[i],
            last: i == r.sections.length - 1,
            onOpenInContext: onOpenInContext,
            onOpenSource: onOpenSource,
          ),
        ],
      ],
    ));
  }
}

class _Section extends StatelessWidget {
  final CohesiveSection section;

  /// Nothing follows it: its last card keeps the 14 every other one does,
  /// which the space before a next section takes in.
  final bool last;
  final void Function(CohesivePassage passage) onOpenInContext;
  final void Function(String documentId) onOpenSource;

  const _Section({
    required this.section,
    required this.last,
    required this.onOpenInContext,
    required this.onOpenSource,
  });

  @override
  Widget build(BuildContext context) {
    // `.cohesive-bridge`
    final bridge = KitText.said(context, fontSize: 15.5);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          section.title,
          // `.cohesive-title`
          style: KitText.title(context, role: SerifRole.heading, fontSize: 22, height: 1.15),
        ),
        if (section.bridge.isNotEmpty) ...[
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints:
                BoxConstraints(maxWidth: 60 * KitText.ch(context, bridge)),
            child: KitPretty(child: Text(section.bridge, style: bridge)),
          ),
        ],
        const SizedBox(height: 18),
        for (final p in section.passages)
          _CohesivePassageCard(
            passage: p,
            under: !last && identical(p, section.passages.last) ? 0 : 14,
            onOpenInContext: () => onOpenInContext(p),
            onOpenSource: () => onOpenSource(p.documentId),
          ),
      ],
    );
  }
}

/// A placed passage. The kit's §5.2 anatomy — meta row, serif quote, action bar
/// behind a rule — with the search screen's meta row rather than §5.2's
/// page-ref, as a result row ([SearchResultD]) has its own: a passage here is identified
/// by which source it came from and how well it matched.
///
/// The quote is the stored `html`, rendered as-is. It was sanitized at ingest
/// (INV-11) — the same trust basis the reader and the daily letter render on —
/// and `html` is null only on a chunk written before html existed, where `text`
/// is the whole passage.
class _CohesivePassageCard extends StatefulWidget {
  final CohesivePassage passage;
  final double under;
  final VoidCallback onOpenInContext;
  final VoidCallback onOpenSource;

  const _CohesivePassageCard({
    required this.passage,
    required this.under,
    required this.onOpenInContext,
    required this.onOpenSource,
  });

  @override
  State<_CohesivePassageCard> createState() => _CohesivePassageCardState();
}

class _CohesivePassageCardState extends State<_CohesivePassageCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final p = widget.passage;
    final html = (p.html ?? '').trim();

    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Container(
        margin: EdgeInsets.only(bottom: widget.under),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 22),
        decoration: BoxDecoration(
          color: t.surface,
          borderRadius: AppRadius.mdR,
          border: Border.all(color: t.border),
          boxShadow: _hover ? AppShadows.s1 : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                // The source as its object (§33 Cover lead at 22, ADR-306),
                // read from the DOCUMENT's type, falling back to the passage's
                // `source_type` — the same pair the reference passes.
                KitCoverLead(
                  id: p.documentId,
                  type: p.document.type == 'unknown'
                      ? p.sourceType
                      : p.document.type,
                  size: KitCoverLeadSize.small,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    p.document.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    // `.cohesive-passage .pmeta .srctitle`
                    style: KitText.title(context,
                        role: SerifRole.name, fontSize: 14, height: 24 / 14),
                  ),
                ),
                const SizedBox(width: 10),
                // A measured figure (the blended score the server ranked on)
                // — the same slot the passages mode gives it, and the same §16 explainer behind it (4.44.0, ADR-082). Both
                // surfaces carry ONE explainer; what differs is only the
                // element it hangs on.
                SearchScoreAnchor(
                  score: p.score,
                  cosine: p.cosine,
                  sourcePriority: p.sourcePriority,
                  sourcePrioritySet: p.sourcePrioritySet,
                  favorite: p.favorite,
                  child: Text(p.score.toStringAsFixed(2),
                      style: KitText.count(context)),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (html.isEmpty)
              // `text` is the representation `[Image: …]` lives in, so the
              // no-html branch draws its markers as §17.2 rather than as the
              // reader's own sentence.
              // `.passage .quote` — serif 18/30 (F-75 (1); was 17/28).
              KitMarkedText(p.text,
                  style: KitText.bodyReading(context,
                      fontSize: 18, height: 30))
            else
              // `.passage .quote` 18 — the browser's auto optical size.
              AppTheme.htmlSerif(t, child: Html(
                // Annotated for §17 as every read-only chunk is (web
                // `renderChunkHtml`): unannotated, `[Image: …]` read as the
                // reader's own sentence.
                data: markSanitizedHtml(html),
                extensions: [
                  ...AppTheme.htmlExtensions,
                  kitMarkInHtml(context, size: 18),
                ],
                style: {
                  ...AppTheme.htmlStyles(
                    t,
                    // The same quote in its stored html: the reading serif,
                    // which this branch never named, so html set in the UI
                    // sans while the plain branch was serif (F-75 (2)).
                    body: Style(
                      margin: Margins.zero,
                      fontFamily: AppTheme.fontSerif,
                      fontSize: FontSize(18),
                      lineHeight: LineHeight(30 / 18),
                      color: t.fg,
                    ),
                  ),
                  // `.cohesive-passage .quote p`: nothing around the quote,
                  // 0.6em between its paragraphs.
                  'p': Style(margin: Margins.zero),
                  'p + p': Style(margin: Margins.only(top: 0.6 * 18)),
                },
              )),
            const SizedBox(height: 12),
            Container(height: 1, color: t.rule),
            const SizedBox(height: 10),
            Row(
              children: [
                KitPassageAction.openInContext(onTap: widget.onOpenInContext),
                const SizedBox(width: AppSpacing.s4),
                KitSourceLink(
                  docId: p.documentId,
                  onOpen: widget.onOpenSource,
                  builder: (context, open) => KitPassageAction.openSource(onTap: open),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
