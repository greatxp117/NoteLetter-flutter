import '../services/firestore_service.dart';

/// For a notifier held above the screens: it outlives the reader it read for.
///
/// `start` asks [anotherReader] first, and drops everything it holds when the
/// answer is yes. Its subscription's `onError` drops the subscription too: a
/// sign-out ends a listener for good, and a dead one kept is a list no later
/// `start` ever reads again.
mixin AccountBound {
  String? _bound;

  /// Whether the reader signed in now is not the one last asked for. No one
  /// signed in (or no Firebase app, in a widget test) is not another reader.
  bool anotherReader() {
    final String? uid;
    try {
      uid = FirestoreService.instance.signedInUid;
    } catch (_) {
      return false;
    }
    if (uid == null || uid == _bound) return false;
    final another = _bound != null;
    _bound = uid;
    return another;
  }
}
