import 'package:flutter/material.dart';

import '../../services/api.dart';
import '../../services/api_service.dart';
import '../../services/error_text.dart';
import '../../services/firestore_service.dart';
import '../../services/now_playing.dart';
import '../../shared/priority.dart';
import '../../widgets/kit/kit.dart';

/// The passage being heard (screens/letters.md §Listen, 5.123.0, ADR-315; web
/// `pages/letters/HeardPassage.jsx`): under the transport of a playing letter,
/// which passage this is, the source it comes from, and *More from this
/// source* / *Less from this source*.
///
/// Both are the source's own Priority ([priorityChoices]), High and Low,
/// written with the call its page uses, so the two cannot disagree. Pressing
/// the lit one puts the source back to the default. Write before you move: a
/// button lights only once the server has the value.
class LetterHeardPassage extends StatefulWidget {
  const LetterHeardPassage({
    super.key,
    required this.passages,
    required this.time,
  });

  final List<HeardPassage> passages;
  final Duration time;

  @override
  State<LetterHeardPassage> createState() => _LetterHeardPassageState();
}

const _note = 'Sets this source’s priority, in your letters and search.';
const _notes = {
  'high': 'Priority High. It weighs more in your letters and search.',
  'low': 'Priority Low. It weighs less in your letters and search.',
};

/// What stands in for a priority on a source that is not in the library.
const _gone = 'gone';

class _LetterHeardPassageState extends State<LetterHeardPassage> {
  // Every answer is kept under its own source: the next passage may begin
  // while a write for this one is out.
  final Map<String, String> _chosen = {};
  final Map<String, String> _busy = {};
  final Set<String> _asked = {};
  ({String docId, String name, String message})? _failed;

  int get _at => HeardPassage.indexAt(widget.passages, widget.time);
  HeardPassage get _passage => widget.passages[_at < 0 ? 0 : _at];

  @override
  void initState() {
    super.initState();
    _read();
  }

  @override
  void didUpdateWidget(LetterHeardPassage old) {
    super.didUpdateWidget(old);
    _read();
  }

  /// The source's stored priority, once per source.
  Future<void> _read() async {
    final id = _passage.documentId;
    if (id.isEmpty || !_asked.add(id)) return;
    try {
      final doc = await FirestoreService.instance.findOwnDocument(id);
      if (!mounted) return;
      setState(
        () => _chosen.putIfAbsent(
          id,
          () => doc == null ? _gone : priorityChoice(doc),
        ),
      );
    } catch (_) {
      // Unread leaves both buttons unlit, and a press still sends exactly what
      // it says.
    }
  }

  Future<void> _press(String choice) async {
    final p = _passage;
    final id = p.documentId;
    final next = _chosen[id] == choice ? 'default' : choice;
    setState(() {
      _failed = null;
      _busy[id] = choice;
    });
    String? error;
    try {
      await Api.instance.updateDocument(id, {
        'sourcePriority': priorityChoices
            .firstWhere((c) => c.id == next)
            .value,
      });
    } on ApiException catch (e) {
      error = e.message;
    } catch (e) {
      error = describeSdkError(e);
    }
    if (!mounted) return;
    setState(() {
      _busy.remove(id);
      if (error == null) {
        _chosen[id] = next;
      } else {
        _failed = (docId: id, name: p.name, message: error);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final at = _at;
    final p = _passage;
    final id = p.documentId;
    final lit = _chosen[id];
    final failed = _failed;
    return KitHeardPassage(
      place: at < 0
          ? 'Up first'
          : 'Passage ${at + 1} of ${widget.passages.length}',
      source: p.name,
      actions: id.isEmpty || lit == _gone
          ? const []
          : [
              for (final (choice, label, icon) in const [
                ('high', 'More from this source', Icons.add),
                ('low', 'Less from this source', Icons.remove),
              ])
                KitHeardAction(
                  key: ValueKey('heard-$choice'),
                  label: label,
                  icon: icon,
                  on: lit == choice,
                  busy: _busy[id] == choice,
                  onPressed: _busy.containsKey(id)
                      ? null
                      : () => _press(choice),
                ),
            ],
      note: _notes[lit] ?? _note,
      failure: failed == null
          ? null
          : failed.docId == id
          ? failed.message
          : '${failed.name}: ${failed.message}',
    );
  }
}
