import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../models/tag.dart';
import '../../services/api_service.dart';
import '../../services/error_text.dart';
import '../../shared/notes.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'kit_controls.dart';
import 'kit_d_parts.dart';
import 'kit_failure.dart';

/// The words a refused note write says (web `failureDetail`): the server's
/// sentence, the SDK's in our words, else that it did not complete.
String noteFailure(Object e) {
  if (e is ApiException) return e.message;
  if (e is FirebaseException) return describeSdkError(e);
  return 'The request did not complete.';
}

/// Kit §46 · Note composer (5.105.0, ADR-297) — web `shared/NoteComposer.jsx`.
/// A shelf's page and a Notes volume mount it; the shelves it files on are
/// the HOST's ([onSave] sends them), and the classifier adds the rest.
///
/// §38's field (serif italic, one line, growing to ~7) in a bordered card,
/// because it sits in the column rather than docked at its foot; its answer
/// is said beside *Save note*, muted.
///
/// Write before you move: the field empties only once the write answers, so a
/// refused note is still there to send again, under its refusal (§14.2). The
/// answer is said in the server's terms ([noteFiledSentence] reads
/// `classification`, never an empty list read as "nothing fit"). A note over
/// the cap says so before anything is sent, and *Save note* is held.
class KitNoteComposer extends StatefulWidget {
  final Future<NoteAnswer> Function(String text) onSave;
  final List<Tag> shelves;
  final String placeholder;
  final ValueChanged<NoteAnswer>? onSaved;

  const KitNoteComposer({
    super.key,
    required this.onSave,
    required this.shelves,
    this.placeholder = 'Write a note…',
    this.onSaved,
  });

  @override
  State<KitNoteComposer> createState() => _KitNoteComposerState();
}

class _KitNoteComposerState extends State<KitNoteComposer> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  bool _busy = false;
  String? _error;
  String? _said;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  String get _v => _text.text.trim();
  bool get _over => _v.length > noteMaxChars;

  Future<void> _save() async {
    final v = _v;
    if (v.isEmpty || _busy || _over) return;
    setState(() {
      _busy = true;
      _error = null;
      _said = null;
    });
    try {
      final res = await widget.onSave(v);
      if (!mounted) return;
      _text.clear();
      setState(() => _said = noteFiledSentence(res, widget.shelves));
      widget.onSaved?.call(res);
    } catch (e) {
      if (mounted) setState(() => _error = noteFailure(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final saying = _over ? noteOverSentence : _said;
    return Semantics(
      container: true,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        padding: const EdgeInsets.fromLTRB(16, 10, 14, 12),
        decoration: BoxDecoration(
          color: t.surface,
          borderRadius: AppRadius.mdR,
          border: Border.all(color: _focus.hasFocus ? t.accent : t.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              label: 'Write a note',
              child: KitGrowField(
                controller: _text,
                focusNode: _focus,
                placeholder: widget.placeholder,
                // Three lines while empty, and Enter is a new line: a note is
                // often more than one (kit §46).
                minLines: 3,
                onChanged: (_) => setState(() => _said = null),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      saying ?? '',
                      style: TextStyle(
                        fontFamily: AppTheme.fontSans,
                        fontSize: 12.5,
                        height: 18 / 12.5,
                        color: t.fgMuted,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                KitButton.primary(
                  _busy ? 'Saving…' : 'Save note',
                  busy: _busy,
                  onPressed: _v.isEmpty || _busy || _over ? null : _save,
                ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              KitFailureInline(_error!),
            ],
          ],
        ),
      ),
    );
  }
}
