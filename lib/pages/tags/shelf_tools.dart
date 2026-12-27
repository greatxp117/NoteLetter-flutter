/// What *Edit shelf* holds beside a shelf's own fields — `screens/library.md`
/// §Editing a shelf. Xavier, 2026-12-23: *"the subshelf stuff and the other
/// shelf options are separate, which makes them hard to find"*. *Edit shelf* is
/// the one place a shelf is changed, one sheet with one Save on a phone and a
/// tablet and the settings panel wider, and both draw these, in the same order:
/// its sub-shelves under *Inside*, and last, after the letter, what else can be
/// done with it (web `shelves/parts.jsx`).
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/tag.dart';
import '../../services/api.dart';
import '../../services/api_service.dart';
import '../../shared/shelf_tree.dart';
import '../../state/documents_notifier.dart';
import '../../state/tags_notifier.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/kit/kit.dart';
import 'shelf_parts.dart';
import 'shelf_sheet.dart' show backfillStartedToast, requestShelfBackfill;
import 'split_shelf_sheet.dart' show splitMinDocuments;

/// The shelves inside this one, and the way to make another. The page's own
/// sheet draws the same rows, to browse by.
class ShelfSubRows extends StatelessWidget {
  final Tag shelf;
  final ValueChanged<Tag> onOpen;
  final VoidCallback onNew;

  /// A write is in flight around them.
  final bool held;

  const ShelfSubRows({
    super.key,
    required this.shelf,
    required this.onOpen,
    required this.onNew,
    this.held = false,
  });

  @override
  Widget build(BuildContext context) {
    final docs = context.watch<DocumentsNotifier>();
    final tags = context.watch<TagsNotifier>();
    final tree = ShelfTree(tags.tags);
    // INV-24: a figure is counted from the documents read, and a failed read
    // counts zero of everything.
    final unread = docs.error != null || tags.error != null;
    return KitShelfRows(
      held: held,
      children: [
        for (final k in tree.childrenOf(shelf.id))
          KitShelfRow(
            key: ValueKey('sub-shelf-${k.id}'),
            title: k.title.isEmpty ? 'Untitled' : k.title,
            color: kitShelfColorOf(context, k.color),
            count: unread
                ? '—'
                : kitThousands(shelfVolumes(k, docs.complete, tree).length),
            onTap: () => onOpen(k),
          ),
        KitShelfRow.create(title: 'New sub-shelf', onTap: onNew),
      ],
    );
  }
}

/// What else can be done with a shelf, the delete at the very end. Finding
/// sources and a split run in the background (4.102.0, ADR-136): each says so
/// where it was pressed, and shows a refusal there (§14.2).
class ShelfAlso extends StatefulWidget {
  final Tag shelf;

  /// The volumes filed on this shelf itself. A split is offered from five, and
  /// ABSENT below that rather than disabled: the endpoint 400s there, and there
  /// is nothing to divide (2.20.0, ADR-025).
  final int filedDirectly;

  /// The library holds a complete source, so there is one to look in.
  final bool canBackfill;
  final bool held;

  /// Opens §Deleting a shelf's confirmation; nothing is deleted from here.
  final VoidCallback onDelete;

  /// In a §15 sheet's form, whose parts stand 14 apart: the label too.
  final bool form;

  const ShelfAlso({
    super.key,
    required this.shelf,
    required this.filedDirectly,
    required this.canBackfill,
    required this.onDelete,
    this.held = false,
    this.form = false,
  });

  @override
  State<ShelfAlso> createState() => _ShelfAlsoState();
}

class _ShelfAlsoState extends State<ShelfAlso> {
  bool _finding = false;
  bool _found = false;
  String? _findError;
  bool _splitting = false;
  bool _splitAsked = false;
  String? _splitError;

  Future<void> _find() async {
    setState(() {
      _finding = true;
      _findError = null;
    });
    final refused = await requestShelfBackfill(widget.shelf.id);
    if (!mounted) return;
    setState(() {
      _finding = false;
      _findError = refused;
      _found = refused == null;
    });
    if (refused == null) {
      AppToast.show(context, backfillStartedToast(widget.shelf.title));
    }
  }

  Future<void> _split() async {
    setState(() {
      _splitting = true;
      _splitError = null;
    });
    String? refused;
    try {
      await Api.instance.requestShelfSplit(widget.shelf.id);
    } on ApiException catch (e) {
      refused = e.message;
    } catch (_) {
      // Not swallowed: no envelope came back; rendered beside the control.
      refused = 'That request could not be completed.';
    }
    if (!mounted) return;
    setState(() {
      _splitting = false;
      _splitError = refused;
      _splitAsked = refused == null;
    });
    if (refused == null) {
      AppToast.show(
        context,
        'Suggesting a split of “${widget.shelf.title}” in the background. '
        "You'll find it in For your review.",
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final held = widget.held;
    return KitSheetAlso(
      children: [
        if (widget.form) const SizedBox(height: 14),
        if (widget.canBackfill && !_found)
          KitAlsoButton(
            _finding ? 'Asking' : 'Find sources for this shelf',
            icon: Icons.search,
            busy: _finding,
            onTap: _finding || held ? null : _find,
          ),
        if (_found)
          const KitRowNote(
            'Finding sources in the background. You’ll find them in '
            'For your review.',
          ),
        if (_findError != null) KitFailureInline(_findError!),
        if (widget.filedDirectly >= splitMinDocuments && !_splitAsked)
          KitAlsoButton(
            _splitting ? 'Asking' : 'Split this shelf',
            icon: Icons.call_split,
            busy: _splitting,
            onTap: _splitting || held ? null : _split,
          ),
        if (_splitAsked)
          const KitRowNote(
            'A split is being suggested — it will wait for you in '
            'For your review. Nothing changes until you confirm there.',
          ),
        if (_splitError != null) KitFailureInline(_splitError!),
        KitAlsoButton(
          'Delete shelf',
          icon: Icons.delete_outline,
          danger: true,
          onTap: held ? null : widget.onDelete,
        ),
      ],
    );
  }
}
