// A Notes volume in the reader (screens/reader.md §A Notes volume; 5.105.0,
// ADR-297, INV-46). Its passages are notes — one copy per shelf a note is on
// — so this section stands where the Manuscript does for any other source:
// each entry headed with the moment it was written (kit §47), changed from
// the entry itself through the note endpoints, never through the document
// ones (which answer a volume 409 NOTES_VOLUME). The composer at its foot
// writes the next entry on this volume's shelf (kit §46). Web
// `pages/reader/NotesPanel.jsx`.
//
// A change can take an entry OUT of this volume (moved off this shelf, or
// deleted). The reader then reloads; when that was the volume's last entry
// the volume no longer exists, so the host is told ([onEmptied]) instead of
// reloading a source that is gone.
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseException;
import 'package:flutter/material.dart';

import '../../models/chunk.dart';
import '../../models/document.dart';
import '../../models/tag.dart';
import '../../services/api.dart';
import '../../services/api_service.dart' show ApiException;
import '../../services/error_text.dart' show describeSdkError;
import '../../services/firestore_service.dart';
import '../../shared/notes.dart';
import '../../widgets/kit/kit.dart';
import '../tags/shelf_sheet.dart' show showShelfSheet;
import 'reader_ui.dart';

/// What the last READ of the note said: its words as written and its
/// shelves. No copy carries either, so Edit, Shelves and Delete read the note
/// itself, once, when opened. A deleted note is not readable under the owner
/// rule, so the read is refused rather than empty: said the way the endpoint
/// would.
Future<NoteRecord> _readNote(String noteId) async {
  try {
    final n = await FirestoreService.instance.getNote(noteId);
    if (n == null) throw const _Said(noteNotFound);
    return n;
  } on FirebaseException catch (e) {
    if (e.code == 'permission-denied') throw const _Said(noteNotFound);
    rethrow;
  }
}

class _Said implements Exception {
  final String sentence;
  const _Said(this.sentence);
}

String _failure(Object e) => switch (e) {
      _Said(:final sentence) => sentence,
      ApiException(:final message) => message,
      _ => describeSdkError(e),
    };

class NotesPanel extends StatefulWidget {
  final String docId;
  final Document doc;
  final List<Chunk> chunks;
  final List<Tag> shelves;

  /// A letter's `?p=`: the entry it quoted, landed on once with the
  /// manuscript's flash (kit §47 rule 3).
  final String? anchorChunkId;
  final VoidCallback onChanged;
  final VoidCallback onEmptied;

  const NotesPanel({
    super.key,
    required this.docId,
    required this.doc,
    required this.chunks,
    required this.shelves,
    required this.onChanged,
    required this.onEmptied,
    this.anchorChunkId,
  });

  @override
  State<NotesPanel> createState() => _NotesPanelState();
}

class _NotesPanelState extends State<NotesPanel> {
  final Map<String, GlobalKey> _keys = {};
  String? _jumped;
  String? _linked;
  Timer? _flash;

  @override
  void initState() {
    super.initState();
    _land();
  }

  @override
  void didUpdateWidget(NotesPanel old) {
    super.didUpdateWidget(old);
    _land();
  }

  @override
  void dispose() {
    _flash?.cancel();
    super.dispose();
  }

  /// Once per document and target, a flash and no more.
  void _land() {
    final target = widget.anchorChunkId;
    if (target == null || _jumped == '${widget.docId}:$target') return;
    if (!widget.chunks.any((c) => c.chunkId == target)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _keys[target]?.currentContext;
      if (!mounted || ctx == null) return;
      _jumped = '${widget.docId}:$target';
      Scrollable.ensureVisible(ctx,
          alignment: 0.5, duration: const Duration(milliseconds: 400));
      setState(() => _linked = target);
      _flash?.cancel();
      _flash = Timer(const Duration(milliseconds: 2600), () {
        if (mounted) setState(() => _linked = null);
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final entries = widget.chunks;
    final tagId = widget.doc.notesVolumeTagId;
    final shelf = tagId == null
        ? null
        : widget.shelves.where((s) => s.id == tagId).firstOrNull;
    return KitNotesPanel(
      entries: entries.isEmpty
          ? [ReaderUi(context).note('No notes are filed here any more.')]
          : [
              for (var i = 0; i < entries.length; i++)
                _NoteEntry(
                  key: _keys.putIfAbsent(entries[i].chunkId, GlobalKey.new),
                  chunk: entries[i],
                  docId: widget.docId,
                  shelves: widget.shelves,
                  first: i == 0,
                  lastHere: entries.length == 1,
                  linked: _linked == entries[i].chunkId,
                  onChanged: widget.onChanged,
                  onEmptied: widget.onEmptied,
                ),
            ],
      composer: KitNoteComposer(
        onSave: (v) async => NoteAnswer.fromJson(await Api.instance
            .addNote(v, tagIds: tagId == null ? const [] : [tagId])),
        shelves: widget.shelves,
        placeholder: shelf != null
            ? 'Write a note on ${shelf.title}…'
            : 'Write a note — NoteLetter files it on the shelves it is about…',
        onSaved: (_) => widget.onChanged(),
      ),
    );
  }
}

enum _Mode { edit, shelves }

class _NoteEntry extends StatefulWidget {
  final Chunk chunk;
  final String docId;
  final List<Tag> shelves;
  final bool first;
  final bool lastHere;
  final bool linked;
  final VoidCallback onChanged;
  final VoidCallback onEmptied;

  const _NoteEntry({
    super.key,
    required this.chunk,
    required this.docId,
    required this.shelves,
    required this.first,
    required this.lastHere,
    required this.linked,
    required this.onChanged,
    required this.onEmptied,
  });

  @override
  State<_NoteEntry> createState() => _NoteEntryState();
}

class _NoteEntryState extends State<_NoteEntry> {
  _Mode? _mode;
  String? _opening;
  NoteRecord? _note;
  final _text = TextEditingController();
  bool _busy = false;
  String? _err;

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  String? get _noteId => widget.chunk.noteId;

  Future<void> _open(String which) async {
    final id = _noteId;
    if (id == null) return;
    setState(() {
      _err = null;
      _opening = which;
    });
    NoteRecord n;
    try {
      n = await _readNote(id);
    } catch (e) {
      if (mounted) {
        setState(() {
          _err = _failure(e);
          _opening = null;
        });
      }
      return;
    }
    if (!mounted) return;
    setState(() {
      _note = n;
      _opening = null;
      if (which == 'edit') {
        _text.text = n.text;
        _mode = _Mode.edit;
      } else if (which == 'shelves') {
        _mode = _Mode.shelves;
      }
    });
    if (which == 'delete') await _confirmDelete();
  }

  /// After any write the reader reloads; an entry that left the volume it was
  /// the last of leaves no volume to reload.
  void _landed(NoteAnswer res) {
    final stillHere = res.volumeDocumentIds.contains(widget.docId);
    if (!stillHere && widget.lastHere) {
      widget.onEmptied();
    } else {
      widget.onChanged();
    }
  }

  Future<void> _saveText() async {
    final id = _noteId;
    final v = _text.text.trim();
    if (id == null || v.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _err = null;
    });
    try {
      final res =
          NoteAnswer.fromJson(await Api.instance.updateNote(id, text: v));
      if (!mounted) return;
      setState(() => _mode = null);
      _landed(res);
    } catch (e) {
      if (mounted) setState(() => _err = _failure(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _refile(List<String> next) async {
    final id = _noteId;
    if (id == null) return;
    setState(() {
      _busy = true;
      _err = null;
    });
    try {
      final res =
          NoteAnswer.fromJson(await Api.instance.updateNote(id, tagIds: next));
      if (!mounted) return;
      setState(() => _note = _note?.withTagIds(
          res.tagIds.isNotEmpty || next.isEmpty ? res.tagIds : next));
      _landed(res);
    } catch (e) {
      if (mounted) setState(() => _err = _failure(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// §18 (ADR-092): it names what is lost — the note on every shelf it is
  /// on, from search, Ask and the letter — and what is not. Holds until
  /// `fn_delete_note` answers; a refusal stays in the panel.
  Future<void> _confirmDelete() async {
    final id = _noteId;
    if (id == null) return;
    final ok = await KitConfirm.show(
      context,
      title: 'Delete this note?',
      body: noteDeleteBody(_onNames),
      confirmLabel: 'Delete note',
      cancelLabel: 'Keep the note',
      danger: true,
      onConfirm: () async {
        try {
          await Api.instance.deleteNote(id);
          return null;
        } catch (e) {
          return _failure(e);
        }
      },
    );
    if (ok != true || !mounted) return;
    if (widget.lastHere) {
      widget.onEmptied();
    } else {
      widget.onChanged();
    }
  }

  Map<String, Tag> get _byId => {for (final s in widget.shelves) s.id: s};

  List<String> get _on => [
        for (final id in _note?.tagIds ?? const <String>[])
          if (_byId.containsKey(id)) id,
      ];

  List<String> get _onNames => [for (final id in _on) _byId[id]!.title];

  @override
  Widget build(BuildContext context) {
    final held = _opening != null;
    final tooLong = _text.text.trim().length > noteMaxChars;
    final on = _on;
    final byId = _byId;
    return KitNoteEntry(
      first: widget.first,
      time: noteTime(widget.chunk.createdAt),
      actions: _mode != null || _noteId == null
          ? const []
          : [
              KitNoteAct('Edit',
                  busy: _opening == 'edit',
                  onTap: held ? null : () => _open('edit')),
              KitNoteAct('Shelves',
                  busy: _opening == 'shelves',
                  onTap: held ? null : () => _open('shelves')),
              KitNoteAct('Delete',
                  busy: _opening == 'delete',
                  onTap: held ? null : () => _open('delete')),
            ],
      body: _mode == _Mode.edit
          ? KitNoteEditField(controller: _text)
          : KitNoteBody(
              html: widget.chunk.html ?? '', linked: widget.linked),
      below: [
        if (_mode == _Mode.edit)
          KitNoteBar(
            note: noteEditSentence(tooLong),
            children: [
              KitButton.ghost(
                'Cancel',
                onPressed: _busy
                    ? null
                    : () => setState(() {
                          _mode = null;
                          _err = null;
                        }),
              ),
              KitButton.primary(
                _busy ? 'Saving…' : 'Save',
                busy: _busy,
                onPressed: _busy ||
                        _text.text.trim().isEmpty ||
                        tooLong ||
                        _text.text.trim() == _note?.text
                    ? null
                    : _saveText,
              ),
            ],
          ),
        if (_mode == _Mode.shelves) ...[
          KitNoteBelow(
            child: KitShelfChipEditor(
              chips: [for (final id in on) KitShelfChip(byId[id]!)],
              addable: [
                for (final s in widget.shelves)
                  if (!on.contains(s.id)) s,
              ],
              allShelves: widget.shelves,
              busy: _busy,
              removeLabel: (s) => 'Take this note off ${s.title}',
              onAdd: (id) => _refile([...on, id]),
              onRemove: (id) => _refile([
                for (final x in on)
                  if (x != id) x,
              ]),
              onCreate: (name) => showShelfSheet(
                context,
                canBackfill: true,
                land: null,
                initialName: name,
                createSubtitle:
                    'This note goes on it as soon as it is created.',
                onCreated: (id) {
                  final read = _on;
                  if (!read.contains(id)) _refile([...read, id]);
                },
              ),
            ),
          ),
          KitNoteBar(
            note: noteShelvesSentence(on.length),
            children: [
              KitButton.ghost(
                'Done',
                onPressed: _busy ? null : () => setState(() => _mode = null),
              ),
            ],
          ),
        ],
        if (_err != null) KitNoteBelow(child: KitFailureInline(_err!)),
      ],
    );
  }
}
