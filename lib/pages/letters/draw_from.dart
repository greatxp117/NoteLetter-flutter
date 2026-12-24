import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../models/tag.dart';
import '../../shared/shelf_pick.dart' show shelvesReadLine;
import '../../shared/shelf_tree.dart';
import '../../state/tags_notifier.dart';
import '../../widgets/kit/kit.dart';

/// **Draw from** (screens/letters.md §Draw from, 5.122.0, ADR-314; web
/// `DrawFrom.jsx`): which shelves the daily letter draws from. Each switch IS
/// that shelf's own *In your letter*: it reads `/tags.letter_mode` and writes
/// it with `fn_update_tag`, so the shelf's page and this list cannot disagree.
/// Until 5.122.0 it kept shelf titles of its own, which only tilted the
/// ranking: a shelf left off was still drawn from.
///
/// Each switch writes when it is pressed and moves once its write has landed.
/// Only its own row is held, so a reader can go down the list without waiting.
class LetterDrawFrom extends StatefulWidget {
  const LetterDrawFrom({super.key});

  @override
  State<LetterDrawFrom> createState() => _LetterDrawFromState();
}

class _LetterDrawFromState extends State<LetterDrawFrom> {
  /// Writes the endpoint has taken and the subscription has not brought yet:
  /// the stored mode each one replaced, and the mode it wrote. The stored
  /// value is the truth the moment it moves, whoever moved it.
  final Map<String, ({String? was, String mode})> _landed = {};
  final Set<String> _busy = {};
  final Map<String, String> _errors = {};

  Tag _shown(Tag s) {
    final w = _landed[s.id];
    return w == null
        ? s
        : Tag(
            id: s.id,
            userId: s.userId,
            title: s.title,
            color: s.color,
            parentTagId: s.parentTagId,
            letterMode: w.mode,
            ownLetterMode: w.mode,
          );
  }

  Future<void> _press(Tag shelf, bool on) async {
    final mode = on ? 'mixed' : 'muted';
    final was = shelf.ownLetterMode;
    setState(() {
      _busy.add(shelf.id);
      _errors.remove(shelf.id);
    });
    final err = await context
        .read<TagsNotifier>()
        .updateTag(shelf.id, letterMode: mode);
    if (!mounted) return;
    setState(() {
      _busy.remove(shelf.id);
      if (err == null) {
        _landed[shelf.id] = (was: was, mode: mode);
      } else {
        _errors[shelf.id] = err;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final read = context.watch<TagsNotifier>();
    final stored = {for (final s in read.tags) s.id: s};
    _landed.removeWhere((id, w) => stored[id]?.ownLetterMode != w.was);
    if (stored.isEmpty) {
      return read.error == null
          ? const SizedBox.shrink()
          : KitFieldGroup(
              label: 'Draw from',
              child:
                  KitFailureInline(shelvesReadLine(read.error!), dense: true),
            );
    }
    final tree = ShelfTree([for (final s in read.tags) _shown(s)]);
    final rows = [
      for (final r in tree.ordered()) (r.shelf, tree.letterMode(r.shelf.id)),
    ];
    final on = rows.where((r) => r.$2.mode != 'muted').length;
    return KitFieldGroup(
      label: 'Draw from',
      note: on == rows.length
          ? 'all shelves'
          : '$on of ${kitCounted(rows.length, 'shelf', 'shelves')}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (shelf, eff) in rows)
            KitSourceToggle(
              key: ValueKey('draw-from-${shelf.id}'),
              label: shelf.title,
              path: tree.parent[shelf.id] == null
                  ? null
                  : '${tree.pathLabel(shelf.id)}$shelfPathSep',
              note: _note(shelf, eff),
              colorToken: shelf.color,
              semanticLabel: 'Draw from ${shelf.title}',
              value: eff.mode != 'muted',
              busy: _busy.contains(shelf.id),
              error: _errors[shelf.id],
              onChanged: (v) => _press(stored[shelf.id]!, v),
            ),
          const KitDConfigSub(
            'The same setting as “In your letter” on each shelf. A passage is '
            'left out only when every shelf it’s on is off. One on no shelf is '
            'always included.',
          ),
        ],
      ),
    );
  }

  /// What the switch alone cannot say: a lead, and a mode set on a shelf above.
  static String? _note(Tag shelf, ShelfLetterMode eff) {
    if (eff.mode == 'mixed') return null;
    final label = KitShelfLetter.labelOf(eff.mode);
    final from = eff.from;
    if (from != null && from.id != shelf.id) return '$label by ${from.title}';
    return eff.mode == 'lead' ? label : null;
  }
}
