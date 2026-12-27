// §47 · Note entry (5.105.0, ADR-297) — one note in a Notes volume
// (screens/reader.md §A Notes volume). Web `pages/reader/NotesPanel.jsx`
// (`NoteEntry`) and `app-notes.css`.
import 'package:flutter/material.dart';
import 'package:flutter_html/flutter_html.dart';

import '../../shared/extraction_markers.dart' show markSanitizedHtml;
import '../../theme/app_radius.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'kit_lift.dart';
import 'kit_markers.dart' show kitMarkInHtml;
import 'kit_busy_mark.dart';
import 'kit_d_parts.dart' show KitD, KitDTap;
import 'kit_text.dart' show KitText;
import 'kit_underline.dart';

/// `.note-entry` — the time (the label, `--fg-subtle`) with, on the same
/// baseline and trailing, the entry's quiet actions; then the words, or an edit
/// in their place; then whatever stands below (shelves, a failure). Entries
/// are ruled apart by 1px `--rule`, 18 above and 20 below; the first carries
/// no rule and 4 above.
class KitNoteEntry extends StatelessWidget {
  final String time;
  final bool first;

  /// The three quiet actions, or none while the entry is being changed.
  final List<Widget> actions;
  final Widget body;
  final List<Widget> below;

  const KitNoteEntry({
    super.key,
    required this.time,
    required this.body,
    this.first = false,
    this.actions = const [],
    this.below = const [],
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Container(
      padding: EdgeInsets.fromLTRB(0, first ? 4 : 18, 0, 20),
      decoration: BoxDecoration(
        border: first ? null : Border(top: BorderSide(color: t.rule)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                child: Text(
                  time,
                  style: KitText.label(context, color: t.fgSubtle),
                ),
              ),
              for (final (i, a) in actions.indexed) ...[
                SizedBox(width: i == 0 ? 12 : 14),
                a,
              ],
            ],
          ),
          const SizedBox(height: 8),
          body,
          ...below,
        ],
      ),
    );
  }
}

/// `.note-act` — a quiet text action: sans 12.5/18 `--fg-muted`, underlined
/// in `--border-strong` 3 below; hover `--fg`; held at the token while any of
/// the entry's reads is out, with its own busy mark while it is the one.
class KitNoteAct extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final bool busy;

  const KitNoteAct(this.label, {super.key, this.onTap, this.busy = false});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Opacity(
      opacity: onTap == null && !busy ? AppSpacing.heldOpacity : 1,
      child: KitDTap(
        lift: KitLiftFace.type,
        label: label,
        enabled: onTap != null,
        onTap: onTap,
        builder: (context, hover, focus) {
          final fg = hover ? t.fg : t.fgMuted;
          return Container(
            decoration: focus
                ? BoxDecoration(
                    borderRadius: AppRadius.xsR,
                    border: Border.all(color: t.accent, width: 2),
                  )
                : null,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                KitUnderline(
                  color: t.borderStrong,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      fontFamily: AppTheme.fontSans,
                      fontSize: 12.5,
                      height: 18 / 12.5,
                      color: fg,
                    ),
                  ),
                ),
                if (busy) KitBusyMark(size: 11, color: fg),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// `.note-entry-body` — the passage's sanitized html (INV-10) in the reading
/// serif 18/28 at optical size 18, at most 68ch. [linked]: a letter's `?p=`
/// landed here — `--accent-soft` behind the words, which fades over 600 ms
/// when the host lets it go (the manuscript's flash).
class KitNoteBody extends StatelessWidget {
  final String html;
  final bool linked;

  const KitNoteBody({super.key, required this.html, this.linked = false});

  /// 68ch of the 18px serif.
  static const double measure = 68 * 9.2;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: measure),
        child: AnimatedContainer(
          duration: KitD.dur(context, const Duration(milliseconds: 600)),
          decoration: BoxDecoration(
            color: linked ? t.accentSoft : t.accentSoft.withValues(alpha: 0),
            borderRadius: AppRadius.xsR,
          ),
          child: AppTheme.htmlSerif(
            t,
            child: Html(
              data: markSanitizedHtml(html),
              extensions: [
                ...AppTheme.htmlExtensions,
                kitMarkInHtml(context, size: 18),
              ],
              style: {
                ...AppTheme.htmlStyles(
                  t,
                  body: Style(
                    margin: Margins.zero,
                    padding: HtmlPaddings.zero,
                    fontFamily: AppTheme.fontSerif,
                    fontSize: FontSize(18),
                    lineHeight: const LineHeight(28 / 18),
                    color: t.fg,
                  ),
                ),
                'p': Style(margin: Margins.only(bottom: 12)),
                'p:last-child': Style(margin: Margins.zero),
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// `.note-entry-edit` — the note's words as written, in a field bordered in
/// `--accent` on `--surface` (serif 17/26, padded 10 12), growing to 320;
/// under it the bar: [note] (sans 12.5/18 `--fg-muted`) and the buttons,
/// 10 apart, 10 below the field. Also `.note-entry-shelves`' bar.
class KitNoteEditField extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode? focusNode;

  const KitNoteEditField({super.key, required this.controller, this.focusNode});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final style = AppTheme.serif(SerifRole.reading, t, fontSize: 17, height: 26 / 17, color: t.fg);
    return Container(
      constraints: const BoxConstraints(maxHeight: 320),
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: AppRadius.smR,
        border: Border.all(color: t.accent),
      ),
      child: Semantics(
        label: 'Edit this note',
        child: TextField(
          controller: controller,
          focusNode: focusNode,
          autofocus: true,
          minLines: 2,
          maxLines: null,
          textInputAction: TextInputAction.newline,
          style: style,
          cursorColor: t.accent,
          decoration: const InputDecoration(
            isCollapsed: true,
            contentPadding: EdgeInsets.zero,
            filled: false,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
          ),
        ),
      ),
    );
  }
}

/// The bar under an entry being changed: a sentence that takes the room and
/// the buttons after it, wrapping as one when the line is too short.
class KitNoteBar extends StatelessWidget {
  final String note;
  final List<Widget> children;

  const KitNoteBar({super.key, required this.note, required this.children});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final say = Text(
      note,
      style: TextStyle(
        fontFamily: AppTheme.fontSans,
        fontSize: 12.5,
        height: 18 / 12.5,
        color: t.fgMuted,
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: LayoutBuilder(
        builder: (context, box) {
          final buttons = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) const SizedBox(width: 10),
                children[i],
              ],
            ],
          );
          // `.note-entry-edit-note { flex: 1; min-width: 12em }` — the
          // sentence keeps 12em of its own, or the buttons wrap below it.
          if (box.maxWidth < 380) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [say, const SizedBox(height: 10), buttons],
            );
          }
          return Row(
            children: [
              Expanded(child: say),
              const SizedBox(width: 10),
              buttons,
            ],
          );
        },
      ),
    );
  }
}

/// The space an entry's failure stands in (`.note-entry-fail`, 8 above).
class KitNoteBelow extends StatelessWidget {
  final Widget child;
  const KitNoteBelow({super.key, required this.child});

  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.only(top: 8), child: child);
}

/// `.notes-panel` — the entries, then (22 below) the composer that writes the
/// next one.
class KitNotesPanel extends StatelessWidget {
  final List<Widget> entries;
  final Widget composer;

  const KitNotesPanel({super.key, required this.entries, required this.composer});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ...entries,
          const SizedBox(height: 22),
          composer,
        ],
      );
}
