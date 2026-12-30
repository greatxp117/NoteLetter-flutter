import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../models/tag.dart';
import '../../services/api_service.dart';
import '../../services/error_text.dart';
import '../../shared/note_capture.dart';
import '../../shared/notes.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'kit_controls.dart';
import 'kit_d_parts.dart' show KitGrowField;
import 'kit_failure.dart';
import '../../theme/app_motion.dart';

/// The words a refused note write says (web `failureDetail`): the server's
/// sentence, the SDK's in our words, else that it did not complete.
String noteFailure(Object e) {
  if (e is ApiException) return e.message;
  if (e is FirebaseException) return describeSdkError(e);
  return 'The request didn’t go through.';
}

/// Kit §46 · Note composer (5.105.0, ADR-297) — web `shared/NoteComposer.jsx`.
/// A shelf's page and a Notes volume mount it; the shelves it files on are
/// the HOST's ([tagIds], fixed — a shelf files on itself, Unshelved notes on
/// none), and the classifier adds the rest.
///
/// §38's field, three lines while empty, in a bordered card, because it sits
/// in the column rather than docked at its foot; its answer is said beside
/// *Save note*, muted.
///
/// Write before you move (5.114.0, ADR-307, rule 2): *Save note* WRITES the
/// note as a capture ([NoteCapture]), and the field empties only once that
/// write has landed, saying *Saved.*; until then *Saving…* holds and the
/// words stay, read-only. Where it went follows from the note the capture
/// filed, in the server's terms ([noteFiledSentence] reads `classification`,
/// never an empty list read as "nothing fit"). A refusal brings the words
/// back under its sentence (§14.2, rule 5). A capture the rules refuse goes
/// to fn_add_note, whose 201 is the answer at once. A note over the cap says
/// so before anything is sent, and *Save note* is held.
class KitNoteComposer extends StatefulWidget {
  final List<String> tagIds;
  final List<Tag> shelves;
  final String placeholder;

  /// Told once a note is filed: where it went, or null when that could not
  /// be read (the note was saved either way).
  final ValueChanged<NoteAnswer?>? onSaved;

  const KitNoteComposer({
    super.key,
    this.tagIds = const [],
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
  final _notes = NoteCapture();
  bool _busy = false;
  String? _error;
  String? _said;

  /// The save whose answer the slot is showing. Typing clears the slot, and
  /// a filing that answers after that is not put back over the reader's
  /// words.
  String? _showing;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    // Gone: a refusal after this is the capture_refused event's to tell.
    _notes.stopAll();
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  String get _v => _text.text.trim();
  bool get _over => _v.length > noteMaxChars;

  void Function(NoteCaptureAnswer?, Object?) _answered(
          String id, String words) =>
      (a, err) {
        // The watch itself failed: the note was written, so *Saved.* stays
        // true, and a refusal still reaches the reader as its event.
        if (!mounted || err != null || a == null) return;
        if (a.refused) {
          final back = wordsBack(_text.text, a.text ?? words);
          setState(() {
            _text.value = TextEditingValue(
                text: back,
                selection: TextSelection.collapsed(offset: back.length));
            _error = a.message;
            if (_showing == id) {
              _showing = null;
              _said = null;
            }
          });
          return;
        }
        if (_showing == id) {
          setState(() => _said = a.answer == null
              ? 'Saved.'
              : noteFiledSentence(a.answer!, widget.shelves));
        }
        widget.onSaved?.call(a.answer);
      };

  Future<void> _save() async {
    if (_v.isEmpty || _busy || _over) return;
    final words = _text.text;
    _showing = null;
    setState(() {
      _busy = true;
      _error = null;
      _said = null;
    });
    try {
      final out = await _notes.save(words, widget.tagIds);
      if (!mounted) return;
      if (_text.text == words) _text.clear();
      _showing = out.id;
      if (out.captured) {
        setState(() => _said = 'Saved.');
        _notes.watch(out.id, _answered(out.id, words));
      } else {
        setState(() => _said = noteFiledSentence(out.res!, widget.shelves));
        widget.onSaved?.call(out.res);
      }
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
        duration: AppMotion.durFast,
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
                serif: true,
                // Three lines while empty, and Enter is a new line: a note is
                // often more than one (kit §46).
                minLines: 3,
                // The words being written stay as they are until the write
                // lands.
                readOnly: _busy,
                onChanged: (_) => setState(() {
                  if (_said != null) {
                    _said = null;
                    _showing = null;
                  }
                }),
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
                  _busy ? 'Saving' : 'Save note',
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
