import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';

import '../../models/scripture_lookup.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_shadows.dart';
import '../../theme/tokens.dart';
import '../../widgets/kit/kit.dart';

/// **Verse search** (`spec/screens/search.md`, `spec/api/scripture.md`;
/// 2.28.0 / 4.9.0, ADR-027 §2 + ADR-045) — a citation read verse by verse,
/// with the passages from the reader's own library that answer it.
///
/// The shape of the answer is the **server's** to decide, not this widget's.
/// [ScriptureLookup.granularity] says whether each verse was its own query or
/// the whole citation was one; rendering per-verse passages for a
/// passage-granularity answer would pin a match to a verse it was never
/// measured against — a fabricated attribution, and one nothing about the
/// screen would look wrong for. So this reads the field; it never infers it.
///
/// The library matches are **one merged list** (4.9.0): the primary citation's
/// and the parallels', in the order the server returned them. Deliberately not
/// re-sorted — the two groups' distances come from different queries and do not
/// share a scale, so a client-side re-rank would present two rankings as one.
/// Every row names what it answered, which is what makes the merge safe rather
/// than a lie.
class ScriptureResults extends StatelessWidget {
  final ScriptureLookup data;
  final void Function(String documentId) onOpenSource;

  const ScriptureResults({
    super.key,
    required this.data,
    required this.onOpenSource,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final withText = data.verses.where((v) => v.text != null).length;
    final edition = data.edition ?? 'Public domain';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Head(data: data, edition: edition),

        // Said once, plainly: these words are not the reader's own edition.
        // Web's margins do not collapse here: 4 under the head, and 4 under
        // this line and the next.
        if (withText > 0) ...[
          const SizedBox(height: 16),
          Row(
            children: [
              KitIcon(Icons.book_outlined, size: 13, color: t.fgSubtle),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Verse text is $edition — your own notes and books are '
                  'what’s matched against it.',
                  style: KitText.small(context, color: t.fgSubtle, height: 18),
                ),
              ),
            ],
          ),
        ],

        // Where else scripture tells this (4.9.0, ADR-045). The relation and
        // the label are the BACKEND's — the reason two passages are related is
        // committed data, and a client inventing one would assert something
        // nothing measured.
        if (data.parallels.isNotEmpty) ...[
          const SizedBox(height: 18),
          _Parallels(parallels: data.parallels),
        ],

        // The passage itself, verse by verse. Matches are the merged list
        // below, so nothing hangs under a verse.
        const SizedBox(height: 4),
        for (final v in data.verses) _Verse(verse: v),

        if (data.results.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(top: 26, bottom: 14),
            child: Semantics(
              header: true,
              child: Text(
                'From your library · ${data.found + data.parallelFound} matched'
                '${data.parallels.isNotEmpty ? ' · including the parallel passages' : ''}',
                style: KitText.label(context),
              ),
            ),
          ),
          for (final p in data.results)
            _PassageCard(passage: p, onOpenSource: onOpenSource),
        ],

        if (data.results.isEmpty) ...[
          const SizedBox(height: 20),
          Text(
            data.parallels.isNotEmpty
                ? 'Nothing on your shelves answers this passage yet, or the '
                      'places it’s told again.'
                : 'Nothing on your shelves answers this passage yet.',
            style: KitText.ui(context, color: t.fgSubtle, height: 20),
          ),
        ],
      ],
    );
  }
}

/// The reference, its measured counts, and the edition the verse text came
/// from — closed by a `--border-strong` rule.
class _Head extends StatelessWidget {
  final ScriptureLookup data;
  final String edition;

  const _Head({required this.data, required this.edition});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final n = data.verses.length;
    return Container(
      padding: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: t.borderStrong)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  data.reference,
                  style:
                      // `.sc-ref`
                      KitText.title(context, role: SerifRole.display, fontSize: 30, height: 1.05),
                ),
                const SizedBox(height: 7),
                Text(
                  '$n ${n == 1 ? 'verse' : 'verses'} · ${data.found} '
                  '${data.found == 1 ? 'passage' : 'passages'} in your library'
                  '${data.perVerse ? '' : ' · matched across the whole passage'}',
                  style: KitText.ui(context, color: t.fgMuted, height: 24),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          // The edition NoteLetter searches with — named, so a reader can see
          // whose words these are (ADR-030).
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(
              borderRadius: AppRadius.xsR,
              border: Border.all(color: t.borderStrong),
            ),
            child: Text(
              edition,
              // `.sc-trans`
              style: KitText.labelSmall(context),
            ),
          ),
        ],
      ),
    );
  }
}

class _Parallels extends StatelessWidget {
  final List<ScriptureParallel> parallels;

  const _Parallels({required this.parallels});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          (parallels.first.relation ?? 'Also told in'),
          // `.sc-par-rel`
          style: KitText.labelSmall(context, color: Tokens.of(context).fgSubtle),
        ),
        for (final p in parallels)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
            decoration: BoxDecoration(
              color: t.hover,
              borderRadius: AppRadius.xsR,
              border: Border.all(color: t.border),
            ),
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: p.reference),
                  if (p.label != null)
                    TextSpan(
                      text: ' · ${p.label}',
                      // kit-ok: span emphasis inside a kit role, not a type of its own
                      style: TextStyle(
                        fontStyle: FontStyle.italic,
                        color: t.fg.withValues(alpha: 0.75),
                      ),
                    ),
                ],
              ),
              // `.sc-par-chip`
              style: KitText.chipLabel(context, color: t.fg)
                  .copyWith(height: 24 / 12.5),
            ),
          ),
      ],
    );
  }
}

/// One verse: its number, small and quiet, on the first line of its text — or,
/// where the shipped edition does not carry it, of a line saying so. **An
/// absence is stated, never omitted.**
class _Verse extends StatelessWidget {
  final ScriptureVerse verse;

  const _Verse({required this.verse});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final has = verse.text != null;
    // `.sc-verse.bare .sc-vtext` / `.sc-vtext.none`
    final style = has
        ? KitText.bodyReading(context,
            fontSize: 15, height: 24, color: t.fgMuted)
        : KitText.bodyReading(context,
            fontSize: 14, height: 24, color: t.fgSubtle);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 13),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: t.rule)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          SizedBox(
            width: 30,
            child: Text(
              '${verse.verse}',
              textAlign: TextAlign.right,
              // `.sc-vno`
              style: KitText.count(context, height: 2),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _Measured(
              68,
              style: style,
              child: Text(
                verse.text ??
                    'This verse isn’t in the edition NoteLetter '
                        'carries.',
                style: style,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One row of the merged list.
///
/// [ScripturePassage.matchedReference] is **mandatory on every row and drawn
/// on every row**: the list holds the primary citation's matches and the
/// parallels' together, so without it a Luke passage reads as though it
/// answered a Matthew query — the fabricated attribution ADR-045 made data
/// precisely so that a rendering convention could not lose it.
class _PassageCard extends StatelessWidget {
  final ScripturePassage passage;
  final void Function(String documentId) onOpenSource;

  const _PassageCard({required this.passage, required this.onOpenSource});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final p = passage;
    // The endpoint sends a match's text and not what it is from; the library
    // held for the covers has its name and its type.
    final held = KitHeldDocs.of(context)?[p.documentId];
    final heldTitle = held?.title ?? '';
    // `.sc-p-t`
    final quote = KitText.bodyReading(context,
        fontSize: 15, height: 25, color: t.fgLede);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: AppRadius.mdR,
        boxShadow: AppShadows.s1,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              KitCoverLead(
                id: p.documentId,
                type: held?.type ?? '',
                size: KitCoverLeadSize.small,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  p.title ?? (heldTitle.isEmpty ? 'Untitled' : heldTitle),
                  style: KitText.ui(context,
                      color: t.fg, weight: FontWeight.w600, height: 24),
                ),
              ),
              const SizedBox(width: 10),
              if (p.documentId.isNotEmpty)
                KitSourceLink(
                  docId: p.documentId,
                  onOpen: () => onOpenSource(p.documentId),
                  builder: (context, open) => KitPassageAction.openSource(onTap: open),
                ),
            ],
          ),
          if (p.matchedReference != null) ...[
            const SizedBox(height: 6),
            Text.rich(
              TextSpan(
                children: [
                  const TextSpan(text: 'matched '),
                  TextSpan(
                    text: p.matchedReference!,
                    // kit-ok: span emphasis inside a kit role, not a type of its own
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: t.fgMuted,
                    ),
                  ),
                  if (p.isParallel && p.parallelLabel != null)
                    TextSpan(text: ' · ${p.parallelLabel}'),
                ],
              ),
              // `.sc-prov`
              style: KitText.count(context, height: 2),
            ),
          ],
          SizedBox(height: p.matchedReference != null ? 7 : 8),
          // `text` is the representation `[Image: …]` lives in, so a marker
          // here draws as §17.2 rather than as one of the reader's sentences.
          _Measured(62, style: quote, child: KitMarkedText(p.text, style: quote)),
        ],
      ),
    );
  }
}

/// [child] on lines of at most [ch] characters of [style], at the start of
/// what holds it.
class _Measured extends StatelessWidget {
  final int ch;
  final TextStyle style;
  final Widget child;

  const _Measured(this.ch, {required this.style, required this.child});

  @override
  Widget build(BuildContext context) => Align(
        alignment: AlignmentDirectional.topStart,
        heightFactor: 1,
        child: ConstrainedBox(
          constraints:
              BoxConstraints(maxWidth: ch * KitText.ch(context, style)),
          child: child,
        ),
      );
}
