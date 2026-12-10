// Quick notes (5.105.0, ADR-297, INV-46) — the words every surface says about
// a note it has just saved, and the time an entry is headed with. One
// spelling, read by quick add, a shelf's composer and a Notes volume: the
// reference's `shared/notes.js`, word for word (screens/sources.md §Quick add
// · Write a note).
import '../models/tag.dart';

/// The cap `fn_add_note` holds a note to (api/notes.md §The words). Said
/// before sending, so a reader is never told after a wait what the field could
/// see.
const noteMaxChars = 10000;

/// A note as written (data-model §/notes): its words and the shelves it is
/// on, which no copy carries — read once, when an entry's Edit, Shelves or
/// Delete opens.
class NoteRecord {
  final String id;
  final String text;
  final List<String> tagIds;
  final int? createdAt;
  final int? editedAt;

  const NoteRecord({
    required this.id,
    required this.text,
    this.tagIds = const [],
    this.createdAt,
    this.editedAt,
  });

  NoteRecord withTagIds(List<String> ids) => NoteRecord(
      id: id, text: text, tagIds: ids, createdAt: createdAt, editedAt: editedAt);
}

/// What a refused or empty read of a note says (web `NotesPanel` NOT_FOUND):
/// a deleted note is not readable under the owner rule, so the read is
/// refused rather than empty.
const noteNotFound = 'This note was not found. It may have been deleted.';

/// The sentence a field over the cap says, before anything is sent.
const noteOverSentence = 'A note holds at most 10,000 characters. '
    'Add a longer text as a source instead.';

String _andList(List<String> names) {
  if (names.length < 2) return names.join();
  return '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';
}

/// What `fn_add_note` / `fn_update_note` answered, read by the sentence.
class NoteAnswer {
  final String? noteId;
  final List<String> tagIds;
  final List<String> chosenTagIds;
  final List<String> classifiedTagIds;
  final String? classification;
  final String? classificationError;
  final List<String> volumeDocumentIds;

  const NoteAnswer({
    this.noteId,
    this.tagIds = const [],
    this.chosenTagIds = const [],
    this.classifiedTagIds = const [],
    this.classification,
    this.classificationError,
    this.volumeDocumentIds = const [],
  });

  static List<String> _ids(Object? v) =>
      v is List ? [for (final e in v) if (e is String) e] : const [];

  factory NoteAnswer.fromJson(Map<String, dynamic>? j) {
    final d = j ?? const <String, dynamic>{};
    final volumes = d['volumes'];
    return NoteAnswer(
      noteId: d['noteId'] as String?,
      tagIds: _ids(d['tagIds']),
      chosenTagIds: _ids(d['chosenTagIds']),
      classifiedTagIds: _ids(d['classifiedTagIds']),
      classification: d['classification'] as String?,
      classificationError: d['classificationError'] as String?,
      volumeDocumentIds: volumes is List
          ? [
              for (final v in volumes)
                if (v is Map && v['documentId'] is String) v['documentId'] as String,
            ]
          : const [],
    );
  }
}

/// Where the answer says the note went, in one sentence. `classification` is
/// the server's statement of what the classifier did; it is read, never
/// inferred from an empty list — a failed classifier and one that found no
/// fit both leave `classifiedTagIds` empty (INV-46).
String noteFiledSentence(NoteAnswer res, List<Tag> shelves) {
  final byId = {for (final s in shelves) s.id: s};
  String title(String id) {
    final t = byId[id]?.title;
    return t == null || t.isEmpty ? 'a shelf' : t;
  }

  final on = res.tagIds;
  final chosen = res.chosenTagIds.toSet();
  final added = [
    for (final id in res.classifiedTagIds)
      if (on.contains(id) && !chosen.contains(id)) id,
  ];
  final err = res.classificationError;
  final why = res.classification == 'unavailable' && err != null && err.isNotEmpty
      ? ' $err'
      : '';

  if (on.isEmpty) {
    if (res.classification == 'classified') {
      return 'Saved in Unshelved notes — none of your shelves fit it.';
    }
    if (res.classification == 'no_shelves') {
      return 'Saved in Unshelved notes. Make a shelf, and notes about it are filed there.';
    }
    return 'Saved in Unshelved notes.$why';
  }
  final kept = [for (final id in on) if (chosen.contains(id)) id];
  if (kept.isNotEmpty && added.isNotEmpty) {
    return 'Filed on ${_andList(kept.map(title).toList())} — NoteLetter added '
        '${_andList(added.map(title).toList())}.$why';
  }
  return 'Filed on ${_andList(on.map(title).toList())}.$why';
}

/// An entry's head: when the note was written, to the minute (kit §47). The
/// year only when it is not this one — `Wed, Dec 9 · 3:42 PM`, the
/// reference's `en-US` `toLocaleDateString`/`toLocaleTimeString`.
String noteTime(int? ms, {DateTime? now}) {
  if (ms == null) return '';
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  final sameYear = d.year == (now ?? DateTime.now()).year;
  final day = '${days[d.weekday - 1]}, ${months[d.month - 1]} ${d.day}'
      '${sameYear ? '' : ', ${d.year}'}';
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final m = d.minute.toString().padLeft(2, '0');
  return '$day · $h:$m ${d.hour < 12 ? 'AM' : 'PM'}';
}

/// §18's body for *Delete this note?* (web `NoteEntry`): what is lost — the
/// note on every shelf it is on, and from search, Ask and the letter — and
/// what is not. [names] are the shelves the last read of the note said.
String noteDeleteBody(List<String> names) {
  final off = names.length > 1
      ? 'It comes off all ${names.length} shelves it is filed on — '
          '${_andList(names)} — '
      : names.length == 1
          ? 'It comes off ${names.single}, '
          : 'It comes out of Unshelved notes, ';
  return '${off}and out of search, Ask and your next letters.\n\n'
      'Letters you have already received keep it, and your shelves stay as '
      'they are.';
}

/// The line beside an entry's shelves (web `.note-entry-shelves-note`).
String noteShelvesSentence(int on) => on > 0
    ? 'A note on no shelf is kept in Unshelved notes.'
    : 'On no shelf — it is in Unshelved notes.';

/// The line under an entry being edited (web `.note-entry-edit-note`).
String noteEditSentence(bool tooLong) => tooLong
    ? 'A note holds at most 10,000 characters.'
    : 'Saved on every shelf this note is filed on.';
