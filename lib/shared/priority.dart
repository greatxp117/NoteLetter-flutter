/// A source's priority (`screens/reader.md` §Source priority; 4.118.0,
/// ADR-155) — the values the reader's Priority row and kit §20.4 (priority at
/// add, 5.101.0, ADR-294) both send. Web `shared/priority.js`.
library;

import 'package:flutter/foundation.dart';

import '../models/document.dart';

/// One segment of the Priority row: what it is called and what it sends.
/// `null` is **Default** — `fn_update_document {sourcePriority: null}` hands
/// the source back to the default (0.5, the stamp deleted; ADR-155 §2).
typedef PriorityChoice = ({String id, String label, double? value});

/// `screens/reader.md` §Source priority — the reference's `PRIORITY_CHOICES`.
const List<PriorityChoice> priorityChoices = [
  (id: 'default', label: 'Default', value: null),
  (id: 'low', label: 'Low', value: 0.2),
  (id: 'normal', label: 'Normal', value: 0.5),
  (id: 'high', label: 'High', value: 0.8),
];

/// Which segment is lit — **read off the stamp, never the number** (ADR-155
/// §3). A stored 0.5 is the default or a choice and only
/// `source_priority_set_at` says which, so no stamp is Default whatever the
/// value. A stamped number lights the band it falls in (≤ 0.3 Low, ≥ 0.8
/// High, between Normal): a number another client chose is drawn, not
/// refused. The reference's `priorityChoice`.
String priorityChoice(Document doc) {
  if (doc.sourcePrioritySetAt == null) return 'default';
  final v = doc.sourcePriority;
  if (v == null) return 'default';
  if (v <= 0.3) return 'low';
  if (v >= 0.8) return 'high';
  return 'normal';
}


/// What one add carries from kit §20.4 (5.101.0, ADR-294) — web
/// `chosenAtAdd`'s two keys. [weighed] says a priority was chosen: its number
/// goes as given, and a null as itself (the server reads it as Default,
/// `ingest:priority-null-is-the-default`). Unweighed, no `sourcePriority` key;
/// [pin] null, no `includeInNextLetter`. At both defaults an add is byte for
/// byte the request it always was.
@immutable
class AddWeight {
  final bool weighed;
  final double? priority;
  final bool? pin;

  const AddWeight({this.pin})
      : weighed = false,
        priority = null;

  const AddWeight.weighed(this.priority, {this.pin}) : weighed = true;

  static const none = AddWeight();

  /// The endpoints' keys (`fn_ingest_url`, `fn_create_upload_session`,
  /// `fn_create_multi_image_session`).
  Map<String, dynamic> get keys => {
        if (weighed) 'sourcePriority': priority,
        'includeInNextLetter': ?pin,
      };

  /// The capture inbox's fields (`captures/{id}`, `api/ingest.md` §The
  /// capture inbox; the extension's `commitCaptures`): a number as
  /// `source_priority`, a pin as `include_in_next_letter`. A null priority is
  /// the default, which a capture says by carrying nothing.
  Map<String, dynamic> get captureFields => {
        if (weighed && priority != null)
          'source_priority': {'doubleValue': priority},
        if (pin == true) 'include_in_next_letter': {'booleanValue': true},
      };
}

/// Kit §20.4's draft (web `useChosenPriority`): the priority segment and the
/// pin box, Default and off when a host opens. Nothing is written by a press;
/// each add takes [weight] as it stands when pressed. [any] is the rule that
/// keeps the block drawn after its host's §20.3 row goes away.
class ChosenWeight extends ChangeNotifier {
  String _priority = 'default';
  bool _pin = false;

  String get priority => _priority;
  bool get pin => _pin;
  bool get any => _priority != 'default' || _pin;

  void setPriority(String id) {
    if (id == _priority) return;
    _priority = id;
    notifyListeners();
  }

  void setPin(bool on) {
    if (on == _pin) return;
    _pin = on;
    notifyListeners();
  }

  void clear() {
    if (!any) return;
    _priority = 'default';
    _pin = false;
    notifyListeners();
  }

  /// Default sends no key, and an unticked box none either (§20.4 *What an
  /// add carries*).
  AddWeight get weight {
    final value = priorityChoices.firstWhere((c) => c.id == _priority).value;
    final pin = _pin ? true : null;
    return value == null
        ? AddWeight(pin: pin)
        : AddWeight.weighed(value, pin: pin);
  }
}
