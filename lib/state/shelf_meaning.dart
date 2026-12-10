/// The shelf map's points by meaning (5.108.0, ADR-301; `screens/library.md`
/// §The shelf map) — web `pages/map/shelfMeaning.js`. Asked once per session
/// per reader and per SET of shelves: a shelf added, removed or moved under
/// another is a new set and asks again; coming back to the map is not. Kept in
/// memory only — two numbers a shelf — and a restart asks afresh.
library;

import 'package:flutter/foundation.dart';

import '../services/api.dart';

/// The cache key: the reader and every live shelf with its parent, in any
/// order.
String shelfSetKey(
  String? uid,
  Iterable<({String id, String? parent})> shelves,
) {
  final parts = [for (final s in shelves) '${s.id}<${s.parent ?? ''}']..sort();
  return '${uid ?? ''}|${parts.join(',')}';
}

/// `fn_shelf_map`'s answer → the field's `meaning`: `{shelfId: (x, y)}`. A
/// malformed point is left out rather than drawn at NaN.
Map<String, (double, double)> meaningOf(Object? answer) {
  final out = <String, (double, double)>{};
  final positions = answer is Map ? answer['positions'] : null;
  if (positions is! List) return out;
  for (final p in positions) {
    if (p is! Map) continue;
    final id = p['tagId'], x = p['x'], y = p['y'];
    if (id is String && x is num && x.isFinite && y is num && y.isFinite) {
      out[id] = (x.toDouble(), y.toDouble());
    }
  }
  return out;
}

/// The call's state for the map: [status] is `none` (fewer than two shelves:
/// nothing to arrange, no call), `out`, `ok` or `failed`; [meaning] is null
/// until an answer is in hand, and a new set keeps the points in hand while
/// its own are asked for — the shelves already placed stay where they were
/// until the answer moves them.
class ShelfMeaning extends ChangeNotifier {
  final Future<Map<String, dynamic>> Function() _ask;

  ShelfMeaning({Future<Map<String, dynamic>> Function()? ask})
    : _ask = ask ?? Api.instance.shelfMap;

  static final Map<String, Map<String, (double, double)>> _answers = {};

  /// Forgets the session's answers — a test's fresh session.
  @visibleForTesting
  static void clearSession() => _answers.clear();

  String status = 'none';
  Map<String, (double, double)>? meaning;
  Object? error;

  String? _key;
  bool _wanted = false;
  int _asked = 0;
  bool _disposed = false;

  /// Called from the page's build with the set it draws: asks when the set is
  /// new and wanted. Settles [status] at once, notifies only when an answer
  /// lands.
  void want(String key, {required bool enabled, required int shelves}) {
    final wanted = enabled && shelves >= 2;
    if (key == _key && wanted == _wanted) return;
    _key = key;
    _wanted = wanted;
    _run();
  }

  /// Ask again after a refusal (§14.1's *Try again*).
  void retry() {
    _run();
    notifyListeners();
  }

  void _run() {
    final n = ++_asked;
    final key = _key;
    if (!_wanted || key == null) {
      status = 'none';
      meaning = null;
      error = null;
      return;
    }
    final hit = _answers[key];
    if (hit != null) {
      status = 'ok';
      meaning = hit;
      error = null;
      return;
    }
    status = 'out';
    error = null;
    _ask().then(
      (answer) {
        final m = meaningOf(answer);
        _answers[key] = m;
        if (_disposed || n != _asked) return;
        status = 'ok';
        meaning = m;
        notifyListeners();
      },
      onError: (Object e) {
        if (_disposed || n != _asked) return;
        status = 'failed';
        error = e;
        notifyListeners();
      },
    );
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
