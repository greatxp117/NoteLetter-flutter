import 'package:cloud_firestore/cloud_firestore.dart';

enum DocumentStatus {
  pendingUpload,
  queued,
  processing,
  complete,
  error,
  skipped,

  /// A status this build does not know, or none at all (F-182). `status` is
  /// written by the backend alone and a later one may write a token this
  /// client has never seen; web fails a source only on a literal `error` or
  /// `skipped` and draws anything else as in progress (`procPill`'s
  /// *Processing*). So does this client: never Failed, never in For your
  /// review, never offered Retry — `fn_retry_document` would 409 it. No stall
  /// clock judges it. Every screen counts it as work in progress
  /// (`shared/stalled.dart` `docPhase`), exactly as on web.
  unknown;

  static DocumentStatus fromString(String? s) {
    switch (s) {
      case 'pending_upload':
        return DocumentStatus.pendingUpload;
      case 'queued':
        return DocumentStatus.queued;
      case 'processing':
        return DocumentStatus.processing;
      case 'complete':
        return DocumentStatus.complete;
      case 'error':
        return DocumentStatus.error;
      case 'skipped':
        return DocumentStatus.skipped;
      default:
        return DocumentStatus.unknown;
    }
  }
}

/// Epoch-ms conversion at the read boundary (INV-06) — null-safe, never
/// passes a raw Firestore Timestamp into UI/state.
int? tsMs(dynamic value) {
  if (value == null) return null;
  if (value is Timestamp) return value.millisecondsSinceEpoch;
  if (value is int) return value;
  return null;
}

/// `/documents/{docId}` — field skeleton per contract data-model.md.
/// `embedding` is not a document field (only chunks carry it); nothing to
/// strip here (INV-05 applies to chunk/tag reads).
///
/// Tags are read from `tag_ids` (data-model.md) — the 1.0.0 spec named this
/// `tags`, which was extraction drift; the backend has always written
/// `tag_ids`. Docs created before 1.1.0 also carry a vestigial empty `tags`
/// field, so reading `tags` would drop their real tags — read `tag_ids` only.
///
/// Deliberately absent: `display_html` (1.1.0, ADR-002 — no longer stored;
/// clients assemble reading content from chunks) and `questions` (1.5.0,
/// ADR-008 — deprecated; summaries are free-structured prose, no client
/// renders "Questions to consider").
class Document {
  final String id;
  final String userId;
  final String title;
  final String type;
  final String? mimeType;
  final DocumentStatus status;
  final String? sourceUrl;
  final String? gcsPath;

  /// `gcs_paths` — an image set's pages, in upload order (data-model.md).
  /// Empty on every other document. Read for Re-process's "has an original"
  /// (5.27.0, ADR-183): a set has no single `gcs_path`.
  final List<String> gcsPaths;

  /// `source_passage` (2.31.0, ADR-032) — present only on a document filed
  /// from text a reader selected on a page; null on every other document.
  /// Kept whole and never switched on (`source` is an open vocabulary): what
  /// a client asks is only whether it is there — Re-process is not offered
  /// on a passage, which has no original to read again.
  final Map<String, dynamic>? sourcePassage;

  final int? createdAt;
  final int? processedAt;
  final int? chunkCount;
  final int? wordCount;
  final String? summary;
  final List<String> keyPoints;
  final List<String> themes;
  final List<String> tagIds;
  final String? thumbnailUrl;

  /// podcast only (2.7.0, ADR-016): the resolved RSS `<enclosure>` MP3 URL, so
  /// the reader can play the real episode against the transcript's real
  /// timestamps. Null for every other type and every pre-2.7.0 doc.
  final String? sourceAudioUrl;

  /// `source_audio_path` (5.102.0, ADR-295): the Storage path of a short
  /// video's OWN audio, kept by its reading (`audio/sources/{docId}.mp3`).
  /// Not a URL — Listen plays it from `fn_get_raw_document_url`'s
  /// `audio_url`, signed per request. Absent on every other document and on
  /// a short video read before 5.102.0 until it is re-processed. One of the
  /// three ways a document has its own audio (reader.md §Header).
  final String? sourceAudioPath;

  /// `duration_seconds` (data-model.md, documented 4.108.0, ADR-143; written
  /// since 2.7.0): the length of the media the document was made from, as its
  /// source reports it — a podcast's `itunes:duration`, `ffprobe` of an
  /// uploaded recording or video, yt-dlp's for a short video or a YouTube
  /// Whisper fallback. Null where nothing measured it. The reader's Listen
  /// stat draws it, and only for a document with its own audio.
  final num? durationSeconds;

  /// The TTS narration `fn_generate_audio` wrote (`audio_url`). This model did
  /// not read it until 2026-09-22, so a narration that already existed was
  /// never loaded: the Listen panel offered "Generate audio" again — a paid
  /// call, Listen being paid-only since 4.79.0 — where web and iOS play it.
  final String? audioUrl;

  /// article-from-screenshot only (2.8.0, ADR-017): a durable, directly
  /// renderable URL to the captured screenshot, carried as the document's
  /// SECOND source alongside [sourceUrl]. Provenance, not content — never in
  /// chunk HTML. Null for every other document and every pre-2.8.0 doc.
  final String? sourceImageUrl;

  /// 2.13.0 (ADR-020) — the source's own byline. Extracted on every URL ingest
  /// since 1.0.0 and persisted by nobody until 2.13.0, so null on every older
  /// document and on every source with no byline (pdf/docx/image/plain).
  final String? author;

  /// 2.13.0 — an ISO `YYYY-MM-DD` **string**, deliberately NOT a Timestamp:
  /// INV-06 does not apply. It is the source's claim about itself, not an
  /// instant we observed, and converting it renders an article published
  /// "January 3" as "January 2" for every reader west of UTC. Format it as a
  /// calendar date with no timezone conversion, and never substitute
  /// [createdAt] — "when you saved it" and "when it was published" differ.
  final String? publishDate;

  /// 2.19.0 (ADR-024) — which half of the pipeline is running. Meaningful ONLY
  /// while [status] is processing, cleared at every terminal write. Open
  /// vocabulary (`extraction` | `embedding` today): render an unknown value
  /// neutrally, never as an error, and never render the raw token to a user.
  final String? processingStage;

  /// 4.74.0 (ADR-108) — the moment this run stops being believable, in epoch
  /// millis. Computed and stored by the BACKEND from its own deploy deadlines,
  /// so no client carries a threshold and no client can drift from the
  /// endpoint that referees the retry. Meaningful ONLY while [status] is
  /// `queued` (5.3.0, ADR-161: stamped 24 h out wherever a run token is
  /// minted) or `processing` (the claim overwrites it with the extraction
  /// deadline), cleared at every terminal write. `null` on every pre-4.74.0
  /// document, on a `queued` row no task was enqueued for, and on every
  /// document that is not mid-pipeline — and null is **not** stalled: absence
  /// is not evidence.
  final int? processingStallsAt;

  /// 4.100.0 (ADR-135, INV-30) — when the reader dismissed this source from For
  /// your review, in epoch millis; null while it is in the set. Written only by
  /// `fn_review_documents`, and cleared by every re-entry into a failure, so a
  /// retry that fails again brings it back.
  final int? reviewDismissedAt;

  /// Is this run past its own stall moment? One comparison, no threshold:
  /// `status ∈ {queued, processing} && now > processing_stalls_at`.
  ///
  /// `fn_chunk_and_embed` is Pub/Sub-triggered with no retry, so a run its host
  /// kills is simply gone and the document stays `processing` for ever. Drawn
  /// as a live spinner it is indistinguishable from work in progress — which is
  /// what this answers. Since 5.3.0 (ADR-161) a run that never STARTED is the
  /// same picture one state earlier: a task that fails before its claim writes
  /// nothing, and the document stays `queued` for ever — so every enqueue that
  /// mints a run token stamps a deadline 24 h out, and `queued` is judged by
  /// it too. A `queued` with no stamp (a passage, a pre-5.3.0 row) is never
  /// stalled. Pass [now] so one clock moves every row together.
  bool isStalled([DateTime? now]) {
    if (status != DocumentStatus.processing &&
        status != DocumentStatus.queued) {
      return false;
    }
    final at = processingStallsAt;
    if (at == null) return false;
    return (now ?? DateTime.now()).millisecondsSinceEpoch > at;
  }

  /// 3.1.0 (ADR-039) — the reader finished this document. Written ONLY by
  /// `fn_set_read_state`, never by a client, and reversible. Deliberately not
  /// derivable from chunk coverage: reading every passage and declaring
  /// yourself done are different claims, and only the second is reversible.
  final int? finishedAt;

  /// 2.31.2 (ADR-032, INV-16) — the reader pinned this source for the next
  /// letter. A Timestamp rather than a boolean so overflow beyond the per-letter
  /// cap is carried oldest-first rather than dropped. Cleared only by a letter
  /// that actually carried the document.
  final int? nextLetterRequestedAt;

  final String? errorMessage;

  /// 4.47.0 (ADR-085) — the owner's standing instruction to index this document
  /// even where the image classifier would decline to. Written `true` only by
  /// `fn_retry_document {force: true}` and never cleared, so a `skipped`
  /// document carrying it has already had its appeal heard. Absent (→ false) on
  /// every document nobody has forced.
  final bool forceProcess;

  /// 4.48.0 (ADR-085 §7) — why a `skipped` document was skipped. **Closed**
  /// vocabulary, unlike `image_classification`, so a client may switch on it:
  /// `no_text_content` · `unresolved_article` · `already_in_library` ·
  /// `already_in_library_not_uploaded` (the last two 5.50.0, ADR-202, INV-37:
  /// a COPY of a picture the library already holds — [isPictureCopy]).
  /// `null` on every non-skipped document. The distinction drives the row: the appeal stays on offer on
  /// `unresolved_article` even after `force_process` is true. Its reason changed
  /// at 4.60.0 (ADR-085 §8) — a forced run no longer runs the lookup at all, so
  /// that pair can no longer be produced, and the clause is now the rescue for
  /// the documents stranded in it by the old rule, which without it would have
  /// no control at all.
  final String? skipReason;

  /// 5.50.0 (ADR-202, INV-37) — the ORIGINAL a copy names: the document the
  /// library already held when this picture arrived again. Present only on a
  /// copy (`skip_reason` `already_in_library` / `…_not_uploaded`); the row's
  /// View opens it, never the copy, which has nothing of its own to read.
  /// Cleared by the claim of an Add anyway.
  final String? duplicateOf;

  /// `source_capture.asset_key` (INV-14) — the camera roll's key for the photo
  /// this document came from; null for every other road. Read for one thing:
  /// a copy recognised before its upload (`already_in_library_not_uploaded`)
  /// can be added anyway only by the phone whose ledger holds this key
  /// (`features/picture-dedupe.md` §Add anyway). Opaque, never parsed.
  final String? captureAssetKey;

  /// 5.105.0 (ADR-297) — a Notes volume's shelf: `notes_volume.tag_id`, the
  /// shelf whose quick notes this volume holds, or null for Unshelved notes
  /// (and for every document that is no volume — [isNotesVolume] tells the
  /// two apart). Fixed at creation.
  final String? notesVolumeTagId;

  /// `notes_volume` is present: this row is a Notes volume.
  final bool isNotesVolume;

  /// How this document came in, as a copy's Compare says it (5.51.0, ADR-202
  /// addendum 1; `shared/picture_copy.dart` [howPhrase]) — read for that one
  /// sentence and nothing else:
  /// * [fromCameraRoll] — it carries `source_capture`;
  /// * [cloudProvider] — `cloud_placement.provider` (an open id, named through
  ///   the providers table);
  /// * [uploadOrigin] — `upload_origin`, the client's word (`computer` ·
  ///   `phone` · `share_sheet`); null on every upload before 5.51.0.
  final bool fromCameraRoll;
  final String? cloudProvider;
  final String? uploadOrigin;

  /// `picture.width` × `picture.height` (5.50.0) — the picture's upright pixel
  /// size, drawn only by a copy's Compare. Its hashes are never read here.
  final int? pictureWidth;
  final int? pictureHeight;

  /// A copy of a picture the library already holds (5.50.0, ADR-202): a
  /// `skipped` document whose CLOSED `skip_reason` says so. Nothing failed and
  /// the reader lost nothing, so its row is muted, never failure-styled
  /// (`screens/sources.md` §Document processing).
  bool get isPictureCopy =>
      status == DocumentStatus.skipped &&
      (skipReason == 'already_in_library' ||
          skipReason == 'already_in_library_not_uploaded');

  /// The stored weight (`source_priority`, 0.0–1.0). **Null when the
  /// document has none** — never 0.5 solved for: the reader's Priority row
  /// draws the stored number, and a figure for a field nobody wrote would be
  /// one invented (reader.md §Source priority).
  final double? sourcePriority;

  /// `source_priority_set_at` (4.118.0, ADR-155) — present only once the
  /// READER chose a priority; `fn_update_document {sourcePriority: null}`
  /// deletes it. **Absent is the default, whatever [sourcePriority] holds**:
  /// every creator writes 0.5 and no stamp, so which segment of the Priority
  /// row is lit is read off this, never off the number.
  final int? sourcePrioritySetAt;

  /// INV-03a — OPENED. Bumped by `doc_opened` and, since 4.0.0, by nothing
  /// else: expanding a search hit no longer clears a source's unread dot.
  final int viewCount;
  final int? lastViewedAt;

  /// 4.6.0 (ADR-042) — the shape this document's content was reduced to,
  /// independent of `type`: `recipe` today. **Open vocabulary**, so no client
  /// switches exhaustively on it. Non-null means the stored chunks are a
  /// DISTILLATION, not the source's full text.
  final String? contentForm;

  /// 4.6.0 (ADR-042) — a durable, directly renderable URL holding the full
  /// pre-distillation HTML. Provenance, **not** content: never chunked, never
  /// embedded, never in any chunk HTML. Non-null whenever [contentForm] is
  /// (INV-20b), and it is the honesty guarantee for a reduction — which is why
  /// the Original panel must offer it and nothing else may render it.
  final String? originalContentUrl;

  /// 4.6.0 (ADR-042) — the structured recipe; present iff
  /// `content_form == "recipe"`.
  final Recipe? recipe;

  /// `{ job_id, provider }` when this document was imported from a cloud
  /// provider (data-model.md). Drives the Reader source-freshness check (1.4.0).
  final Map<String, dynamic>? sourceIntegration;

  /// 5.10.0 (ADR-170) — present only while this is a **stitched scroll**: an
  /// image set whose pages were one continuous scroll, joined into one picture
  /// by the run that re-typed it `image`. Null on every other document, and on
  /// a set a later run put back. §15.1 rule 4 reads it before the bytes land.
  final DocumentStitch? stitch;

  const Document({
    required this.id,
    required this.userId,
    required this.title,
    required this.type,
    required this.status,
    this.mimeType,
    this.sourceUrl,
    this.gcsPath,
    this.gcsPaths = const [],
    this.sourcePassage,
    this.createdAt,
    this.processedAt,
    this.chunkCount,
    this.wordCount,
    this.summary,
    this.keyPoints = const [],
    this.themes = const [],
    this.tagIds = const [],
    this.thumbnailUrl,
    this.sourceAudioUrl,
    this.sourceAudioPath,
    this.durationSeconds,
    this.audioUrl,
    this.sourceImageUrl,
    this.author,
    this.publishDate,
    this.processingStage,
    this.processingStallsAt,
    this.reviewDismissedAt,
    this.finishedAt,
    this.nextLetterRequestedAt,
    this.errorMessage,
    this.forceProcess = false,
    this.skipReason,
    this.duplicateOf,
    this.captureAssetKey,
    this.notesVolumeTagId,
    this.isNotesVolume = false,
    this.fromCameraRoll = false,
    this.cloudProvider,
    this.uploadOrigin,
    this.pictureWidth,
    this.pictureHeight,
    this.sourcePriority,
    this.sourcePrioritySetAt,
    this.viewCount = 0,
    this.lastViewedAt,
    this.contentForm,
    this.originalContentUrl,
    this.recipe,
    this.sourceIntegration,
    this.stitch,
  });

  /// Apply an `fn_regenerate_summary` response (4.3.0, ADR-040).
  ///
  /// Deliberately narrow rather than a general `copyWith`: regeneration moves
  /// **exactly** `summary`, `key_points` and `themes`. The title never changes
  /// (it ripples into lists, letters and activity), and neither do passages,
  /// shelves or any counter. A general copyWith here would make it possible to
  /// carry a field the endpoint never returned, and the reader document is a
  /// one-shot fetch with no subscription to correct it.
  Document withRegeneratedSummary(Map<String, dynamic> res) {
    return Document(
      id: id,
      userId: userId,
      title: title,
      type: type,
      status: status,
      mimeType: mimeType,
      sourceUrl: sourceUrl,
      gcsPath: gcsPath,
      gcsPaths: gcsPaths,
      sourcePassage: sourcePassage,
      createdAt: createdAt,
      processedAt: processedAt,
      chunkCount: chunkCount,
      wordCount: wordCount,
      summary: res['summary'] as String? ?? summary,
      keyPoints: (res['keyPoints'] as List?)?.cast<String>() ?? keyPoints,
      themes: (res['themes'] as List?)?.cast<String>() ?? themes,
      tagIds: tagIds,
      thumbnailUrl: thumbnailUrl,
      sourceAudioUrl: sourceAudioUrl,
      sourceAudioPath: sourceAudioPath,
      durationSeconds: durationSeconds,
      audioUrl: audioUrl,
      sourceImageUrl: sourceImageUrl,
      author: author,
      publishDate: publishDate,
      processingStage: processingStage,
      processingStallsAt: processingStallsAt,
      reviewDismissedAt: reviewDismissedAt,
      finishedAt: finishedAt,
      nextLetterRequestedAt: nextLetterRequestedAt,
      errorMessage: errorMessage,
      forceProcess: forceProcess,
      skipReason: skipReason,
      duplicateOf: duplicateOf,
      captureAssetKey: captureAssetKey,
      notesVolumeTagId: notesVolumeTagId,
      isNotesVolume: isNotesVolume,
      fromCameraRoll: fromCameraRoll,
      cloudProvider: cloudProvider,
      uploadOrigin: uploadOrigin,
      pictureWidth: pictureWidth,
      pictureHeight: pictureHeight,
      sourcePriority: sourcePriority,
      sourcePrioritySetAt: sourcePrioritySetAt,
      viewCount: viewCount,
      lastViewedAt: lastViewedAt,
      contentForm: contentForm,
      originalContentUrl: originalContentUrl,
      recipe: recipe,
      sourceIntegration: sourceIntegration,
      stitch: stitch,
    );
  }

  /// Fold in the counters a confirmed `doc_opened` write committed
  /// (`screens/reader.md` §Data).
  ///
  /// Narrow for the same reason [withRegeneratedSummary] is: `doc_opened`
  /// moves **exactly** `view_count` and `last_viewed_at`, and it is applied
  /// only once the transaction has confirmed — never a guess made before it
  /// (ADR-022). Rendering the fetched snapshot unmodified is what showed
  /// `Views 0 · Last read Never` for a whole session on a first open.
  Document withReadLogged({required int viewCount, required int lastViewedAt}) {
    return Document(
      id: id,
      userId: userId,
      title: title,
      type: type,
      status: status,
      mimeType: mimeType,
      sourceUrl: sourceUrl,
      gcsPath: gcsPath,
      gcsPaths: gcsPaths,
      sourcePassage: sourcePassage,
      createdAt: createdAt,
      processedAt: processedAt,
      chunkCount: chunkCount,
      wordCount: wordCount,
      summary: summary,
      keyPoints: keyPoints,
      themes: themes,
      tagIds: tagIds,
      thumbnailUrl: thumbnailUrl,
      sourceAudioUrl: sourceAudioUrl,
      sourceAudioPath: sourceAudioPath,
      durationSeconds: durationSeconds,
      audioUrl: audioUrl,
      sourceImageUrl: sourceImageUrl,
      author: author,
      publishDate: publishDate,
      processingStage: processingStage,
      processingStallsAt: processingStallsAt,
      reviewDismissedAt: reviewDismissedAt,
      finishedAt: finishedAt,
      nextLetterRequestedAt: nextLetterRequestedAt,
      errorMessage: errorMessage,
      forceProcess: forceProcess,
      skipReason: skipReason,
      duplicateOf: duplicateOf,
      captureAssetKey: captureAssetKey,
      notesVolumeTagId: notesVolumeTagId,
      isNotesVolume: isNotesVolume,
      fromCameraRoll: fromCameraRoll,
      cloudProvider: cloudProvider,
      uploadOrigin: uploadOrigin,
      pictureWidth: pictureWidth,
      pictureHeight: pictureHeight,
      sourcePriority: sourcePriority,
      sourcePrioritySetAt: sourcePrioritySetAt,
      viewCount: viewCount,
      lastViewedAt: lastViewedAt,
      contentForm: contentForm,
      originalContentUrl: originalContentUrl,
      recipe: recipe,
      sourceIntegration: sourceIntegration,
      stitch: stitch,
    );
  }

  /// Commit the shelves an accepted `fn_update_document {tagIds}` wrote
  /// (`screens/reader.md` §Document shelves, 4.83.0).
  ///
  /// Narrow for the reason the two above are: the call moves **exactly**
  /// `tag_ids`, and it is applied only once the server accepted it — the list
  /// passed is the one that was SENT, which the reader built from what it last
  /// read. Never a guess made before the call resolves.
  Document withTagIds(List<String> next) {
    return Document(
      id: id,
      userId: userId,
      title: title,
      type: type,
      status: status,
      mimeType: mimeType,
      sourceUrl: sourceUrl,
      gcsPath: gcsPath,
      gcsPaths: gcsPaths,
      sourcePassage: sourcePassage,
      createdAt: createdAt,
      processedAt: processedAt,
      chunkCount: chunkCount,
      wordCount: wordCount,
      summary: summary,
      keyPoints: keyPoints,
      themes: themes,
      tagIds: List.unmodifiable(next),
      thumbnailUrl: thumbnailUrl,
      sourceAudioUrl: sourceAudioUrl,
      sourceAudioPath: sourceAudioPath,
      durationSeconds: durationSeconds,
      audioUrl: audioUrl,
      sourceImageUrl: sourceImageUrl,
      author: author,
      publishDate: publishDate,
      processingStage: processingStage,
      processingStallsAt: processingStallsAt,
      reviewDismissedAt: reviewDismissedAt,
      finishedAt: finishedAt,
      nextLetterRequestedAt: nextLetterRequestedAt,
      errorMessage: errorMessage,
      forceProcess: forceProcess,
      skipReason: skipReason,
      duplicateOf: duplicateOf,
      captureAssetKey: captureAssetKey,
      notesVolumeTagId: notesVolumeTagId,
      isNotesVolume: isNotesVolume,
      fromCameraRoll: fromCameraRoll,
      cloudProvider: cloudProvider,
      uploadOrigin: uploadOrigin,
      pictureWidth: pictureWidth,
      pictureHeight: pictureHeight,
      sourcePriority: sourcePriority,
      sourcePrioritySetAt: sourcePrioritySetAt,
      viewCount: viewCount,
      lastViewedAt: lastViewedAt,
      contentForm: contentForm,
      originalContentUrl: originalContentUrl,
      recipe: recipe,
      sourceIntegration: sourceIntegration,
      stitch: stitch,
    );
  }

  /// This source as a page draws it while it is read again: everything it
  /// loaded, under the status its row says now.
  Document withStatus(DocumentStatus next) {
    return Document(
      id: id,
      userId: userId,
      title: title,
      type: type,
      status: next,
      mimeType: mimeType,
      sourceUrl: sourceUrl,
      gcsPath: gcsPath,
      gcsPaths: gcsPaths,
      sourcePassage: sourcePassage,
      createdAt: createdAt,
      processedAt: processedAt,
      chunkCount: chunkCount,
      wordCount: wordCount,
      summary: summary,
      keyPoints: keyPoints,
      themes: themes,
      tagIds: tagIds,
      thumbnailUrl: thumbnailUrl,
      sourceAudioUrl: sourceAudioUrl,
      sourceAudioPath: sourceAudioPath,
      durationSeconds: durationSeconds,
      audioUrl: audioUrl,
      sourceImageUrl: sourceImageUrl,
      author: author,
      publishDate: publishDate,
      processingStage: processingStage,
      processingStallsAt: processingStallsAt,
      reviewDismissedAt: reviewDismissedAt,
      finishedAt: finishedAt,
      nextLetterRequestedAt: nextLetterRequestedAt,
      errorMessage: errorMessage,
      forceProcess: forceProcess,
      skipReason: skipReason,
      duplicateOf: duplicateOf,
      captureAssetKey: captureAssetKey,
      notesVolumeTagId: notesVolumeTagId,
      isNotesVolume: isNotesVolume,
      fromCameraRoll: fromCameraRoll,
      cloudProvider: cloudProvider,
      uploadOrigin: uploadOrigin,
      pictureWidth: pictureWidth,
      pictureHeight: pictureHeight,
      sourcePriority: sourcePriority,
      sourcePrioritySetAt: sourcePrioritySetAt,
      viewCount: viewCount,
      lastViewedAt: lastViewedAt,
      contentForm: contentForm,
      originalContentUrl: originalContentUrl,
      recipe: recipe,
      sourceIntegration: sourceIntegration,
      stitch: stitch,
    );
  }

  /// Commit the priority an accepted `fn_update_document {sourcePriority}`
  /// wrote (`screens/reader.md` §Source priority; 4.118.0, ADR-155).
  ///
  /// Narrow for the reason the three above are, and applied only once the
  /// server accepted the write. `null` is the reset: the server stores 0.5 and
  /// deletes the stamp. A number is stamped with the SERVER's time, which this
  /// screen never draws — only whether there is one — so a stamp already read
  /// is kept and a first one is marked now (as the reference's `onSaved`).
  Document withSourcePriority(double? value) {
    return Document(
      id: id,
      userId: userId,
      title: title,
      type: type,
      status: status,
      mimeType: mimeType,
      sourceUrl: sourceUrl,
      gcsPath: gcsPath,
      gcsPaths: gcsPaths,
      sourcePassage: sourcePassage,
      createdAt: createdAt,
      processedAt: processedAt,
      chunkCount: chunkCount,
      wordCount: wordCount,
      summary: summary,
      keyPoints: keyPoints,
      themes: themes,
      tagIds: tagIds,
      thumbnailUrl: thumbnailUrl,
      sourceAudioUrl: sourceAudioUrl,
      sourceAudioPath: sourceAudioPath,
      durationSeconds: durationSeconds,
      audioUrl: audioUrl,
      sourceImageUrl: sourceImageUrl,
      author: author,
      publishDate: publishDate,
      processingStage: processingStage,
      processingStallsAt: processingStallsAt,
      reviewDismissedAt: reviewDismissedAt,
      finishedAt: finishedAt,
      nextLetterRequestedAt: nextLetterRequestedAt,
      errorMessage: errorMessage,
      forceProcess: forceProcess,
      skipReason: skipReason,
      duplicateOf: duplicateOf,
      captureAssetKey: captureAssetKey,
      notesVolumeTagId: notesVolumeTagId,
      isNotesVolume: isNotesVolume,
      fromCameraRoll: fromCameraRoll,
      cloudProvider: cloudProvider,
      uploadOrigin: uploadOrigin,
      pictureWidth: pictureWidth,
      pictureHeight: pictureHeight,
      sourcePriority: value ?? 0.5,
      sourcePrioritySetAt: value == null
          ? null
          : (sourcePrioritySetAt ?? DateTime.now().millisecondsSinceEpoch),
      viewCount: viewCount,
      lastViewedAt: lastViewedAt,
      contentForm: contentForm,
      originalContentUrl: originalContentUrl,
      recipe: recipe,
      sourceIntegration: sourceIntegration,
      stitch: stitch,
    );
  }

  factory Document.fromJson(String id, Map<String, dynamic> json) {
    return Document(
      id: id,
      userId: json['user_id'] as String? ?? '',
      title: json['title'] as String? ?? 'Untitled',
      type: json['type'] as String? ?? 'unknown',
      mimeType: json['mime_type'] as String?,
      status: DocumentStatus.fromString(json['status'] as String?),
      sourceUrl: json['source_url'] as String?,
      gcsPath: json['gcs_path'] as String?,
      gcsPaths: json['gcs_paths'] is List
          ? (json['gcs_paths'] as List).whereType<String>().toList()
          : const [],
      sourcePassage: json['source_passage'] is Map
          ? (json['source_passage'] as Map).cast<String, dynamic>()
          : null,
      createdAt: tsMs(json['created_at']),
      processedAt: tsMs(json['processed_at']),
      chunkCount: json['chunk_count'] as int?,
      wordCount: json['word_count'] as int?,
      summary: json['summary'] as String?,
      keyPoints: (json['key_points'] as List?)?.cast<String>() ?? [],
      themes: (json['themes'] as List?)?.cast<String>() ?? [],
      tagIds: (json['tag_ids'] as List?)?.cast<String>() ?? [],
      thumbnailUrl: json['thumbnail_url'] as String?,
      sourceAudioUrl: json['source_audio_url'] as String?,
      sourceAudioPath: json['source_audio_path'] as String?,
      durationSeconds: json['duration_seconds'] as num?,
      audioUrl: json['audio_url'] as String?,
      sourceImageUrl: json['source_image_url'] as String?,
      author: json['author'] as String?,
      // NOT tsMs(): publish_date is an ISO date STRING, not a Timestamp.
      publishDate: json['publish_date'] as String?,
      processingStage: json['processing_stage'] as String?,
      processingStallsAt: tsMs(json['processing_stalls_at']),
      reviewDismissedAt: tsMs(json['review_dismissed_at']),
      finishedAt: tsMs(json['finished_at']),
      nextLetterRequestedAt: tsMs(json['next_letter_requested_at']),
      errorMessage: json['error_message'] as String?,
      forceProcess: json['force_process'] as bool? ?? false,
      skipReason: json['skip_reason'] as String?,
      duplicateOf: json['duplicate_of'] as String?,
      captureAssetKey: json['source_capture'] is Map
          ? (json['source_capture'] as Map)['asset_key'] as String?
          : null,
      notesVolumeTagId: json['notes_volume'] is Map
          ? (json['notes_volume'] as Map)['tag_id'] as String?
          : null,
      isNotesVolume: json['notes_volume'] is Map,
      fromCameraRoll: json['source_capture'] is Map,
      cloudProvider: json['cloud_placement'] is Map
          ? (json['cloud_placement'] as Map)['provider'] as String?
          : null,
      uploadOrigin: json['upload_origin'] as String?,
      pictureWidth: json['picture'] is Map
          ? ((json['picture'] as Map)['width'] as num?)?.toInt()
          : null,
      pictureHeight: json['picture'] is Map
          ? ((json['picture'] as Map)['height'] as num?)?.toInt()
          : null,
      sourcePriority: (json['source_priority'] as num?)?.toDouble(),
      sourcePrioritySetAt: tsMs(json['source_priority_set_at']),
      viewCount: json['view_count'] as int? ?? 0,
      lastViewedAt: tsMs(json['last_viewed_at']),
      contentForm: json['content_form'] as String?,
      originalContentUrl: json['original_content_url'] as String?,
      // Present iff `content_form == "recipe"`, but read off its own field:
      // `content_form` is an OPEN vocabulary and a client that gated the
      // object on a value it recognises would drop the structure the first
      // time the backend names a second form.
      recipe: (json['recipe'] as Map?) == null
          ? null
          : Recipe.fromJson((json['recipe'] as Map).cast<String, dynamic>()),
      sourceIntegration: (json['source_integration'] as Map?)?.cast<String, dynamic>(),
      stitch: DocumentStitch.fromJson(json['stitch']),
    );
  }
}

/// `documents.stitch` (5.10.0, ADR-170; data-model.md) — the record of a
/// stitched scroll. Only what a client draws is read: the frame count for the
/// caption, the picture's size so §15.1 rule 4 can draw it tall before the
/// bytes arrive. `joins` and `order` are the backend's account of the stitch.
class DocumentStitch {
  final int frameCount;
  final int? width;
  final int? height;

  const DocumentStitch({required this.frameCount, this.width, this.height});

  /// More than twice as tall as wide — the §15.1 rule 4 threshold.
  bool get tall => width != null && height != null && height! > 2 * width!;

  /// Null for an absent, null or malformed record: a caption saying "Joined
  /// from 0 screenshots" is worse than no caption.
  static DocumentStitch? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final n = (raw['frame_count'] as num?)?.toInt();
    if (n == null || n < 2) return null;
    return DocumentStitch(
      frameCount: n,
      width: (raw['width'] as num?)?.toInt(),
      height: (raw['height'] as num?)?.toInt(),
    );
  }
}

/// One ingredient group (`recipe.ingredients[]`, 4.6.0 ADR-042).
///
/// [group] is `null` where the source did not group — and a single-group
/// recipe renders no heading at all (§5.4): a heading invented over an
/// ungrouped list says the source made a distinction it did not make.
class RecipeGroup {
  final String? group;
  final List<String> items;

  const RecipeGroup({this.group, this.items = const []});

  factory RecipeGroup.fromJson(Map<String, dynamic> j) => RecipeGroup(
        group: j['group'] as String?,
        items: (j['items'] as List?)?.map((e) => '$e').toList() ?? const [],
      );
}

/// One method step (`recipe.steps[]`).
///
/// [start] is a float seconds offset **or null**, and null far more often than
/// not: INV-20(c) makes the backend refuse to estimate rather than guess. A
/// client MUST NOT fill the gap — no interpolation, no proportional guess, no
/// falling back to the manuscript's own `data-start` (a distilled document has
/// none). Showing the time without making it seek conforms; seeking to the
/// wrong place does not.
class RecipeStep {
  final String text;
  final String? imageId;
  final double? start;

  const RecipeStep({required this.text, this.imageId, this.start});

  factory RecipeStep.fromJson(Map<String, dynamic> j) => RecipeStep(
        text: j['text'] as String? ?? '',
        imageId: j['image_id'] as String?,
        start: (j['start'] as num?)?.toDouble(),
      );
}

/// The structured recipe (`document.recipe`, 4.6.0 ADR-042) — present iff
/// `content_form == "recipe"`.
///
/// It is **not** what makes the document readable: the chunk HTML already IS
/// the recipe (ADR-042 §3), so a client that reads none of these fields still
/// renders a complete one. What the structure buys is the checkable list, the
/// step-bound pictures and the step times.
///
/// [yield_] and the three times are **strings as the source stated them**, and
/// `null` where it did not state them — never inferred, the same posture as
/// `author`/`publish_date`. An omitted stat is ABSENT from the row, never a
/// zero and never an em-dash: a placeholder reads as a measured value.
class Recipe {
  final String title;
  final String? yield_;
  final String? prepTime;
  final String? cookTime;
  final String? totalTime;
  final List<RecipeGroup> ingredients;
  final List<RecipeStep> steps;
  final List<String> notes;

  /// `data-nl-image-id` content hashes matching `images[]` — the pictures no
  /// step claimed, rendered as the trailing gallery (the first is the lead).
  final List<String> gallery;

  const Recipe({
    required this.title,
    this.yield_,
    this.prepTime,
    this.cookTime,
    this.totalTime,
    this.ingredients = const [],
    this.steps = const [],
    this.notes = const [],
    this.gallery = const [],
  });

  factory Recipe.fromJson(Map<String, dynamic> j) => Recipe(
        title: j['title'] as String? ?? '',
        yield_: j['yield'] as String?,
        prepTime: j['prep_time'] as String?,
        cookTime: j['cook_time'] as String?,
        totalTime: j['total_time'] as String?,
        ingredients: (j['ingredients'] as List?)
                ?.whereType<Map>()
                .map((e) => RecipeGroup.fromJson(e.cast<String, dynamic>()))
                .toList() ??
            const [],
        steps: (j['steps'] as List?)
                ?.whereType<Map>()
                .map((e) => RecipeStep.fromJson(e.cast<String, dynamic>()))
                .toList() ??
            const [],
        notes: (j['notes'] as List?)?.map((e) => '$e').toList() ?? const [],
        gallery: (j['gallery'] as List?)?.map((e) => '$e').toList() ?? const [],
      );
}
