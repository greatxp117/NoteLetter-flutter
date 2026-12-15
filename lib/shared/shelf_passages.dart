/// The shelf page's *Passages from other sources* (5.115.0, ADR-310;
/// `screens/library.md` §A shelf; web `shared/passageShelves.js`): every
/// passage whose shelves include this shelf or one below it while its source
/// is on none of them. Pure, so it can be asserted directly.
library;

import 'package:html/parser.dart' as html_parser;

import '../models/chunk.dart';
import '../models/document.dart';
import '../pages/reader/chunk_shelves.dart';
import 'extraction_markers.dart';

/// An echo's excerpt (`api/echoes.md`): at most 240 characters.
const int kPassageExcerptMax = 240;

/// The two queries' `array-contains-any` holds at most this many ids
/// (data-model's client-read summary): a larger subtree is several.
const int kShelfPassageIdsPerQuery = 30;

String _plain(String? text) {
  final stripped = (text ?? '').replaceAll(RegExp(r'<[^>]+>'), ' ');
  final decoded = html_parser.parseFragment(stripped).text ?? stripped;
  return decoded.replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// `[On screen: …]` taken out, unless nothing else would be left.
String _withoutOnScreen(String flat) {
  final pieces = splitMarkers(flat);
  final kept = [
    for (final p in pieces)
      if (!(p.isMark && p.label == 'On screen')) p,
  ];
  if (kept.length == pieces.length) return flat;
  if (!kept.any((p) => !p.isMark && RegExp(r'\w').hasMatch(p.text))) {
    return flat;
  }
  final out =
      kept.map((p) => p.isMark ? '[${p.label}: ${p.body}]' : p.text).join();
  return out
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAllMapped(RegExp(r'\s+([,.;:!?])'), (m) => m[1]!)
      .trim();
}

final _openMarker =
    RegExp(r'\[(?:On screen|Video|Image|Diagram|Notes|Chart):[^\]]*$');

/// The passage's opening as an echo row draws it (kit §43): tags and entities
/// out, `[On screen: …]` out, cut at a word at most 240 characters in, and a
/// marker cut short closed so it still draws as §17.2. Web `passageExcerpt`.
String passageExcerpt(String? text) {
  final flat = _withoutOnScreen(_plain(text));
  if (flat.length <= kPassageExcerptMax) return flat;
  var cut = flat.substring(0, kPassageExcerptMax);
  final space = cut.lastIndexOf(' ');
  if (space > kPassageExcerptMax / 2) cut = cut.substring(0, space);
  final trailing = RegExp(r'[ ,;:—-]+$');
  cut = cut.replaceAll(trailing, '');
  cut = cut.replaceAll(RegExp(r'\s*\[[A-Za-z ]*$'), '').replaceAll(trailing, '');
  return _openMarker.hasMatch(cut) ? '$cut…]' : '$cut…';
}

/// One row of the section: kit §43's echo, opening the reader at the passage.
class ShelfPassageRow {
  final String docId;
  final String chunkId;
  final int chunkIndex;
  final String excerpt;
  final String type;
  final String title;

  const ShelfPassageRow({
    required this.docId,
    required this.chunkId,
    required this.chunkIndex,
    required this.excerpt,
    required this.type,
    required this.title,
  });
}

/// The rows, from what the two queries returned. A passage is drawn when its
/// shelves (`((document.tag_ids ∪ auto_tag_ids) − removed) ∪ added`) meet
/// [subtree] while its source's do not; one whose source is not in
/// [documents] is not drawn. Ordered by source title, then source, then
/// passage order.
List<ShelfPassageRow> passagesFromOtherSources(
  Iterable<Chunk> chunks,
  Iterable<Document> documents,
  Set<String> subtree,
) {
  final docs = {for (final d in documents) d.id: d};
  final seen = <String>{};
  final rows = <ShelfPassageRow>[];
  for (final c in chunks) {
    if (!seen.add(c.chunkId)) continue;
    final doc = docs[c.documentId];
    if (doc == null) continue;
    if (doc.tagIds.any(subtree.contains)) continue;
    final shelves = effectiveChunkShelves(doc.tagIds, c.tagOverrides,
        autoTagIds: c.autoTagIds);
    if (!shelves.any(subtree.contains)) continue;
    rows.add(ShelfPassageRow(
      docId: doc.id,
      chunkId: c.chunkId,
      chunkIndex: c.chunkIndex,
      excerpt: passageExcerpt(c.text),
      type: doc.type,
      title: doc.title,
    ));
  }
  String title(ShelfPassageRow r) =>
      (r.title.isEmpty ? 'Untitled' : r.title).toLowerCase();
  rows.sort((a, b) {
    final t = title(a).compareTo(title(b));
    if (t != 0) return t;
    final d = a.docId.compareTo(b.docId);
    if (d != 0) return d;
    return a.chunkIndex.compareTo(b.chunkIndex);
  });
  return rows;
}

/// The shelf ids in groups the queries can take.
List<List<String>> shelfIdGroups(Iterable<String> ids) {
  final all = ids.toSet().toList();
  return [
    for (var i = 0; i < all.length; i += kShelfPassageIdsPerQuery)
      all.sublist(
          i,
          i + kShelfPassageIdsPerQuery > all.length
              ? all.length
              : i + kShelfPassageIdsPerQuery),
  ];
}
