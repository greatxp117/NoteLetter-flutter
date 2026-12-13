// A quick note written as a capture (5.114.0, ADR-307; kit §46 rules 2 and 5),
// for the two places this client writes one: §46's composer and Quick add's
// note row. Web `shared/useNoteCapture.js` with `api.js` `captureNote` and
// `subscribeNoteCapture`.
//
// One id per note's words, kept until the write is known to have landed: a
// write can land and its answer be lost, so the same words sent again reuse
// the id, and `Api.captureNote` reads a 403 against `captures/{id}` before its
// fallback. A second id there would be a second note. Once the words have
// landed (or fn_add_note saved them) the next save mints a new one.
//
// The watches stop when the composer goes away ([stopAll], from its
// `dispose`): a refusal that comes after that reaches the reader as its
// `capture_refused` event, and its words stay on the capture.
import 'dart:async';

import '../services/api.dart';
import '../services/firestore_service.dart';
import 'notes.dart';

/// How a save went: [captured], the capture landed and [watch] says where
/// the note went; otherwise the rules refused it and fn_add_note saved it,
/// [res] its 201.
typedef NoteSaved = ({bool captured, String id, NoteAnswer? res});

class NoteCapture {
  NoteCapture({String Function()? mint}) : _mint = mint ?? mintCaptureId;

  final String Function() _mint;

  /// Sent, not known to have landed.
  ({String id, String words})? _held;

  final _watches = <String, _Watch>{};

  /// Write [words] as a note capture on [tagIds]. Resolves once it is saved;
  /// throws when it was not, keeping the id for these words.
  Future<NoteSaved> save(String words, List<String> tagIds) async {
    final id = noteIdFor(_held, words, _mint);
    _held = (id: id, words: words);
    NoteAnswer? res;
    final captured =
        await Api.instance.captureNote(id, words, tagIds: tagIds);
    if (!captured) {
      // A bare 403 says nothing a reader can act on: the endpoint refuses the
      // same note in its own words, or saves it where the rules were the
      // stricter (ADR-292 addendum 1).
      res = NoteAnswer.fromJson(
          await Api.instance.addNote(words, tagIds: tagIds));
    }
    if (_held?.id == id) _held = null;
    return (captured: captured, id: id, res: res);
  }

  /// Watch a landed capture until it is answered, then stop. [onAnswer] is
  /// called once: with the answer, or `(null, err)` when the watch itself
  /// failed (a refusal still reaches the reader as its event).
  void watch(String id,
      void Function(NoteCaptureAnswer? answer, Object? err) onAnswer) {
    if (_watches.containsKey(id)) return;
    final w = _Watch();
    _watches[id] = w;
    void done(NoteCaptureAnswer? a, Object? err) {
      if (w.stopped) return;
      _watches.remove(id);
      onAnswer(a, err);
    }

    w.sub = FirestoreService.instance.subscribeCapture(id).listen((c) {
      if (w.over || c == null) return;
      final status = c['status'];
      if (status == 'refused') {
        w.end();
        done(NoteCaptureAnswer.fromRefused(c), null);
        return;
      }
      if (status != 'filed') return; // pending, or filing
      w.end();
      // Read once, when the capture is filed: these are records of the
      // writing, which a later fn_update_note never changes (api/notes.md).
      final noteId = c['note_id'];
      FirestoreService.instance
          .getNoteAnswer(noteId is String && noteId.isNotEmpty ? noteId : id)
          // Gone (deleted since), or refused for that reason: the note WAS
          // saved, and *Saved.* stays the answer.
          .then<NoteAnswer?>((a) => a, onError: (_) => null)
          .then((a) => done(NoteCaptureAnswer.filed(a), null));
    }, onError: (Object e) {
      if (w.over) return;
      w.end();
      done(null, e);
    });
  }

  /// Stop every watch: nothing more is read, nothing more is said.
  void stopAll() {
    for (final w in _watches.values) {
      w.stopped = true;
      w.end();
    }
    _watches.clear();
  }
}

class _Watch {
  StreamSubscription<Map<String, dynamic>?>? sub;

  /// Answered, failed or stopped: nothing more is read.
  bool over = false;

  /// The caller went away: nothing more is said.
  bool stopped = false;

  void end() {
    over = true;
    sub?.cancel();
  }
}
