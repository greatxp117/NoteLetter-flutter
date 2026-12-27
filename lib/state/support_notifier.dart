import 'dart:async';
import 'package:flutter/foundation.dart';

import '../build_info.dart';
import '../models/support.dart';
import '../services/api.dart';
import '../services/api_service.dart';
import '../services/firestore_service.dart';
import '../shared/trim_text.dart';
import '../services/error_text.dart';
import 'account_bound.dart';

/// The support conversation (4.18.0, ADR-054; `spec/screens/support.md`).
///
/// **App-scoped, not screen-scoped**, and that is the whole point: the shell's
/// footer, at the end of every screen's scroll, renders an unread count
/// (INV-22), so the thread has
/// to be subscribed above any one screen. A notifier created by the Support
/// page would leave the badge with nothing to read.
///
/// [start] is idempotent and lazy — nothing touches Firestore until something
/// asks. That keeps the widget tree constructible in a plain widget test, where
/// there is no Firebase app at all.
class SupportNotifier extends ChangeNotifier with AccountBound {
  SupportThread? _thread;
  List<SupportMessage> _messages = const [];
  bool _loading = true;
  bool _sending = false;
  String? _error; // a send that was rejected
  /// The subscription's failure (INV-24) — a different thing from a rejected
  /// send, and rendered in a different place.
  String? _subError;
  String? get subError => _subError;

  StreamSubscription<SupportThread?>? _threadSub;
  StreamSubscription<List<SupportMessage>>? _messageSub;

  /// A mark-read request is in flight (one at a time). Once per visit is the
  /// page's guard; a write per render is how a counter screen becomes a
  /// billing surprise (`spec/screens/support.md` §Behaviour).
  bool _marked = false;

  SupportThread? get thread => _thread;
  List<SupportMessage> get messages => List.unmodifiable(_messages);
  bool get loading => _loading;
  bool get sending => _sending;
  String? get error => _error;

  /// The footer's badge. **Absent thread ⇒ 0**, never an error state.
  int get unreadForUser => _thread?.unreadForUser ?? 0;

  /// Derived from `last_sender`, never from a stored status field.
  bool get awaitingAnswer => _thread?.awaitingAnswer ?? false;

  void start() {
    if (anotherReader()) {
      _drop();
      _thread = null;
      _messages = const [];
      _loading = true;
      _error = null;
      _subError = null;
      notifyListeners();
    }
    // INV-24 (ADR-071): "Nothing sent yet" is the empty state a failed thread
    // read used to produce — on the one screen whose whole purpose is that the
    // reader can reach a person.
    _threadSub ??= FirestoreService.instance.subscribeSupportThread().listen(
      (t) {
        _thread = t;
        _subError = null;
        _loading = false;
        notifyListeners();
      },
      onError: (e) {
        _threadSub?.cancel();
        _threadSub = null;
        _subError = describeSdkError(e);
        _loading = false;
        notifyListeners();
      },
    );
    _messageSub ??= FirestoreService.instance.subscribeSupportMessages().listen(
      (list) {
        _messages = list;
        _subError = null;
        notifyListeners();
      },
      onError: (e) {
        _messageSub?.cancel();
        _messageSub = null;
        _subError = describeSdkError(e);
        notifyListeners();
      },
    );
  }

  void _drop() {
    _threadSub?.cancel();
    _threadSub = null;
    _messageSub?.cancel();
    _messageSub = null;
  }

  /// The §14.1 block's Try again: both read again from the top.
  void retry() {
    _drop();
    _loading = true;
    _subError = null;
    notifyListeners();
    start();
  }

  /// Opening the screen marks it read — once a VISIT (the page guards that,
  /// as web's per-mount ref does), only with something to clear, and never
  /// twice at once. Until F-144 this guard lasted the app's whole run, so a
  /// second visit with a new reply was never marked read.
  ///
  /// Failure is swallowed deliberately: the badge is cosmetic and must never
  /// block or redden the screen the user came here to use.
  Future<void> markRead() async {
    if (_marked || unreadForUser == 0) return;
    _marked = true;
    try {
      await Api.instance.markSupportRead();
    } catch (_) {
      // Cosmetic; the subscription still carries the truth.
    } finally {
      _marked = false;
    }
  }

  /// Send, **write-before-you-move** (ADR-022).
  ///
  /// Returns `true` only once the endpoint has accepted the message — the
  /// composer clears on that and on nothing else. On a `400`/`429` this returns
  /// `false` with [error] set, and the caller keeps the user's text. Clearing
  /// optimistically loses a bug report on the exact path where it matters most.
  Future<bool> send(String body, {String? route}) async {
    final text = trimText(body);
    if (text.isEmpty || _sending) return false;
    _sending = true;
    _error = null;
    notifyListeners();
    try {
      await Api.instance.sendSupportMessage(
        body: text,
        route: route,
        clientVersion: BuildInfo.clientVersion,
      );
      return true;
    } on ApiException catch (e) {
      // The endpoint's own copy, rendered as-is: a 429 cooldown is a sentence
      // the backend writes, not an error this client invents. One carrying its
      // number (4.107.0, ADR-140) is the send control's WAIT, which says the
      // sentence for exactly as long as it runs — a copy here would outlive it.
      _error = e.retryAfterS != null ? null : e.message;
      return false;
    } catch (_) {
      _error = 'Could not send that message.';
      return false;
    } finally {
      _sending = false;
      notifyListeners();
    }
  }

  void clearError() {
    if (_error == null) return;
    _error = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _threadSub?.cancel();
    _messageSub?.cancel();
    super.dispose();
  }
}
