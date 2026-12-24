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
///
/// *Turn all on* and *Turn all off* press only the switches that have to move:
/// a shelf that takes its mode from the one above follows it, and gets none of
/// its own. At the first refusal no further write starts, and one line says how
/// many were not changed: the same sentence under thirty-six rows says it no
/// better.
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

  /// The all-shelves press that is out: the mode it writes, and the shelves it
  /// has still to change. They are held with no mark — the button is what was
  /// pressed (kit §6.1).
  String? _all;
  final Set<String> _held = {};
  String? _allError;

  /// How many of its writes are out at once.
  static const _atOnce = 4;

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
      _allError = null;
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

  Future<void> _pressAll(String mode, List<Tag> toMove) async {
    // Read once: the writes go on if the reader leaves the page.
    final tags = context.read<TagsNotifier>();
    final queue = [...toMove];
    var left = queue.length;
    String? refusal;
    void show(VoidCallback change) {
      if (mounted) {
        setState(change);
      } else {
        change();
      }
    }

    setState(() {
      _all = mode;
      _allError = null;
      _errors.clear();
      _held.addAll(queue.map((s) => s.id));
    });
    Future<void> next() async {
      while (queue.isNotEmpty && refusal == null) {
        final shelf = queue.removeAt(0);
        final err = await tags.updateTag(shelf.id, letterMode: mode);
        show(() {
          _held.remove(shelf.id);
          if (err == null) {
            left -= 1;
            _landed[shelf.id] = (was: shelf.ownLetterMode, mode: mode);
          } else {
            refusal ??= err;
          }
        });
      }
    }

    await Future.wait([for (var i = 0; i < _atOnce; i++) next()]);
    show(() {
      _all = null;
      _held.clear();
      if (refusal != null) {
        _allError =
            '${kitCounted(left, 'shelf was', 'shelves were')} not changed — '
            '$refusal';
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
    bool own((Tag, ShelfLetterMode) r) => r.$2.from?.id == r.$1.id;
    final toMove = {
      'mixed': [
        for (final r in rows)
          if (own(r) && r.$2.mode == 'muted') stored[r.$1.id]!,
      ],
      'muted': [
        for (final r in rows)
          if (own(r)
              ? r.$2.mode != 'muted'
              : tree.parent[r.$1.id] == null)
            stored[r.$1.id]!,
      ],
    };
    return KitFieldGroup(
      label: 'Draw from',
      note: on == rows.length
          ? 'all shelves'
          : '$on of ${kitCounted(rows.length, 'shelf', 'shelves')}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (rows.length > 1) ...[
            // The first ghost's label on the column's edge, its ground in the
            // gutter (web `.df-all`).
            Transform.translate(
              offset: const Offset(-14, -6),
              child: Wrap(
                children: [
                  for (final (mode, label) in const [
                    ('mixed', 'Turn all on'),
                    ('muted', 'Turn all off'),
                  ])
                    KitButton(
                      label,
                      key: ValueKey('draw-from-all-$mode'),
                      variant: KitButtonVariant.ghost,
                      busy: _all == mode,
                      onPressed: _all != null ||
                              _busy.isNotEmpty ||
                              toMove[mode]!.isEmpty
                          ? null
                          : () => _pressAll(mode, toMove[mode]!),
                    ),
                ],
              ),
            ),
            if (_allError != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: KitFailureInline(_allError!, dense: true),
              ),
          ],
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
              onChanged: _held.contains(shelf.id)
                  ? null
                  : (v) => _press(stored[shelf.id]!, v),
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
