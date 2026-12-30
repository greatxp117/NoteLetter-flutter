import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;

import '../shared/cooldown.dart';
import '../shared/priority.dart';
import 'api_service.dart';

/// Where an upload came from, in the closed words `fn_create_upload_session`
/// takes as `origin` (5.51.0, ADR-202 addendum 1; `data-model.md`
/// `upload_origin`). Only a copy's Compare sheet reads it back — *Uploaded
/// from your phone* — so the word is the client's, said once per upload, and
/// a value outside the set is a 400 by name.
abstract final class UploadOrigin {
  static const computer = 'computer';
  static const phone = 'phone';
  static const shareSheet = 'share_sheet';

  /// This app's own picker and quick add: `phone` (the spec's word for the
  /// app's picker on a phone). The same build served in a desktop browser is
  /// a computer, as web's `uploadOrigin()` says for one.
  static String get app => kIsWeb &&
          defaultTargetPlatform != TargetPlatform.iOS &&
          defaultTargetPlatform != TargetPlatform.android
      ? computer
      : phone;
}

/// A capture's id (5.99.0, ADR-292; `api/ingest.md` §The capture inbox): a v4
/// UUID the client mints, in lowercase — the rules refuse any other form, and
/// it is the id its document is filed under, `documents/{id}`.
String mintCaptureId([Random? random]) {
  final r = random ?? Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40; // version 4
  b[8] = (b[8] & 0x3f) | 0x80; // RFC 4122 variant
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
      '${h.substring(16, 20)}-${h.substring(20)}';
}

/// A `note` capture's fields (5.114.0, ADR-307; `api/notes.md` §A note as a
/// capture), as Firestore REST's typed values: exactly the rules'
/// `captureNote` key set but `created_at`, which the commit's `REQUEST_TIME`
/// transform writes. The words go as written — trimming, and the empty and
/// overlong sentences, are the core's — and the shelves only when some were
/// chosen: an absent key is left out, never null. No priority and no pin: a
/// note is no source. Web `noteCaptureFields`.
Map<String, dynamic> noteCaptureFields(
    String uid, String text, List<String>? tagIds) {
  Map<String, dynamic> str(String v) => {'stringValue': v};
  return {
    'user_id': str(uid),
    'status': str('pending'),
    'kind': str('note'),
    'text': str(text),
    if (tagIds != null && tagIds.isNotEmpty)
      'tag_ids': {
        'arrayValue': {'values': [for (final t in tagIds) str(t)]},
      },
  };
}

/// The uid a Firebase ID token names (`user_id`, else `sub`), read from the
/// token the write is signed with — the extension's `uidOf`. Null for anything
/// that is not a readable JWT; the caller then takes the endpoint.
String? tokenUid(String idToken) {
  try {
    final parts = idToken.split('.');
    if (parts.length < 2) return null;
    final claims = jsonDecode(utf8.decode(base64Url.decode(
        base64Url.normalize(parts[1])))) as Map<String, dynamic>;
    final uid = claims['user_id'] ?? claims['sub'];
    return uid is String && uid.isNotEmpty ? uid : null;
  } catch (_) {
    return null;
  }
}

/// The shelves a reader chose (5.73.0, ADR-238, INV-38; web `chosenShelves`):
/// the `tagIds` key, or nothing at all with none chosen.
Map<String, dynamic> _chosenShelves(List<String>? tagIds) =>
    tagIds == null || tagIds.isEmpty ? const {} : {'tagIds': tagIds};

/// `purposeText`'s bound (api/newsletter.md, 5.48.0; web `MISSION_MAX`).
/// Since 5.61.0 `fn_newsletter_settings` refuses a longer one with a 400, as it
/// refuses every other key out of bounds (until then it kept the first 1000
/// characters without a word), so every field that writes the mission (Letter
/// settings' *Your librarian*, onboarding's mission box) stops there as the
/// reader types (§6.9: no counter) and never sends what would be refused. Not
/// Suggest shelves' `purposeMax`, which is `fn_suggest_tags`' own 2000.
const missionMax = 1000;

/// `fn_import_from_cloud`'s caps are PER REQUEST (cloud-storage.md
/// §Validation): ≤20 `folder_ids` and ≤50 `file_ids`, and over either is a
/// 400, never a truncation. The folder cap is also the reader's — every
/// request naming folders replaces `sync_config.folder_ids`, so folders are
/// never split — but the file cap is not (5.56.0, ADR-208): [Api.importFromCloud]
/// sends more files as batches. Web `IMPORT_FOLDER_CAP` / `IMPORT_FILE_BATCH`.
const int kImportFolderCap = 20;
const int kImportFileBatch = 50;

/// The jobs window (screens/sources.md §Import job status): the 50 newest,
/// and while a kickoff is held, wide enough to hold all of it plus the
/// window's ordinary reach — `max(50, queued_files + 50)`, at most 500 (the
/// held-jobs query's bound). A 130-file import otherwise showed 50 rows,
/// "… of 50 imported", and a completion notice that counted 50 (5.56.0,
/// ADR-208). Web `IMPORT_JOBS_WINDOW` / `importJobsWindow`.
const int kImportJobsWindow = 50;
int importJobsWindow(int? queuedFiles) {
  final w = (queuedFiles ?? 0) + kImportJobsWindow;
  if (w < kImportJobsWindow) return kImportJobsWindow;
  return w > 500 ? 500 : w;
}

/// How far a batched import got before a refusal (5.56.0, ADR-208): the
/// 202s' sums, and which files went and which did not. Web `e.partial`.
class ImportPartial {
  final int queuedFolders;
  final int queuedFiles;
  final List<String> sent;
  final List<String> unsent;
  const ImportPartial({
    required this.queuedFolders,
    required this.queuedFiles,
    required this.sent,
    required this.unsent,
  });
}

/// A refusal AFTER an accepted batch: what the earlier 202s queued IS queued,
/// so the caller must say so and keep the rest. It is the refusal itself (an
/// [ApiException] with its status, code and sentence), so a site that does
/// not know about batches still renders the server's words. A refusal of the
/// FIRST request is thrown as it comes — nothing was queued.
class ImportPartialException extends ApiException {
  final ImportPartial partial;
  ImportPartialException(ApiException cause, this.partial)
      : super(cause.statusCode, cause.message,
            errorCode: cause.errorCode,
            requestId: cause.requestId,
            serverSentence: cause.serverSentence,
            retryAfterS: cause.retryAfterS);
}

/// Canonical request-builder layer — the Flutter mirror of the web reference
/// `src/api.js` and iOS `Networking/`. One thin method per contracted endpoint
/// that builds the exact `{endpoint, method, body}` the contract fixtures pin
/// (canonical field names, conditional keys) and delegates to [ApiService].
///
/// These builders NEVER swallow errors — an [ApiException] propagates so the
/// caller (a notifier) can surface copy. State notifiers call through here so
/// the app's live requests are byte-identical to what `test/contract/
/// api_requests_test.dart` verifies against `fixtures/api/*`.
class Api {
  static final Api instance = Api._();
  Api._();

  final ApiService _http = ApiService.instance;

  // ── Uploads (INV-08) ──────────────────────────────────────────────────────

  /// [origin] (5.51.0): [UploadOrigin]'s word, omitted when none is given —
  /// the closed set refuses anything else by name.
  ///
  /// [tagIds] (5.73.0, ADR-238, INV-38): the shelves the reader chose. No key
  /// at all with none chosen, so a plain add is byte for byte what it was. The
  /// closed key set is the server's, and it refuses what this cannot build.
  ///
  /// [weight] (5.101.0, ADR-294): kit §20.4's priority and pin, the same way —
  /// no key for either at its default.
  Future<Map<String, dynamic>> createUploadSession(
          String filename, String mimeType, int size,
          {String? origin,
          List<String>? tagIds,
          AddWeight weight = AddWeight.none}) =>
      _http.post('/fn_create_upload_session', data: {
        'filename': filename,
        'mimeType': mimeType,
        'size': size,
        'origin': ?origin,
        ..._chosenShelves(tagIds),
        ...weight.keys,
      });

  /// Multi-image note: one session over N image parts (contract 1.1.0).
  /// [tagIds] and [weight] as [createUploadSession], on the set's one document.
  Future<Map<String, dynamic>> createMultiImageSession(
          List<Map<String, dynamic>> files, String? title,
          {List<String>? tagIds, AddWeight weight = AddWeight.none}) =>
      _http.post('/fn_create_multi_image_session', data: {
        'files': files,
        'title': ?title,
        ..._chosenShelves(tagIds),
        ...weight.keys,
      });

  Future<Map<String, dynamic>> signalUploadsComplete(String docId) =>
      _http.post('/fn_signal_uploads_complete', data: {'docId': docId});

  /// One camera-roll photo's upload session (2.18.0, ADR-023, INV-14;
  /// `spec/api/uploads.md`). The closed key set is `assetKey · filename ·
  /// mimeType · size · capturedAt · width · height · pictureHash · precheck ·
  /// force` (the last five 5.50.0, ADR-202, INV-37), and every optional key is
  /// OMITTED, never null, when it has no value: the server refuses a key
  /// outside the set by name, and a null where it wants a number. The answer
  /// carries `duplicate` and, since 5.50.0, `duplicateOf` on every answer;
  /// reading it is the sweep's (`CaptureSession`).
  ///
  /// `capturedAt` goes out as the Swift app sent it — `ISO8601DateFormatter`'s
  /// default, UTC, whole seconds: `2026-10-04T09:00:00Z`.
  ///
  /// * `size` — the staged bytes; absent on a [precheck], which is asked
  ///   BEFORE the photo is read.
  /// * `width`, `height`, `pictureHash` — the photo's size as the library
  ///   records it and the hash of its pre-filter thumbnail: with
  ///   `capturedAt`, the four values the server's check needs.
  /// * [precheck] — ask only whether the library already holds this photo;
  ///   nothing is written for one it does not.
  /// * [force] — Add anyway, from the phone that holds the photo.
  Future<Map<String, dynamic>> createCaptureSession({
    required String assetKey,
    required String filename,
    required String mimeType,
    int? size,
    DateTime? capturedAt,
    int? width,
    int? height,
    String? pictureHash,
    bool precheck = false,
    bool force = false,
  }) =>
      _http.post('/fn_create_capture_session', data: {
        'assetKey': assetKey,
        'filename': filename,
        'mimeType': mimeType,
        'size': ?size,
        if (capturedAt != null) 'capturedAt': captureInstant(capturedAt),
        'width': ?width,
        'height': ?height,
        'pictureHash': ?pictureHash,
        if (precheck) 'precheck': true,
        if (force) 'force': true,
      });

  /// `capturedAt`'s wire form: UTC, whole seconds (sub-second truncated, as
  /// `ISO8601DateFormatter` does), `Z`.
  static String captureInstant(DateTime at) {
    final u = at.toUtc();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${u.year.toString().padLeft(4, '0')}-${two(u.month)}-${two(u.day)}'
        'T${two(u.hour)}:${two(u.minute)}:${two(u.second)}Z';
  }

  // ── Ingest (INV-07) ───────────────────────────────────────────────────────

  /// The single URL-ingest endpoint; `type` is client-detected (INV-07).
  /// [tagIds] and [weight] as [createUploadSession]; a playlist files every
  /// video on them.
  Future<Map<String, dynamic>> ingestUrl(String url, String type,
          {List<String>? tagIds, AddWeight weight = AddWeight.none}) =>
      _http.post('/fn_ingest_url', data: {
        'url': url,
        'type': type,
        ..._chosenShelves(tagIds),
        ...weight.keys,
      });

  /// A shared link as a CAPTURE (5.99.0, ADR-292, INV-45; `api/ingest.md`
  /// §The capture inbox): one create on `captures/{id}`, byte-for-byte the
  /// browser extension's `commitCaptures` — the absence asserted by the
  /// server, `created_at` the request time. `fn_file_capture` files it as
  /// `documents/{id}` in the background, through `fn_ingest_url`'s own code.
  ///
  /// [id] is the caller's, minted once for one shared link and sent again with
  /// it, and [_writeCapture] reads what the answer means.
  ///
  /// True when it landed. False when it must take [ingestUrl] instead: the
  /// rules refused it (a bare 403, which the endpoint turns into a sentence or
  /// files, 5.99.1), or no uid could be read from the token. Never for a
  /// playlist, whose count is the endpoint's answer — the caller keeps that.
  ///
  /// [weight] (5.101.0): `source_priority` and `include_in_next_letter`, each
  /// only when chosen ([AddWeight.captureFields]).
  Future<bool> captureLink(String id, String url, String type,
      {List<String>? tagIds, AddWeight weight = AddWeight.none}) async {
    final token = await _http.token();
    final uid = token == null ? null : tokenUid(token);
    if (uid == null) return false;
    Map<String, dynamic> str(String v) => {'stringValue': v};
    return _writeCapture(id, uid, {
      'user_id': str(uid),
      'status': str('pending'),
      'kind': str('link'),
      'url': str(url),
      'type': str(type),
      if (tagIds != null && tagIds.isNotEmpty)
        'tag_ids': {
          'arrayValue': {'values': [for (final t in tagIds) str(t)]},
        },
      ...weight.captureFields,
    });
  }

  /// The create on `captures/{id}`, for a link and for a note.
  ///
  /// A write can land and its answer be lost, so the same id is sent again and
  /// "already exists" is landed (ADR-307 §8):
  /// * true when it landed — "already exists" included, the earlier write;
  /// * a 403 is read against `captures/{id}` first: the rules see a second
  ///   create of a landed capture as an update. There and this reader's →
  ///   true; not there → false;
  /// * throws when it was not saved, or when that read failed — it says
  ///   nothing either way, and guessing "not there" would file it twice.
  Future<bool> _writeCapture(
      String id, String uid, Map<String, dynamic> fields) async {
    final landed = await _http.commit({
      'writes': [
        {
          'update': {
            'name': 'projects/noteletter-7a111/databases/(default)/documents/'
                'captures/$id',
            'fields': fields,
          },
          'currentDocument': {'exists': false},
          'updateTransforms': [
            {'fieldPath': 'created_at', 'setToServerValue': 'REQUEST_TIME'},
          ],
        },
      ],
    });
    if (landed) return true;
    final there = await _http.readDocument('captures/$id');
    final owner = there?['user_id'];
    return owner is Map && owner['stringValue'] == uid;
  }

  /// A share sheet holding photos or a file wakes the endpoints its add may
  /// call (5.99.0, ADR-292): an unsigned OPTIONS each, the answers ignored.
  void wakeUploads({required bool imageSet}) {
    for (final path in imageSet
        ? const ['/fn_create_multi_image_session', '/fn_signal_uploads_complete']
        : const ['/fn_create_upload_session']) {
      _http.wake(path);
    }
  }

  // ── Documents (INV-04) ────────────────────────────────────────────────────

  /// Metadata edit (tag assignment, source priority). `updates` carries only
  /// the changed fields (`tagIds`, `sourcePriority`); PATCH, mirroring web.
  Future<Map<String, dynamic>> updateDocument(
          String docId, Map<String, dynamic> updates) =>
      _http.patch('/fn_update_document', data: {'docId': docId, ...updates});

  /// Pin / unpin a source for the next letter (2.31.2, ADR-032, INV-16).
  /// `includeInNextLetter` is the request key; the stored field is
  /// `next_letter_requested_at`, a Timestamp rather than a boolean so overflow
  /// beyond the per-letter cap is CARRIED oldest-first rather than dropped.
  Future<Map<String, dynamic>> setNextLetter(String docId, bool on) =>
      updateDocument(docId, {'includeInNextLetter': on});

  // ── Study programs (2.34.0 ADR-033; reshaped 3.0.0 ADR-038) ─────────────
  Future<Map<String, dynamic>> createStudyProgram(Map<String, dynamic> body) =>
      _http.post('/fn_study_programs', data: body);

  Future<Map<String, dynamic>> updateStudyProgram(
          String programId, Map<String, dynamic> partial) =>
      _http.put('/fn_study_programs', data: {'programId': programId, ...partial});

  /// DELETE by query param, never PATCH.
  Future<Map<String, dynamic>> deleteStudyProgram(String programId) =>
      _http.delete('/fn_study_programs?programId=$programId');

  /// 429 is a COOLDOWN, not an error — render it as copy. Its wait is the
  /// PROGRAM's (4.107.0, ADR-140): the refusal arms that program's Study now.
  Future<Map<String, dynamic>> requestStudySession(String programId) =>
      withCooldown(WaitKey.studySession(programId),
          () => _http.post('/fn_request_study_session', data: {'programId': programId}));

  /// `item.due_at` (epoch ms) in the response is the schedule's answer —
  /// RENDER it, never compute it. `alreadyGraded` and `itemRetired` (INV-18)
  /// are informational and must read as recorded, never as errors.
  Future<Map<String, dynamic>> submitStudyAnswer(
          String sessionId, String qid, String grade,
          {String? answerText}) =>
      _http.post('/fn_submit_study_answer', data: {
        'sessionId': sessionId,
        'qid': qid,
        'grade': grade,
        if (answerText != null && answerText.isNotEmpty) 'answerText': answerText,
      });

  /// Start a new unit (3.0.0, ADR-038). **The reader holds the pointer** — this
  /// is always an explicit action, available with or without a syllabus, and
  /// it snapshots the coverage frontier BEFORE the new positions land.
  ///
  /// [positions] is `{documentId: chunkIndex|null}`, asked once per `reading`
  /// source at the moment of advancing; a position on a `notes` source is a
  /// 400. **Deliberately not idempotent — confirm before calling.**
  Future<Map<String, dynamic>> advanceStudyUnit(String programId,
          {Map<String, dynamic>? positions}) =>
      _http.post('/fn_study_advance_unit', data: {
        'programId': programId,
        if (positions != null && positions.isNotEmpty) 'positions': positions,
      });

  /// 3.0.0: takes **`assessments`** where 2.x took `exams`, and `unitIndexes`
  /// is gone — coverage is positional, so there is no index to be wrong about.
  Future<Map<String, dynamic>> applySyllabusPlan(
          String programId,
          String documentId,
          List<Map<String, dynamic>> units,
          List<Map<String, dynamic>> assessments) =>
      _http.post('/fn_apply_syllabus_plan', data: {
        'programId': programId,
        'documentId': documentId,
        'units': units,
        'assessments': assessments,
      });

  Future<Map<String, dynamic>> detachSyllabusPlan(String programId) =>
      _http.delete('/fn_apply_syllabus_plan?programId=$programId');

  // ── Scripture (2.23.0 / 2.24.0 / 2.26.0) ────────────────────────────────
  /// Resolve a citation to the passages the library holds (`fn_scripture_lookup`).
  /// The CLIENT parses the citation (ADR-027 §2); this asks what is behind it.
  Future<Map<String, dynamic>> scriptureLookup(String reference,
          {String? translation}) =>
      _http.post('/fn_scripture_lookup', data: {
        'reference': reference,
        if (translation != null) 'translation': translation,
      });

  /// `/users/{uid}/settings/scripture_newsletter` — its OWN closed key set,
  /// deliberately separate from the daily letter's (ADR-029). Sending a daily
  /// key here is a 400, and vice versa.
  Future<Map<String, dynamic>> updateScriptureNewsletterSettings(
          Map<String, dynamic> partial) =>
      _http.put('/fn_scripture_newsletter_settings', data: partial);

  // No GET builder: `fn_scripture_newsletter_settings` answers GET with a
  // deliberate 410 (api/scripture.md; fixture `settings-get-gone`), and the
  // settings are read through the SDK ([FirestoreService]
  // `getScriptureNewsletterSettings`). One stood here, unused, until round 3.

  /// Per-chunk shelf overrides (2.35.0, ADR-034).
  ///
  /// A chunk INHERITS its document's shelves; this records the reader's
  /// explicit deviations. Effective shelves are computed at read as
  /// `(document.tag_ids - removed) + added` — storing the computed list would
  /// go stale the moment the document's shelves change.
  ///
  /// Each entry REPLACES that chunk's overrides wholesale; both lists empty
  /// clears it, since pure inheritance is the absence of the field.
  Future<Map<String, dynamic>> updateChunkTags(
          String documentId, List<Map<String, dynamic>> overrides) =>
      _http.post('/fn_update_chunk_tags',
          data: {'documentId': documentId, 'overrides': overrides});

  /// Mark a document finished, or un-mark it (3.1.0, ADR-039).
  ///
  /// An endpoint rather than a client write because **un-finish has to be
  /// possible**: `read_events` is append-only and the rules permit a client
  /// only a `+1`, so nothing client-side could ever undo a mark. Sole writer of
  /// `finished_at` AND of the `doc_finished` event, so the automatic
  /// scroll-to-end finish and the manual control take one path.
  ///
  /// [finished] is a required boolean, never a toggle — a toggle makes the
  /// result depend on state the client may have read seconds ago, and two
  /// surfaces set it.
  Future<Map<String, dynamic>> setReadState(String docId, bool finished) =>
      _http.post('/fn_set_read_state',
          data: {'docId': docId, 'finished': finished});

  /// Favorite one passage, or stop (5.110.0, ADR-303; reader.md §Favorite a
  /// passage). [favorite] is the state WANTED, never a toggle; the answer's
  /// `favoritedAt` (epoch ms, or null) is the stored state the reader draws.
  Future<Map<String, dynamic>> setPassageFavorite(
          String chunkId, bool favorite) =>
      _http.post('/fn_set_passage_favorite',
          data: {'chunkId': chunkId, 'favorite': favorite});

  /// The shelf map's points by meaning (5.108.0, ADR-301; library.md §The
  /// shelf map): `{positions: [{tagId, x, y}], shelves, placed, passages}`,
  /// each point in [-1, 1]. The request takes no fields.
  Future<Map<String, dynamic>> shelfMap() =>
      _http.post('/fn_shelf_map', data: const <String, dynamic>{});

  Future<Map<String, dynamic>> deleteDocument(String docId) =>
      _http.post('/fn_delete_document', data: {'docId': docId});

  Future<Map<String, dynamic>> cancelDocument(String docId) =>
      _http.post('/fn_cancel_document', data: {'docId': docId});

  /// For your review's Dismiss (4.100.0, ADR-135): takes the sources out of
  /// the inbox and its count, and changes nothing else. At most 50 ids; the
  /// 200's `skipped` ids are not a failure — something else already moved
  /// them, and they leave by subscription.
  Future<Map<String, dynamic>> reviewDocuments(List<String> docIds) =>
      _http.post('/fn_review_documents',
          data: {'docIds': docIds, 'action': 'dismiss'});

  /// Start a background task (4.101.0, ADR-136; `api/tasks.md`): `kind` plus
  /// the kind's closed key set. 202 `{taskId, status}`, or 200 with
  /// `existing: true` when that subject's slot is open.
  ///
  /// Library-private (5.37.0) and used only for the proposal kinds: a screen
  /// cannot call it, so the only way to delete a shelf is [requestShelfDelete],
  /// which confirm_check binds to its §18 confirm. One public method per kind.
  Future<Map<String, dynamic>> _requestTask(
          String kind, Map<String, dynamic> fields) =>
      _http.post('/fn_request_task', data: {'kind': kind, ...fields});

  /// Delete a shelf in the background, proposing new shelves for its sources
  /// when [reshelve]. Destructive: always behind a §18 confirm. It builds its
  /// own request so the proposal issuer above never carries the delete.
  Future<Map<String, dynamic>> requestShelfDelete(String tagId,
          {required bool reshelve}) =>
      _http.post('/fn_request_task', data: {
        'kind': 'shelf_delete',
        'tagId': tagId,
        'reshelve': reshelve,
      });

  /// Propose existing sources for a shelf (`shelf_backfill`, 4.102.0).
  Future<Map<String, dynamic>> requestShelfBackfill(String tagId) =>
      _requestTask('shelf_backfill', {'tagId': tagId});

  /// Propose a split of a shelf (`shelf_split`, 4.102.0).
  Future<Map<String, dynamic>> requestShelfSplit(String tagId) =>
      _requestTask('shelf_split', {'tagId': tagId});

  /// Read a syllabus into an editable plan (`syllabus_plan`, 4.103.0).
  Future<Map<String, dynamic>> requestSyllabusPlan(
          String programId, String documentId) =>
      _requestTask('syllabus_plan',
          {'programId': programId, 'documentId': documentId});

  /// Draft a reorganization of a document (`reorg_plan`, 4.103.0).
  Future<Map<String, dynamic>> requestReorgPlan(String documentId) =>
      _requestTask('reorg_plan', {'documentId': documentId});

  /// Answer a task: `apply` (with the kind's [decision]), `dismiss` or
  /// `retry`. [decision] is sent only with `apply` — the key set is closed.
  Future<Map<String, dynamic>> resolveTask(String taskId, String action,
          [Map<String, dynamic>? decision]) =>
      _http.post('/fn_resolve_task', data: {
        'taskId': taskId,
        'action': action,
        if (decision != null) 'decision': decision,
      });

  /// Retry from the failed stage — or, with [force], index a SKIPPED image
  /// anyway (4.47.0, ADR-085). [force] widens the endpoint's callable statuses
  /// to `error | skipped` and writes `force_process: true` onto the document,
  /// which the next extraction reads: a would-be `faces`/`photo` image is
  /// re-classed from its own OCR text instead of being thrown away. Same
  /// ownership check, attempt cap and cooldown — a force is a retry and spends
  /// the same budget. `force: false` on a skipped document still 409s.
  ///
  /// One wait for both (4.107.0, ADR-140): a forced retry is a retry, so its
  /// cooldown holds Retry and Index it anyway alike.
  Future<Map<String, dynamic>> retryDocument(String docId, {bool force = false}) =>
      withCooldown(
          WaitKey.documentRetry(docId),
          () => _http.post('/fn_retry_document',
              data: {'docId': docId, if (force) 'force': true}));

  /// Signed GET URL for the original uploaded file (Reader → Original panel).
  /// Response: `{ signed_url, mime_type, doc_type, display_html, audio_url }`
  /// — `audio_url` (5.102.0, ADR-295) is the document's own audio where we
  /// hold it (an upload's object; a short video's kept track), what Listen
  /// plays and asks for again when it lapses; null otherwise.
  Future<Map<String, dynamic>> getRawDocumentUrl(String docId) =>
      _http.post('/fn_get_raw_document_url', data: {'docId': docId});

  /// TTS MP3 for the whole document (Reader → Listen panel). Response:
  /// `{ audio_url, cached }` — no duration (4.111.0): the Listen stat reads
  /// the document's stored `duration_seconds` (ADR-143), never this answer.
  /// 413 = too long, 422 = no text.
  Future<Map<String, dynamic>> generateAudio(String docId) =>
      _http.post('/fn_generate_audio', data: {'docId': docId});

  /// The letter read aloud (5.100.0, ADR-293; api/audio.md §fn_letter_audio):
  /// a 1-hour signed URL for the narration of one of the reader's daily
  /// letters, `{audio_url, cached, passages}`: `passages` says where each one
  /// begins (5.123.0, ADR-315). Asked only where [offersListen] offers it.
  Future<Map<String, dynamic>> letterAudio(String newsletterId) =>
      _http.post('/fn_letter_audio', data: {'newsletterId': newsletterId});

  /// A source's **echoes** (`fn_find_echoes`, 5.83.0, ADR-255; api/echoes.md):
  /// the passages in the reader's OTHER sources nearest this one's, read from
  /// the vectors already stored on its chunks. It embeds nothing and asks no
  /// model, so it answers with generative AI on or off.
  ///
  /// **Closed key set** `{docId, limit}` — an unknown key is a 400 naming it,
  /// so `limit` is OMITTED rather than sent null; the server's default is 6.
  /// Response: `{docId, echoes, count, compared, passages}`, the rows in the
  /// source's own order, which a client draws as given.
  Future<Map<String, dynamic>> findEchoes(String docId, {int? limit}) =>
      _http.post('/fn_find_echoes', data: {
        'docId': docId,
        if (limit != null) 'limit': limit,
      });

  // ── Quick notes (5.105.0, ADR-297, INV-46) ────────────────────────────────

  /// A note as a CAPTURE (5.114.0, ADR-307; `api/notes.md` §A note as a
  /// capture): the commit [captureLink] makes — one create on `captures/{id}`,
  /// its absence asserted by the server, `created_at` the request time — with
  /// [noteCaptureFields]. `fn_file_capture` files it as `notes/{id}` through
  /// `fn_add_note`'s own save, and answers on the capture.
  ///
  /// [id] is the caller's, minted once for these words and sent again with
  /// them (ADR-307 §8), and what the answer means is [_writeCapture]'s. False
  /// too with no uid to write under.
  ///
  /// False means [addNote] with the same words and shelves, which refuses in
  /// its own words or saves it (a note the rules hold too long — spaces
  /// around it, or emoji counted in UTF-16 units — can still be saved there).
  Future<bool> captureNote(String id, String text,
      {List<String>? tagIds}) async {
    final token = await _http.token();
    final uid = token == null ? null : tokenUid(token);
    if (uid == null) return false;
    return _writeCapture(id, uid, noteCaptureFields(uid, text, tagIds));
  }

  /// A note, filed on the shelves it is about. `tagIds` is sent only when
  /// some were chosen (the host's shelf, or §20.3's): the key set is closed,
  /// and an empty list would say "none" where nothing was said. Since 5.114.0
  /// the fallback of a [captureNote] the rules refused.
  Future<Map<String, dynamic>> addNote(String text, {List<String>? tagIds}) =>
      _http.post('/fn_add_note', data: {
        'text': text,
        if (tagIds != null && tagIds.isNotEmpty) 'tagIds': tagIds,
      });

  /// `{text}`, `{tagIds}` or both. `tagIds` is the note's WHOLE shelf list,
  /// sent even when empty — `[]` files the note in Unshelved notes.
  Future<Map<String, dynamic>> updateNote(String noteId,
          {String? text, List<String>? tagIds}) =>
      _http.post('/fn_update_note', data: {
        'noteId': noteId,
        if (text != null) 'text': text,
        if (tagIds != null) 'tagIds': tagIds,
      });

  /// A note off every shelf it is on, out of search, Ask and the next
  /// letters (§18 confirms first).
  Future<Map<String, dynamic>> deleteNote(String noteId) =>
      _http.post('/fn_delete_note', data: {'noteId': noteId});

  // ── Content editing (INV-04 / INV-10 / INV-11) ────────────────────────────

  /// Edit chunk content. Each `chunks` entry carries exactly one of `html`
  /// (1.1.0 shape, sanitized server-side) or `text` (legacy). Only the provided
  /// keys are sent — `docHtml`/`deleteChunkIds` are omitted when null.
  Future<Map<String, dynamic>> updateContent(
    String docId, {
    String? docHtml,
    List<Map<String, dynamic>>? chunks,
    List<String>? deleteChunkIds,
  }) {
    final body = <String, dynamic>{'docId': docId};
    if (docHtml != null) body['docHtml'] = docHtml;
    if (chunks != null) body['chunks'] = chunks;
    if (deleteChunkIds != null) body['deleteChunkIds'] = deleteChunkIds;
    return _http.post('/fn_update_content', data: body);
  }

  // ── Search (INV-01 / INV-05) ──────────────────────────────────────────────

  Future<Map<String, dynamic>> searchNotes(
    String query, {
    List<String>? sourceTypes,
    int limit = 10,
  }) {
    final body = <String, dynamic>{'query': query};
    if (sourceTypes != null) body['sourceTypes'] = sourceTypes;
    body['limit'] = limit;
    return _http.post('/fn_search_notes', data: body);
  }

  /// The cohesive reading of a query (`fn_synthesize_search`, 4.40.0, ADR-078).
  ///
  /// **Closed key set** `{query, sourceTypes, breadth, limit}` — an unknown key
  /// is a 400 naming it, so this builder can express nothing else and an
  /// optional key is OMITTED rather than sent null. `breadth` is the reader's
  /// control (`tight | normal | broad`); the server defaults it to `normal`,
  /// and the fractions behind it are the server's — nothing here recomputes a
  /// floor or re-derives a link.
  Future<Map<String, dynamic>> synthesizeSearch(
    String query, {
    List<String>? sourceTypes,
    String? breadth,
    int? limit,
  }) {
    final body = <String, dynamic>{'query': query};
    if (sourceTypes != null) body['sourceTypes'] = sourceTypes;
    if (breadth != null) body['breadth'] = breadth;
    if (limit != null) body['limit'] = limit;
    return _http.post('/fn_synthesize_search', data: body);
  }

  // ── Ask conversation history (4.53.0/4.54.0, ADR-090) ─────────────────────

  /// One Ask turn (`fn_ask_turn`). Retrieval AND the record in one call.
  ///
  /// **Not `fn_search_notes`.** Ask stopped calling it at 4.53.0; Search still
  /// does. The two-call shape — search, then post the turn — leaves a window in
  /// which a question has been answered and not stored, and puts this client in
  /// charge of composing the stored citation shape.
  ///
  /// **Closed key set** `{threadId, question, sourceTypes, limit}` — an unknown
  /// key is a 400 naming it, so every optional key is OMITTED rather than sent
  /// null. Omitting `threadId` creates the thread and titles it from the
  /// question.
  Future<Map<String, dynamic>> askTurn(
    String question, {
    String? threadId,
    List<String>? sourceTypes,
    int? limit,
    String? tagId,
  }) {
    final body = <String, dynamic>{'question': question};
    if (threadId != null) body['threadId'] = threadId;
    if (sourceTypes != null) body['sourceTypes'] = sourceTypes;
    if (limit != null) body['limit'] = limit;
    // The shelf this turn is scoped to (4.62.0, ADR-098). Omitted, never null:
    // the key set is closed and an unknown or null-valued key is a 400. Sent
    // WITH a threadId it must equal that thread's own scope, so a follow-up
    // sends the threadId alone and inherits it — which is why the caller
    // passes the scope only when it is starting the conversation.
    if (tagId != null) body['tagId'] = tagId;
    return _http.post('/fn_ask_turn', data: body);
  }

  /// Rename a conversation (`fn_ask_threads` PATCH).
  Future<Map<String, dynamic>> renameAskThread(String threadId, String title) =>
      _http.patch('/fn_ask_threads',
          data: {'threadId': threadId, 'title': title});

  /// Delete a conversation and its messages (`fn_ask_threads` DELETE).
  ///
  /// `threadId` rides the QUERY STRING, not the body: a DELETE body is not
  /// reliably carried, which is the same reason `fn_notification_channels`
  /// takes `channelId` that way.
  Future<Map<String, dynamic>> deleteAskThread(String threadId) =>
      _http.delete('/fn_ask_threads', queryParameters: {'threadId': threadId});

  // ── Tags (INV-04) ─────────────────────────────────────────────────────────

  /// `parentTagId` makes the new shelf a sub-shelf (5.28.0, ADR-185); it is
  /// sent only when given, and fn_create_tag's key set is closed from then.
  Future<Map<String, dynamic>> createTag(String title,
      {String? description, String? color, String? parentTagId}) {
    final body = <String, dynamic>{'title': title};
    if (description != null) body['description'] = description;
    if (color != null) body['color'] = color;
    if (parentTagId != null) body['parentTagId'] = parentTagId;
    return _http.post('/fn_create_tag', data: body);
  }

  Future<Map<String, dynamic>> updateTag(
          String tagId, Map<String, dynamic> updates) =>
      _http.post('/fn_update_tag', data: {'tagId': tagId, ...updates});

  Future<Map<String, dynamic>> suggestTags(String purposeText) =>
      _http.post('/fn_suggest_tags', data: {'purposeText': purposeText});

  Future<Map<String, dynamic>> approveTags(List<Map<String, dynamic>> tags) =>
      _http.post('/fn_approve_tags', data: {'tags': tags});

  // ── Newsletter (INV-09) ───────────────────────────────────────────────────

  /// Partial settings update; the caller supplies canonical keys
  /// (`emailAddress`, `excludeRecentDays`, …). Backend rejects unknown keys (2.0.0).
  Future<Map<String, dynamic>> updateNewsletterSettings(
          Map<String, dynamic> partial) =>
      _http.put('/fn_newsletter_settings', data: partial);

  /// The 60s cooldown is the CALLER's (4.107.0, ADR-140): Send now on Letters
  /// and on Letter settings wait on one clock.
  Future<Map<String, dynamic>> requestNewsletter() => withCooldown(
      WaitKey.letterSend(),
      () => _http.post('/fn_request_newsletter', data: const {}));

  // ── Plans (4.79.0, ADR-113, INV-28) ───────────────────────────────────────

  /// The ONLY way a client learns a limit — `config/plans` is denied to every
  /// client — so any figure the Settings Plan row draws came from here, never
  /// from a count of the documents subscription (§12: measured, not
  /// decorative). `null` in `limits` is unlimited.
  Future<Map<String, dynamic>> getPlanStatus() => _http.get('/fn_plan_status');

  // ── Summaries (4.3.0, ADR-040) ────────────────────────────────────────────

  /// Closed key set — `summaryPrompt` only. `null` RESETS to the default (the
  /// field is deleted server-side); the empty string is a 400, so a caller that
  /// wants the default sends null, never `''`. GET is 410 — clients read the
  /// settings doc directly (INV-02), see [FirestoreService.subscribeSummarySettings].
  Future<Map<String, dynamic>> updateSummarySettings(String? summaryPrompt) =>
      _http.put('/fn_summary_settings', data: {'summaryPrompt': summaryPrompt});

  /// Reset to default — `{summaryPrompt: null}` deletes the stored style and
  /// the default takes its place. **DESTRUCTIVE** (ruled 2026-10-07,
  /// settings.md 4.108.0): it discards a hand-written style nothing stores
  /// anywhere else, so every caller confirms first (§18) —
  /// `summary-style-reset` in harness/confirm_required.json names this
  /// method, and /conformance 5ab refuses a call site with no confirm. Web
  /// `resetSummaryPrompt()`.
  Future<Map<String, dynamic>> resetSummaryPrompt() =>
      _http.put('/fn_summary_settings', data: {'summaryPrompt': null});

  // ── AI settings (5.29.0, ADR-186, INV-34; 5.33.0, ADR-190, INV-36) ────────

  /// `fn_ai_settings` PUT — its own document and its own closed key set:
  /// `generativeAI` (bool) and `videoAI` (`openai` | `claude`), each optional,
  /// at least one. A key not sent is not touched, so each control sends exactly
  /// its own key and nothing else (api/ai.md). GET is 410 — clients read
  /// `/users/{uid}/settings/ai` directly, see
  /// [FirestoreService.subscribeAiSettings]. Web `updateAiSettings(partial)`.
  Future<Map<String, dynamic>> updateAiSettings({
    bool? generativeAI,
    String? videoAI,
  }) =>
      _http.put('/fn_ai_settings', data: {
        'generativeAI': ?generativeAI,
        'videoAI': ?videoAI,
      });

  /// Re-run `summary`/`key_points`/`themes` for one complete document under the
  /// current prompt. **The response body is the client's update path**: the
  /// reader doc is a one-shot fetch with no subscription to deliver the new
  /// fields, so the caller updates its in-memory document from this response and
  /// must never re-fetch to learn what it was just told. `title`, passages and
  /// shelves never move. 429 is the 60s per-document cooldown — calm copy, not
  /// an error state.
  Future<Map<String, dynamic>> regenerateSummary(String documentId) =>
      withCooldown(
          WaitKey.summaryRegen(documentId),
          () => _http.post('/fn_regenerate_summary',
              data: {'documentId': documentId}));

  // ── Notification channels (2.5.0, ADR-014) + push devices (2.6.0, ADR-015) ──

  /// Create a channel. Only provided keys are sent (mirrors web/backend closed
  /// key set); `type`/`levels` required.
  Future<Map<String, dynamic>> createNotificationChannel({
    required String type,
    required List<String> levels,
    String? label,
    String? destination,
    bool? enabled,
  }) {
    final body = <String, dynamic>{'type': type, 'levels': levels};
    if (label != null) body['label'] = label;
    if (destination != null) body['destination'] = destination;
    if (enabled != null) body['enabled'] = enabled;
    return _http.post('/fn_notification_channels', data: body);
  }

  Future<Map<String, dynamic>> updateNotificationChannel(
          String channelId, Map<String, dynamic> partial) =>
      _http.put('/fn_notification_channels',
          data: {'channelId': channelId, ...partial});

  /// DELETE carries channelId as a query param (a DELETE body is not portable).
  Future<Map<String, dynamic>> deleteNotificationChannel(String channelId) =>
      _http.delete('/fn_notification_channels',
          queryParameters: {'channelId': channelId});

  /// Register (upsert) a push target — `spec/api/notifications.md`
  /// §fn_register_device (2.6.0 ADR-015; `fid` 4.8.0 ADR-044).
  ///
  /// **`fid` and `token` are each optional and at least one is required.** The
  /// device is keyed by the `fid` when there is one, else by the `token`, and
  /// sending BOTH is what collapses a device's pre-migration record into one
  /// document (ADR-044 §3) — two documents for one device means dispatch sends
  /// the reader everything twice.
  ///
  /// Both were absent here until 4.25.1: this builder sent `token`/`platform`
  /// only, so `device:register-fid-only` (an iOS install with an installation
  /// id and no FCM token yet) built **no request at all**, and `register-fid`
  /// built one missing the key that keys the record. A `fid` is an ADDRESS, not
  /// a subscription — it does not replace `getToken()`.
  Future<Map<String, dynamic>> registerDevice({
    String? token,
    String? fid,
    String platform = 'web',
  }) =>
      _http.post('/fn_register_device', data: {
        if (fid != null && fid.isNotEmpty) 'fid': fid,
        if (token != null && token.isNotEmpty) 'token': token,
        'platform': platform,
      });

  /// Remove a push target by `fid` **or** `token`
  /// (`spec/api/notifications.md` §fn_unregister_device). DELETE carries the
  /// identifier as a query parameter — a DELETE body is not portable.
  ///
  /// Neither is a `400`, and that is the contract rather than an oversight: a
  /// request naming no target would otherwise be a silent no-op that reads as
  /// success. Removing an *unknown* target IS a success — the desired end state
  /// already holds.
  Future<Map<String, dynamic>> unregisterDevice({String? token, String? fid}) =>
      _http.delete('/fn_unregister_device', queryParameters: {
        if (fid != null && fid.isNotEmpty) 'fid': fid,
        if (token != null && token.isNotEmpty) 'token': token,
      });

  // ── Cloud storage (INV-01) ────────────────────────────────────────────────

  Future<Map<String, dynamic>> getCloudIntegrations() =>
      _http.get('/fn_get_cloud_integrations');

  /// [returnTo] is the optional `return` (5.1.0, ADR-159): `'app'` from a
  /// build that runs the consent in an in-app auth session, absent otherwise
  /// — web never sends it, and absent is `web`.
  Future<Map<String, dynamic>> connectCloudStorage(String provider,
          {String? returnTo}) =>
      _http.post('/fn_connect_cloud_storage', data: {
        'provider': provider,
        if (returnTo != null) 'return': returnTo,
      });

  Future<Map<String, dynamic>> disconnectCloudStorage(String provider) =>
      _http.post('/fn_disconnect_cloud_storage', data: {'provider': provider});

  /// The connection's second half (5.0.0, ADR-158, INV-32): the callback
  /// stores nothing and redirects with a one-time `claim`; the account that
  /// started the connection redeems it here, signed in. The answer is the
  /// vocabulary the return URL used to carry — `{cloud_connect, provider,
  /// connection, org, reason}` — and a refusal (403 another account started
  /// it, 404 expired or spent) is the server's sentence. Closed key set.
  Future<Map<String, dynamic>> claimCloudConnection(String claim) =>
      _http.post('/fn_claim_cloud_connection', data: {'claim': claim});

  /// One page of the provider's file listing (`api/cloud-storage.md`
  /// §fn_list_cloud_files; web `listCloudFiles`). The query is built HERE
  /// (F-181), not at the call sites, because this is what the request suite
  /// reads: [folderId] omitted is the provider's root, and [pageToken] is the
  /// last page's `nextPageToken`. Each is sent only when it has a value.
  Future<Map<String, dynamic>> listCloudFiles(String provider,
          {String? folderId, String? pageToken}) =>
      _http.get('/fn_list_cloud_files', queryParameters: {
        'provider': provider,
        if (folderId != null && folderId.isNotEmpty) 'folderId': folderId,
        if (pageToken != null && pageToken.isNotEmpty) 'pageToken': pageToken,
      });

  /// What is inside ONE folder, before it is chosen (4.59.0, ADR-096) —
  /// `screens/sources.md` §Folder contents. Called on a row's disclosure,
  /// never for the rows of a listing: fifteen visible folders would be three
  /// hundred provider calls. `folderId` omitted means the root.
  Future<Map<String, dynamic>> scanCloudFolder(String provider,
          {String? folderId}) =>
      _http.get('/fn_scan_cloud_folder', queryParameters: {
        'provider': provider,
        if (folderId != null) 'folderId': folderId,
      });

  /// Kick off an import. `folder_ids`/`file_ids` are always present (default
  /// empty, mirroring web); `include_types`/`exclude_patterns` only when given.
  /// [folderNames] (5.9.0): what each folder in [folderIds] is called, as the
  /// picker showed it, stored at `sync_config.folder_names` so the import row
  /// and the sync settings draw a name rather than a provider id. Only ids in
  /// [folderIds] may be named (400 otherwise); sent only when given.
  /// No `tag_ids` (F-183): *File under* left both surfaces in 5.52.0
  /// (ADR-203), and since 5.62.0 the endpoint refuses the key with 400
  /// UNKNOWN_KEYS (`api/cloud-storage.md` §fn_import_from_cloud).
  /// Queue folder/file imports (web `importFromCloud`).
  ///
  /// More than [kImportFileBatch] files go as consecutive requests
  /// (screens/sources.md §Cloud import, Batches): in the order given, ONE AT
  /// A TIME — the first refusal must stop the rest, and the plan gate
  /// (INV-28) must see them one after another. The first request carries the
  /// folders, their names and the settings with the first batch; a later one
  /// carries `provider` and its `file_ids` only. 50 or fewer files is one
  /// request, byte-for-byte what it always was.
  ///
  /// Answers the 202s' SUMS (ADR-103 §5). [onProgress] (sent, total) after
  /// each 202 when there is more than one request. A refusal of the first
  /// request is thrown as it comes; one after an accepted request is an
  /// [ImportPartialException]. A 500 may have queued part of its own request
  /// (no ids come back), so that whole request is unsent.
  Future<Map<String, dynamic>> importFromCloud(
    String provider, {
    List<String>? folderIds,
    List<String>? fileIds,
    List<String>? includeTypes,
    List<String>? excludePatterns,
    Map<String, String>? folderNames,
    void Function(int sent, int total)? onProgress,
  }) async {
    final files = fileIds ?? const <String>[];
    final first = <String, dynamic>{
      'provider': provider,
      'folder_ids': folderIds ?? const [],
      'file_ids': files.take(kImportFileBatch).toList(),
    };
    if (includeTypes != null) first['include_types'] = includeTypes;
    if (excludePatterns != null) first['exclude_patterns'] = excludePatterns;
    if (folderNames != null && folderNames.isNotEmpty) {
      first['folder_names'] = folderNames;
    }

    final bodies = <Map<String, dynamic>>[first];
    for (var i = kImportFileBatch; i < files.length; i += kImportFileBatch) {
      final end = i + kImportFileBatch < files.length ? i + kImportFileBatch : files.length;
      bodies.add({
        'provider': provider,
        'file_ids': files.sublist(i, end),
      });
    }

    // One request answers exactly what the endpoint answered, as it always
    // did; several answer the sums.
    if (bodies.length == 1) {
      return _http.post('/fn_import_from_cloud', data: first);
    }
    var queuedFolders = 0;
    var queuedFiles = 0;
    var sent = 0;
    for (var b = 0; b < bodies.length; b++) {
      final Map<String, dynamic> res;
      try {
        res = await _http.post('/fn_import_from_cloud', data: bodies[b]);
      } catch (e) {
        if (b == 0) rethrow;
        final cause = e is ApiException
            ? e
            : const ApiException(0, 'Import failed. Please try again.');
        throw ImportPartialException(
          cause,
          ImportPartial(
            queuedFolders: queuedFolders,
            queuedFiles: queuedFiles,
            sent: files.sublist(0, sent),
            unsent: files.sublist(sent),
          ),
        );
      }
      queuedFolders += (res['queued_folders'] as num?)?.toInt() ?? 0;
      queuedFiles += (res['queued_files'] as num?)?.toInt() ?? 0;
      sent += (bodies[b]['file_ids'] as List).length;
      onProgress?.call(sent, files.length);
    }
    return {'queued_folders': queuedFolders, 'queued_files': queuedFiles};
  }

  Future<Map<String, dynamic>> retryImportJob(String jobId) => withCooldown(
      WaitKey.importJobRetry(jobId),
      () => _http.post('/fn_retry_import_job', data: {'job_id': jobId}));

  /// The cooldown is the PROVIDER's (4.107.0, ADR-140).
  Future<Map<String, dynamic>> requestCloudSync(String provider) =>
      withCooldown(
          WaitKey.cloudSync(provider),
          () => _http.post('/fn_request_cloud_sync',
              data: {'provider': provider}));

  /// Validated partial auto-sync update (1.4.0) — only provided keys are sent.
  ///
  /// [reviewRules] (4.45.0, ADR-083) is a WHOLE-OBJECT replace, not a merge:
  /// a rule is removed by sending a map without it, so a caller always sends
  /// the complete desired map. Mirrors web `syncSettings`. This key was
  /// missing here for four contract versions while the fixture carried it —
  /// the suite was red on `cloud:review-rules-set` and nothing else could
  /// see it, because the app never sent the key at all.
  Future<Map<String, dynamic>> syncSettings(
    String provider, {
    bool? autoSyncEnabled,
    String? syncFrequency,
    int? syncPreferredHour,
    List<String>? folderIds,
    List<String>? includeTypes,
    List<String>? excludePatterns,
    Map<String, dynamic>? reviewRules,
    Map<String, String>? folderNames,
    bool? autoUpdate,
  }) {
    final body = <String, dynamic>{'provider': provider};
    if (autoSyncEnabled != null) body['auto_sync_enabled'] = autoSyncEnabled;
    if (syncFrequency != null) body['sync_frequency'] = syncFrequency;
    if (syncPreferredHour != null) body['sync_preferred_hour'] = syncPreferredHour;
    if (folderIds != null) body['folder_ids'] = folderIds;
    if (includeTypes != null) body['include_types'] = includeTypes;
    if (excludePatterns != null) body['exclude_patterns'] = excludePatterns;
    if (reviewRules != null) body['review_rules'] = reviewRules;
    // 5.9.0: names for this request's folder_ids (or, with none, the ids
    // already stored — a rename sent alone). A kept folder keeps its name.
    if (folderNames != null && folderNames.isNotEmpty) {
      body['folder_names'] = folderNames;
    }
    // 5.12.0 (ADR-172): whether a scheduled sync updates a changed file's
    // document in place. Absent on the stored config reads as true.
    if (autoUpdate != null) body['auto_update'] = autoUpdate;
    return _http.post('/fn_sync_settings', data: body);
  }

  /// Batch triage of held import jobs (`fn_review_import_jobs`, 4.45.0,
  /// ADR-083). [action] is `approve` or `dismiss`; [jobIds] is capped at 50 by
  /// the endpoint, so a caller with more chunks the call.
  ///
  /// Response 202 `{approved, dismissed, failed, skipped}` (4.69.0). **Ids in
  /// `skipped` are not an error**: they are jobs already triaged elsewhere,
  /// reported by id rather than failing the batch so a stale queue triaged
  /// from two places does not 404. **Ids in `failed` are**: the task queue
  /// refused, the row is `error`, and the server stopped there — ids past it
  /// were not attempted. `CloudNotifier.reviewJobs` reads both.
  Future<Map<String, dynamic>> reviewImportJobs(
          List<String> jobIds, String action) =>
      _http.post('/fn_review_import_jobs',
          data: {'job_ids': jobIds, 'action': action});

  Future<Map<String, dynamic>> checkSourceFreshness(String docId) =>
      _http.get('/fn_check_source_freshness', queryParameters: {'docId': docId});

  /// Keyed by the document it was pressed on (4.107.0, ADR-140); the server
  /// measures the linked job's stamp, and a Retry on that job is its own key.
  Future<Map<String, dynamic>> updateFromSource(String documentId) =>
      withCooldown(
          WaitKey.sourceRefresh(documentId),
          () => _http.post('/fn_update_from_source',
              data: {'document_id': documentId}));

  // ── Organization (INV-13) ─────────────────────────────────────────────────

  Future<Map<String, dynamic>> updateOrganizationSettings(
          Map<String, dynamic> partial) =>
      _http.put('/fn_organization_settings', data: partial);

  /// [returnTo] as [connectCloudStorage]'s (5.1.0, ADR-159).
  Future<Map<String, dynamic>> enableOrganization(String provider,
          {String? returnTo}) =>
      _http.post('/fn_enable_organization', data: {
        'provider': provider,
        if (returnTo != null) 'return': returnTo,
      });

  Future<Map<String, dynamic>> setOrganizedFolders(
          String provider, List<String> rootFolderIds) =>
      _http.post('/fn_set_organized_folders',
          data: {'provider': provider, 'root_folder_ids': rootFolderIds});

  Future<Map<String, dynamic>> scanOrganization(String provider,
      {String? folderId}) {
    final body = <String, dynamic>{'provider': provider};
    if (folderId != null) body['folder_id'] = folderId;
    // The 409 COOLDOWN is the PROVIDER's, whichever folder was asked for
    // (4.107.0, ADR-140): a folder's rescan and Rescan all wait on one clock.
    return withCooldown(WaitKey.orgScan(provider),
        () => _http.post('/fn_scan_organization', data: body));
  }

  Future<Map<String, dynamic>> resolveOrganizationSuggestions(
          List<String> suggestionIds, String action) =>
      _http.post('/fn_resolve_organization_suggestions',
          data: {'suggestion_ids': suggestionIds, 'action': action});

  Future<Map<String, dynamic>> updateFolderCharter(
    String folderId, {
    String? charterText,
    bool regenerate = false,
  }) {
    final body = <String, dynamic>{'folder_id': folderId};
    if (regenerate) {
      body['regenerate'] = true;
    } else {
      body['charter_text'] = charterText ?? '';
    }
    return _http.post('/fn_update_folder_charter', data: body);
  }

  Future<Map<String, dynamic>> analyzeReorganization(String documentId) =>
      _http.post('/fn_analyze_reorganization',
          data: {'document_id': documentId});

  Future<Map<String, dynamic>> executeReorganization(
          String planId, List<dynamic> operations) =>
      _http.post('/fn_execute_reorganization',
          data: {'plan_id': planId, 'operations': operations});
  // ── Support (4.18.0, ADR-054; spec/api/support.md) ────────────────────────

  /// The user sends a message; the thread is created on first use.
  ///
  /// Closed key set (ADR-009) — `{body, route, platform, clientVersion}`. Any
  /// key outside it is a `400` and **nothing is written**, so a client that
  /// invents a field is told so rather than having it silently dropped.
  ///
  /// [route] is the screen the user was on when they opened support. The
  /// **shell** supplies it, not this screen — which is the practical reason
  /// INV-22 puts the footer in the shell: only the shell knows where the user
  /// was. "It broke" and "it broke on the reader" are different bug reports.
  ///
  /// [platform] is a closed vocabulary (`web | ios | android | flutter |
  /// extension`) and defaults to this client's own value; it is a parameter
  /// only so the captured fixtures — which were taken from the web reference —
  /// can drive this builder.
  ///
  /// **Never swallows the rejection.** A `400` or `429` propagates as an
  /// [ApiException] so the composer can keep the user's text and render the
  /// message beneath it (ADR-022, write-before-you-move).
  Future<Map<String, dynamic>> sendSupportMessage({
    required String body,
    String? route,
    String? clientVersion,
    String platform = 'flutter',
  }) =>
      withCooldown(
          WaitKey.supportSend(),
          () => _http.post('/fn_send_support_message', data: {
                'body': body,
                'platform': platform,
                if (route != null && route.isNotEmpty) 'route': route,
                if (clientVersion != null && clientVersion.isNotEmpty)
                  'clientVersion': clientVersion,
              }));

  /// The user has seen the thread. **The key set is closed at zero keys** — the
  /// body is `{}` and adding anything to it is a `400`.
  ///
  /// Idempotent; marking an absent thread is a `200` no-op.
  Future<Map<String, dynamic>> markSupportRead() =>
      _http.post('/fn_mark_support_read', data: const <String, dynamic>{});

  /// The password-reset mail (5.128.0, ADR-321): the one call made signed out,
  /// so it goes with no token. The answer never says whether the address has an
  /// account. The mail's link opens `/reset` in the browser.
  Future<Map<String, dynamic>> requestPasswordReset(String email) =>
      _http.post('/fn_request_password_reset', data: {'email': email});
}
