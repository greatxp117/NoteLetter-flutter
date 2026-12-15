import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import '../shared/notes.dart';
import '../shared/shelf_passages.dart' show shelfIdGroups;
import '../models/activity_item.dart';
import '../models/background_task.dart';
import '../models/ask_thread.dart';
import '../models/chunk.dart';
import '../models/cloud_folder.dart';
import '../models/document.dart';
import '../models/import_job.dart';
import '../models/newsletter.dart';
import '../models/notification_channel.dart';
import '../models/organization_settings.dart';
import '../models/organization_suggestion.dart';
import '../models/newsletter_settings.dart';
import '../models/scripture_newsletter_settings.dart';
import '../models/study.dart';
import '../models/support.dart';
import '../models/tag.dart';
import 'activity_merge.dart';
import 'source_history.dart' show sourceHistoryLimit;
import '../shared/document_window.dart';
import '../shared/notion_links.dart';
import 'read_counters.dart';
import 'row_decode.dart';
import 'auth_service.dart';

/// What a `doc_opened` write actually committed to the document's counters
/// (`screens/reader.md` §Data).
///
/// The reader's one-shot `get` happens BEFORE the open is logged, so the
/// snapshot it renders is pre-increment: a client that renders it unmodified
/// shows `Views 0 · Last read Never` for the whole session on a first open —
/// which web carried from 1.0.0 to 3.1.0 and this client carried until 4.54.1.
/// The fix is to fold in what the write returned **once it confirms**, never a
/// value minted optimistically before it (ADR-022).
class ReadLogged {
  final int viewCount;
  final int lastViewedAt;

  const ReadLogged({required this.viewCount, required this.lastViewedAt});
}

/// Direct Firestore access (INV-02): documents/activity/tags are realtime
/// subscriptions; newsletters/settings/import jobs are one-shot reads.
/// Every query filters `where('user_id', '==', uid)` — mirrors web `api.js`.
/// A tag the background delete has marked (4.101.0): `status == "deleting"`.
bool isDeletingTag(Map<String, dynamic> data) => data['status'] == 'deleting';

/// What [FirestoreService.findCapture] found: the document an asset key
/// already has, and its status (null when the stored value is not a string).
class CaptureMatch {
  const CaptureMatch({required this.docId, required this.status});
  final String docId;
  final String? status;
}

class FirestoreService {
  static FirestoreService _instance = FirestoreService._();

  /// A snapshot's rows through [decodeRows]: one row that cannot be read is
  /// dropped and logged, never the list's failure.
  static List<T> _rows<T>(
          String collection,
          Iterable<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
          T Function(QueryDocumentSnapshot<Map<String, dynamic>> d) decode) =>
      decodeRows(collection, docs, (d) => d.id, decode);

  /// The one every notifier and screen reads — 33 call sites, all of them
  /// `FirestoreService.instance.subscribeX()`.
  static FirestoreService get instance => _instance;

  /// **The test seam** (C1). Every screen on this client gets its data from a
  /// subscription, and INV-24 says a failed subscription is a failure STATE —
  /// so what a notifier does with a stream error is behaviour, and it was
  /// behaviour nothing could reach: there is no Firebase app in a plain widget
  /// test and this client has no fake Firestore, so a notifier could only be
  /// tested by replacing its getters, which tests the stub. C1's page half was
  /// gated that way and its notifier half was not; §C is four more items of
  /// the same shape.
  ///
  /// Swap in a subclass, drive the stream, and **reset in `tearDown`** — a
  /// static that outlives its test is the leak that makes the next one flaky,
  /// which is why [resetInstance] exists rather than a bare setter.
  @visibleForTesting
  static set instance(FirestoreService service) => _instance = service;

  @visibleForTesting
  static void resetInstance() => _instance = FirestoreService._();

  FirestoreService._();

  /// The constructor a test double calls. The private one cannot be reached
  /// from outside this library, so without this the seam above has nothing to
  /// put through it.
  @visibleForTesting
  FirestoreService.stub();

  FirebaseFirestore get _db => FirebaseFirestore.instance;

  /// The signed-in caller, as ONE overridable point. Every query here filters
  /// on it, and a double that cannot answer it can subscribe to nothing.
  @protected
  @visibleForTesting
  String? get currentUid => AuthService.instance.currentUser?.uid;

  String? get _uid => currentUid;

  /// The signed-in account, for a notifier that holds its rows across a
  /// sign-out and must not hand one reader's to the next.
  String? get signedInUid => currentUid;

  /// Realtime document list, newest first. Strips `embedding` if present.
  /// The newest [documentWindow] (2,000 since 5.58.0, ADR-211; it was 200):
  /// a count over it is the library's only while it is not full.
  Stream<List<Document>> subscribeDocuments({int limit = documentWindow}) {
    final uid = _uid;
    if (uid == null) return Stream.value(const []);
    return _db
        .collection('documents')
        .where('user_id', isEqualTo: uid)
        .orderBy('created_at', descending: true)
        .limit(limit)
        .snapshots()
        .map((snap) => _rows('documents', snap.docs, (d) {
              final data = Map<String, dynamic>.from(d.data());
              data.remove('embedding');
              return Document.fromJson(d.id, data);
            }));
  }

  /// Pinned-for-the-next-letter sources (2.33.0). **Its own subscription, not a
  /// filter over [subscribeDocuments]**: that one is a window (the newest
  /// [documentWindow], ADR-211), so a pin on an older source would silently
  /// never appear.
  ///
  /// Ordered by the field and filtered client-side rather than with `!= null`,
  /// because an unpin writes **null** rather than deleting the key, so those
  /// rows still come back and are dropped here. `orderBy` alone already
  /// excludes documents that never had the field, which is nearly all of them.
  Stream<List<Document>> subscribePinnedDocuments() {
    final uid = _uid;
    if (uid == null) return Stream.value(const []);
    return _db
        .collection('documents')
        .where('user_id', isEqualTo: uid)
        .orderBy('next_letter_requested_at')
        .snapshots()
        .map((snap) => _rows(
                'documents',
                snap.docs.where(
                    (d) => d.data()['next_letter_requested_at'] != null),
                (d) {
              final data = Map<String, dynamic>.from(d.data());
              data.remove('embedding');
              return Document.fromJson(d.id, data);
            }));
  }

  // ── Study (2.34.0, ADR-033) ─────────────────────────────────────────────
  /// Programs, newest first. Read-only for clients (INV-04) — every write goes
  /// through an `fn_study_*` endpoint.
  Stream<List<StudyProgram>> subscribeStudyPrograms() {
    final uid = _uid;
    if (uid == null) return Stream.value(const []);
    return _db
        .collection('study_programs')
        .where('user_id', isEqualTo: uid)
        .orderBy('created_at', descending: true)
        .snapshots()
        .map((snap) => _rows('study_programs', snap.docs,
            (d) => StudyProgram.fromJson(d.id, d.data())));
  }

  /// ONE session, live.
  ///
  /// This is the single record in the system a client watches **while a
  /// function writes into it** — `responses` lands via `fn_submit_study_answer`
  /// — and that is exactly what makes a session resumable: close the app
  /// mid-session, come back, and the grades already given are there.
  Stream<StudySession?> subscribeStudySession(String sessionId) {
    final uid = _uid;
    if (uid == null) return Stream.value(null);
    return _db.collection('study_sessions').doc(sessionId).snapshots().map((d) {
      if (!d.exists) return null;
      final data = d.data()!;
      // A single-doc read cannot carry a `user_id ==` filter, so ownership is
      // checked here rather than assumed.
      if (data['user_id'] != uid) return null;
      return StudySession.fromJson(d.id, data);
    });
  }

  /// Session history for a program (or all programs when [programId] is null).
  Stream<List<StudySession>> subscribeStudySessions({String? programId,
      int limit = 30}) {
    final uid = _uid;
    if (uid == null) return Stream.value(const []);
    var q = _db
        .collection('study_sessions')
        .where('user_id', isEqualTo: uid);
    if (programId != null) {
      q = q.where('program_id', isEqualTo: programId);
    }
    return q
        .orderBy('generated_at', descending: true)
        .limit(limit)
        .snapshots()
        .map((snap) => _rows('study_sessions', snap.docs,
            (d) => StudySession.fromJson(d.id, d.data())));
  }

  /// Realtime tags list. Strips `embedding` (INV-05).
  Stream<List<Tag>> subscribeTags() {
    final uid = _uid;
    if (uid == null) return Stream.value(const []);
    return _db
        .collection('tags')
        .where('user_id', isEqualTo: uid)
        .orderBy('created_at', descending: true)
        .snapshots()
        .map((snap) => _rows(
                'tags',
                // A shelf being deleted in the background (4.101.0, ADR-136)
                // is gone to the reader the moment they confirmed: the rail,
                // the index, every picker and every source's shelf row. One
                // filter here reaches all of them; a delete that fails puts
                // the mark back, and the shelf reappears.
                snap.docs.where((d) => !isDeletingTag(d.data())), (d) {
              final data = Map<String, dynamic>.from(d.data());
              data.remove('embedding');
              return Tag.fromJson(d.id, data);
            }));
  }

  /// Realtime cloud import jobs (INV-02, 1.2.4): `user_id ==`, `created_at
  /// desc`, limit 50; aggregate/filter by provider client-side. Read-only —
  /// the Cloud Tasks workers own writes.
  Stream<List<ImportJob>> subscribeCloudImportJobs({int limit = 50}) {
    final uid = _uid;
    if (uid == null) return Stream.value(const []);
    return _db
        .collection('cloud_import_jobs')
        .where('user_id', isEqualTo: uid)
        .orderBy('created_at', descending: true)
        .limit(limit)
        .snapshots()
        .map((snap) => _rows('cloud_import_jobs', snap.docs,
            (d) => ImportJob.fromJson(d.id, d.data())));
  }

  /// For your review's held imports (4.100.0, `screens/review.md` §Data):
  /// `status == awaiting_review`, newest first, limit [limit]. Its own query —
  /// NOT a window over [subscribeCloudImportJobs]'s 50 newest, where a file
  /// held before the fiftieth job was invisible.
  Stream<List<ImportJob>> subscribeHeldImportJobs({int limit = 500}) {
    final uid = _uid;
    if (uid == null) return Stream.value(const []);
    return _db
        .collection('cloud_import_jobs')
        .where('user_id', isEqualTo: uid)
        .where('status', isEqualTo: 'awaiting_review')
        .orderBy('created_at', descending: true)
        .limit(limit)
        .snapshots()
        .map((snap) => _rows('cloud_import_jobs', snap.docs,
            (d) => ImportJob.fromJson(d.id, d.data())));
  }

  /// For your review's sources (4.100.0): `status in [error, skipped, queued,
  /// processing]`, newest first, limit [limit]. `queued` (5.3.0, ADR-161) and
  /// `processing` are read so a stalled run — one that stopped, or one that
  /// never started — can be seen crossing its threshold; a fresh one is not in
  /// the needs-decision set.
  Stream<List<Document>> subscribeAttentionDocuments({int limit = 500}) {
    final uid = _uid;
    if (uid == null) return Stream.value(const []);
    return _db
        .collection('documents')
        .where('user_id', isEqualTo: uid)
        .where('status',
            whereIn: const ['error', 'skipped', 'queued', 'processing'])
        .orderBy('created_at', descending: true)
        .limit(limit)
        .snapshots()
        .map((snap) => _rows('documents', snap.docs, (d) {
              final data = Map<String, dynamic>.from(d.data());
              data.remove('embedding');
              return Document.fromJson(d.id, data);
            }));
  }

  /// The open background tasks (4.101.0, ADR-136) — in flight, waiting on the
  /// reader, or failed. Closed ones have nothing left to say here; Activity is
  /// their record. Index `(user_id, status, created_at desc)`.
  Stream<List<BackgroundTask>> subscribeBackgroundTasks({int limit = 200}) {
    final uid = _uid;
    if (uid == null) return Stream.value(const []);
    return _db
        .collection('background_tasks')
        .where('user_id', isEqualTo: uid)
        .where('status', whereIn: const [
          'queued', 'running', 'awaiting_review', 'applying', 'failed', //
        ])
        .orderBy('created_at', descending: true)
        .limit(limit)
        .snapshots()
        .map((snap) => _rows('background_tasks', snap.docs,
            (d) => BackgroundTask.fromJson(d.id, d.data())));
  }

  /// Realtime pending organization suggestions (1.2.0): `user_id ==`,
  /// `status == "pending"`, `created_at desc`. Read-only; resolve via the
  /// endpoint (INV-13). Audit/other-status views are one-shot elsewhere.
  Stream<List<OrganizationSuggestion>> subscribeOrganizationSuggestions() {
    final uid = _uid;
    if (uid == null) return Stream.value(const []);
    return _db
        .collection('organization_suggestions')
        .where('user_id', isEqualTo: uid)
        .where('status', isEqualTo: 'pending')
        .orderBy('created_at', descending: true)
        .snapshots()
        .map((snap) => _rows('organization_suggestions', snap.docs,
            (d) => OrganizationSuggestion.fromJson(d.id, d.data())));
  }

  /// ONE suggestion, by id (4.92.0, ADR-126): how an approval this session
  /// made is followed to `applied | failed`. The queue query reads `pending`
  /// only, so an approved row left it the moment it was approved and its
  /// outcome never reached the screen — `screens/sources.md` §Suggestion
  /// review queue says those transitions are rendered. A single-document
  /// listener: no query, no index, INV-02 via the owner rule. Null when the
  /// document is gone. Web: `subscribeOrganizationSuggestion`.
  Stream<OrganizationSuggestion?> subscribeOrganizationSuggestion(String id) {
    return _db
        .collection('organization_suggestions')
        .doc(id)
        .snapshots()
        .map((snap) => snap.exists
            ? OrganizationSuggestion.fromJson(snap.id, snap.data()!)
            : null);
  }

  /// Realtime organized-folder tree for a provider (1.2.0): `user_id ==`,
  /// `provider ==`. Strips `charter.embedding` (INV-05).
  Stream<List<CloudFolder>> subscribeCloudFolders(String provider) {
    final uid = _uid;
    if (uid == null) return Stream.value(const []);
    return _db
        .collection('cloud_folders')
        .where('user_id', isEqualTo: uid)
        .where('provider', isEqualTo: provider)
        .snapshots()
        .map((snap) => _rows('cloud_folders', snap.docs, (d) {
              final data = Map<String, dynamic>.from(d.data());
              final charter = (data['charter'] as Map?)?.cast<String, dynamic>();
              if (charter != null) {
                charter.remove('embedding');
                data['charter'] = charter;
              }
              return CloudFolder.fromJson(d.id, data);
            }));
  }

  /// One-shot read of `/users/{uid}/settings/organization` (INV-02 — GET is not
  /// served; clients read the doc directly).
  Future<OrganizationSettings> getOrganizationSettings() async {
    final uid = _uid;
    if (uid == null) return const OrganizationSettings();
    final snap = await _db
        .collection('users')
        .doc(uid)
        .collection('settings')
        .doc('organization')
        .get();
    if (!snap.exists) return const OrganizationSettings();
    return OrganizationSettings.fromJson(snap.data()!);
  }

  /// `/users/{uid}/settings/summary` (4.3.0, ADR-040). Read directly — the
  /// endpoint's GET is a 410 (INV-02). An absent doc, or an absent
  /// `summaryPrompt` key, means **the default is in effect**; the backend owns
  /// the operative default text, so the client never stores a copy of it.
  Stream<String?> subscribeSummarySettings() {
    final uid = _uid;
    if (uid == null) return Stream.value(null);
    return _db
        .collection('users')
        .doc(uid)
        .collection('settings')
        .doc('summary')
        .snapshots()
        .map((snap) {
      if (!snap.exists) return null;
      final v = snap.data()?['summaryPrompt'];
      return v is String && v.trim().isNotEmpty ? v : null;
    });
  }

  /// `/users/{uid}/settings/ai` (5.29.0, ADR-186; 5.33.0, ADR-190) — the ONE
  /// app-wide subscription every generated surface and the Settings rows read
  /// (web `subscribeAiSettings`). An absent document is `{}`: absent means
  /// generative AI on and video reading OpenAI (api/ai.md). The mapping of
  /// the raw fields is [AiSettingsNotifier]'s, so the reading rule has one
  /// home.
  Stream<Map<String, dynamic>> subscribeAiSettings() {
    final uid = _uid;
    if (uid == null) return Stream.value(const {});
    return _db
        .collection('users')
        .doc(uid)
        .collection('settings')
        .doc('ai')
        .snapshots()
        .map((snap) => snap.exists ? (snap.data() ?? const {}) : const {});
  }

  /// Canonical activity merge (spec/screens/activity.md): activity_events +
  /// documents not covered by an event's `metadata.doc_id`, sorted by
  /// `created_at desc`, capped at [maxItems].
  Stream<List<ActivityItem>> subscribeActivity({int maxItems = 100}) {
    final uid = _uid;
    if (uid == null) return Stream.value(const []);
    return mergeActivityStreams(
      events: _activityEventRows(uid, maxItems),
      documents: _activityDocumentRows(uid, maxItems),
      maxItems: maxItems,
    );
  }

  /// The events half, already shaped. Separated from the fan-in (C1) so that
  /// the fan-in — which is the part that decides what a FAILURE looks like —
  /// can be exercised over plain streams; a Firestore query is the one piece
  /// no widget test here can reach.
  Stream<List<ActivityItem>> _activityEventRows(String uid, int maxItems) => _db
      .collection('activity_events')
      .where('user_id', isEqualTo: uid)
      .orderBy('created_at', descending: true)
      .limit(maxItems)
      .snapshots()
      .map((snap) => _rows('activity_events', snap.docs, _activityEvent));

  /// One `/activity_events` document as a feed item — the feed's and a
  /// source's History's one decoding.
  static ActivityItem _activityEvent(
      QueryDocumentSnapshot<Map<String, dynamic>> d) {
    final data = d.data();
    return ActivityItem(
      kind: 'event',
      id: d.id,
      type: data['type'] as String? ?? '',
      status: data['status'] as String? ?? '',
      level: ActivityItem.eventLevel(
          data['level'] as String?, data['status'] as String?),
      title: data['title'] as String? ?? '',
      provider: data['provider'] as String?,
      errorMessage: null,
      metadata: data['metadata'] as Map<String, dynamic>?,
      createdAt: tsMs(data['created_at']),
    );
  }

  /// A source's own Activity events, for its History (5.44.0, ADR-199;
  /// reader.md §History): `user_id ==` + `metadata.doc_id ==`, newest first,
  /// limited — a realtime subscription (INV-02) whose error reaches the panel
  /// (INV-24). Served by the composite index activity_events (user_id,
  /// metadata.doc_id, created_at DESC); the emulator enforces no composite
  /// index, so only prod proves the query runs.
  ///
  /// Deliberately not the feed filtered here: the design prototype kept the
  /// latest 200 events whose doc_id — or TITLE — matched, a title match over a
  /// window of the whole account (web `subscribeSourceActivity`).
  Stream<List<ActivityItem>> subscribeSourceActivity(String docId,
      {int limit = sourceHistoryLimit}) {
    final uid = _uid;
    if (uid == null) return Stream.value(const []);
    return _db
        .collection('activity_events')
        .where('user_id', isEqualTo: uid)
        .where('metadata.doc_id', isEqualTo: docId)
        .orderBy('created_at', descending: true)
        .limit(limit)
        .snapshots()
        .map((snap) => _rows('activity_events', snap.docs, _activityEvent));
  }

  /// The documents half — the fallback rows for documents that predate the
  /// events feed, and the source of every row an event's `doc_id` covers.
  Stream<List<ActivityItem>> _activityDocumentRows(String uid, int maxItems) =>
      _db
          .collection('documents')
          .where('user_id', isEqualTo: uid)
          .orderBy('created_at', descending: true)
          .limit(maxItems)
          .snapshots()
          .map((snap) => _rows('documents', snap.docs, (d) {
                final data = d.data();
                final docStatus = data['status'] as String? ?? '';
                return ActivityItem(
                  kind: 'document',
                  id: d.id,
                  type: data['type'] as String? ?? '',
                  status: docStatus,
                  level: ActivityItem.docLevel(docStatus),
                  title: data['title'] as String? ?? 'Untitled',
                  provider: null,
                  errorMessage: data['error_message'] as String?,
                  metadata: {
                    'chunk_count': data['chunk_count'],
                    'word_count': data['word_count'],
                    'thumbnail_url': data['thumbnail_url'],
                    'processed_at': tsMs(data['processed_at']),
                    // 2.19.0 (ADR-024) — which half of the pipeline is running.
                    // Meaningful only while status == processing.
                    'processing_stage': data['processing_stage'],
                    // 4.74.0 (ADR-108) — the moment this run stops being
                    // believable.
                    'processing_stalls_at': tsMs(data['processing_stalls_at']),
                  },
                  createdAt: tsMs(data['created_at']),
                );
              }));

  /// Realtime notification channels (2.5.0, ADR-014): `/users/{uid}/
  /// notification_channels`, newest first. Subscribed (INV-02); writes go
  /// through `fn_notification_channels` (INV-04).
  Stream<List<NotificationChannel>> subscribeNotificationChannels() {
    final uid = _uid;
    if (uid == null) return Stream.value(const []);
    return _db
        .collection('users')
        .doc(uid)
        .collection('notification_channels')
        .orderBy('created_at', descending: true)
        .snapshots()
        .map((snap) => _rows('notification_channels', snap.docs,
            (d) => NotificationChannel.fromJson(d.id, d.data())));
  }

  /// One-shot read of `/users/{uid}/settings/newsletter`, strips
  /// `purposeEmbedding` (INV-05).
  Future<NewsletterSettings> getNewsletterSettings() async {
    final uid = _uid;
    // No document is a letter never scheduled: OFF, as web reads it.
    if (uid == null) return const NewsletterSettings(enabled: false);
    final snap =
        await _db.collection('users').doc(uid).collection('settings').doc('newsletter').get();
    if (!snap.exists) return const NewsletterSettings(enabled: false);
    final data = Map<String, dynamic>.from(snap.data()!);
    data.remove('purposeEmbedding');
    return NewsletterSettings.fromJson(data);
  }

  /// One-shot read of `/users/{uid}/settings/scripture_newsletter`.
  ///
  /// **Through the SDK, not the endpoint.** `fn_scripture_newsletter_settings`
  /// answers `GET` with a deliberate 410 (screens/letters.md §Endpoints) — this
  /// client asked it anyway, so every render of the readings panel resolved to
  /// a failure block and the opt-in card could never appear.
  ///
  /// A missing document means **never opted in**, which is a real answer and
  /// not a failure; a read that THROWS is a different thing and is left to the
  /// caller (INV-24).
  Future<ScriptureNewsletterSettings?> getScriptureNewsletterSettings() async {
    final uid = _uid;
    if (uid == null) return null;
    final snap = await _db
        .collection('users')
        .doc(uid)
        .collection('settings')
        .doc('scripture_newsletter')
        .get();
    if (!snap.exists) return const ScriptureNewsletterSettings();
    return ScriptureNewsletterSettings.fromJson(
        Map<String, dynamic>.from(snap.data()!));
  }

  /// Newsletter history by `generated_at desc` (INV-09) — **both kinds**.
  ///
  /// One collection, two letters (2.24.0, ADR-029 §3). The split is made by the
  /// caller and is `kind != "scripture"`, **never** `kind == "daily"`: the field
  /// is absent on every pre-2.24.0 record, so equality would drop a real
  /// reader's entire letter history. It is a client-side split for the same
  /// reason the web reference makes one — an inequality here would need its own
  /// index and would exclude the documents that have no `kind` at all, which is
  /// most of them.
  /// The same window as [listAllNewsletters], live (round 3; web
  /// `subscribeNewsletters`, INV-02's `user_id ==` filter): a Send now build
  /// lands here on its own, `generating` and then `sent`.
  Stream<List<Newsletter>> subscribeNewsletters({int limit = 30}) {
    final uid = _uid;
    if (uid == null) return Stream.value(const []);
    return _db
        .collection('newsletters')
        .where('user_id', isEqualTo: uid)
        .orderBy('generated_at', descending: true)
        .limit(limit)
        .snapshots()
        .map((snap) => _rows('newsletters', snap.docs,
            (d) => Newsletter.fromJson(d.id, d.data())));
  }

  Future<List<Newsletter>> listAllNewsletters({int limit = 30}) async {
    final uid = _uid;
    if (uid == null) return const [];
    final snap = await _db
        .collection('newsletters')
        .where('user_id', isEqualTo: uid)
        .orderBy('generated_at', descending: true)
        .limit(limit)
        .get();
    return _rows(
        'newsletters', snap.docs, (d) => Newsletter.fromJson(d.id, d.data()));
  }

  /// The newest daily record that holds a LETTER (4.98.0, ADR-131; web
  /// `getLatestLetter`) — [Newsletter.isBuiltLetter]. Pages on by
  /// `generated_at desc` (INV-09) past records with no letter in them, ten at a
  /// time as the reference does. `null` when no letter has been built — an
  /// answer, not a failure: the preview says "No letter has been built yet."
  /// for it, and §14.2 only for a throw.
  Future<Newsletter?> getLatestLetter() async {
    final uid = _uid;
    if (uid == null) throw StateError('Not signed in.');
    const page = 10;
    DocumentSnapshot<Map<String, dynamic>>? cursor;
    for (;;) {
      var q = _db
          .collection('newsletters')
          .where('user_id', isEqualTo: uid)
          .orderBy('generated_at', descending: true);
      if (cursor != null) q = q.startAfterDocument(cursor);
      final snap = await q.limit(page).get();
      final found = pickLatestLetter(_rows('newsletters', snap.docs,
          (d) => Newsletter.fromJson(d.id, d.data())));
      if (found != null) return found;
      if (snap.docs.length < page) return null;
      cursor = snap.docs.last;
    }
  }

  /// Reader: one-shot doc + its chunks (`chunk_index` asc). Fires
  /// `logReadEvent('doc_opened', ...)` — fire-and-forget (INV-03).
  ///
  /// The third element is that log's own future: it resolves with the counters
  /// the transaction committed, or null when it wrote nothing. Deliberately
  /// NOT awaited here — the counter is display-only, and blocking the document
  /// render on a transaction that is allowed to fail silently would trade
  /// something that matters for something that does not. Mirrors `api.js`'s
  /// `readLogged`.
  Future<(Document, List<Chunk>, Future<ReadLogged?>)?> getReaderDocument(
      String docId) async {
    final result = await _fetchReaderDocument(docId);
    if (result == null) return null;
    return (result.$1, result.$2, logReadEvent('doc_opened', docId));
  }

  /// Same reads as [getReaderDocument] but WITHOUT logging `doc_opened` — used
  /// to refresh the open reader after a content edit / reorganization rewrites
  /// chunks (INV-03: one +1 per open, not per reload).
  Future<(Document, List<Chunk>)?> getReaderDocumentQuietly(String docId) =>
      _fetchReaderDocument(docId);

  Future<(Document, List<Chunk>)?> _fetchReaderDocument(String docId) async {
    final uid = _uid;
    if (uid == null) return null;
    final snap = await _db.collection('documents').doc(docId).get();
    if (!snap.exists) return null;
    final data = Map<String, dynamic>.from(snap.data()!);
    data.remove('embedding');
    final document = Document.fromJson(snap.id, data);

    final chunksSnap = await _db
        .collection('chunks')
        .where('document_id', isEqualTo: docId)
        .where('user_id', isEqualTo: uid)
        .orderBy('chunk_index')
        .get();
    final chunks = _rows('chunks', chunksSnap.docs, (c) {
      final cd = Map<String, dynamic>.from(c.data());
      cd.remove('embedding');
      cd['chunk_id'] = c.id;
      return Chunk.fromJson(cd);
    });

    return (document, chunks);
  }

  /// The passages on any of [shelfIds] by something other than their source's
  /// shelves (5.115.0, ADR-310; data-model's client-read summary; web
  /// `listShelfPassages`): two one-shot queries per group of at most 30 ids —
  /// `auto_tag_ids` and `tag_overrides.added` `array-contains-any` — merged by
  /// id. Throws on a refused read: the shelf page draws it (§14.2), never an
  /// empty section. Which of these the page draws is the formula's
  /// (`passagesFromOtherSources`), never this query's.
  Future<List<Chunk>> listShelfPassages(Iterable<String> shelfIds) async {
    final uid = _uid;
    if (uid == null) throw StateError('Not signed in');
    final snaps = await Future.wait([
      for (final group in shelfIdGroups(shelfIds))
        for (final field in const ['auto_tag_ids', 'tag_overrides.added'])
          _db
              .collection('chunks')
              .where('user_id', isEqualTo: uid)
              .where(field, arrayContainsAny: group)
              .get(),
    ]);
    final byId = <String, Chunk>{};
    for (final snap in snaps) {
      for (final c in _rows('chunks', snap.docs, (c) {
        final cd = Map<String, dynamic>.from(c.data());
        cd.remove('embedding');
        cd['chunk_id'] = c.id;
        return Chunk.fromJson(cd);
      })) {
        byId.putIfAbsent(c.chunkId, () => c);
      }
    }
    return byId.values.toList();
  }

  /// Chunk context window ±2 around [chunkId] (Reader chunk-context panel).
  /// Fires `logReadEvent('chunk_viewed', ...)` — fire-and-forget (INV-03).
  Future<List<Chunk>> getChunkContext(String chunkId) async {
    final uid = _uid;
    if (uid == null) return const [];
    final centerSnap = await _db.collection('chunks').doc(chunkId).get();
    if (!centerSnap.exists) return const [];
    final center = centerSnap.data()!;
    if (center['user_id'] != uid) return const [];
    final documentId = center['document_id'] as String;
    final idx = center['chunk_index'] as int;

    final ctxSnap = await _db
        .collection('chunks')
        .where('document_id', isEqualTo: documentId)
        .where('user_id', isEqualTo: uid)
        .where('chunk_index', isGreaterThanOrEqualTo: idx - 2)
        .where('chunk_index', isLessThanOrEqualTo: idx + 2)
        .orderBy('chunk_index')
        .get();
    final chunks = _rows('chunks', ctxSnap.docs, (c) {
      final cd = Map<String, dynamic>.from(c.data());
      cd.remove('embedding');
      cd['chunk_id'] = c.id;
      return Chunk.fromJson(cd);
    });

    unawaited(logReadEvent('chunk_viewed', documentId, chunkId));
    return chunks;
  }

  /// Which document each Notion page in [pageIds] is (5.58.0, ADR-212;
  /// web `api.js` `resolveNotionPages`): page id → document id, for each one
  /// that resolved. The rule is [resolveNotionPagesWith]'s, over the reader's
  /// own import jobs ([notionImportJobs]) and a document `get` for each
  /// candidate [held] — the documents subscription's ids — does not hold.
  ///
  /// Throws when a jobs query fails; the Reader leaves every link as written.
  Future<Map<String, String>> resolveNotionPages(Iterable<String> pageIds,
      {Set<String>? held}) async {
    final uid = _uid;
    if (uid == null) return const {};
    return resolveNotionPagesWith(
      pageIds,
      uid: uid,
      held: held,
      queryJobs: notionImportJobs,
      readDocument: getDocument,
    );
  }

  /// The reader's `cloud_import_jobs` for some Notion pages: `user_id == uid`
  /// and `provider_file_id in` [providerFileIds] (dashed, at most 30). Two
  /// equality filters, which Firestore serves without a composite index
  /// (ADR-212, verified in prod). The seam a test answers like the rules do.
  @protected
  @visibleForTesting
  Future<List<Map<String, dynamic>>> notionImportJobs(
      String uid, List<String> providerFileIds) async {
    final snap = await _db
        .collection('cloud_import_jobs')
        .where('user_id', isEqualTo: uid)
        .where('provider_file_id', whereIn: providerFileIds)
        .get();
    return [for (final d in snap.docs) d.data()];
  }

  /// One-shot document read (Library detail sheet): strip `embedding`,
  /// timestamps → ms. Ownership is enforced by the security rule on the get.
  Future<Document?> getDocument(String docId) async {
    final snap = await _db.collection('documents').doc(docId).get();
    if (!snap.exists) return null;
    final data = Map<String, dynamic>.from(snap.data()!);
    data.remove('embedding');
    return Document.fromJson(snap.id, data);
  }

  /// One-shot read of a note (5.105.0, ADR-297; data-model §/notes): its
  /// words as written and the shelves it is on, which no copy carries. Null
  /// when it is gone; a deleted note's get is refused by the owner rule, and
  /// that refusal throws for the caller to say.
  Future<NoteRecord?> getNote(String noteId) async {
    final snap = await _db.collection('notes').doc(noteId).get();
    if (!snap.exists) return null;
    final d = snap.data()!;
    final ids = d['tag_ids'];
    return NoteRecord(
      id: snap.id,
      text: d['text'] as String? ?? '',
      tagIds: ids is List ? [for (final e in ids) if (e is String) e] : const [],
      createdAt: tsMs(d['created_at']),
      editedAt: tsMs(d['edited_at']),
    );
  }

  /// A capture this reader wrote, watched (5.114.0, ADR-307; INV-45): its
  /// fields on each change, null while it is not there. A single-document
  /// listener — no query, no index, INV-02 via the owner rule. A note's
  /// composer watches its own until it is answered. Web
  /// `subscribeNoteCapture`'s `onSnapshot`.
  Stream<Map<String, dynamic>?> subscribeCapture(String captureId) => _db
      .collection('captures')
      .doc(captureId)
      .snapshots()
      .map((snap) => snap.exists ? snap.data() : null);

  /// `fn_add_note`'s answer, read once from the note a capture filed
  /// (api/notes.md §The answer, read from the note). Null when it is gone; a
  /// deleted note's get is refused by the owner rule, and that throws for the
  /// caller, who says *Saved.* either way.
  Future<NoteAnswer?> getNoteAnswer(String noteId) async {
    final snap = await _db.collection('notes').doc(noteId).get();
    return snap.exists ? noteAnswerFromNote(snap.data()!) : null;
  }

  /// The caller's own document [docId], or null when the caller has none by
  /// that id — the original a copy names (5.51.0, ADR-202 addendum 1; the
  /// row's *In your library since…* and the Compare sheet).
  ///
  /// A query scoped to `user_id` (INV-02), not a get, for [findCapture]'s
  /// reason: the documents rule reads `resource.data.user_id`, so a get on a
  /// document deleted since answers `permission-denied`, and *The original is
  /// no longer in your library.* would be the same answer as *couldn't be
  /// read*. Here an empty result is a real "removed"; a refusal still throws.
  /// Equality on `user_id` and the id alone: no composite index.
  Future<Document?> findOwnDocument(String docId) async {
    final uid = _uid;
    if (uid == null) {
      throw StateError('findOwnDocument: nobody is signed in');
    }
    final snap = await _db
        .collection('documents')
        .where('user_id', isEqualTo: uid)
        .where(FieldPath.documentId, isEqualTo: docId)
        .limit(1)
        .get();
    if (snap.docs.isEmpty) return null;
    final d = snap.docs.single;
    final data = Map<String, dynamic>.from(d.data());
    data.remove('embedding');
    return Document.fromJson(d.id, data);
  }

  /// The caller's own document for one camera-roll asset key (INV-14), or
  /// null when there is none — the sweep's dry run (F-125 S2), which must say
  /// whether a photo is already filed without asking the endpoint that FILES
  /// it.
  ///
  /// A query scoped to `user_id` (INV-02), not a get on the backend's derived
  /// `cam-…` id: the rule on a get reads `resource.data.user_id`, so a
  /// document that does not exist is answered `permission-denied`, and "never
  /// swept" would be the same answer as "refused". An empty result here is a
  /// real "none"; a refusal still throws.
  Future<CaptureMatch?> findCapture(String assetKey) async {
    final uid = _uid;
    if (uid == null) {
      throw StateError('findCapture: nobody is signed in');
    }
    final snap = await _db
        .collection('documents')
        .where('user_id', isEqualTo: uid)
        .where('source_capture.asset_key', isEqualTo: assetKey)
        .limit(1)
        .get();
    if (snap.docs.isEmpty) return null;
    final d = snap.docs.single;
    final status = d.data()['status'];
    return CaptureMatch(docId: d.id, status: status is String ? status : null);
  }

  /// One-shot tags read (`created_at desc`) for pickers that don't need a live
  /// subscription. Strips `embedding` (INV-05).
  Future<List<Tag>> getTags() async {
    final uid = _uid;
    if (uid == null) return const [];
    final snap = await _db
        .collection('tags')
        .where('user_id', isEqualTo: uid)
        .orderBy('created_at', descending: true)
        .get();
    return _rows('tags', snap.docs, (d) {
      final data = Map<String, dynamic>.from(d.data());
      data.remove('embedding');
      return Tag.fromJson(d.id, data);
    });
  }

  /// Reading history for one document (Reader → History, its reading half):
  /// the `read_events` for [docId], `created_at desc`, limit
  /// [sourceHistoryLimit] (INV-02 — `user_id ==` filter). Timestamps → epoch
  /// ms (INV-06).
  Future<List<Map<String, dynamic>>> getReadHistory(String docId) async {
    final uid = _uid;
    if (uid == null) return const [];
    final snap = await _db
        .collection('read_events')
        .where('user_id', isEqualTo: uid)
        .where('document_id', isEqualTo: docId)
        .orderBy('created_at', descending: true)
        .limit(sourceHistoryLimit)
        .get();
    return snap.docs.map((d) {
      final data = d.data();
      return {
        'id': d.id,
        'event_type': data['event_type'],
        'chunk_id': data['chunk_id'],
        'created_at': tsMs(data['created_at']),
      };
    }).toList();
  }

  /// Live `/reorg_plans/{planId}` subscription (Reorganize sheet): tracks
  /// `status` (`executing → done | failed`) as the backend rewrites chunks
  /// under the reader (INV-02 — a doc subscription, never a poll).
  Stream<Map<String, dynamic>?> subscribeReorgPlan(String planId) {
    return _db.collection('reorg_plans').doc(planId).snapshots().map((snap) {
      if (!snap.exists) return null;
      return Map<String, dynamic>.from(snap.data()!);
    });
  }

  /// Passages the reader actually read, flushed as ONE batch (INV-03b: never
  /// one write per scroll event). Each chunk gets its own +1, which the rules
  /// allow because that rule is per document. The event is always
  /// `chunk_read`, so the counter that moves is `chunks.view_count` and
  /// nothing else (INV-03a/03b) — whoever calls it: the dwell rule's batch,
  /// **Mark as read** (5.27.0, ADR-184) or the study player.
  ///
  /// Resolves with **the ids the batch committed**, and `[]` when nothing was
  /// (a signed-out caller, a refused or failed commit) — web's
  /// `logChunksRead`, which resolves `[]` on failure. It never throws: a
  /// failed log must never block the UI, so a caller that does not care may
  /// still fire and forget. A caller that does (Mark as read; the reader's
  /// fold-in of a confirmed batch) reads its answer instead of guessing: an id
  /// absent from it was NOT recorded, and nothing may show it read.
  Future<List<String>> logChunksRead(
      String documentId, List<String> chunkIds) async {
    final uid = _uid;
    final ids = chunkIds.where((id) => id.isNotEmpty).toSet().toList();
    if (uid == null || ids.isEmpty) return const [];
    try {
      final batch = _db.batch();
      final written = <String>[];
      for (final id in ids) {
        final ref = _db.collection('chunks').doc(id);
        final snap = await ref.get();
        if (!snap.exists) continue;
        batch.update(ref, {
          'view_count': ((snap.data()?['view_count'] as int?) ?? 0) + 1,
          'last_viewed_at': FieldValue.serverTimestamp(),
        });
        batch.set(_db.collection('read_events').doc(), {
          'user_id': uid,
          'event_type': 'chunk_read',
          'document_id': documentId,
          'chunk_id': id,
          'created_at': FieldValue.serverTimestamp(),
        });
        written.add(id);
      }
      if (written.isEmpty) return const [];
      await batch.commit();
      return written;
    } catch (e) {
      // Audible, as web's console.warn is: a denied batch means the reader
      // dwelled (or pressed) and nothing was recorded.
      debugPrint('[read-tracking] logChunksRead failed for $documentId: $e');
      return const [];
    }
  }

  /// Mark a document finished / un-finish it (3.1.0). Delegates to the
  /// endpoint, which is the SOLE writer of `finished_at` and `doc_finished`.
  /// The ONE sanctioned transaction that bumps a read counter and writes the
  /// matching `read_events` doc (INV-03a/INV-03b). Fire-and-forget — a failed
  /// log must never block the UI.
  ///
  /// WHICH counter moves is a property of the EVENT, never of whether a
  /// `chunkId` was passed. Since contract 4.0.0 (ADR-039 §Amendment) each event
  /// moves EXACTLY ONE counter:
  ///
  ///   doc_opened    → documents.view_count + last_viewed_at
  ///   chunk_read    → chunks.view_count    + last_viewed_at
  ///   chunk_viewed  → chunks.search_view_count, and nothing else
  ///
  /// This client used to bump the document on EVERY event and the chunk on any
  /// `chunkId`, which meant expanding a search result cleared the source's
  /// unread dot and counted as having read the passage. A counter fed by more
  /// than one event cannot be read as an answer to anything — that is the whole
  /// of 4.0.0, and this client is configured against real prod, so the old
  /// behaviour re-inflated counters the 4.0.0 backfill had just corrected.
  ///
  /// Returns **what the write actually committed** for the document counters,
  /// or null when nothing was committed (a signed-out caller, a rules denial,
  /// an aborted transaction, or an event that moves no document counter). The
  /// reader folds that in so its stat row reflects the read it just logged —
  /// never a value guessed BEFORE the write confirms, which is the ADR-022
  /// rule. See [ReadLogged].
  Future<ReadLogged?> logReadEvent(String eventType, String documentId,
      [String? chunkId]) async {
    final uid = _uid;
    if (uid == null) return null;
    // The rule lives in read_counters.dart as a pure function so it can be
    // asserted directly — this transaction cannot be (see that file).
    final targets = readCounterTargets(eventType, chunkId: chunkId);
    final bumpsDocument = targets.document;
    final bumpsChunkRead = targets.chunkRead;
    final bumpsChunkSearch = targets.chunkSearch;
    ReadLogged? written;
    try {
      await _db.runTransaction((tx) async {
        final docRef = _db.collection('documents').doc(documentId);
        // Firestore requires every read before any write in a transaction.
        final docSnap = bumpsDocument ? await tx.get(docRef) : null;
        final chunkRef = (bumpsChunkRead || bumpsChunkSearch)
            ? _db.collection('chunks').doc(chunkId)
            : null;
        final chunkSnap = chunkRef != null ? await tx.get(chunkRef) : null;

        if (bumpsDocument) {
          final next = ((docSnap!.data()?['view_count'] as int?) ?? 0) + 1;
          // `last_viewed_at` is a server timestamp we cannot read back without
          // another round trip; the local instant is within milliseconds of it
          // and this value is display-only (INV-03: nothing computes on these
          // counters).
          written =
              ReadLogged(viewCount: next, lastViewedAt: DateTime.now()
                  .millisecondsSinceEpoch);
          tx.update(docRef, {
            'view_count': next,
            'last_viewed_at': FieldValue.serverTimestamp(),
          });
        }
        if (bumpsChunkRead) {
          tx.update(chunkRef!, {
            'view_count': ((chunkSnap!.data()?['view_count'] as int?) ?? 0) + 1,
            'last_viewed_at': FieldValue.serverTimestamp(),
          });
        }
        if (bumpsChunkSearch) {
          // No last_viewed_at: the rules permit this shape and only this shape,
          // and how recently a passage was glanced at in a result list is not a
          // question any screen asks. Absent on every pre-4.0.0 chunk, so the
          // `?? 0` is the contract's "treat absent as 0", not padding.
          tx.update(chunkRef!, {
            'search_view_count':
                ((chunkSnap!.data()?['search_view_count'] as int?) ?? 0) + 1,
          });
        }

        final eventRef = _db.collection('read_events').doc();
        tx.set(eventRef, {
          'user_id': uid,
          'event_type': eventType,
          'document_id': documentId,
          'chunk_id': chunkId,
          'created_at': FieldValue.serverTimestamp(),
        });
      });
      return written;
    } catch (_) {
      // STILL fire-and-forget — a failed log must never block the UI (INV-03).
      // The caller reads null as "leave the stored counters alone", which is
      // the honest answer: nothing was written.
      return null;
    }
  }
  // ── Support thread (4.18.0, ADR-054; spec/api/support.md §Reads) ──────────

  /// The caller's own thread, at the fixed path `/support_threads/{uid}`.
  ///
  /// A **document, not a query** (INV-02): one thread per user is
  /// unrepresentable any other way, and keying by uid is what lets the client
  /// read a known path instead of filtering a collection.
  ///
  /// **Absent is a normal state, not an error** — it means no conversation has
  /// started. It arrives as `null` and the screen renders its empty composer.
  ///
  /// An error is NOT reported as `null` (C1). It was, on the reasoning that
  /// this stream feeds the shell's footer badge on every screen and a badge is
  /// cosmetic — true, and it is the CONSUMER's answer to give: `unreadForUser`
  /// reads an absent thread as 0 either way, so the badge was never the thing
  /// at risk. What the swallow did was make `SupportNotifier._subError`
  /// unreachable from this half, on the one screen whose whole purpose is that
  /// the reader can reach a person — INV-24 (ADR-071), which `support_page`
  /// has drawn a §14 block for since 4.34.0 and could not reach. The messages
  /// half never swallowed; the two behave alike now.
  Stream<SupportThread?> subscribeSupportThread() {
    final uid = _uid;
    if (uid == null) return Stream.value(null);
    return _db
        .collection('support_threads')
        .doc(uid)
        .snapshots()
        .map((snap) => snap.exists
            ? SupportThread.fromJson(
                snap.id, Map<String, dynamic>.from(snap.data()!))
            : null)
        .cast<SupportThread?>();
  }

  /// The transcript, oldest first. Single-field `orderBy`, so no composite
  /// index — which is worth stating, because a declared-but-uncreated index is
  /// a query that throws for the first user who reaches it.
  Stream<List<SupportMessage>> subscribeSupportMessages() {
    final uid = _uid;
    if (uid == null) return Stream.value(const []);
    return _db
        .collection('support_threads')
        .doc(uid)
        .collection('messages')
        .orderBy('created_at')
        .snapshots()
        .map((snap) => _rows(
            'support_messages',
            snap.docs,
            (d) => SupportMessage.fromJson(
                d.id, Map<String, dynamic>.from(d.data()))));
  }

  // ── Ask conversation history (4.53.0, ADR-090) ─────────────────────────────

  /// The §9 rail's list: the caller's conversations, most recently used first.
  ///
  /// The equality filter is not decoration — `firestore.rules` allows this LIST
  /// only because every document it can return matches it, and an unfiltered
  /// read of the collection is denied outright. Needs the `ask_threads`
  /// composite index (`user_id` ASC, `updated_at` DESC).
  Stream<List<AskThread>> subscribeAskThreads({int limit = 100}) {
    final uid = _uid;
    if (uid == null) return Stream.value(const []);
    return _db
        .collection('ask_threads')
        .where('user_id', isEqualTo: uid)
        .orderBy('updated_at', descending: true)
        .limit(limit)
        .snapshots()
        .map((snap) => _rows(
            'ask_threads',
            snap.docs,
            (d) =>
                AskThread.fromJson(d.id, Map<String, dynamic>.from(d.data()))));
  }

  /// One conversation, oldest first. One ordering field, so no composite index.
  Stream<List<AskMessage>> subscribeAskMessages(String threadId) {
    if (threadId.isEmpty) return Stream.value(const []);
    return _db
        .collection('ask_threads')
        .doc(threadId)
        .collection('messages')
        .orderBy('created_at')
        .snapshots()
        .map((snap) => _rows(
            'ask_messages',
            snap.docs,
            (d) =>
                AskMessage.fromJson(d.id, Map<String, dynamic>.from(d.data()))));
  }
}
