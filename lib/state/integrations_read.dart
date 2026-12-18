import 'package:flutter/foundation.dart';

import '../models/cloud_integration.dart';
import '../services/api.dart';
import '../services/auth_service.dart';

/// The connected services, read once for the sync mark (kit §53, 5.118.0,
/// ADR-311) wherever a listing names a source that came from one — Home, the
/// Library, Shelves, a shelf, the reader. Web: `src/shared/integrationsRead.js`.
///
/// Asked only when a mark is drawn ([want]), so a library with no cloud
/// document never makes the request, and asked once per account: the screens
/// that read the integrations themselves (everything that goes through
/// `CloudNotifier.loadIntegrations` — the Library's services, a service's
/// page, Settings, the OAuth return) hand each answer over with [publish], so
/// a mark follows a change of sync settings without a read of its own.
///
/// Keyed by the signed-in uid: a sign-out or an account switch forgets the
/// answer, so one account's services are never drawn on another's sources.
/// [CloudNotifier] is app-wide and NOT keyed, which is why this is its own
/// object rather than a read of that list.
class IntegrationsRead extends ChangeNotifier {
  IntegrationsRead({
    String? Function()? uid,
    Future<List<CloudIntegration>> Function()? fetch,
  })  : _uidOf = uid ?? _signedIn,
        _fetch = fetch ?? _read;

  static final IntegrationsRead instance = IntegrationsRead();

  /// No Firebase app (a widget test, a hold before init) is no one signed
  /// in: the mark then draws as not read, never throws.
  static String? _signedIn() {
    try {
      return AuthService.instance.currentUser?.uid;
    } catch (_) {
      return null;
    }
  }

  static Future<List<CloudIntegration>> _read() async {
    final data = await Api.instance.getCloudIntegrations();
    final raw = (data['integrations'] as List?) ?? const [];
    return raw
        .map((e) => CloudIntegration.fromJson((e as Map).cast<String, dynamic>()))
        .toList();
  }

  final String? Function() _uidOf;
  final Future<List<CloudIntegration>> Function() _fetch;

  String? _uid;
  List<CloudIntegration>? _list;
  Object? _error;
  bool _asked = false;

  /// The read's state for the account signed in NOW; another account's is
  /// forgotten first.
  void _current() {
    final uid = _uidOf();
    if (uid != _uid) {
      _uid = uid;
      _list = null;
      _error = null;
      _asked = false;
    }
  }

  /// → the integrations list, or null while it is out or was refused (the
  /// mark then claims nothing about sync, INV-24).
  List<CloudIntegration>? get list {
    _current();
    return _list;
  }

  /// Whether the read was refused (the mark draws as not read).
  Object? get error {
    _current();
    return _error;
  }

  /// Ask once for the signed-in account; a later call while asked is nothing.
  /// Called by a mark as it is drawn.
  void want() {
    _current();
    if (_asked || _uid == null) return;
    final uid = _uid;
    _asked = true;
    _fetch().then((res) {
      if (_uidOf() != uid) return;
      _list = res;
      _error = null;
      notifyListeners();
    }, onError: (Object e) {
      if (_uidOf() != uid) return;
      _error = e;
      notifyListeners();
    });
  }

  /// A screen that read the integrations hands its answer over.
  void publish(List<CloudIntegration> list) {
    _current();
    if (_uid == null) return;
    _list = List.unmodifiable(list);
    _error = null;
    _asked = true;
    notifyListeners();
  }
}
