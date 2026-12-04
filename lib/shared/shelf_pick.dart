/// §20.1 Shelf picker — the matching rules (contract 4.104.0, ADR-137).
///
/// Mirrors the reference's `NoteLetter-web/src/shared/shelfPick.js`; the rules
/// are normative in `component-kit.md` §20.1 §Matching, so every client ranks
/// alike. Pure, so they are asserted rather than eyeballed
/// (`test/kit/shelf_picker_test.dart`).
library;

import '../models/document.dart';
import '../models/tag.dart';

/// Latin-script letters with their diacritics removed. Dart has no NFD, so the
/// fold is a table — the letters a shelf title in this app is written with.
/// A character not in it folds to itself, lower-cased: the rule degrades to
/// "case-insensitive", never to "no match".
const Map<String, String> _plain = {
  'à': 'a', 'á': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', 'å': 'a', 'ā': 'a',
  'ç': 'c', 'č': 'c', 'ć': 'c',
  'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e', 'ē': 'e', 'ě': 'e',
  'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i', 'ī': 'i',
  'ñ': 'n', 'ń': 'n', 'ň': 'n',
  'ò': 'o', 'ó': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o', 'ō': 'o', 'ø': 'o',
  'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u', 'ū': 'u', 'ů': 'u',
  'ý': 'y', 'ÿ': 'y', 'š': 's', 'ś': 's', 'ž': 'z', 'ź': 'z', 'ż': 'z',
  'ř': 'r', 'ď': 'd', 'ť': 't', 'ł': 'l', 'ß': 'ss', 'æ': 'ae', 'œ': 'oe',
};

/// A title folded for matching, with `map[i]` the index in the ORIGINAL title
/// of folded character i — one character at a time, so a highlight drawn from
/// a folded match lands on the characters the reader typed against ("ß" folds
/// to two characters that both map to the one they came from).
class Folded {
  final String text;
  final List<int> map;
  const Folded(this.text, this.map);
}

Folded fold(String s) {
  final out = StringBuffer();
  final map = <int>[];
  var at = 0;
  for (final rune in s.runes) {
    final c = String.fromCharCode(rune);
    final lower = c.toLowerCase();
    final f = _plain[lower] ?? lower;
    for (var k = 0; k < f.length; k++) {
      out.write(f[k]);
      map.add(at);
    }
    at += c.length;
  }
  map.add(at);
  return Folded(out.toString(), map);
}

String foldQuery(String q) => fold(q.trim()).text;

/// Where a query matched a title: [rank] 0 — the title starts with it; 1 — a
/// word in it does; 2 — it is anywhere inside. [start]/[end] index the
/// ORIGINAL title; an empty query matches at rank 0 with no run.
class ShelfMatch {
  final int rank;
  final int start;
  final int end;
  const ShelfMatch(this.rank, this.start, this.end);
}

final _wordChar = RegExp(r'[\p{L}\p{N}]', unicode: true);

ShelfMatch? matchShelf(String title, String q) {
  final needle = foldQuery(q);
  if (needle.isEmpty) return const ShelfMatch(0, 0, 0);
  final f = fold(title);
  final any = f.text.indexOf(needle);
  if (any == -1) return null;
  // The first occurrence that begins a word is the one to rank and draw.
  var word = -1;
  for (var p = any; p != -1; p = f.text.indexOf(needle, p + 1)) {
    if (p == 0 || !_wordChar.hasMatch(f.text[p - 1])) {
      word = p;
      break;
    }
  }
  final at = word == -1 ? any : word;
  final rank = word == 0 ? 0 : (word > 0 ? 1 : 2);
  return ShelfMatch(rank, f.map[at], f.map[at + needle.length]);
}

class PickRow {
  final Tag shelf;
  final ShelfMatch match;
  const PickRow(this.shelf, this.match);
}

/// The rows the picker lists: the shelves the item does not carry, filtered
/// and ranked. Equal ranks keep the order they arrived in — the tags
/// subscription's, the rail's — so the list never reshuffles among equals.
List<PickRow> pickRows(List<Tag> addable, String q) {
  final rows = <(PickRow, int)>[];
  for (var i = 0; i < addable.length; i++) {
    final m = matchShelf(addable[i].title, q);
    if (m != null) rows.add((PickRow(addable[i], m), i));
  }
  rows.sort((a, b) {
    final r = a.$1.match.rank.compareTo(b.$1.match.rank);
    return r != 0 ? r : a.$2.compareTo(b.$2);
  });
  return [for (final r in rows) r.$1];
}

/// The tags read a §20 host lists from (INV-24, ADR-071; web
/// `shelvesRead.js`'s `shelvesReadState`): every §20.1 sentence is a claim
/// about the reader's shelves, so none is made before the read has ANSWERED.
enum ShelvesRead { answered, loading, failed }

/// The one line every §20 host draws for a refused tags read (§14.2 in the
/// host's slot), after §14.3's [detail] — a subscription has no envelope of
/// ours (web `shelvesReadLine`, F-196).
String shelvesReadLine(String detail) =>
    'Your shelves could not be read — $detail';

/// The two reads a library screen stands on (F-206).
enum LibraryRead { documents, shelves }

/// Which read a library screen's failure is (kit §14.3, *the naming line
/// names the read that was refused*; web `refusedRead`, F-206). Home, the
/// Library, the Shelves index, a shelf's page and the map stand on the
/// documents read and the shelves read, and each drew the documents read's
/// sentence for either — so with the shelves read alone refused the Library
/// said *Your sources could not be read* of sources it had just read.
///
/// Web tells the two apart by comparing one error object with the shelves
/// context's; this client holds the two streams' errors apart, so the rule
/// reads them directly: the documents read is named whenever it was refused,
/// the shelves read only when it alone was.
LibraryRead? refusedRead(String? docsError, String? tagsError) =>
    docsError != null
        ? LibraryRead.documents
        : tagsError != null
            ? LibraryRead.shelves
            : null;

/// §14.2's line for it (web `libraryReadLine`): the screen's own
/// [documentsSentence] for the documents read, §20's [shelvesReadLine] for the
/// shelves read; null when neither was refused.
String? libraryReadLine(
        String? docsError, String? tagsError, String documentsSentence) =>
    switch (refusedRead(docsError, tagsError)) {
      LibraryRead.documents => '$documentsSentence — $docsError',
      LibraryRead.shelves => shelvesReadLine(tagsError!),
      null => null,
    };

/// §14.1's naming line for it (web `libraryReadSentence`); the block draws
/// §14.3's detail itself.
String? libraryReadSentence(
        String? docsError, String? tagsError, String documentsSentence) =>
    switch (refusedRead(docsError, tagsError)) {
      LibraryRead.documents => documentsSentence,
      LibraryRead.shelves => 'Your shelves could not be read.',
      null => null,
    };

/// The word for a source's shelf when the read holds none of its own (web
/// `noShelfWord`, F-201). The DOCUMENT says whether it is shelved; the tags
/// read only NAMES the shelf. So with that read [refused], a source carrying
/// shelves is not *Unshelved* — its shelf is a dash, like any figure nobody
/// read (INV-24). Every surface that names a source's shelf says it through
/// here: the reader's folio, identity and loading masthead, §35's tag (so
/// §32's row and an import row), and the covers' captions.
String noShelfWord(Document? doc, bool refused) =>
    refused && (doc?.tagIds.isNotEmpty ?? false) ? '—' : 'Unshelved';

/// What the create row offers and what an empty list says.
///
/// [createName] is the name *Create "…"* offers, `''` for *New shelf…*, or
/// null for no create row (a refused read: a name cannot be checked against
/// shelves nobody could read); [empty] is the sentence for an empty list, or
/// null when rows exist or the read has not answered. A query that exactly
/// names a shelf (folded) never offers a second one: on the item the list
/// says so; off it, that shelf is the first row already.
class PickState {
  final String? createName;
  final String? empty;
  const PickState(this.createName, this.empty);
}

PickState pickState({
  required List<Tag> onItem,
  required List<Tag> addable,
  required String q,
  required List<PickRow> rows,
  ShelvesRead read = ShelvesRead.answered,
}) {
  // Refused (F-196, web 97b4b85): no sentence and no create row — the host
  // draws §14's line where the sentence would be.
  if (read == ShelvesRead.failed) return const PickState(null, null);
  final name = q.trim();
  final needle = foldQuery(name);
  Tag? here;
  if (needle.isNotEmpty) {
    for (final s in onItem) {
      if (foldQuery(s.title) == needle) {
        here = s;
        break;
      }
    }
  }
  final exists = here != null ||
      (needle.isNotEmpty && addable.any((s) => foldQuery(s.title) == needle));
  String? empty;
  if (rows.isEmpty && read == ShelvesRead.answered) {
    if (here != null) {
      empty = '“${here.title}” is already here.';
    } else if (needle.isNotEmpty) {
      empty = 'No shelf matches “$name”.';
    } else if (onItem.isNotEmpty) {
      empty = 'Every shelf is already here.';
    } else {
      empty = 'No shelves yet.';
    }
  }
  return PickState(exists ? '' : name, empty);
}
