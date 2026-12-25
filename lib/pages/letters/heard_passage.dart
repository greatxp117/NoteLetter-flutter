import 'package:flutter/material.dart';

import '../../services/now_playing.dart';
import '../../services/source_weights.dart';
import '../../widgets/kit/kit.dart';

/// The passage being heard (screens/letters.md §Listen, 5.123.0, ADR-315; web
/// `pages/letters/HeardPassage.jsx`): under the transport of a playing letter,
/// which passage this is, the source it comes from, and *More from this
/// source* / *Less from this source*.
///
/// Both are the source's own Priority, High and Low, written with the call its
/// page uses, so the two cannot disagree ([SourceWeights], which the car's
/// buttons share). Pressing the lit one puts the source back to the default.
/// Write before you move: a button lights only once the server has the value.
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

class _LetterHeardPassageState extends State<LetterHeardPassage> {
  final SourceWeights _weights = SourceWeights.instance;

  /// The sources this card has read: each is asked once a mount.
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

  void _read() {
    final id = _passage.documentId;
    if (id.isNotEmpty && _asked.add(id)) _weights.read(id);
  }

  Future<void> _press(String choice) async {
    final p = _passage;
    setState(() => _failed = null);
    final error = await _weights.press(p.documentId, choice);
    if (!mounted || error == null) return;
    // The next passage may have begun while the write was out.
    setState(
      () => _failed = (docId: p.documentId, name: p.name, message: error),
    );
  }

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: _weights, builder: (_, _) => _card());

  Widget _card() {
    final at = _at;
    final p = _passage;
    final id = p.documentId;
    final lit = _weights.chosen(id);
    final failed = _failed;
    return KitHeardPassage(
      place: at < 0
          ? 'Up first'
          : 'Passage ${at + 1} of ${widget.passages.length}',
      source: p.name,
      actions: !_weights.offers(id)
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
                  busy: _weights.busy(id) == choice,
                  onPressed: _weights.busy(id) != null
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
