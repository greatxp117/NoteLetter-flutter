import 'package:flutter/material.dart';

import '../../models/document.dart';
import '../../shared/cloud_providers.dart';
import '../../shared/sync_state.dart';
import '../../state/integrations_read.dart';
import '../../theme/app_shadows.dart';
import '../../theme/tokens.dart';
import 'kit_icon.dart';
import 'kit_text.dart';

/// Where a §53 mark is drawn — web `SyncMark`'s `size`.
enum KitSyncMarkSize {
  /// After a register row's title (§32): the glyph at 14.
  row(14),

  /// A seal on a Grid cover's lower right (§33), the glyph at 12 on a 22
  /// disc of `--surface`.
  cover(12),

  /// The reader's catalog card and the Original bar: the glyph at 13.
  figure(13);

  const KitSyncMarkSize(this.glyph);
  final double glyph;
}

/// Component kit §53 — the sync mark (5.118.0, ADR-311; web
/// `kit/d/SyncMark.jsx`). A source that came from a connected service says so
/// wherever a listing names it, and says whether it stays in sync: a sage turn
/// for kept in sync, an ochre turn for a sync that is paused, and a quiet
/// cloud for a source only brought in from the service (or whose sync is not
/// known yet — the mark never claims a sync it has not read). Its words are
/// its tooltip and its accessible name; the reader says them in full.
///
/// The state is read from the document AND the integrations
/// ([syncStateOf], [IntegrationsRead]); a source with no
/// `source_integration` draws nothing. The colour sits on the glyph, never on
/// words, so the contrast gate reads it as a glyph's.
class KitSyncMark extends StatelessWidget {
  final Document doc;
  final KitSyncMarkSize size;

  /// The integrations read; [IntegrationsRead.instance] when null (a test
  /// hands its own).
  final IntegrationsRead? read;

  const KitSyncMark({
    super.key,
    required this.doc,
    this.size = KitSyncMarkSize.row,
    this.read,
  });

  @override
  Widget build(BuildContext context) {
    if (!kitFromService(doc)) return const SizedBox.shrink();
    final r = read ?? IntegrationsRead.instance;
    return ListenableBuilder(
      listenable: r,
      builder: (context, _) {
        r.want();
        final s = syncStateOf(doc, r.list);
        if (s == null) return const SizedBox.shrink();
        final t = Tokens.of(context);
        final label = syncLabel(s)!;
        final color = switch (s.state) {
          KitSync.synced => t.positive,
          KitSync.paused => t.warning,
          KitSync.from => t.fgSubtle,
        };
        Widget glyph = KitIcon(
          s.state == KitSync.from ? Icons.cloud_outlined : Icons.sync_rounded,
          size: size.glyph,
          color: color,
        );
        if (size == KitSyncMarkSize.cover) {
          // `.sync-cover`: a 22 disc of the page's surface, a hairline
          // `--border` and `--shadow-1`, so it reads on any cloth.
          glyph = Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: t.surface,
              shape: BoxShape.circle,
              border: Border.all(color: t.border),
              boxShadow: AppShadows.s1,
            ),
            child: glyph,
          );
        }
        return Semantics(
          image: true,
          label: label,
          excludeSemantics: true,
          child: Tooltip(
            message: label,
            child: KeyedSubtree(
              key: ValueKey('sync-mark-${s.state.name}'),
              child: glyph,
            ),
          ),
        );
      },
    );
  }
}

/// Whether [doc] came from a connected service (it carries
/// `source_integration.provider`), so a §53 mark is drawn for it at all.
bool kitFromService(Document doc) {
  final p = doc.sourceIntegration?['provider'];
  return p is String && p.isNotEmpty;
}

/// The mark's words for a label whose visible mark is hidden (a Grid cover):
/// ` — Kept in sync with Google Drive`, or '' for a source from nowhere. Web
/// `SyncWords`. Call inside a [ListenableBuilder] on the read, so the words
/// follow the answer.
String kitSyncWords(Document doc, {IntegrationsRead? read}) {
  if (!kitFromService(doc)) return '';
  final r = read ?? IntegrationsRead.instance;
  r.want();
  final label = syncLabel(syncStateOf(doc, r.list));
  return label == null ? '' : ' — $label';
}

/// The reader's catalog card figure for a source from a connected service
/// (reader.md §Composition; web `SyncFigureValue`): §53's mark and its state
/// in a word — *In sync* · *Held by your edits* · *Sync paused* · *Imported* ·
/// *Disconnected*, or the dash while the connected services are not read. In
/// the figure's own type role (the ledger's [DefaultTextStyle]); gap 7.
class KitSyncFigure extends StatelessWidget {
  final Document doc;

  /// A passage of this source carries the reader's edits.
  final bool edited;
  final IntegrationsRead? read;

  const KitSyncFigure(
      {super.key, required this.doc, this.edited = false, this.read});

  @override
  Widget build(BuildContext context) {
    final r = read ?? IntegrationsRead.instance;
    return ListenableBuilder(
      listenable: r,
      builder: (context, _) {
        r.want();
        final word = syncFigure(syncStateOf(doc, r.list), edited: edited);
        if (word == null) return const SizedBox.shrink();
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            KitSyncMark(doc: doc, size: KitSyncMarkSize.figure, read: r),
            const SizedBox(width: 7),
            Text(word),
          ],
        );
      },
    );
  }
}

/// The catalog card's row for [doc], named for its service (*Google Drive*),
/// or null for a source from nowhere (web `syncFigureRow`).
({String term, String provider})? kitSyncFigureTerm(Document doc) {
  final p = doc.sourceIntegration?['provider'];
  if (p is! String || p.isEmpty) return null;
  return (term: cloudProviders[p]?.name ?? 'Service', provider: p);
}

/// The Original bar's provenance line (reader.md §Source freshness; web
/// `.ufs-sync`): §53's mark, then the sentence that says whether the source
/// stays in sync — in web's `.panel-note`, the italic serif 15/23 at
/// `--fg-lede` (opsz 18), the mark 2 down and 7 before the words. Until
/// 5.118.0 this line was the UI sans here, a standfirst in the body face.
/// Follows the integrations read.
class KitSyncSentence extends StatelessWidget {
  final Document doc;

  /// A passage of this source carries the reader's edits.
  final bool edited;
  final IntegrationsRead? read;

  const KitSyncSentence(
      {super.key, required this.doc, this.edited = false, this.read});

  @override
  Widget build(BuildContext context) {
    final r = read ?? IntegrationsRead.instance;
    return ListenableBuilder(
      listenable: r,
      builder: (context, _) {
        r.want();
        final sentence =
            syncSentence(syncStateOf(doc, r.list), edited: edited);
        if (sentence == null) return const SizedBox.shrink();
        return Text.rich(
          TextSpan(children: [
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Padding(
                padding: const EdgeInsets.only(right: 7, top: 2),
                child: KitSyncMark(
                    doc: doc, size: KitSyncMarkSize.figure, read: r),
              ),
            ),
            TextSpan(text: sentence),
          ]),
          style: KitText.lede(context, fontSize: 15, height: 23, opsz: 18),
        );
      },
    );
  }
}

