import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_app/services/api.dart';
import 'package:flutter_app/services/api_service.dart';
import 'package:flutter_app/shared/priority.dart';
import 'fixtures.dart';
import 'token_match.dart';

/// api/* request construction (INV-01 and the per-suite invariants): every
/// Flutter [Api] builder must send the exact {endpoint, method, body} the
/// fixtures captured, attach the Bearer token, and map the standard error
/// envelope onto [ApiException]. Mirrors the web reference
/// `tests/contract/api-request.test.js`: we swap the Dio adapter to capture the
/// outgoing request and return the captured response, invoke the builder with
/// inputs derived from the fixture request, and assert request + resolve/throw.
///
/// The 2xx fixture request is the canonical client request — its body is
/// asserted exactly (token-aware). Error cases exist to pin the envelope;
/// Flutter maps 401 to [UnauthorizedException] by design (its errorCode is
/// `UNAUTHORIZED`, not the envelope's), so errorCode equality is asserted only
/// for non-401 errors — asserting it on 401 would blame the client for a
/// deliberate session-expiry mapping.

// A cooldown's wait (4.107.0, ADR-140) is captured as the token
// «retry_after_s», because it measures how long the capture took. Fed to the
// client as that STRING it would be (rightly) refused by the parser, so the fed
// body carries a concrete number in its place — and the assertion is that the
// number arrives on ApiException.retryAfterS exactly (web api-request.test.js).
const _fedRetryAfterS = 42;
dynamic _feedable(dynamic body) {
  if (body is! Map || body['retry_after_s'] != '«retry_after_s»') return body;
  return {...body, 'retry_after_s': _fedRetryAfterS};
}

// ── Dio capture adapter ─────────────────────────────────────────────────────
class _CaptureAdapter implements HttpClientAdapter {
  RequestOptions? lastOptions;
  dynamic lastBody;
  int status = 200;
  dynamic responseBody;

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    lastOptions = options;
    if (requestStream != null) {
      final bytes = <int>[];
      await for (final part in requestStream) {
        bytes.addAll(part);
      }
      final text = utf8.decode(bytes);
      lastBody = text.isEmpty ? null : jsonDecode(text);
    } else {
      lastBody = null;
    }
    final text = responseBody == null ? '{}' : jsonEncode(responseBody);
    return ResponseBody.fromString(
      text,
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

// ── request-input decoding: «uuid#N» and «iso8601» ──────────────────────────
// The client sends a real uuid where a fixture request carries the «uuid#N»
// identity sentinel, and a real date where it carries «iso8601» (5.125.0's
// `settings-retired-date-range`); decode so the builder emits one that [match]
// then validates against the token in the expected body.
final _uuidTok = RegExp(r'^«uuid#(\d+)»$');
dynamic _decodeTokens(dynamic v) {
  if (v is String) {
    if (v == '«iso8601»') return '2026-01-01T00:00:00Z';
    final m = _uuidTok.firstMatch(v);
    if (m != null) {
      final d = m.group(1)![0];
      return '${d * 8}-${d * 4}-4${d * 3}-8${d * 3}-${d * 12}';
    }
    return v;
  }
  if (v is List) return v.map(_decodeTokens).toList();
  if (v is Map) return v.map((k, val) => MapEntry(k, _decodeTokens(val)));
  return v;
}

// ── token-aware deep match ───────────────────────────────────────────────────
// One implementation, in `token_match.dart` (F-28): the reference's comparator,
// embedded tokens included. This file used to carry a uuid-only copy.

// ── endpoint → builder invocation, args read from the fixture body ───────────
List<String>? _strs(dynamic v) => (v as List?)?.map((e) => e as String).toList();

/// Kit §20.4's two keys (5.101.0, ADR-294) as a case sends them: a
/// `sourcePriority` present — a null included — is a choice the builder
/// carries as given; `includeInNextLetter` only when present. The typed
/// builder cannot send a boolean priority or a pin that is not a boolean, so
/// those cases are local cast failures pinning the server's refusal.
AddWeight _weight(Map<String, dynamic> b) {
  final pin = b['includeInNextLetter'] as bool?;
  return b.containsKey('sourcePriority')
      ? AddWeight.weighed((b['sourcePriority'] as num?)?.toDouble(), pin: pin)
      : AddWeight(pin: pin);
}
List<Map<String, dynamic>> _maps(dynamic v) =>
    (v as List).map((e) => (e as Map).cast<String, dynamic>()).toList();

final Map<String, Future<dynamic> Function(Map<String, dynamic> b)> adapters = {
  // 5.51.0: `origin`, passed through and omitted when the case sends none —
  // `create-origin-unknown` sends a word outside the closed set, which the
  // builder carries and the server refuses by name.
  //
  // 5.73.0 (ADR-238): `tagIds`, passed through and omitted when the case sends
  // none. `create-unknown-key` spells it `tagids`, which the builder cannot
  // send: the key is dropped and the case pins the 400 the capture answered.
  'fn_create_upload_session': (b) => Api.instance.createUploadSession(
      b['filename'], b['mimeType'], b['size'],
      origin: b['origin'] as String?,
      tagIds: _strs(b['tagIds']),
      weight: _weight(b)),
  // The same: `multi-image-unknown-key`'s `layout` and an unknown file key are
  // the server's refusal, and a set's `title` is omitted when none was given.
  'fn_create_multi_image_session': (b) => Api.instance.createMultiImageSession(
      _maps(b['files']), b['title'] as String?,
      tagIds: _strs(b['tagIds']), weight: _weight(b)),
  'fn_signal_uploads_complete': (b) =>
      Api.instance.signalUploadsComplete(b['docId']),
  // The camera-roll sweep (F-125 S2; INV-14). `capturedAt` is a «iso8601»
  // token in the capture, so any instant stands in for it — and it is passed
  // only when the case sends one, because the builder OMITS an absent date.
  // 5.50.0 (ADR-202, INV-37): `width` · `height` · `pictureHash` ·
  // `precheck` · `force`, each omitted when the case does not send it — a
  // precheck carries no `size`. The typed builder cannot send a width that is
  // a string (`capture-session-bad-width`), so that case is a local cast
  // failure pinning the server's refusal.
  'fn_create_capture_session': (b) => Api.instance.createCaptureSession(
        assetKey: b['assetKey'],
        filename: b['filename'],
        mimeType: b['mimeType'],
        size: b['size'] as int?,
        capturedAt: b.containsKey('capturedAt')
            ? DateTime.utc(2026, 7, 14, 9, 30, 15, 999)
            : null,
        width: b['width'] as int?,
        height: b['height'] as int?,
        pictureHash: b['pictureHash'] as String?,
        precheck: b['precheck'] == true,
        force: b['force'] == true,
      ),
  // `shelves-not-a-list` sends a string the typed builder cannot carry: a local
  // cast failure pinning the server's refusal.
  'fn_ingest_url': (b) => Api.instance
      .ingestUrl(b['url'], b['type'],
          tagIds: _strs(b['tagIds']), weight: _weight(b)),
  'fn_update_document': (b) => Api.instance
      .updateDocument(b['docId'], Map<String, dynamic>.of(b)..remove('docId')),
  'fn_delete_document': (b) => Api.instance.deleteDocument(b['docId']),
  'fn_request_study_session': (b) =>
      Api.instance.requestStudySession(b['programId']),
  'fn_submit_study_answer': (b) => Api.instance.submitStudyAnswer(
      b['sessionId'], b['qid'], b['grade'],
      answerText: b['answerText']),
  'fn_study_advance_unit': (b) => Api.instance.advanceStudyUnit(b['programId'],
      positions: (b['positions'] as Map?)?.cast<String, dynamic>()),
  'fn_scripture_lookup': (b) =>
      Api.instance.scriptureLookup(b['reference'], translation: b['translation']),
  'fn_set_read_state': (b) =>
      Api.instance.setReadState(b['docId'], b['finished'] as bool),
  'fn_update_chunk_tags': (b) =>
      Api.instance.updateChunkTags(b['documentId'], _maps(b['overrides'])),
  'fn_cancel_document': (b) => Api.instance.cancelDocument(b['docId']),
  // For your review (4.100.0) and the background tasks (4.101.0–4.103.0).
  // The negative cases' stray keys (`until`, `force`, an unknown kind) are
  // ones no builder here can send; the loop then asserts only that the
  // builder does not resolve on the error status.
  'fn_review_documents': (b) =>
      Api.instance.reviewDocuments(_strs(b['docIds']) ?? const []),
  // One public method per kind since 5.37.0 (`_requestTask` is private, so a
  // shelf delete can only be requestShelfDelete). A kind no method sends — the
  // unknown-kind case — is refused here, which the error path accepts.
  'fn_request_task': (b) => switch (b['kind']) {
        'shelf_delete' => Api.instance.requestShelfDelete(b['tagId'],
            reshelve: b['reshelve'] as bool? ?? false),
        'shelf_backfill' => Api.instance.requestShelfBackfill(b['tagId']),
        'shelf_split' => Api.instance.requestShelfSplit(b['tagId']),
        'syllabus_plan' =>
          Api.instance.requestSyllabusPlan(b['programId'], b['documentId']),
        'reorg_plan' => Api.instance.requestReorgPlan(b['documentId']),
        final k => throw ArgumentError('no method sends kind $k'),
      },
  'fn_resolve_task': (b) => Api.instance.resolveTask(
      b['taskId'] as String,
      b['action'] as String,
      (b['decision'] as Map?)?.cast<String, dynamic>()),
  // Batch triage of held import jobs (4.45.0, ADR-083). `job_ids` and `action`
  // are snake_case on this endpoint, unlike most of the surface — the fixture
  // is the authority and the builder mirrors it.
  'fn_review_import_jobs': (b) =>
      Api.instance.reviewImportJobs(_strs(b['job_ids']) ?? const [],
          b['action'] as String),
  // The three cloud READS. Their fixtures are GETs, so the suite skips them a
  // step later as "a read, not a builder call" — but an endpoint with no
  // adapter at all is counted as undriven and has to be DECLARED, which is how
  // these three sat in `_noBuilder` describing screens this client has had for
  // versions. Naming the builder is what takes them out of the debt list.
  'fn_get_cloud_integrations': (_) => Api.instance.getCloudIntegrations(),
  'fn_list_cloud_files': (b) => Api.instance.listCloudFiles(
      b['provider'] as String? ?? '',
      folderId: b['folderId'] as String?,
      pageToken: b['pageToken'] as String?),
  // The per-folder disclosure (4.59.0, ADR-096) — QUEUE F-23.
  'fn_scan_cloud_folder': (b) => Api.instance.scanCloudFolder(
      b['provider'] as String? ?? '',
      folderId: b['folderId'] as String?),
  'fn_check_source_freshness': (b) =>
      Api.instance.checkSourceFreshness(b['docId'] as String? ?? ''),
  // `force` is passed through from the fixture rather than defaulted, so the
  // forced and unforced cases drive DIFFERENT request bodies (4.47.0,
  // ADR-085) — the builder omits the key entirely when it is false, which
  // is the shape every pre-4.47.0 client sends.
  'fn_retry_document': (b) =>
      Api.instance.retryDocument(b['docId'], force: b['force'] == true),
  'fn_update_content': (b) =>
      Api.instance.updateContent(b['docId'], chunks: _maps(b['chunks'])),
  // One Ask turn (4.53.0, ADR-090). `threadId` is conditional — omitted, the
  // endpoint creates the thread — so the builder must not send it as null.
  'fn_ask_turn': (b) => Api.instance.askTurn(
        b['question'],
        threadId: b['threadId'] as String?,
        sourceTypes: _strs(b['sourceTypes']),
        limit: (b['limit'] as num?)?.toInt(),
        tagId: b['tagId'] as String?,
      ),
  'fn_search_notes': (b) => Api.instance.searchNotes(b['query'],
      sourceTypes: _strs(b['sourceTypes']), limit: b['limit'] ?? 10),
  // Closed key set (4.40.0, ADR-078). Every optional key is passed straight
  // through from the fixture and OMITTED when absent — the endpoint rejects an
  // unknown key by name, and a builder that sent `breadth: null` would be
  // sending a key the capture never did.
  'fn_synthesize_search': (b) => Api.instance.synthesizeSearch(b['query'],
      sourceTypes: _strs(b['sourceTypes']),
      breadth: b['breadth'] as String?,
      limit: b['limit'] as int?),
  'fn_create_tag': (b) => Api.instance
      .createTag(b['title'],
          description: b['description'],
          color: b['color'],
          parentTagId: b['parentTagId']),
  'fn_update_tag': (b) => Api.instance
      .updateTag(b['tagId'], Map<String, dynamic>.of(b)..remove('tagId')),
  'fn_suggest_tags': (b) => Api.instance.suggestTags(b['purposeText']),
  'fn_approve_tags': (b) => Api.instance.approveTags(_maps(b['tags'])),
  'fn_newsletter_settings': (b) => Api.instance.updateNewsletterSettings(b),
  // Closed key set: the builder can only express `summaryPrompt`, which is why
  // the unknown-key case can only be pinned as a server rejection here.
  'fn_summary_settings': (b) =>
      Api.instance.updateSummarySettings(b['summaryPrompt'] as String?),
  // 5.29.0 (ADR-186) + 5.33.0 (ADR-190): a closed key set of two optional
  // keys. The typed builder cannot express a non-boolean `generativeAI` or an
  // unknown key, so those cases pin the server's rejection (a local cast
  // failure, or the key dropped and the 400 the capture answered).
  'fn_ai_settings': (b) => Api.instance.updateAiSettings(
      generativeAI: b['generativeAI'] as bool?,
      videoAI: b['videoAI'] as String?),
  // The source-file / source-set viewer (4.37.0 ADR-075, 4.38.0 ADR-076). One
  // call answers for BOTH shapes that have bytes: `signed_url` for a `file`,
  // `members` for a `set`.
  'fn_get_raw_document_url': (b) =>
      Api.instance.getRawDocumentUrl(b['docId'] as String),
  'fn_regenerate_summary': (b) =>
      Api.instance.regenerateSummary(b['documentId'] as String),
  'fn_request_newsletter': (b) => Api.instance.requestNewsletter(),
  'fn_connect_cloud_storage': (b) =>
      Api.instance.connectCloudStorage(b['provider'], returnTo: b['return']),
  'fn_disconnect_cloud_storage': (b) =>
      Api.instance.disconnectCloudStorage(b['provider']),
  // 5.0.0 (ADR-158) — the claim the callback's redirect carries (F-95).
  'fn_claim_cloud_connection': (b) =>
      Api.instance.claimCloudConnection(b['claim']),
  'fn_import_from_cloud': (b) => Api.instance.importFromCloud(b['provider'],
      folderIds: _strs(b['folder_ids']),
      fileIds: _strs(b['file_ids']),
      includeTypes: _strs(b['include_types']),
      excludePatterns: _strs(b['exclude_patterns']),
      // No `tag_ids` (F-183): retired in 5.62.0, so the builder cannot send
      // it, and `cloud:import-tag-ids-retired`'s 400 is a server refusal
      // this loop asserts only as one the builder does not resolve on.
      folderNames: (b['folder_names'] as Map?)?.cast<String, String>()),
  'fn_retry_import_job': (b) => Api.instance.retryImportJob(b['job_id']),
  'fn_request_cloud_sync': (b) => Api.instance.requestCloudSync(b['provider']),
  'fn_sync_settings': (b) => Api.instance.syncSettings(b['provider'],
      autoSyncEnabled: b['auto_sync_enabled'],
      syncFrequency: b['sync_frequency'],
      syncPreferredHour: b['sync_preferred_hour'],
      folderIds: _strs(b['folder_ids']),
      includeTypes: _strs(b['include_types']),
      excludePatterns: _strs(b['exclude_patterns']),
      reviewRules: (b['review_rules'] as Map?)?.cast<String, dynamic>(),
      folderNames: (b['folder_names'] as Map?)?.cast<String, String>(),
      autoUpdate: b['auto_update']),
  'fn_update_from_source': (b) =>
      Api.instance.updateFromSource(b['document_id']),
  'fn_organization_settings': (b) =>
      Api.instance.updateOrganizationSettings(b),
  'fn_enable_organization': (b) =>
      Api.instance.enableOrganization(b['provider'], returnTo: b['return']),
  'fn_set_organized_folders': (b) => Api.instance
      .setOrganizedFolders(b['provider'], _strs(b['root_folder_ids'])!),
  'fn_scan_organization': (b) =>
      Api.instance.scanOrganization(b['provider'], folderId: b['folder_id']),
  'fn_resolve_organization_suggestions': (b) => Api.instance
      .resolveOrganizationSuggestions(_strs(b['suggestion_ids'])!, b['action']),
  'fn_analyze_reorganization': (b) =>
      Api.instance.analyzeReorganization(b['document_id']),
  // Support (4.18.0, ADR-054). `platform` is passed through from the fixture —
  // the captures were taken from the web reference, so they carry
  // `platform: "web"`; the live app defaults to `flutter`. Both are members of
  // the endpoint's closed vocabulary.
  //
  // There is no `fn_reply_support_message` adapter: replying is the support
  // console's endpoint and this client has no console (CHANGELOG 4.19.0 —
  // "Flutter · iOS — pending: no console"). Its four fixture cases are skipped
  // by the loop below, which is the same treatment every not-yet-implemented
  // endpoint gets.
  'fn_send_support_message': (b) => Api.instance.sendSupportMessage(
        body: b['body'],
        route: b['route'],
        clientVersion: b['clientVersion'],
        platform: b['platform'] ?? 'flutter',
      ),
  'fn_mark_support_read': (b) => Api.instance.markSupportRead(),
  'fn_request_password_reset': (b) =>
      Api.instance.requestPasswordReset(b['email']),
  // 4.79.0 (ADR-113, INV-28). A GET, so the loop below skips it as a read —
  // naming the builder is what takes it out of the debt list, exactly as the
  // three cloud reads above.
  'fn_plan_status': (_) => Api.instance.getPlanStatus(),
  'fn_generate_audio': (b) => Api.instance.generateAudio(b['docId']),
  // 5.100.0 (ADR-293) — the letter read aloud: one id, nothing else.
  'fn_letter_audio': (b) => Api.instance.letterAudio(b['newsletterId']),
  // 5.83.0 (ADR-255) — a source's echoes. `limit` is passed only when the case
  // sends one: the key set is closed, so the builder omits it rather than
  // sending null. A case whose `limit` is not a whole number (`"3"`, `true`,
  // `2.5`) cannot be typed through this builder — a local cast failure pinning
  // the server's 400, as `capture-session-bad-width` is.
  'fn_find_echoes': (b) => Api.instance
      .findEchoes(b['docId'] as String, limit: b['limit'] as int?),
  'fn_execute_reorganization': (b) => Api.instance
      .executeReorganization(b['plan_id'], b['operations'] as List),
  // 5.105.0 (ADR-297) — quick notes (F-220). `tagIds` reaches the builder
  // only as a list; `add-tagids-type-mismatch-400` pins the server's 400 for
  // a string and is skipped as a negative fixture. An unknown key (`shelf`)
  // cannot be typed through the builder: it sends `{text}` alone and the
  // fixture's 400 is the server's answer to the request it describes.
  'fn_add_note': (b) => Api.instance.addNote(b['text'] as String,
      tagIds: (b['tagIds'] as List?)?.cast<String>()),
  'fn_update_note': (b) => Api.instance.updateNote(b['noteId'] as String,
      text: b['text'] as String?,
      tagIds: (b['tagIds'] as List?)?.cast<String>()),
  'fn_delete_note': (b) => Api.instance.deleteNote(b['noteId'] as String),
  // 5.110.0 (ADR-303) — favorite a passage (F-223). A wrong type or a missing
  // key cannot be typed through the builder: the cast refuses locally, and the
  // fixture's 400 is the server's answer to the request it describes.
  'fn_set_passage_favorite': (b) => Api.instance
      .setPassageFavorite(b['chunkId'] as String, b['favorite'] as bool),
  // 5.108.0 (ADR-301) — the shelf map by meaning (F-222). It takes no fields;
  // the fixture's 400 is the server's answer to a body no builder can send.
  'fn_shelf_map': (b) => Api.instance.shelfMap(),
};

const _suites = [
  'api/uploads',
  'api/ingest',
  'api/documents',
  'api/update-content',
  'api/search',
  // 4.40.0 (ADR-078) — the cohesive reading.
  'api/search-cohesive',
  'api/tags',
  'api/newsletter',
  'api/cloud-storage',
  'api/organization',
  'api/notification-channels',
  'api/device-registration',
  // 4.0.0 realignment — the suites this client now implements.
  'api/read-state',
  'api/chunk-tags',
  // The two verticals, built 2026-08-15.
  'api/study-programs',
  'api/study-review',
  'api/study-syllabus',
  'api/study-units',
  'api/scripture-lookup',
  'api/scripture-newsletter',
  // 4.3.0 (ADR-040).
  'api/summary-settings',
  // 4.18.0 (ADR-054) — the support thread.
  'api/support',
  // 5.128.0 (ADR-321) — the password-reset mail (F-277).
  'api/password-reset',
  // 4.53.0 (ADR-090) — Ask conversation history.
  'api/ask',
  // 4.79.0 (ADR-113, INV-28) — the plan status and the refusals it explains.
  // Added by F-36, and it had been captured since 4.79.0 with this list never
  // naming it: the accounting below runs both ways over the cases INSIDE a
  // suite, and could not see a suite that was never iterated. A fixture suite
  // absent from here is the same silence the `_noBuilder` note describes, one
  // level up.
  'api/plans',
  // 4.101.0 (ADR-136) — the background tasks For your review answers (F-72).
  'api/tasks',
  // 5.29.0 (ADR-186) + 5.33.0 (ADR-190) — the AI settings (F-133, in F-144).
  'api/ai-settings',
  // 5.83.0 (ADR-255) — Echoes (F-177).
  'api/echoes',
  // 5.100.0 (ADR-293) — the letter read aloud (F-215).
  'api/letter-audio',
  // 5.105.0 (ADR-297) — quick notes (F-220).
  'api/notes',
  // 5.110.0 (ADR-303) — favorite a passage (F-223).
  'api/passage-favorite',
];

// ── What this client does NOT drive, declared ───────────────────────────────
// The loop below skips a case for four reasons and used to skip all four in
// silence: the suite reported the cases it drove and said nothing about the
// rest. On 2026-09-08 that was **64 of 335** — the TODO item that prompted this
// knew about four of them, the `fn_reply_support_message` ones, because those
// were the ones someone happened to look for.
//
// A suite that reports only what it did is the same shape as a gate that reads
// nothing and passes. So every skip is now accounted for, and the accounting
// runs BOTH ways: a case skipped for an endpoint not named here fails, so a new
// endpoint's fixtures cannot arrive unnoticed; and an endpoint named here whose
// cases are all driven fails too, so the list shrinks when this client catches
// up instead of quietly describing an app that has moved on.
//
// This is debt, not permission. Each entry is an endpoint the Flutter client
// has no builder for at all — the fixtures exist and nothing here exercises
// them.
const _noBuilder = <String, String>{
  'fn_ingest_passage':
      'passage capture is the browser extension\'s (ADR-032); no client but it '
      'sends this',
  'fn_reply_support_message':
      'there is no support console in this client (CHANGELOG 4.19.0)',
};

// Request keys another client sends and this one never does, by design. A
// case whose body carries one pins THAT client's request, not this one's, so
// driving it compares Flutter's builder to the extension's body and fails for
// being right. Counted as a category, and declared here so a key this client
// SHOULD send cannot hide behind it.
const _otherClientsKeys = <String, Map<String, String>>{
  'fn_ingest_url': {
    'html': 'the page capture is the browser extension\'s (5.6.0, ADR-166): '
        'only a browser holds the page as the reader saw it',
  },
};

// A case with no `endpoint` at all asserts what the BACKEND stored, or that it
// stored nothing — not what a client sent. A request-construction suite cannot
// drive one by construction, so this is a category and never debt. It is
// counted and printed rather than matched against a naming convention: a first
// pass demanded a `-check` suffix and immediately fired on
// `read-state:unfinish-writes-no-event`, which is correctly named and correctly
// undriveable. A detector red on something correct is worse than none.

// Endpoints whose builder needs the request METHOD (and possibly query) — the
// single-arg [adapters] map can't express these, so they dispatch here.
const _methodAware = {
  'fn_notification_channels',
  'fn_register_device',
  'fn_unregister_device',
  'fn_study_programs',
  'fn_apply_syllabus_plan',
  'fn_scripture_newsletter_settings',
  'fn_ask_threads',
};

Future<dynamic> _invokeMethodAware(
    String endpoint, String method, Map<String, dynamic> b) {
  switch (endpoint) {
    case 'fn_notification_channels':
      if (method == 'PUT') {
        final rest = Map<String, dynamic>.of(b)..remove('channelId');
        return Api.instance.updateNotificationChannel(b['channelId'], rest);
      }
      if (method == 'DELETE') {
        return Api.instance.deleteNotificationChannel(b['channelId']);
      }
      return Api.instance.createNotificationChannel(
        type: b['type'],
        levels: _strs(b['levels'])!,
        label: b['label'],
        destination: b['destination'],
        enabled: b['enabled'],
      );
    // `b` is the body merged with the query, so a DELETE's identifier arrives
    // here too. Both builders take fid and token as NAMED optionals because
    // each is optional and at least one is required (ADR-044): the positional
    // `registerDevice(b['token'], …)` this replaces could not express an
    // install that has a fid and no token yet, so `device:register-fid-only`
    // built no request at all rather than the wrong one.
    case 'fn_register_device':
      return Api.instance.registerDevice(
        token: b['token'],
        fid: b['fid'],
        platform: b['platform'] ?? 'web',
      );
    case 'fn_unregister_device':
      return Api.instance.unregisterDevice(token: b['token'], fid: b['fid']);
    case 'fn_study_programs':
      if (method == 'PUT') {
        final rest = Map<String, dynamic>.of(b)..remove('programId');
        return Api.instance.updateStudyProgram(b['programId'], rest);
      }
      if (method == 'DELETE') {
        return Api.instance.deleteStudyProgram(b['programId']);
      }
      return Api.instance.createStudyProgram(b);
    case 'fn_apply_syllabus_plan':
      // DELETE detaches; POST applies. 3.0.0 sends `assessments`, never
      // `exams`, and there is no `unitIndexes` any more.
      if (method == 'DELETE') {
        return Api.instance.detachSyllabusPlan(b['programId']);
      }
      return Api.instance.applySyllabusPlan(
        b['programId'],
        b['documentId'],
        _maps(b['units']),
        _maps(b['assessments']),
      );
    // PUT only: its GET is a 410 (`settings-get-gone`), skipped above as a
    // read, and this client has no GET builder to drive (round 3).
    case 'fn_scripture_newsletter_settings':
      return Api.instance.updateScriptureNewsletterSettings(b);
    // `b` is the body merged with the query, so the DELETE's threadId — which
    // rides the QUERY STRING, because a DELETE body is not reliably carried —
    // arrives here the same way the PATCH's body does.
    case 'fn_ask_threads':
      if (method == 'DELETE') {
        return Api.instance.deleteAskThread(b['threadId']);
      }
      return Api.instance.renameAskThread(b['threadId'], b['title']);
  }
  throw StateError('no method-aware dispatch for $endpoint');
}

void main() {
  final capture = _CaptureAdapter();

  setUpAll(() {
    ApiService.instance.tokenProvider = () async => 'test-token';
    ApiService.instance.httpClientAdapter = capture;
  });

  // `ApiService.instance` is a static singleton and both seams above are set
  // on it, so leaving them installed hands a canned transport to every suite
  // that runs after this one in the same process (C4g).
  tearDownAll(ApiService.instance.resetTestSeams);

  // Every endpoint this run actually skipped for want of a builder, so the
  // declaration above can be checked in the direction a hand-written list
  // cannot check itself.
  final skippedEndpoints = <String>{};

  for (final suiteId in _suites) {
    final suite = loadSuite(suiteId);
    group(suiteId, () {
      test('captured', () => expect(suite, isNotNull));
      final undeclared = <String>[];
      final skipped = <String, int>{};
      var driven = 0;
      for (final c in (suite?['cases'] as List? ?? [])) {
        final req = (c['request'] as Map).cast<String, dynamic>();
        final endpoint = req['endpoint'] as String?;
        final method = req['method'] as String?;
        final adapter = endpoint == null ? null : adapters[endpoint];
        final methodAware = endpoint != null && _methodAware.contains(endpoint);
        final id = c['id'] as String;
        final status = ((c['response'] as Map?)?['status'] as int?) ?? 0;
        // A GET answered by a redirect is the provider sending a BROWSER to
        // the callback (`cloud:callback-claim-redirect`, 5.0.0): no client
        // builds that request, by construction. A category, counted, before
        // the builder check — so it is never mistaken for a missing builder,
        // and never declared as debt a builder could pay.
        if (method == 'GET' && status >= 300 && status < 400) {
          skipped['a redirect a browser follows, not a builder call'] =
              (skipped['a redirect a browser follows, not a builder call'] ??
                      0) +
                  1;
          continue;
        }
        // Only cases with a builder we can drive from the request body/query.
        // Each skip is recorded rather than dropped — see _noBuilder.
        if (adapter == null && !methodAware) {
          if (endpoint == null) {
            skipped['no request in the fixture'] =
                (skipped['no request in the fixture'] ?? 0) + 1;
          } else {
            skippedEndpoints.add(endpoint);
            skipped['no builder'] = (skipped['no builder'] ?? 0) + 1;
            if (!_noBuilder.containsKey(endpoint)) {
              undeclared.add('$id ($endpoint) — no builder and not declared');
            }
          }
          continue;
        }
        // A case whose request names a `kind` and no method pins what the
        // SERVER builds — `tags:suggest-prompt` (4.116.0, ADR-153) asserts
        // the shape of fn_suggest_tags' model prompt — not a request a client
        // sends. Driving it sends an empty body to a builder and fails for
        // being right. A category, counted like a fixture with no request.
        if (req['kind'] != null && method == null) {
          skipped['a backend prompt case, not a client request'] =
              (skipped['a backend prompt case, not a client request'] ?? 0) + 1;
          continue;
        }
        // A case with no body and no query that says what it is in a `note`
        // reads back what earlier cases made the server store
        // (`uploads:origin-stored`, 5.51.0: each `upload_origin` as sent) —
        // a statement about the database, not a request any client builds.
        // Its content is asserted where it is read: the model
        // (picture_copy_row_test.dart). A category, counted.
        if (req['body'] == null && req['query'] == null && req['note'] != null) {
          skipped['a read-back of what the server stored, not a client request'] =
              (skipped['a read-back of what the server stored, not a client request'] ??
                      0) +
                  1;
          continue;
        }
        final body = req['body'];
        final foreign = _otherClientsKeys[endpoint];
        if (foreign != null && body is Map && body.keys.any(foreign.containsKey)) {
          skipped['a key only another client sends'] =
              (skipped['a key only another client sends'] ?? 0) + 1;
          continue;
        }
        if (method == 'OPTIONS' || method == 'GET') {
          skipped['a read or a preflight, not a builder call'] =
              (skipped['a read or a preflight, not a builder call'] ?? 0) + 1;
          continue;
        }
        // A 405 case pins the SERVER's method rejection: the request it
        // describes is one no client builder can make, because the builder
        // knows the endpoint's verb. Driving it would compare a GET builder
        // against a POST fixture and fail for being right.
        if (id.endsWith('-405') ||
            id.contains('mismatch') ||
            id.contains('missing-url')) {
          skipped['a negative fixture pinning server validation'] =
              (skipped['a negative fixture pinning server validation'] ?? 0) + 1;
          continue;
        }
        driven++;

        test(id, () async {
          final resp = (c['response'] as Map).cast<String, dynamic>();
          final status = resp['status'] as int;
          capture
            ..lastOptions = null
            ..lastBody = null
            ..status = status
            ..responseBody = _feedable(resp['body']);

          // Body may be absent (DELETE); id/token then arrives via the query.
          final b = <String, dynamic>{
            if (req['body'] is Map)
              ...(_decodeTokens(req['body']) as Map).cast<String, dynamic>(),
            if (req['query'] is Map)
              ...(_decodeTokens(req['query']) as Map).cast<String, dynamic>(),
          };
          Object? threw;
          try {
            await (methodAware
                ? _invokeMethodAware(endpoint, method!, b)
                : adapter!(b));
          } catch (e) {
            threw = e;
          }

          void assertShape() {
            expect(capture.lastOptions, isNotNull, reason: 'adapter was called');
            expect(capture.lastOptions!.uri.path.endsWith('/$endpoint'), isTrue,
                reason: '${capture.lastOptions!.uri} ends with /$endpoint');
            expect(capture.lastOptions!.method, method);
            expect(capture.lastOptions!.headers['Authorization'],
                'Bearer test-token');
          }

          if (status < 400) {
            // Success: the request must go out with the canonical shape/body
            // (INV-01 token attached) and the builder must resolve.
            assertShape();
            if (req['body'] != null) {
              match(capture.lastBody, req['body'], '$id.body');
            }
            expect(threw, isNull, reason: threw?.toString());
          } else {
            // Error: the builder must NOT resolve. It may either send a
            // well-formed request the server rejects (→ ApiException carrying
            // the envelope), or reject locally when the fixture omits a
            // required field (an input the client would never construct — these
            // pin server-side validation, not client request construction).
            expect(threw, isNotNull, reason: 'builder rejects on error status');
            if (capture.lastOptions != null) {
              assertShape();
              expect(threw, isA<ApiException>());
              final err = threw as ApiException;
              expect(err.statusCode, status);
              final body = resp['body'];
              if (status != 401 && body is Map && body['error_code'] != null) {
                expect(err.errorCode, body['error_code']);
              }
              // A cooldown's wait reaches the structured error exactly, and
              // no envelope without the key grows one (4.107.0, ADR-140).
              if (status != 401) {
                expect(err.retryAfterS,
                    body is Map && body.containsKey('retry_after_s')
                        ? _fedRetryAfterS
                        : isNull,
                    reason: 'retry_after_s → ApiException.retryAfterS');
              }
            }
          }
        });
      }

      // An undriven case is a fact about this client, and it belongs in the
      // report either way. Silence here is what let 64 of them accumulate.
      test('every undriven case is accounted for', () {
        final total = (suite?['cases'] as List? ?? []).length;
        final n = skipped.values.fold(0, (a, b) => a + b);
        // Printed on every run, pass or fail: the number is the finding.
        // ignore: avoid_print
        print('  $suiteId — $total case(s): $driven driven, $n undriven'
            '${skipped.isEmpty ? '' : ' (${skipped.entries.map((e) => '${e.value} ${e.key}').join('; ')})'}');
        expect(driven + n, total,
            reason: 'every case is either driven or counted as undriven');
        expect(undeclared, isEmpty,
            reason: 'these cases are skipped by the loop and nothing declares '
                'why:\n  ${undeclared.join('\n  ')}');
      });
    });
  }

  // F-181 · A READ's query is built here too. The loop above skips every GET
  // as "a read, not a builder call", so a query assembled at a call site was
  // invisible to this suite: a misspelt `folderId` would pass and the picker
  // would quietly list the provider's root. fn_list_cloud_files is the one
  // read whose keys vary (web api.js `listCloudFiles`: provider, then
  // folderId and pageToken only when given), so its builder takes them as
  // named parameters and every captured case drives it, its query asserted
  // key for key.
  group('fn_list_cloud_files — the query is the builder\'s', () {
    final cases = [
      for (final c in (loadSuite('api/cloud-storage')?['cases'] as List? ?? []))
        if ((c['request'] as Map)['endpoint'] == 'fn_list_cloud_files') c,
    ];
    test('the fixtures have cases to drive', () => expect(cases, isNotEmpty));
    for (final c in cases) {
      test(c['id'], () async {
        final q = ((c['request'] as Map)['query'] as Map).cast<String, dynamic>();
        final resp = (c['response'] as Map).cast<String, dynamic>();
        capture
          ..lastOptions = null
          ..status = resp['status'] as int
          ..responseBody = _feedable(resp['body']);
        try {
          await Api.instance.listCloudFiles(q['provider'] as String,
              folderId: q['folderId'] as String?,
              pageToken: q['pageToken'] as String?);
        } on ApiException {
          // A refusal's query is the same query; the loop owns the envelope.
        }
        expect(capture.lastOptions!.method, 'GET');
        expect(capture.lastOptions!.uri.path, endsWith('/fn_list_cloud_files'));
        expect(capture.lastOptions!.queryParameters, q);
      });
    }
    test('a page token travels with its folder; absent keys are not sent',
        () async {
      capture
        ..status = 200
        ..responseBody = {'items': <Object>[]};
      await Api.instance
          .listCloudFiles('google_drive', folderId: 'f-1', pageToken: 'p-2');
      expect(capture.lastOptions!.queryParameters,
          {'provider': 'google_drive', 'folderId': 'f-1', 'pageToken': 'p-2'});
      await Api.instance.listCloudFiles('google_drive', folderId: '', pageToken: '');
      expect(capture.lastOptions!.queryParameters, {'provider': 'google_drive'},
          reason: 'web sets a key only when it has a value');
    });
  });

  // The direction the list cannot supply about itself: an entry that has
  // stopped being true. When this client grows a builder, the fixtures start
  // driving and the declaration must shrink in the same commit — otherwise it
  // becomes a list nobody re-derives, describing an app that has moved on.
  group('undriven declaration', () {
    test('no entry has stopped being true', () {
      final stale = _noBuilder.keys
          .where((e) => !skippedEndpoints.contains(e))
          .toList();
      expect(stale, isEmpty,
          reason: 'these endpoints are declared as having no builder and every '
              'fixture case for them is now driven — shrink _noBuilder in the '
              'same commit: $stale');
    });

    // The direction the list cannot supply about its OWNER. An entry here is
    // either a decision (spec/clients/flutter.md §Out of scope names it) or a
    // debt somebody owns (an open QUEUE.md item names the endpoint it will
    // land). An entry that is neither is a fixture nothing drives and nobody
    // is going to — the 2026-09-08 shape, 64 of 335 cases skipped in silence.
    // Read both ways: an out-of-scope row whose endpoint has a builder is a
    // stale decision, and is reported too.
    test('every entry is a decision or an owned debt', () {
      final root = contractsRoot();
      final spec = File('$root/spec/clients/flutter.md').readAsStringSync();
      final outOfScope = _outOfScopeEndpoints(spec);
      expect(outOfScope, isNotEmpty,
          reason: 'flutter.md §Out of scope parsed to zero endpoints — the '
              'reader is broken, not the spec (a gate that reads nothing '
              'agrees with everything)');
      final queue = File('QUEUE.md').readAsStringSync();
      final owned = _openQueueEndpoints(queue);

      final orphans = _noBuilder.keys
          .where((e) => !outOfScope.contains(e) && !owned.contains(e))
          .toList();
      expect(orphans, isEmpty,
          reason: 'declared as having no builder, named by no flutter.md '
              '§Out of scope row and by no open QUEUE.md item: $orphans');

      final staleRows = outOfScope
          .where((e) => !_noBuilder.containsKey(e))
          .toList();
      expect(staleRows, isEmpty,
          reason: 'flutter.md §Out of scope names these and this client has '
              'a builder for them — the row is stale, or the builder should '
              'not exist: $staleRows');
    });
  });
}

/// `fn_*` names in the §Out of scope table rows of spec/clients/flutter.md.
/// Only the table — an endpoint mentioned in prose elsewhere is not a
/// decision about this client.
Set<String> _outOfScopeEndpoints(String spec) {
  final start = spec.indexOf('## Out of scope');
  if (start < 0) return {};
  final rest = spec.substring(start + 1);
  final end = rest.indexOf('\n## ');
  final section = end < 0 ? rest : rest.substring(0, end);
  return section
      .split('\n')
      .where((l) => l.startsWith('|'))
      .expand((l) => RegExp(r'`(fn_[a-z_]+)`').allMatches(l))
      .map((m) => m.group(1)!)
      .toSet();
}

/// `fn_*` names appearing anywhere in an OPEN (or in-progress / blocked)
/// QUEUE.md item — a done item owns nothing any more.
Set<String> _openQueueEndpoints(String queue) {
  final out = <String>{};
  for (final block in queue.split(RegExp(r'^## F-', multiLine: true)).skip(1)) {
    final status = RegExp(r'^- status: *(\S+)', multiLine: true).firstMatch(block);
    if (status == null || status.group(1)!.startsWith('done')) continue;
    out.addAll(RegExp(r'`(fn_[a-z_]+)`')
        .allMatches(block)
        .map((m) => m.group(1)!));
  }
  return out;
}
