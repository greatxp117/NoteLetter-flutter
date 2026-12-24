// Quick notes (5.105.0, ADR-297, INV-46; F-220) — the rules this client reads
// a note and a Notes volume by, held to the reference's words
// (web `shared/notes.js`, `pages/reader/NotesPanel.jsx`, `ReaderView.jsx`).
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/models/chunk.dart';
import 'package:flutter_app/models/document.dart';
import 'package:flutter_app/models/tag.dart';
import 'package:flutter_app/pages/reader_page.dart'
    show notesLedger, notesVolumeShelfSentence, readerContentsItems,
        readerSectionIds;
import 'package:flutter_app/shared/notes.dart';

Tag _shelf(String id, String title) => Tag.fromJson(id, {
      'user_id': 'u1',
      'title': title,
    });

Document _volume({String? tagId, Map<String, dynamic> extra = const {}}) =>
    Document.fromJson('notes_${tagId ?? 'unshelved'}', {
      'user_id': 'u1',
      'title': 'Birds — Notes',
      'type': 'notes',
      'status': 'complete',
      'notes_volume': {'tag_id': tagId},
      ...extra,
    });

void main() {
  group('the models read a volume and a note\'s copy', () {
    test('notes_volume: the shelf, or none for Unshelved notes', () {
      final v = _volume(tagId: 'b');
      expect(v.isNotesVolume, isTrue);
      expect(v.notesVolumeTagId, 'b');
      final u = _volume();
      expect(u.isNotesVolume, isTrue);
      expect(u.notesVolumeTagId, isNull);
      final plain = Document.fromJson('d1', {
        'user_id': 'u1',
        'title': 'A source',
        'type': 'plain',
        'status': 'complete',
      });
      expect(plain.isNotesVolume, isFalse);
      expect(plain.notesVolumeTagId, isNull);
    });

    test('a passage carries the note it is a copy of', () {
      final c = Chunk.fromJson({
        'chunk_id': 'c1',
        'document_id': 'notes_b',
        'chunk_index': 0,
        'text': 'Herons stand still.',
        'source_type': 'notes',
        'note_id': 'note-1',
      });
      expect(c.noteId, 'note-1');
      expect(c.withChunkRead().noteId, 'note-1',
          reason: 'a read keeps which note it is');
      expect(
          Chunk.fromJson({
            'chunk_id': 'c2',
            'document_id': 'd1',
            'chunk_index': 0,
            'text': 'x',
            'source_type': 'pdf',
          }).noteId,
          isNull);
    });
  });

  group('the answer and its sentence (web noteFiledSentence)', () {
    final shelves = [_shelf('a', 'Attention'), _shelf('b', 'Birds')];

    test('chosen and added', () {
      final res = NoteAnswer.fromJson({
        'tagIds': ['a', 'b'],
        'chosenTagIds': ['a'],
        'classifiedTagIds': ['b'],
        'classification': 'classified',
        'volumes': [
          {'documentId': 'notes_a'},
          {'documentId': 'notes_b'},
        ],
      });
      expect(res.volumeDocumentIds, ['notes_a', 'notes_b']);
      expect(noteFiledSentence(res, shelves),
          'Filed on Attention — NoteLetter added Birds.');
    });

    test('no fit, no shelves, and an unavailable classifier say so', () {
      expect(
          noteFiledSentence(
              NoteAnswer.fromJson({'classification': 'classified'}), shelves),
          'Saved in Unshelved notes — none of your shelves fit it.');
      expect(
          noteFiledSentence(
              NoteAnswer.fromJson({'classification': 'no_shelves'}), shelves),
          'Saved in Unshelved notes. Make a shelf, and notes about it are '
          'filed there.');
      expect(
          noteFiledSentence(
              NoteAnswer.fromJson({
                'classification': 'unavailable',
                'classificationError': 'The librarian is away.',
              }),
              shelves),
          'Saved in Unshelved notes. The librarian is away.');
    });
  });

  group('an entry (kit §47)', () {
    test('its time: the year only when it is not this one', () {
      final now = DateTime(2026, 12, 10, 9);
      final ms = DateTime(2026, 12, 9, 15, 42).millisecondsSinceEpoch;
      expect(noteTime(ms, now: now), 'Wed, Dec 9 · 3:42 PM');
      final old = DateTime(2025, 3, 2, 0, 5).millisecondsSinceEpoch;
      expect(noteTime(old, now: now), 'Sun, Mar 2, 2025 · 12:05 AM');
    });

    test('Delete\'s §18 body names what is lost and what is not', () {
      expect(
          noteDeleteBody(['Attention', 'Birds', 'Cooking']),
          'It comes off all 3 shelves it is filed on — Attention, Birds and '
          'Cooking — and out of search, Ask and your next letters.\n\n'
          'Letters you have already received keep it, and your shelves stay '
          'as they are.');
      expect(noteDeleteBody(['Birds']),
          startsWith('It comes off Birds, and out of search'));
      expect(noteDeleteBody([]),
          startsWith('It comes out of Unshelved notes, and out of search'));
    });

    test('Shelves and Edit say where the note is kept', () {
      expect(noteShelvesSentence(2),
          'A note on no shelf is kept in Unshelved notes.');
      expect(noteShelvesSentence(0), 'On no shelf — it is in Unshelved notes.');
      expect(noteEditSentence(false),
          'Saved on every shelf this note is filed on.');
      expect(noteEditSentence(true), 'A note holds at most 10,000 characters.');
    });
  });

  group('the reader on a Notes volume (reader.md §A Notes volume)', () {
    test('its sections: Notes first, no Summary, Manuscript or Original', () {
      final v = _volume(tagId: 'b');
      const want = ['notes', 'echoes', 'speedread', 'listen', 'history'];
      expect(readerSectionIds(v), want);
      expect(readerSectionIds(v, aiOn: false), want,
          reason: 'a volume has no summary either way');
      expect([for (final i in readerContentsItems(v)) i.id], want);
      expect(readerContentsItems(v).first.label, 'Notes');
    });

    test('its catalogue card is its notes\', with no reading coverage', () {
      final v = _volume(tagId: 'b', extra: {'word_count': 1234, 'view_count': 3});
      Chunk at(int day) => Chunk.fromJson({
            'chunk_id': 'c$day',
            'document_id': v.id,
            'chunk_index': day,
            'text': 'x',
            'source_type': 'notes',
            'created_at': DateTime(2026, 12, day).millisecondsSinceEpoch,
          });
      final rows = notesLedger(v, [at(1), at(9)]);
      expect([for (final r in rows) r.term],
          ['Notes', 'Words', 'First', 'Latest', 'Views']);
      expect(rows[0].value, '2');
      expect(rows[1].value, '1,234');
      expect(rows[2].value, isNot('—'));
      expect(rows[4].value, '3');
      expect([for (final r in notesLedger(_volume(), const [])) r.value],
          ['0', '—', '—', '—', '0']);
    });

    test('The volume\'s shelf is fixed, said as a sentence', () {
      final shelves = [_shelf('b', 'Birds')];
      expect(notesVolumeShelfSentence(_volume(tagId: 'b'), shelves),
          'Birds. A note moves from its own Shelves, in Notes.');
      expect(notesVolumeShelfSentence(_volume(), shelves),
          'None — these notes are on no shelf. A note moves from its own '
          'Shelves, in Notes.');
      expect(notesVolumeShelfSentence(_volume(tagId: 'gone'), shelves),
          'Its shelf. A note moves from its own Shelves, in Notes.');
    });
  });
}
