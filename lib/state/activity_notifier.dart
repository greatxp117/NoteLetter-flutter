import 'dart:async';
import 'package:flutter/foundation.dart';
import '../models/activity_item.dart';
import '../models/notification_channel.dart';
import '../services/api.dart';
import '../services/api_service.dart';
import '../services/firestore_service.dart';
import '../services/error_text.dart';
import 'account_bound.dart';

/// The rail's unread count (`spec/screens/activity.md` §Toasts and unread,
/// 2.5.0/ADR-014): **events** newer than the last time the feed was viewed.
///
/// A pure function, not a getter on the notifier, for the reason `tsMs` and
/// `mergeActivity` are pure: this is a rule, and a rule that can only be
/// exercised through a live subscription is a rule nothing asserts.
///
/// Two things it is deliberately NOT, both read off the reference
/// (`shell/notify.jsx`):
///
/// * It counts `kind == 'event'` only. The merge's **document** rows are the
///   fallback for documents that predate the events feature; counting them
///   would put a badge on a library that has simply never produced an event,
///   and every one of them would stay unread forever because nothing new ever
///   arrives to clear them.
/// * A null `created_at` is 0, never "now". The merge already treats null as 0
///   when sorting (INV-06), and an item that sorts oldest cannot be the news.
int activityUnread(List<ActivityItem> items, int lastSeenMs) => items
    .where((i) => i.kind == 'event' && (i.createdAt ?? 0) > lastSeenMs)
    .length;

/// The sentence a feed row draws under its title — the reference's
/// `detailFor` (`shared/activityKinds.jsx`), and what an on-screen toast says
/// under its title (ADR-057): a document row's `error_message`; an event's
/// `metadata.note` (the pipeline note, the skip reason, the support answer),
/// else `metadata.error` (every pipeline failure's sentence). An empty string
/// is no sentence, as it is to the reference's `||`.
String? activityDetail(ActivityItem item) {
  String? said(Object? v) => v is String && v.isNotEmpty ? v : null;
  if (item.kind == 'document') return said(item.errorMessage);
  final meta = item.metadata ?? const <String, dynamic>{};
  return said(meta['note']) ?? said(meta['error']);
}

/// The levels the reader's ENABLED `onscreen` channels subscribe to, together
/// (`spec/screens/activity.md` §Toasts and unread, ADR-014). A disabled
/// channel is kept and receives nothing; an email or push channel never
/// raises a toast.
Set<String> onscreenLevels(Iterable<NotificationChannel> channels) => {
      for (final c in channels)
        if (c.type == 'onscreen' && c.enabled) ...c.levels,
    };

/// Which arriving feed items raise an on-screen toast — the reference's
/// `ToastHost` (`shell/notify.jsx`), as a rule nothing needs a live
/// subscription to assert.
///
/// The FIRST answer primes: every item in it is backlog and none toasts, or a
/// launch would fire a burst of the whole feed. This client's merge answers
/// only once both halves have (`mergeActivityStreams`), which is the
/// reference's `meta.complete`, so one answer is enough. After that, an item
/// toasts once, the first time it is seen, and only when its level is one an
/// enabled onscreen channel subscribes to — read at arrival, so a channel
/// turned on later routes the next event, never the ones already seen.
class ToastFeed {
  final Set<String> _seen = {};
  bool _primed = false;

  bool get primed => _primed;

  List<ActivityItem> arrive(List<ActivityItem> items, Set<String> levels) {
    if (!_primed) {
      _primed = true;
      _seen.addAll(items.map((i) => i.id));
      return const [];
    }
    final fresh = [
      for (final i in items)
        if (!_seen.contains(i.id) && levels.contains(i.level)) i,
    ];
    _seen.addAll(items.map((i) => i.id));
    return fresh;
  }

  /// A different reader (sign-out, an account switch): nothing of the last
  /// one's is seen, and the next answer primes again.
  void reset() {
    _seen.clear();
    _primed = false;
  }
}

/// Backs the Activity/Library screens with the canonical merge
/// (activity_events + documents, see spec/screens/activity.md) — realtime
/// Firestore subscriptions, never HTTP polling (INV-02).
class ActivityNotifier extends ChangeNotifier with AccountBound {
  List<ActivityItem> _items = [];
  bool _isLoading = false;
  String? _error;
  StreamSubscription<List<ActivityItem>>? _sub;

  List<ActivityItem> get items => List.unmodifiable(_items);

  /// The feed has answered at least once (direction D's Reader's card draws
  /// *Nothing new* only for a feed that ANSWERED empty — never before).
  bool _answered = false;
  bool get answered => _answered;

  /// The newest EVENT on the feed, or null (the Reader's card's stub).
  ActivityItem? get latestEvent {
    ActivityItem? best;
    for (final i in _items) {
      if (i.kind != 'event') continue;
      if (best == null || (i.createdAt ?? 0) > (best.createdAt ?? 0)) best = i;
    }
    return best;
  }
  bool get isLoading => _isLoading;
  String? get error => _error;

  List<ActivityItem> get documents =>
      _items.where((i) => i.kind == 'document').toList();

  /// [activityUnread] over the live feed.
  int unreadSince(int lastSeenMs) => activityUnread(_items, lastSeenMs);

  /// The mark the feed writes when it is looked at: the newest event it is
  /// showing, not `DateTime.now()`.
  ///
  /// The clock would clear events this client has not received yet — the feed
  /// is a realtime subscription and a write that lands a beat before the
  /// snapshot does is newer than the moment the reader opened the screen, but
  /// it was never on it. Marking what is actually on screen cannot skip one.
  int get newestEventAt => _items
      .where((i) => i.kind == 'event')
      .fold<int>(0, (n, i) => (i.createdAt ?? 0) > n ? i.createdAt! : n);

  /// Idempotent — starts the subscription once; safe to call from initState.
  void start({int limit = 100}) {
    if (anotherReader()) {
      _sub?.cancel();
      _sub = null;
      _items = [];
      _error = null;
      _answered = false;
    }
    if (_sub != null) return;
    _isLoading = true;
    notifyListeners();
    _sub = FirestoreService.instance
        .subscribeActivity(maxItems: limit)
        .listen((items) {
      _items = items;
      _error = null;
      _answered = true;
      _isLoading = false;
      notifyListeners();
    }, onError: (e) {
      // The subscription survives its own error and `start` is idempotent on
      // `_sub`, so leaving it in place made the §14 block's Retry a control
      // that does nothing and says nothing (C1). Dropping it is what lets
      // `refresh()` re-subscribe.
      _sub?.cancel();
      _sub = null;
      // The server's own sentence, not a constant: the block draws this as
      // §14's detail UNDER a sentence of ours, so a canned string here says
      // the same thing twice and quotes nothing (ADR-070, PARTS). This is the
      // shape `SupportNotifier` already uses for the same kind of failure.
      _error = describeSdkError(e);
      _isLoading = false;
      notifyListeners();
    });
  }

  /// Kept for call-site compatibility — the subscription is already live.
  Future<void> load({int limit = 100}) async => start(limit: limit);
  Future<void> refresh() async => start();

  /// Permanent delete (doc + chunks + GCS) — the document list updates via
  /// the live subscription, not a local mutation.
  Future<String?> deleteDocument(String docId) async {
    try {
      await Api.instance.deleteDocument(docId);
      return null;
    } on ApiException catch (e) {
      return e.message;
    } catch (_) {
      return 'Failed to delete document.';
    }
  }

  /// Retry from the failed stage — `status: "error"` documents only.
  Future<String?> retryDocument(String docId) async {
    try {
      await Api.instance.retryDocument(docId);
      return null;
    } on ApiException catch (e) {
      return e.message;
    } catch (_) {
      return 'Failed to retry document.';
    }
  }

  /// Index a SKIPPED image anyway (4.47.0, ADR-085) — the owner overruling the
  /// image classifier's skip verdict. Its own method rather than a flag on
  /// [retryDocument]: the two are different requests, only one of them is
  /// offered on a skipped row, and the fallback sentence differs.
  Future<String?> forceProcessDocument(String docId) async {
    try {
      await Api.instance.retryDocument(docId, force: true);
      return null;
    } on ApiException catch (e) {
      return e.message;
    } catch (_) {
      return 'Failed to index this image.';
    }
  }

  /// Cancel mid-pipeline.
  Future<String?> cancelDocument(String docId) async {
    try {
      await Api.instance.cancelDocument(docId);
      return null;
    } on ApiException catch (e) {
      return e.message;
    } catch (_) {
      return 'Failed to cancel document.';
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
