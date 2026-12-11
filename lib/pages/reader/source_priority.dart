import 'package:flutter/material.dart';

import '../../models/document.dart';
import '../../shared/priority.dart';
import '../../services/api.dart';
import '../../services/api_service.dart';
import '../../services/error_text.dart';
import '../../theme/tokens.dart';
import '../../widgets/kit/kit.dart';

// The values and the rule that lights a segment live in shared/priority.dart,
// which kit §20.4 (priority at add, 5.101.0) reads too.
export '../../shared/priority.dart';

/// §Source priority (4.118.0, ADR-155; built on web 2026-10-12, ruled into the
/// reader 2026-10-13). Under the Shelves row and in its anatomy: the mono caps
/// label, a kit §34 Switch (§6.8's Segmented control until D), the stored
/// number in mono beside the label, and
/// one quiet line under them. A finished source's own settings — its shelves,
/// its priority and Delete — live here, the one screen about a single source
/// (ADR-138 §Rationale); the library rows carry no control (`sources.md`
/// §Per-source affordances).
///
/// **Write before you move.** The pressed segment reads *Saving* (§6.1's mark
/// writing its ellipsis) and the
/// track is held until the call resolves; the document — and with it the lit
/// segment — changes only through [onSaved], after the server accepted the
/// write. A refusal renders under the row (§14.2) and nothing moves. Pressing
/// the lit segment sends nothing.
class SourcePriorityRow extends StatefulWidget {
  final String docId;
  final Document doc;

  /// The value the server accepted (`null` = Default). The reader commits it
  /// with [Document.withSourcePriority].
  final ValueChanged<double?> onSaved;

  /// Seam for the widget test; null is [Api.updateDocument].
  final Future<void> Function(String docId, double? value)? update;

  const SourcePriorityRow({
    super.key,
    required this.docId,
    required this.doc,
    required this.onSaved,
    this.update,
  });

  @override
  State<SourcePriorityRow> createState() => _SourcePriorityRowState();
}

class _SourcePriorityRowState extends State<SourcePriorityRow> {
  /// The segment whose write is in flight; while set the track is held.
  String? _busy;
  String? _error;

  Future<void> _choose(PriorityChoice c) async {
    if (_busy != null || c.id == priorityChoice(widget.doc)) return;
    setState(() {
      _busy = c.id;
      _error = null;
    });
    final run = widget.update ??
        (String id, double? v) =>
            Api.instance.updateDocument(id, {'sourcePriority': v});
    String? err;
    var saved = false;
    try {
      await run(widget.docId, c.value);
      saved = true;
    } on ApiException catch (e) {
      err = e.message;
    } catch (e) {
      err = describeSdkError(e);
    }
    if (!mounted) return;
    setState(() {
      _busy = null;
      _error = err;
    });
    if (saved) widget.onSaved(c.value);
  }

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final on = priorityChoice(widget.doc);
    final value = widget.doc.sourcePriority;

    final label = Text('PRIORITY', style: KitText.monoCaps(context));
    // The stored number, never one solved for: a document with none draws no
    // figure.
    final figure = value == null
        ? null
        : Text(value.toStringAsFixed(2),
            style: KitText.monoMeta(context,
                fontSize: 12, letterSpacing: 0.02, color: t.fgMuted));
    // Kit §34's sliding switch, the `pri` variant (§6.8's segmented control
    // until direction D). It moves only when `on` moves — after the write —
    // and while one is in flight the whole switch is held and the pressed
    // option says so.
    final track = KitSlideSwitch<String>(
      label: 'Priority',
      variant: KitSlideVariant.priority,
      held: _busy != null,
      value: on,
      options: [
        for (final c in priorityChoices)
          KitSlideOption(c.id, _busy == c.id ? 'Saving' : c.label,
              disabled: _busy != null),
      ],
      onChanged: (id) =>
          _choose(priorityChoices.firstWhere((c) => c.id == id)),
    );
    const gapX = SizedBox(width: 10);
    const gapY = SizedBox(height: 8);

    // In Source details (kit §28): the label and the figure on one line, the
    // switch under them at its own width, then the quiet line — web's
    // `.doc-priority` wrap in the panel (reader-details, light and phone).
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [label, if (figure != null) ...[gapX, figure]]),
        gapY,
        track,
        gapY,
        Text(
          'How much this source weighs in search and your letters — a '
          'nudge, not a guarantee.',
          style: KitText.note(context),
        ),
        if (_error != null) ...[
          const SizedBox(height: 6),
          KitFailureInline(_error!),
        ],
      ],
    );
  }
}
