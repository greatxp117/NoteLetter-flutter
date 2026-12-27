/// *Edit shelf* — `screens/library.md` §Editing a shelf (Xavier, 2026-12-22:
/// *"we need to rethink how we edit the shelves, and there needs to be the
/// ability to add a description, at least on mobile"*).
///
/// On a phone or a tablet everything a shelf keeps is changed in **one sheet
/// with one Save**, the form a new shelf is made with, filled in: its name, its
/// description, its color, the shelf it is inside and its place in the letter.
/// Until then each lived in the Shelf settings panel and wrote itself, the name
/// whenever the field lost focus — which a phone gives no sign of — the
/// description could be written only as the shelf was made, and *Delete* was in
/// a different sheet from all of them.
///
/// **Nothing is written until Save**, and Save is ONE `fn_update_tag` carrying
/// only what changed, so a new name and a new description re-embed the shelf
/// once. A refusal is the server's sentence over the buttons and the sheet
/// keeps every edit; leaving with edits unsaved is asked about.
///
/// It also holds everything else done to a shelf (`shelf_tools.dart`): its
/// sub-shelves, finding sources for it, a split, the delete. Those are requests
/// of their own, no part of Save.
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/tag.dart';
import '../../services/api.dart';
import '../../services/api_service.dart';
import '../../shared/shelf_tree.dart';
import '../../shared/trim_text.dart';
import '../../state/tags_notifier.dart';
import '../../widgets/kit/kit.dart';
import 'shelf_parts.dart';
import 'shelf_sheet.dart';
import 'shelf_tools.dart';

/// Opens the sheet over [context]'s page. The sheet owns the draft, which goes
/// with the sheet's last frame, not with the press that closed it. [describe]
/// puts the cursor in the description: the masthead's *Add a description* asked
/// for exactly that.
Future<void> showShelfEditSheet(
  BuildContext context, {
  required Tag shelf,
  required int filedDirectly,
  required bool canBackfill,
  required ValueChanged<Tag> onOpenShelf,
  required Future<bool> Function(BuildContext over) onDelete,
  required VoidCallback onDeleted,
  bool describe = false,
  CreateTag? create,
}) {
  final edit = ShelfEdit(shelf, context.read<TagsNotifier>(), create: create);
  return KitOverlaySheet.show(
    context,
    icon: Icons.shelves,
    // The shelf's own mark, in the color being chosen: the one part of the
    // edit that is a look and not a sentence.
    lead: ListenableBuilder(
      listenable: edit,
      builder: (context, _) =>
          KitShelfMarkTile(kitShelfColorOf(context, edit.color)),
    ),
    title: 'Edit shelf',
    subtitle: shelf.title,
    width: 480,
    heightFactor: 0.92,
    phoneSheet: true,
    holding: edit.held,
    foot: _Foot(edit: edit),
    builder: (ctx) => ShelfEditBody(
      edit: edit,
      describe: describe,
      filedDirectly: filedDirectly,
      canBackfill: canBackfill,
      onOpenShelf: onOpenShelf,
      onDelete: onDelete,
      onDeleted: onDeleted,
    ),
  );
}

/// The draft: what the sheet's fields hold, and what of it differs from the
/// shelf as it was opened. The body and the sheet's foot both read it.
class ShelfEdit extends ChangeNotifier {
  final Tag shelf;
  final TagsNotifier _tags;
  final CreateTag _create;

  ShelfEdit(this.shelf, this._tags, {CreateTag? create})
      : _create = create ?? Api.instance.createTag,
        name = TextEditingController(text: shelf.title),
        description = TextEditingController(text: shelf.description ?? ''),
        color = shelf.color,
        letterMode = shelf.ownLetterMode,
        _parent = ShelfTree(_tags.tags).parent[shelf.id] ?? '' {
    inside = _parent;
    name.addListener(notifyListeners);
    description.addListener(notifyListeners);
  }

  final TextEditingController name;
  final TextEditingController description;

  /// The stored color, whatever it is — a legacy hex is kept until one of the
  /// twenty is picked.
  String? color;

  /// The shelf's OWN mode; null inherits (5.28.0, ADR-185).
  String? letterMode;

  /// The parent's id, `''` at the top level, and the one it opened on.
  late String inside;
  final String _parent;

  bool get busy => held.value;
  String? error;

  /// A write is out: §15's hold, so the sheet cannot be left under it.
  final held = ValueNotifier<bool>(false);

  bool get _renamed => trimText(name.text) != trimText(shelf.title);
  bool get _described =>
      trimText(description.text) != trimText(shelf.description ?? '');
  bool get _moved => inside != _parent;
  bool get _letter => letterMode != shelf.ownLetterMode;
  bool get dirty =>
      _renamed || _described || color != shelf.color || _moved || _letter;

  /// A shelf has a name; nothing else is required of it.
  bool get canSave => dirty && !busy && trimText(name.text).isNotEmpty;

  /// The sheet is gone. [held] keeps it up under a write, but not a sign-out,
  /// which takes the whole screen; the answer then has nobody to tell.
  bool _gone = false;

  void set(VoidCallback change) {
    if (_gone) return;
    change();
    notifyListeners();
  }

  /// The one write. True once the server has accepted it.
  Future<bool> save() async {
    if (!canSave) return false;
    set(() {
      held.value = true;
      error = null;
    });
    final refused = await _tags.updateTag(
      shelf.id,
      title: _renamed ? trimText(name.text) : null,
      // An emptied description is sent as `''`, which clears it.
      description: _described ? trimText(description.text) : null,
      color: color != shelf.color ? color : null,
      letterMode: _letter ? letterMode : null,
      clearLetterMode: _letter && letterMode == null,
      moveTo: _moved && inside.isNotEmpty ? inside : null,
      toTopLevel: _moved && inside.isEmpty,
    );
    set(() {
      held.value = false;
      error = refused;
    });
    return refused == null;
  }

  /// *Inside*'s create row: a typed name becomes a top-level shelf, and this
  /// one is set to go into it when the edit is saved.
  Future<void> createParent(String typed) async {
    final title = trimText(typed);
    if (title.isEmpty || busy) return;
    set(() {
      held.value = true;
      error = null;
    });
    try {
      final res = await _create(title, description: '', color: color);
      set(() => inside = res['tagId'] as String? ?? inside);
    } on ApiException catch (e) {
      error = e.message;
    } catch (_) {
      // Not swallowed: no envelope came back; said over the buttons.
      error = 'The shelf could not be created right now.';
    }
    set(() => held.value = false);
  }

  @override
  void dispose() {
    _gone = true;
    name.dispose();
    description.dispose();
    held.dispose();
    super.dispose();
  }
}

/// The sheet's body. Public for the widget test.
class ShelfEditBody extends StatefulWidget {
  final ShelfEdit edit;
  final bool describe;

  /// The volumes filed on this shelf itself: a split is offered from five.
  final int filedDirectly;

  /// The library holds a complete source: finding sources is offered.
  final bool canBackfill;

  /// Opens a sub-shelf, once this sheet is gone (and an edit asked about).
  final ValueChanged<Tag> onOpenShelf;

  /// Opens §Deleting a shelf's confirmation over the sheet; true once the
  /// delete is under way. The sheet then closes, and [onDeleted] leaves the
  /// page: in that order, so nothing navigates under an open sheet.
  final Future<bool> Function(BuildContext over) onDelete;
  final VoidCallback onDeleted;

  const ShelfEditBody({
    super.key,
    required this.edit,
    required this.filedDirectly,
    required this.canBackfill,
    required this.onOpenShelf,
    required this.onDelete,
    required this.onDeleted,
    this.describe = false,
  });

  @override
  State<ShelfEditBody> createState() => _ShelfEditBodyState();
}

class _ShelfEditBodyState extends State<ShelfEditBody> {
  bool _asking = false;

  @override
  void dispose() {
    widget.edit.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    final sheet = Navigator.of(context);
    final leave = widget.onDeleted;
    if (!await widget.onDelete(context) || !sheet.mounted) return;
    sheet.pop();
    leave();
  }

  /// A sub-shelf: leaves for it, asking first when there is an edit to lose.
  Future<void> _openShelf(Tag to) async {
    final open = widget.onOpenShelf;
    if (!widget.edit.dirty) {
      Navigator.of(context).pop();
    } else if (!await _askToLeave()) {
      return;
    }
    open(to);
  }

  /// A new one is made over the sheet and joins the list, the edits as they
  /// were.
  void _newSubShelf() => showShelfSheet(
        context,
        canBackfill: widget.canBackfill,
        land: null,
        shelves: context.read<TagsNotifier>().tags,
        parent: widget.edit.shelf,
      );

  /// The scrim, the close button, Android's back and a sub-shelf, with edits
  /// unsaved. True once the sheet has been left.
  Future<bool> _askToLeave() async {
    if (_asking || widget.edit.busy) return false;
    _asking = true;
    final sheet = Navigator.of(context);
    final leave = await KitConfirm.show(
      context,
      title: 'Discard your changes?',
      body: 'This shelf stays as it was.',
      confirmLabel: 'Discard changes',
      cancelLabel: 'Keep editing',
      onConfirm: () async => null,
    );
    _asking = false;
    if (leave != true || !sheet.mounted) return false;
    sheet.pop();
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final edit = widget.edit;
    final all = context.watch<TagsNotifier>().tags;
    return ListenableBuilder(
      listenable: edit,
      builder: (context, _) {
        final shelf = edit.shelf;
        final tree = ShelfTree(all);
        final valid = [
          for (final s in all)
            if (s.id != shelf.id && tree.canHold(shelf.id, s.id)) s,
        ];
        // The mode in force under the draft: its own, or the nearest one above
        // the shelf it would sit in.
        final above = edit.inside.isEmpty ? null : tree.letterMode(edit.inside);
        final mode = edit.letterMode ?? above?.mode ?? 'mixed';
        return PopScope(
          canPop: !edit.dirty && !edit.busy,
          onPopInvokedWithResult: (popped, _) {
            if (!popped) _askToLeave();
          },
          child: KitSheetForm(
            children: [
              KitDFieldRow.form(
                label: 'Name',
                top: 0,
                child: KitTextField(
                  key: const ValueKey('shelf-edit-name'),
                  controller: edit.name,
                  placeholder: 'Shelf name…',
                  face: KitFieldFace.serif,
                  wraps: true,
                  maxLength: shelfTitleMax,
                  enabled: !edit.busy,
                ),
              ),
              KitDFieldRow.form(
                label: 'Description',
                child: KitTextField(
                  key: const ValueKey('shelf-edit-description'),
                  controller: edit.description,
                  placeholder: 'What belongs here? A sentence helps '
                      'NoteLetter recognize what to file here.',
                  maxLength: shelfDescriptionMax,
                  face: KitFieldFace.sans,
                  minLines: 3,
                  maxLines: 6,
                  autofocus: widget.describe,
                  enabled: !edit.busy,
                ),
              ),
              KitDFieldRow.form(
                label: 'Color',
                child: ShelfSwatches(
                  selected: edit.color,
                  enabled: !edit.busy,
                  showCurrent: true,
                  onPick: (c) => edit.set(() => edit.color = c),
                ),
              ),
              KitDFieldRow.form(
                label: 'Inside',
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: KitShelfSelect(
                    value: edit.inside,
                    shelves: valid,
                    allShelves: all,
                    none: 'Top level',
                    label: 'The shelf this one goes inside',
                    disabled: edit.busy,
                    onChanged: (id) => edit.set(() => edit.inside = id),
                    onCreate: edit.createParent,
                  ),
                ),
              ),
              KitDFieldRow.form(
                label: 'Sub-shelves',
                child: ShelfSubRows(
                  shelf: shelf,
                  held: edit.busy,
                  onOpen: _openShelf,
                  onNew: _newSubShelf,
                ),
              ),
              const KitDLabel('In your letter', top: 24),
              const SizedBox(height: 14),
              KitShelfLetter(
                form: true,
                mode: mode,
                inheritedFrom:
                    edit.letterMode == null ? above?.from?.title : null,
                canInherit: edit.letterMode != null && edit.inside.isNotEmpty,
                held: edit.busy,
                onMode: (m) => edit.set(() => edit.letterMode = m),
              ),
              ShelfAlso(
                form: true,
                shelf: shelf,
                filedDirectly: widget.filedDirectly,
                canBackfill: widget.canBackfill,
                held: edit.busy,
                onDelete: _delete,
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Save and Cancel, held at the sheet's foot over the keyboard, with a
/// refusal's sentence above them.
class _Foot extends StatelessWidget {
  final ShelfEdit edit;
  const _Foot({required this.edit});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: edit,
        builder: (context, _) => KitSheetFoot(
          error: edit.error,
          actions: [
            KitButton.primary(
              edit.busy ? 'Saving' : 'Save',
              busy: edit.busy,
              onPressed: !edit.canSave
                  ? null
                  : () async {
                      final sheet = Navigator.of(context);
                      if (await edit.save() && sheet.mounted) sheet.pop();
                    },
            ),
            KitButton.ghost(
              'Cancel',
              // Through [PopScope], so edits are asked about here too.
              onPressed:
                  edit.busy ? null : () => Navigator.of(context).maybePop(),
            ),
          ],
        ),
      );
}
