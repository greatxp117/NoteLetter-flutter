/// Effective shelves for a chunk (contract 2.35.0, ADR-034; 5.115.0, ADR-310).
///
/// A chunk INHERITS its document's shelves, and the ones its own words stand
/// out for (`auto_tag_ids`, written only by the backend). `tag_overrides`
/// records only the reader's explicit deviations, and the effective list is
/// computed AT READ — storing it would go stale the moment the document's
/// shelves change.
///
/// Pure so it can be asserted directly; the chips that render it cannot be.
library;

/// `((documentTagIds ∪ autoTagIds) - removed) + added`, order-stable: the
/// document's own ordering, then the passage's own shelves, then additions.
///
/// A **stored** id that later dangles — its tag deleted, or the document's
/// shelves changed underneath it — is INERT rather than an error. Strictness
/// is for write time only, which is what stops a background shelf change from
/// making a reader's save start failing.
List<String> effectiveChunkShelves(
  List<String> documentTagIds,
  Map<String, dynamic>? overrides, {
  List<String> autoTagIds = const [],
}) {
  final added = ((overrides?['added'] as List?) ?? const []).cast<String>();
  final removed = ((overrides?['removed'] as List?) ?? const []).cast<String>();
  final out = <String>[];
  for (final id in [...documentTagIds, ...autoTagIds]) {
    if (!removed.contains(id) && !out.contains(id)) out.add(id);
  }
  for (final id in added) {
    if (!out.contains(id)) out.add(id);
  }
  return out;
}

/// Whether a shelf on a chunk came from the document or the passage's own
/// words (inherited) or was added by the reader. Drives the quiet/solid chip
/// distinction: user intent and an algorithm's guess must not look the same.
bool isInheritedShelf(String tagId, List<String> documentTagIds,
        [List<String> autoTagIds = const []]) =>
    documentTagIds.contains(tagId) || autoTagIds.contains(tagId);

/// The override entry for one chunk, in the wire shape. Both lists empty means
/// "clear it" — pure inheritance is the ABSENCE of the field, not an empty one.
Map<String, dynamic> chunkOverrideEntry({
  required String chunkId,
  required List<String> added,
  required List<String> removed,
}) =>
    {
      'chunkId': chunkId,
      'addedTagIds': added,
      'removedTagIds': removed,
    };
