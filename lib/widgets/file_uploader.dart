import 'dart:typed_data';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:file_picker/file_picker.dart';
import 'package:mime/mime.dart';
import '../models/upload_file.dart';
import '../services/resumable_upload.dart';
import '../shared/chosen_shelves.dart';
import '../shared/priority.dart';
import '../state/upload_notifier.dart';
import '../theme/app_radius.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import '../shared/playlist.dart';
import '../shared/upload_types.dart';
import 'add_shelves.dart';
import 'kit/kit.dart';

/// The add flows (`screens/sources.md` §Composition body 1): the **drop zone**,
/// the link row, and the files currently in flight.
///
/// Composed from the kit (ADR-041): the zone is [KitDropZone], the actions are
/// [KitButton]s and an in-flight file is a §4.1 row. It previously drew its own
/// dashed container, its own Material progress bar and its own status chips in
/// `Colors.green`/`Colors.orange` — palette steps that belong to no token file
/// and do not flip with the theme.
///
/// The zone **opens** the Sources screen (contract 4.5.3): a dropped source
/// lands where the reader is already looking.
class FileUploader extends StatefulWidget {
  final VoidCallback? onUploadComplete;
  final void Function(String message)? onUploadError;

  /// Which page the uploader stands on. [FileUploaderLook.panel] (onboarding)
  /// keeps its in-flight rows; the D pages draw the documents themselves, so
  /// under them the uploader says only what adding answered ([AddAnswered]).
  final FileUploaderLook look;

  /// Kit §20.3 (5.73.0, ADR-238), held by the page it stands on: Add a source
  /// and the empty Library draw the row, and every add from here carries what it
  /// holds. Null where
  /// no shelf is offered (`screens/sources.md`: onboarding's first add).
  final ChosenShelves? chosen;

  /// Kit §20.4 (5.101.0, ADR-294), held by the same pages and drawn under
  /// [chosen]'s row: every add from here carries its priority and pin. Null
  /// where no shelf is offered — §20.4 goes only where §20.3 does.
  final ChosenWeight? weighed;

  /// [FileUploaderLook.panel]'s head figure (F-190; web steps.jsx `.ob-added`):
  /// onboarding's *{indexed} indexed · {total} total*, drawn beside *In your
  /// library* over the rows it counts. The head is drawn only with a row.
  final String? addedTotal;

  const FileUploader({
    super.key,
    this.onUploadComplete,
    this.onUploadError,
    this.look = FileUploaderLook.panel,
    this.chosen,
    this.weighed,
    this.addedTotal,
  });

  @override
  State<FileUploader> createState() => FileUploaderState();
}

/// Where a [FileUploader] stands (screens/sources.md §Composition, direction
/// D). One upload and link-add path whatever it looks like:
///
/// * [panel] — the drop zone, the link row and the rows in flight (onboarding).
/// * [add] — Add a source: the drop zone (*Drop files, or tap to add a few*),
///   the link row, then what adding answered; the documents it made are the
///   page's *Just added*, read from the documents subscription.
/// * [first] — the Library's empty catalogue: the drop zone card (*Drop files
///   to begin*) and the link field, then what adding answered.
///
/// This client's device row — *Add an image set (up to 20)* and its sentence
/// (Flutter CLAUDE.md, device capabilities web lacks) — stays in all three.
enum FileUploaderLook { panel, add, first }

/// Public so the screen can drive it from elsewhere — the browse section's
/// empty state offers "Add your first file", and an offer that does nothing is
/// an apology wearing the pattern.
class FileUploaderState extends State<FileUploader> {
  final _urlCtrl = TextEditingController();
  final _urlFocus = FocusNode();
  bool _urlSubmitting = false;

  /// What an add from here carries of §20.4, read when it is pressed.
  AddWeight get _weight => widget.weighed?.weight ?? AddWeight.none;

  @override
  void dispose() {
    _urlCtrl.dispose();
    _urlFocus.dispose();
    super.dispose();
  }

  /// Open the system file picker.
  Future<void> pickFiles() => _pickFiles(context.read<UploadNotifier>());

  /// Put the cursor in the link field. The field is always on screen (the
  /// reference's `.link-add`); this is the empty state's "Add a link" offer.
  void revealLinkField() => _urlFocus.requestFocus();

  /// The §14.2 slot for a file or a link this client refused **before** any
  /// request. Every other ingest failure has a document row to carry its
  /// reason; a refusal at the door creates none, so without this the refusal is
  /// not rendered anywhere (4.19.3).
  String? _rejection;

  /// One object per [_rejection] that arrived: it comes into view then, and
  /// only then (F-194, [KitIntoView]).
  Object? _rejectionArrival;

  void _reject(String? message) {
    if (!mounted) return;
    setState(() {
      _rejection = message;
      _rejectionArrival = message == null ? null : Object();
    });
  }

  Future<void> _pickFiles(UploadNotifier notifier) async {
    final result = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      // F-121: on a device the file is read from its path a slice at a time
      // as it uploads, never pulled whole into memory first — a long
      // recording could exhaust the app before its first byte left. The web
      // has no paths, so a web pick carries its bytes.
      withData: kIsWeb,
      // The contracted set (4.10.0, ADR-046), not `FileType.any`. Advisory
      // only — a share sheet and a paste bypass it entirely — which is why
      // every file still goes through `uploadRejection` below.
      type: FileType.custom,
      allowedExtensions: uploadAllowedExtensions,
    );
    if (result == null) return;
    _reject(null);
    notifier.beginIntake();

    for (final file in result.files) {
      final bytes = file.bytes;
      final path = kIsWeb ? null : file.path;
      if (bytes == null && path == null) continue;
      final mimeType = lookupMimeType(file.name) ?? 'application/octet-stream';
      // The same words the server would use, without the round trip — and a
      // `null` is not an accept, it is "worth sending". The server still
      // decides, and its message still reaches the row.
      final refused = uploadRejection(
        name: file.name,
        size: file.size,
        mimeType: mimeType,
      );
      if (refused != null) {
        _reject(refused);
        notifier.refuse(file.name, refused);
        continue;
      }
      // By ROW ID, never by name: two drops of the same filename are two rows,
      // and `lastWhere(name)` reported the later row's status for both — a
      // failed upload read as complete because a later one of the same name
      // succeeded.
      notifier
          .addFile(file.name, file.size, bytes, mimeType,
              source: path == null ? null : ChunkSource.file(path, file.size),
              tagIds: widget.chosen?.ids,
              weight: _weight)
          .then((rowId) {
        if (!mounted) return;
        final match = notifier.files.firstWhere(
          (f) => f.id == rowId,
          orElse: () => UploadFile(id: '', name: '', size: 0),
        );
        if (match.status == UploadStatus.completed) {
          widget.onUploadComplete?.call();
        } else if (match.status == UploadStatus.error) {
          widget.onUploadError?.call(match.errorMessage ?? 'Upload failed.');
        }
      });
    }
  }

  // Multi-image note capture (contract 1.1.0): pick ≤20 images → one image_set.
  Future<void> _pickImageSet(UploadNotifier notifier) async {
    final result = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      withData: true,
      type: FileType.image,
    );
    if (result == null || result.files.isEmpty) return;
    notifier.beginIntake();

    final images =
        <({String name, int size, Uint8List bytes, String mimeType})>[];
    for (final f in result.files.take(20)) {
      final bytes = f.bytes;
      if (bytes == null) continue;
      images.add((
        name: f.name,
        size: f.size,
        bytes: bytes,
        mimeType: lookupMimeType(f.name) ?? 'image/jpeg',
      ));
    }
    if (images.isEmpty) return;

    final rowId = await notifier.addImageSet(images,
        tagIds: widget.chosen?.ids, weight: _weight);
    if (!mounted || rowId == null) return;
    final match = notifier.files.firstWhere(
      (f) => f.id == rowId,
      orElse: () => UploadFile(id: '', name: '', size: 0),
    );
    if (match.status == UploadStatus.completed) {
      widget.onUploadComplete?.call();
    } else if (match.status == UploadStatus.error) {
      widget.onUploadError?.call(match.errorMessage ?? 'Image upload failed.');
    }
  }

  Future<void> _submitUrl(UploadNotifier notifier) async {
    final url = _urlCtrl.text.trim();
    // Enter reaches here with the button held.
    if (url.isEmpty || _urlSubmitting) return;

    setState(() {
      _urlSubmitting = true;
      _rejection = null;
    });
    notifier.beginIntake();
    try {
      final refused = await notifier.addUrl(url,
          tagIds: widget.chosen?.ids, weight: _weight);
      if (!mounted) return;
      if (refused != null) {
        // **Keep the field, keep the text, say why.** Clearing it on a
        // rejection is the 4.19.3 defect exactly: the paste disappears, no row
        // appears, and the reader is left with nothing to correct.
        _reject(refused);
        return;
      }
      // Only the link that was added: the field stays open while it goes.
      if (_urlCtrl.text.trim() == url) _urlCtrl.clear();
      widget.onUploadComplete?.call();
    } finally {
      if (mounted) setState(() => _urlSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<UploadNotifier>(
      builder: (context, notifier, _) {
        final uploading = notifier.files.any(
          (f) => f.status == UploadStatus.uploading,
        );
        if (widget.look != FileUploaderLook.panel) {
          return _dLook(notifier, uploading);
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            KitDropZone(
              icon: KitUploadGlyph.icon,
              title: uploading
                  ? 'Uploading…'
                  : 'Drop files, or tap to add a few',
              // Copy from the one declaration, so the zone cannot promise a
              // class the picker does not offer or omit one it does. The cap
              // is **per type** (4.13.0, ADR-049): a flat "100 MB each" is
              // wrong for video by a factor of twenty, and a reader with a
              // phone-shot clip reads it as a refusal that has not happened.
              help: '$uploadAcceptHelp — up to 100 MB each, 2 GB for video',
              // No format pills here: the reference's add panel has none (the
              // help line already names every class), and "What can I add?"
              // in the section header is where the detail lives.
              onTap: () => _pickFiles(notifier),
            ),

            // The link row is the zone's sibling, not a control hidden
            // behind a button (`screens/sources.md` §Composition body 1: "the
            // drop zone, then the link row (a field and an Add-link button)").
            _LinkRow(
              gap: 14,
              controller: _urlCtrl,
              focusNode: _urlFocus,
              submitting: _urlSubmitting,
              onSubmit: () => _submitUrl(notifier),
            ),
            // Multi-image capture (1.1.0) is a device capability the web has
            // no surface for; it stays, as a quiet offer under the row, with
            // the set-making sentence (ADR-170) under it.
            const SizedBox(height: 4),
            KitImageSetRow(onPressed: () => _pickImageSet(notifier)),

            // §14.2 — the rejection this client made itself, in the place the
            // reader is looking. Dense: it sits under a control group.
            if (_rejection != null) ...[
              const SizedBox(height: 10),
              KitIntoView(
                arrival: _rejectionArrival,
                child: KitFailureInline(_rejection!),
              ),
            ],

            // web `.ob-added` (F-190): In your library heads the rows it
            // counts, and only when there is one.
            if (notifier.files.isNotEmpty) ...[
              const SizedBox(height: 16),
              KitAddedList(
                label: 'In your library',
                total: widget.addedTotal ?? '',
                rows: [
                  for (final f in notifier.files) _InFlightRow(file: f),
                ],
              ),
            ],
          ],
        );
      },
    );
  }
}

extension on FileUploaderState {
  /// The D pages' uploader: Add a source's drop zone and link row, or the
  /// empty Library's drop zone card and link field — then the device's image
  /// set row, and what adding answered. The same calls as [panel]'s.
  Widget _dLook(UploadNotifier notifier, bool uploading) {
    final first = widget.look == FileUploaderLook.first;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (first) ...[
          KitDropCard(
            icon: KitUploadGlyph.icon,
            title: uploading ? 'Uploading…' : 'Drop files to begin',
            // Touch copy (Flutter CLAUDE.md): web's "or click to browse".
            sub: 'or tap to browse — PDF, EPUB, Word, slides, Markdown, '
                'images, audio, video',
            onTap: () => _pickFiles(notifier),
          ),
          KitLibLinkField(
            controller: _urlCtrl,
            focusNode: _urlFocus,
            submitting: _urlSubmitting,
            onSubmit: () => _submitUrl(notifier),
          ),
        ] else ...[
          KitDropZone(
            icon: KitUploadGlyph.icon,
            title: uploading ? 'Uploading…' : 'Drop files, or tap to add a few',
            help: '$uploadAcceptHelp — up to 100 MB each, 2 GB for video',
            onTap: () => _pickFiles(notifier),
          ),
          // `.dp-add .empty-dropzone{margin:0 0 12px}`.
          _LinkRow(
            gap: 12,
            controller: _urlCtrl,
            focusNode: _urlFocus,
            submitting: _urlSubmitting,
            onSubmit: () => _submitUrl(notifier),
          ),
        ],
        // The device capability web lacks: one source of up to 20 images.
        const SizedBox(height: 4),
        KitImageSetRow(onPressed: () => _pickImageSet(notifier)),
        if (widget.chosen != null) ...[
          // `.dp-add .add-shelves { margin-top: 14px }`.
          const SizedBox(height: 14),
          AddShelves(chosen: widget.chosen!),
        ],
        if (widget.weighed != null) ...[
          // `.add-priority { margin-top: 12px }`.
          const SizedBox(height: 12),
          KitAddPriority(chosen: widget.weighed!),
        ],
        const AddAnswered(),
      ],
    );
  }
}

/// **What adding answered** (screens/sources.md §Composition, column 3): each
/// file or link the library would not take, by name (§12, `.dz-rejection`),
/// and a playlist's measured count. Read from [UploadNotifier], which outlives
/// the drop zone — the Library draws it beside the rows a drop made, after
/// its empty catalogue's zone has gone. Nothing when there is nothing to say.
class AddAnswered extends StatelessWidget {
  const AddAnswered({super.key});

  @override
  Widget build(BuildContext context) {
    final n = context.watch<UploadNotifier>();
    final refused = n.refused;
    final note = n.linkNote;
    if (refused.isEmpty && note == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Brought into view when a refusal arrives (F-194): under Add's
        // Shelves block it lies below a phone's fold.
        KitIntoView(
          arrival: n.refusedArrival,
          child: KitRefusedNotices(children: [
            for (final r in refused)
              KitRefusedNotice(name: r.name, reason: r.reason),
          ]),
        ),
        if (note != null) KitLibNote(note),
      ],
    );
  }
}

/// The link row: a field and an Add-link button. `fn_ingest_url` (INV-07).
class _LinkRow extends StatelessWidget {
  /// How far under the drop zone it stands: 14 in a panel, 12 on Add a source.
  final double gap;
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool submitting;
  final VoidCallback onSubmit;

  const _LinkRow({
    required this.gap,
    required this.controller,
    required this.focusNode,
    required this.submitting,
    required this.onSubmit,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    // `.link-add`: a plain field (no glyph — the button carries it) at
    // `11px 14px` on `--surface`, `--r-sm`, and the Add-link button beside it.
    return Padding(
      padding: EdgeInsets.only(top: gap),
      child: Row(
        children: [
          Expanded(
            child: ListenableBuilder(
              listenable: focusNode,
              builder: (context, field) => Container(
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                alignment: Alignment.centerLeft,
                decoration: BoxDecoration(
                  color: t.surface,
                  borderRadius: AppRadius.smR,
                  border: Border.all(
                    color: focusNode.hasFocus ? t.accent : t.border,
                  ),
                ),
                child: TextField(
                  controller: controller,
                  focusNode: focusNode,
                  keyboardType: TextInputType.url,
                  style: TextStyle(
                    fontFamily: AppTheme.fontSans,
                    fontSize: 14,
                    color: t.fg,
                  ),
                  decoration: InputDecoration(
                    isDense: true,
                    // The box above IS the field; the theme's own outline
                    // would draw a second, pill-shaped one inside it.
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    hintText: 'Paste a link — article, video, or podcast…',
                    hintStyle: TextStyle(
                      fontFamily: AppTheme.fontSans,
                      fontSize: 14,
                      color: t.fgSubtle,
                    ),
                    contentPadding: EdgeInsets.zero,
                  ),
                  onSubmitted: (_) => onSubmit(),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          ListenableBuilder(
            listenable: controller,
            builder: (context, _) => KitButton.secondary(
              submitting ? 'Adding' : 'Add link',
                icon: Icons.link,
                busy: submitting,
              // Disabled on an empty field, as the reference's is.
              onPressed: submitting || controller.text.trim().isEmpty
                  ? null
                  : onSubmit,
            ),
          ),
        ],
      ),
    );
  }
}

/// A file this run added, in web's words (steps.jsx `.ob-urow`, F-190): the
/// name, where it stands — *uploading…*, the refusal, or *added — indexing
/// continues in the background* — and the Uploading / Added / Failed pill.
/// The bar is the **only determinate progress this screen has**: the
/// client's own PUT. Both server phases are indeterminate by contract
/// (ADR-024), so nothing here draws a figure for them.
class _InFlightRow extends StatelessWidget {
  final UploadFile file;

  const _InFlightRow({required this.file});

  @override
  Widget build(BuildContext context) {
    final playlist = file.linkType == playlistType;
    final uploading = file.status == UploadStatus.uploading ||
        file.status == UploadStatus.pending;
    final (sub, state) = switch (file.status) {
      // A playlist's `docIds` answer is said with its measured count
      // (4.114.0, ADR-151 — api/ingest.md §A playlist link); anything else
      // says web's line.
      UploadStatus.completed =>
        (file.note ?? 'added — indexing continues in the background', 'Added'),
      UploadStatus.error => (file.errorMessage ?? 'could not be added', 'Failed'),
      UploadStatus.uploading || UploadStatus.pending => (
          playlist ? '$playlistLabel — uploading…' : 'uploading…',
          'Uploading'
        ),
    };
    // The object it will become (§33 Cover lead, ADR-306; web onboarding's
    // `type`): a link its detected type, a playlist YouTube's screen; a set —
    // the one row whose MIME is `image/*` — its stack of prints; a file by
    // its MIME and then its extension. No document exists yet: ink.
    final type = file.linkType != null
        ? pendingCoverType(file.linkType!)
        : file.mimeType == 'image/*'
            ? 'image_set'
            : uploadSourceType(name: file.name, mimeType: file.mimeType);
    return KitAddedRow(
      cover: KitCoverLead(id: file.id, type: type),
      name: file.name.isEmpty ? 'Untitled' : file.name,
      sub: sub,
      state: state,
      ready: file.status == UploadStatus.completed,
      uploading: uploading,
      progress: file.status == UploadStatus.uploading ? file.progress : null,
    );
  }
}
