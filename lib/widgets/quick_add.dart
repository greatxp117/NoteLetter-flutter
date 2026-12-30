import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:mime/mime.dart';
import 'package:provider/provider.dart';

import '../models/upload_file.dart';
import '../pages/sources/sources_info_sheet.dart';
import '../services/resumable_upload.dart';
import '../shared/chosen_shelves.dart';
import '../shared/cloud_return.dart';
import '../shared/note_capture.dart';
import '../shared/notes.dart';
import '../shared/playlist.dart';
import '../shared/priority.dart';
import '../shared/upload_types.dart';
import '../state/cloud_notifier.dart';
import '../state/tags_notifier.dart';
import '../state/upload_notifier.dart';
import 'add_shelves.dart';
import 'kit/kit.dart';

/// **Quick add** — *Add to your library* (F-152; web `overlays/QuickAdd.jsx`).
///
/// A sheet over the current page, never a route (component-kit §15's add
/// sheet, 540 wide, 82% tall): the zone (*Drop files, or tap to add one* —
/// touch copy — and the accepted kinds), the one-source question when 2+
/// images come in one pick (5.10.0, ADR-170), the link row, this client's
/// *Add an image set* row, kit §20.3's shelves (5.73.0, ADR-238), what this
/// opening is sending (*Going to your library*), *Or connect a service* with
/// the four providers, and the foot:
/// *What can I add?* and *More options →* (Add a source, `/sources/add`).
///
/// Opened by the same buttons as on web: Home's and the Library's *Add a
/// source*, the tab bar's default *Add*, Home's checklist *Add your first
/// source*, and an empty Home's *Paste a link* and drop zone (which picks
/// first and opens it already filing — [pickThenShow]). On a phone it rises
/// from the foot and a swipe closes it; wider it is web's dialog.
///
/// One upload path: every file, link and set goes through [UploadNotifier]
/// (the Library's and Add a source's intake), which outlives the sheet — a
/// closed sheet stops nothing that has started. Each row is the notifier's
/// own row, found by the id it was made under; a refusal at the door has no
/// row there and is drawn here with its reason. *Connect* is the app's one
/// connect entry point ([CloudNotifier.connect], F-151) — awaited, and only
/// a return that came back closes the sheet: the app opens the connect page
/// for it, its own route over the Library (5.52.0, ADR-203, `ConnectOnReturn`).
class QuickAdd extends StatefulWidget {
  /// Files picked before the sheet opened (an empty Home's drop zone), filed
  /// exactly as if they had been picked here.
  final List<PlatformFile> seed;

  /// *More options →* — close, then Add a source.
  final VoidCallback onMore;

  /// A connect whose session came back with a return: close. The app opens
  /// the connect page, which spends it.
  final VoidCallback onReturn;

  const QuickAdd({
    super.key,
    this.seed = const [],
    required this.onMore,
    required this.onReturn,
  });

  static const title = 'Add to your library';
  static const subtitle =
      'Drop a file, paste a link, write a note, or connect a service.';

  /// The four services, by the backend's provider ids (sources.md §Data; web
  /// `QA_CONNECTORS` — a non-canonical id once made connect 400).
  static const connectors = [
    (id: 'google_drive', name: 'Google Drive'),
    (id: 'onedrive', name: 'OneDrive'),
    (id: 'notion', name: 'Notion'),
    (id: 'dropbox', name: 'Dropbox'),
  ];

  /// Open quick add over the page that owns [context].
  static Future<void> show(BuildContext context,
      {List<PlatformFile> seed = const []}) {
    final router = GoRouter.maybeOf(context);
    return KitOverlaySheet.show(
      context,
      icon: KitQuill.icon,
      title: title,
      subtitle: subtitle,
      width: 540,
      heightFactor: 0.82,
      phoneSheet: true,
      foot: Builder(
        builder: (ctx) => KitQaFoot(
          onHelp: () => SourcesInfoSheet.show(ctx,
              beforeGuide: () => Navigator.of(ctx).pop()),
          onMore: () {
            Navigator.of(ctx).pop();
            router?.go('/sources/add');
          },
        ),
      ),
      builder: (ctx) => QuickAdd(
        seed: seed,
        onMore: () {
          Navigator.of(ctx).pop();
          router?.go('/sources/add');
        },
        onReturn: () => Navigator.of(ctx).pop(),
      ),
    );
  }

  /// An empty Home's drop zone (web `FirstSources` → `addFiles`): the picker
  /// first, then quick add already filing what was picked. A cancelled pick
  /// opens nothing.
  static Future<void> pickThenShow(BuildContext context) async {
    final picked = await pickFiles();
    if (picked == null || picked.isEmpty || !context.mounted) return;
    await show(context, seed: picked);
  }

  /// The zone's picker: the contracted set (4.10.0, ADR-046), advisory — every
  /// file still meets `uploadRejection`. On a device each file is read from its
  /// path a slice at a time as it uploads (F-121); a web pick carries bytes.
  static Future<List<PlatformFile>?> pickFiles() async {
    final r = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      withData: kIsWeb,
      type: FileType.custom,
      allowedExtensions: uploadAllowedExtensions,
    );
    return r?.files;
  }

  @override
  State<QuickAdd> createState() => _QuickAddState();
}

/// One source this opening is sending. [rowId] is the notifier's row once it
/// exists; [refusal] is a refusal at the door, which makes no row.
class _Item {
  _Item(this.name, this.type, {this.playlist = false, this.note = false})
      : id = 'qa-${_next++}';
  static int _next = 0;

  /// The row's own id, a cover's cloth depth — no document exists yet.
  final String id;
  final String name;

  /// The document `type` it will become — the object its row draws (§33
  /// Cover lead, ADR-306; web QuickAdd's `type`).
  final String type;
  final bool playlist;

  /// A note (5.105.0): its row stands on its own answer — [filed], the
  /// sentence of where it went, once its capture is filed (5.114.0) — never
  /// on an upload.
  final bool note;
  String? rowId;
  String? refusal;
  String? filed;
}

class _QuickAddState extends State<QuickAdd> {
  final _link = TextEditingController();
  final _linkFocus = FocusNode();

  /// Write a note (5.105.0, ADR-297; sources.md §Quick add 3n). Since
  /// 5.114.0 (ADR-307) a note is a capture: its words stay in the field until
  /// that write lands, and a refusal puts them back (kit §46 rules 2 and 5).
  final _note = TextEditingController();
  final _noteFocus = FocusNode();
  bool _noteSaving = false;
  final _notes = NoteCapture();

  /// Newest first, as web prepends.
  final List<_Item> _items = [];

  /// 2+ images from one pick, waiting for the one-source question. Closing
  /// the sheet abandons them — nothing has been sent.
  List<PlatformFile>? _setChoice;

  String? _connectBusy;
  ({String id, String message})? _connectFail;

  /// Kit §20.3: for this opening. Each opening is its own state, so closing
  /// drops it, and a seed goes in before anything can be chosen.
  final _chosen = ChosenShelves();

  /// Kit §20.4 (5.101.0, ADR-294), by the same rules: Default and off on
  /// open, and each add takes it as it stands when pressed. A seed is sent
  /// before anything can be chosen, so with neither.
  final _weighed = ChosenWeight();

  @override
  void initState() {
    super.initState();
    if (widget.seed.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _take(widget.seed);
      });
    }
  }

  @override
  void dispose() {
    // Closing stops the note watches: a refusal after that is the
    // capture_refused event's to tell, and its words stay on the capture.
    _notes.stopAll();
    _link.dispose();
    _linkFocus.dispose();
    _note.dispose();
    _noteFocus.dispose();
    _chosen.dispose();
    _weighed.dispose();
    super.dispose();
  }

  UploadNotifier get _upload => context.read<UploadNotifier>();

  static String _mime(PlatformFile f) =>
      lookupMimeType(f.name) ?? 'application/octet-stream';

  Future<void> _pick() async {
    final picked = await QuickAdd.pickFiles();
    if (picked == null || picked.isEmpty || !mounted) return;
    _take(picked);
  }

  /// A pick: 2+ images wait for the question, everything else goes now, one
  /// by one. A second pick while the question is open joins the first.
  void _take(List<PlatformFile> files) {
    final images = <PlatformFile>[];
    final rest = <PlatformFile>[];
    for (final f in files) {
      (isSetImage(name: f.name, size: f.size, mimeType: _mime(f))
              ? images
              : rest)
          .add(f);
    }
    if (images.length < 2) {
      files.forEach(_addFile);
      return;
    }
    rest.forEach(_addFile);
    setState(() => _setChoice = [...?_setChoice, ...images]);
  }

  void _addFile(PlatformFile f) {
    final mime = _mime(f);
    final item =
        _Item(f.name, uploadSourceType(name: f.name, mimeType: mime));
    setState(() => _items.insert(0, item));
    // The same words the server would use, without the round trip; the server
    // still decides, and its message still reaches the row.
    final refused = uploadRejection(name: f.name, size: f.size, mimeType: mime);
    final bytes = f.bytes;
    final path = kIsWeb ? null : f.path;
    if (refused != null || (bytes == null && path == null)) {
      setState(() => item.refusal = refused ?? 'Upload failed.');
      return;
    }
    unawaited(_upload.addFile(f.name, f.size, bytes, mime,
        source: path == null ? null : ChunkSource.file(path, f.size),
        onRow: (id) => item.rowId = id,
        tagIds: _chosen.ids,
        weight: _weighed.weight));
  }

  void _separate() {
    final images = _setChoice ?? const <PlatformFile>[];
    setState(() => _setChoice = null);
    images.forEach(_addFile);
  }

  /// *One source*: one image set, its pages oldest first then by natural
  /// filename (sources.md §Endpoints used).
  Future<void> _oneSource() async {
    final frames = orderFrames(_setChoice ?? const <PlatformFile>[],
        name: (f) => f.name,
        lastModified: (f) => fileModifiedMs(kIsWeb ? null : f.path));
    setState(() => _setChoice = null);
    await _sendSet(frames);
  }

  /// *Add an image set*: the device's own picker (Photos on a phone), one set
  /// of up to 20, never asked — as on Add a source.
  Future<void> _pickImageSet() async {
    final r = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      withData: true,
      type: FileType.image,
    );
    if (r == null || r.files.isEmpty || !mounted) return;
    await _sendSet(r.files.take(kImageSetMax).toList());
  }

  Future<void> _sendSet(List<PlatformFile> frames) async {
    if (frames.isEmpty) return;
    // Taken now, before the frames are read: the row stays live meanwhile.
    final tagIds = _chosen.ids;
    final weight = _weighed.weight;
    final item = _Item('${frames.length} images as one source', 'image_set');
    setState(() => _items.insert(0, item));
    final images =
        <({String name, int size, Uint8List bytes, String mimeType})>[];
    try {
      for (final f in frames) {
        final bytes = f.bytes ??
            await ChunkSource.file(f.path!, f.size).read(0, f.size);
        images.add((
          name: f.name,
          size: f.size,
          bytes: bytes,
          mimeType: imageMimeOf(f.name, _mime(f)) ?? 'image/jpeg',
        ));
      }
    } catch (_) {
      if (mounted) {
        setState(() => item.refusal = 'Image upload failed. Please try again.');
      }
      return;
    }
    if (!mounted) return;
    await _upload.addImageSet(images,
        onRow: (id) => item.rowId = id, tagIds: tagIds, weight: weight);
  }

  Future<void> _addLink() async {
    final v = _link.text.trim();
    if (v.isEmpty) return;
    final type = detectUrlType(v);
    final bare = v.replaceFirst(RegExp(r'^https?://'), '');
    final item = _Item(bare.length <= 44 ? bare : bare.substring(0, 44),
        pendingCoverType(type ?? 'article'),
        playlist: type == playlistType);
    setState(() => _items.insert(0, item));
    _link.clear();
    final rejection = await _upload.addUrl(v,
        onRow: (id) => item.rowId = id,
        tagIds: _chosen.ids,
        weight: _weighed.weight);
    // A link refused at the door makes no row: its reason is said here, and
    // the words come back to be corrected.
    if (mounted && rejection != null && item.rowId == null) {
      setState(() => item.refusal = rejection);
      if (_link.text.trim().isEmpty) _link.text = v;
    }
  }

  /// A note is written as a capture (5.114.0, ADR-307): the field clears
  /// once the write lands, and the row says where the note went once its
  /// capture is filed, in the server's terms ([noteFiledSentence] reads
  /// `classification`, so a failed classifier is never read as "no shelf
  /// fit"), on this opening's §20.3 shelves. A refusal is the row's Error
  /// with the capture's sentence, and the words back in the field.
  Future<void> _saveNote() async {
    final words = _note.text;
    final v = words.trim();
    if (v.isEmpty || v.length > noteMaxChars || _noteSaving) return;
    final collapsed = v.replaceAll(RegExp(r'\s+'), ' ');
    final item = _Item(
        collapsed.length <= 44 ? collapsed : collapsed.substring(0, 44),
        'plain',
        note: true);
    setState(() {
      _noteSaving = true;
      _items.insert(0, item);
    });
    final shelves = context.read<TagsNotifier>().tags;
    void settle(void Function() patch) {
      if (mounted) setState(patch);
    }

    try {
      final out = await _notes.save(words, _chosen.ids);
      if (!mounted) return;
      setState(() {
        // Only the words that were sent leave.
        if (_note.text == words) _note.clear();
      });
      if (!out.captured) {
        // The rules refused the capture and fn_add_note saved it: its 201.
        settle(() => item.filed = noteFiledSentence(out.res!, shelves));
        return;
      }
      _notes.watch(out.id, (a, err) {
        if (err != null || a == null) {
          // The watch failed, not the note: it was written, so *Saved.* is
          // true, and a refusal still reaches the reader as its event.
          settle(() => item.filed = 'Saved.');
          return;
        }
        if (a.refused) {
          settle(() {
            item.refusal = a.message;
            final back = wordsBack(_note.text, a.text ?? words);
            _note.value = TextEditingValue(
                text: back,
                selection: TextSelection.collapsed(offset: back.length));
          });
          return;
        }
        settle(() => item.filed = a.answer == null
            ? 'Saved.'
            : noteFiledSentence(a.answer!, shelves));
      });
    } catch (e) {
      settle(() => item.refusal = noteFailure(e));
    } finally {
      if (mounted) setState(() => _noteSaving = false);
    }
  }

  Future<void> _connect(String id) async {
    setState(() {
      _connectBusy = id;
      _connectFail = null;
    });
    final err = await context.read<CloudNotifier>().connect(id);
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _connectBusy = null;
        _connectFail = (id: id, message: err);
      });
      return;
    }
    // The app's session came back with a return (5.1.0, ADR-159): the connect
    // page, opened over the Library, is where it is spent and answered.
    if (CloudReturn.pending.value != null) {
      widget.onReturn();
      return;
    }
    // A web build has left for the provider: the chip stays busy, as web's.
    if (!CloudReturn.appReturn) return;
    // A cancelled session parked nothing: the chip can be pressed again.
    setState(() => _connectBusy = null);
  }

  KitQaRow _row(
      _Item it, Map<String, UploadFile> byId, Map<String, double> put) {
    if (it.note) {
      final state = it.refusal != null
          ? KitQaState.error
          : it.filed != null
              ? KitQaState.filed
              : KitQaState.uploading;
      return KitQaRow(
        id: it.id,
        type: it.type,
        name: it.name,
        line: switch (state) {
          KitQaState.uploading => 'filing…',
          KitQaState.error => it.refusal!,
          KitQaState.filed => it.filed!,
        },
        state: state,
        note: true,
      );
    }
    final f = it.rowId == null ? null : byId[it.rowId];
    final KitQaState state;
    if (f == null) {
      state = it.refusal != null ? KitQaState.error : KitQaState.uploading;
    } else {
      state = switch (f.status) {
        UploadStatus.completed => KitQaState.filed,
        UploadStatus.error => KitQaState.error,
        UploadStatus.uploading || UploadStatus.pending => KitQaState.uploading,
      };
    }
    final frac = f?.docId == null ? null : put[f!.docId];
    final pct = frac == null ? null : (frac * 100).round();
    final line = switch (state) {
      KitQaState.uploading =>
        '${it.playlist ? '$playlistLabel — ' : ''}'
            '${pct == null ? 'uploading…' : 'uploading… $pct%'}',
      KitQaState.error => f?.errorMessage ?? it.refusal ?? 'failed to add',
      KitQaState.filed => f?.note ?? 'added, and indexing will start shortly',
    };
    return KitQaRow(
      id: it.id,
      type: it.type,
      name: it.name,
      line: line,
      state: state,
      pct: state == KitQaState.uploading ? pct : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final upload = context.watch<UploadNotifier>();
    final byId = {for (final f in upload.files) f.id: f};
    final put = upload.uploadFractions;
    final rows = [for (final it in _items) _row(it, byId, put)];
    final ready = rows.where((r) => r.state == KitQaState.filed).length;
    final fail = _connectFail;
    final failName = fail == null
        ? null
        : QuickAdd.connectors
            .where((c) => c.id == fail.id)
            .map((c) => c.name)
            .firstOrNull;
    // A keyboard comes up uninvited on a touch device; web focuses the field
    // on open, which a desktop build keeps.
    final focusOnOpen = kIsWeb ||
        const {TargetPlatform.macOS, TargetPlatform.windows, TargetPlatform.linux}
            .contains(defaultTargetPlatform);

    return KitQaBody(children: [
      KitQaHang(
        // The body's 14, as web's flex gap; the question adds its own 12.
        gap: 14,
        below: _setChoice == null
            ? null
            : KitImageSetChoice(
                count: _setChoice!.length,
                onOne: _oneSource,
                onSeparate: _separate,
              ),
        child: KitDropZone(
          compact: true,
          icon: KitUploadGlyph.icon,
          title: 'Drop files, or tap to add one',
          help: uploadAcceptHelp,
          onTap: _pick,
        ),
      ),
      KitQaHang(
        gap: 4,
        // The device capability web lacks (Flutter CLAUDE.md).
        below: KitImageSetRow(onPressed: _pickImageSet),
        child: KitQaLinkRow(
          controller: _link,
          focusNode: _linkFocus,
          autofocus: focusOnOpen,
          onSubmit: _addLink,
        ),
      ),
      // Over the cap is said as it is typed, before anything is sent.
      ListenableBuilder(
        listenable: _note,
        builder: (context, _) => KitQaHang(
          gap: 4,
          below: _note.text.trim().length > noteMaxChars
              ? const KitFailureInline(noteOverSentence, dense: true)
              : null,
          child: KitQaNoteRow(
            controller: _note,
            focusNode: _noteFocus,
            onSave: _saveNote,
            busy: _noteSaving,
            maxChars: noteMaxChars,
          ),
        ),
      ),
      AddShelves(chosen: _chosen),
      KitAddPriority(chosen: _weighed),
      if (rows.isNotEmpty)
        KitQaAdded(
          ready: ready,
          // A refusal is brought into view as it arrives: on a phone its row
          // stands under the fields, behind the sheet's foot, and Add seemed
          // to do nothing (web found it, 2026-12-23).
          rows: [
            for (final (i, r) in rows.indexed)
              KitIntoView(
                key: ValueKey(_items[i].id),
                arrival: r.state == KitQaState.error ? _items[i] : null,
                child: r,
              ),
          ],
        ),
      const KitQaOr('or connect a service'),
      KitQaHang(
        below: fail == null
            ? null
            : KitFailureInline('${failName ?? 'That service'} — ${fail.message}',
                dense: true),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final c in QuickAdd.connectors)
              KitQaChip(
                provider: c.id,
                name: c.name,
                busy: _connectBusy == c.id,
                onTap: () => _connect(c.id),
              ),
          ],
        ),
      ),
    ]);
  }
}
