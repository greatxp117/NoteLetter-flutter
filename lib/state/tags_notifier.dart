import 'dart:async';
import 'package:flutter/foundation.dart';
import '../models/tag.dart';
import '../services/api.dart';
import '../services/api_service.dart';
import '../services/firestore_service.dart';
import '../services/error_text.dart';
import 'account_bound.dart';

/// Tags surface — the live tags subscription (INV-02) plus the function-mediated
/// mutations (INV-04; tags are written only through `fn_*`).
class TagsNotifier extends ChangeNotifier with AccountBound {
  List<Tag> _tags = [];
  StreamSubscription<List<Tag>>? _sub;
  bool _loading = true;
  /// The subscription's failure (INV-24), beside the data it replaces.
  String? _error;
  String? get error => _error;

  List<Tag> get tags => List.unmodifiable(_tags);
  bool get loading => _loading;

  void start() {
    if (anotherReader()) {
      _sub?.cancel();
      _sub = null;
      _tags = [];
      _error = null;
      _loading = true;
      scheduleMicrotask(notifyListeners);
    }
    // INV-24 (ADR-071): without onError a stream failure goes to the zone and
    // this notifier keeps its last value — an empty list, on first load — so
    // every shelf surface renders as a reader with no shelves.
    _sub ??= FirestoreService.instance.subscribeTags().listen((list) {
      _tags = list;
      _error = null;
      _loading = false;
      notifyListeners();
    }, onError: (e) {
      // As DocumentsNotifier's: the failed subscription is dropped, so the
      // next `start` — the next screen that needs the shelves — reads again.
      // Kept, it pinned the error for the life of the app: Home (F-141), which
      // reads the shelves to know whether the library is measured, drew a
      // refused read after a sign-in whose first read had been refused, and
      // nothing could ever clear it.
      _sub?.cancel();
      _sub = null;
      _error = describeSdkError(e);
      _loading = false;
      notifyListeners();
    });
  }

  /// [clearLetterMode] sends `letter_mode: null` — the shelf inherits again
  /// (5.28.0, ADR-185). [moveTo] sends `parentTagId`; [toTopLevel] sends it as
  /// null. A refusal comes back as the server's sentence.
  Future<String?> updateTag(String tagId,
      {String? title,
      String? description,
      String? color,
      String? letterMode,
      bool clearLetterMode = false,
      String? moveTo,
      bool toTopLevel = false}) async {
    try {
      await Api.instance.updateTag(tagId, {
        if (title != null) 'title': title,
        if (description != null) 'description': description,
        if (color != null) 'color': color,
        if (letterMode != null) 'letter_mode': letterMode,
        if (clearLetterMode) 'letter_mode': null,
        if (moveTo != null) 'parentTagId': moveTo,
        if (toTopLevel) 'parentTagId': null,
      });
      return null;
    } on ApiException catch (e) {
      return e.message;
    } catch (_) {
      return 'Couldn’t update the shelf.';
    }
  }

  /// Persist accepted suggestions in one batch.
  Future<String?> approveTags(List<Map<String, dynamic>> tags) async {
    try {
      await Api.instance.approveTags(tags);
      return null;
    } on ApiException catch (e) {
      return e.message;
    } catch (_) {
      return 'Couldn’t save the shelves.';
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
