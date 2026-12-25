import 'package:flutter/foundation.dart';

import '../shared/priority.dart';
import 'api.dart';
import 'api_service.dart';
import 'error_text.dart';
import 'firestore_service.dart';

/// *More from this source* / *Less from this source* (screens/letters.md
/// §Listen, 5.123.0, ADR-315): the source's own Priority ([priorityChoices]),
/// High and Low, and what each source is known to hold. One for the app, so
/// the letter's card and the car's buttons cannot disagree.
///
/// Write before you move: a choice changes here only once the server has it.
class SourceWeights extends ChangeNotifier {
  static SourceWeights instance = SourceWeights();

  /// What stands in for a priority on a source that is not in the library.
  static const gone = 'gone';

  final Map<String, String> _chosen = {};
  final Map<String, String> _busy = {};

  /// Bumped by each press, and by a change of account: a read that began
  /// before it answers about a value since replaced.
  final Map<String, int> _presses = {};
  int _account = 0;

  /// *high*, *low*, *default* or [gone]; null while nobody has read it.
  String? chosen(String id) => _chosen[id];

  /// The choice being saved, if one is.
  String? busy(String id) => _busy[id];

  /// Whether the two choices are offered: a source that has left the library
  /// has no priority to set.
  bool offers(String id) => id.isNotEmpty && _chosen[id] != gone;

  /// Reads the source's stored priority. The caller decides when it is worth
  /// asking again: its own page may have changed it since.
  Future<void> read(String id) async {
    if (id.isEmpty) return;
    final (account, presses) = (_account, _presses[id] ?? 0);
    try {
      final doc = await FirestoreService.instance.findOwnDocument(id);
      if (account != _account || presses != (_presses[id] ?? 0)) return;
      _chosen[id] = doc == null ? gone : priorityChoice(doc);
      notifyListeners();
    } catch (_) {
      // Unread leaves both choices unlit, and a press still sends exactly what
      // it says.
    }
  }

  /// Presses [choice]; the lit one puts the source back to the default.
  /// Answers the refusal's sentence, or null once it is saved.
  Future<String?> press(String id, String choice) async {
    if (_busy.containsKey(id)) return null;
    final account = _account;
    final next = _chosen[id] == choice ? 'default' : choice;
    _presses[id] = (_presses[id] ?? 0) + 1;
    _busy[id] = choice;
    notifyListeners();
    String? error;
    try {
      await Api.instance.updateDocument(id, {
        'sourcePriority': priorityChoices
            .firstWhere((c) => c.id == next)
            .value,
      });
    } on ApiException catch (e) {
      error = e.message;
    } catch (e) {
      error = describeSdkError(e);
    }
    if (account != _account) return null;
    _busy.remove(id);
    if (error == null) _chosen[id] = next;
    notifyListeners();
    return error;
  }

  /// Sign-out and an account switch: another reader's sources.
  void accountChanged() {
    _account++;
    _chosen.clear();
    _busy.clear();
    _presses.clear();
    notifyListeners();
  }
}
