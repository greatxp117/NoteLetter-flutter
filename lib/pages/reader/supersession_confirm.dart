import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/chunk.dart';
import '../../services/firestore_service.dart';
import '../../shared/cooldown.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/kit/kit.dart';

/// How an operation that re-derives a document ended.
enum SupersessionOutcome {
  /// The call succeeded — through the confirm, or directly.
  done,

  /// The reader kept the document as it is. Nothing was sent.
  kept,

  /// The call ran WITHOUT a confirm (none was owed) and was refused;
  /// [SupersessionResult.message] is the server's sentence, for the caller's
  /// own §14.2 slot. A refusal inside the confirm never gets here: the §18
  /// panel renders it in its failure slot and stays open.
  refused,
}

class SupersessionResult {
  final SupersessionOutcome outcome;
  final String? message;

  /// A [SupersessionOutcome.refused] that was a cooldown carrying its number
  /// (4.107.0, ADR-140): the wait registry then holds the sentence for exactly
  /// as long as the wait runs, and the caller reads it from there — keeping
  /// [message] in its own slot would outlive the wait.
  final bool waits;

  const SupersessionResult(this.outcome, [this.message, this.waits = false]);
}

/// The body of a confirm that re-derives a source (web `SupersessionBody` in
/// `.confirm-body`): sans 14/1.55 in `--fg-muted`, 8 between paragraphs, each
/// consequence opening in bold.
class SupersessionBody extends StatelessWidget {
  final List<String> lines;
  const SupersessionBody(this.lines, {super.key});

  /// What a paragraph says in bold; the rest of it follows plain.
  static const _bold = [
    'Your edits to these passages will be replaced',
    'We could not check whether these passages were edited.',
    'This source is in a study program',
    'We could not check whether this source is in a study program.',
    SupersessionConfirm.reprocessEditedLine,
  ];

  /// The type of a confirm's body.
  static TextStyle type(BuildContext context) => AppTheme.sans(
      fontSize: 14, height: 1.55, color: Tokens.of(context).fgMuted);

  @override
  Widget build(BuildContext context) {
    final plain = type(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, line) in lines.indexed)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
            child: Text.rich(TextSpan(style: plain, children: [
              if (_bold.where(line.startsWith).firstOrNull case final bold?) ...[
                TextSpan(
                    text: bold,
                    style: plain.copyWith(fontWeight: FontWeight.w700)),
                TextSpan(text: line.substring(bold.length)),
              ] else
                TextSpan(text: line),
            ])),
          ),
      ],
    );
  }
}

/// `screens/reader.md` §Supersession confirm (2.35.0, ADR-034; a §18
/// Confirmation since 4.56.0, ADR-092): before any operation that re-derives
/// content from the source — **Update from source** among them — the client
/// MUST confirm when any chunk has `user_edited: true` or the document belongs
/// to a study program, naming both consequences. The confirming control is the
/// danger variant.
///
/// Both facts are three-valued. `null` is "we could not check", and the
/// confirm then SAYS it could not — a failed check that resolved to `false`
/// would drop the warning the dialog exists to give. Only two definite
/// `false`s skip the confirm.
class SupersessionConfirm {
  SupersessionConfirm._();

  /// Did the reader edit any passage? From [chunks] when the caller already
  /// holds them (the reader), else one quiet read — no `doc_opened`, since
  /// nobody opened anything (INV-03).
  static Future<bool?> anyEdited(String docId, {List<Chunk>? chunks}) async {
    if (chunks != null) return chunks.any((c) => c.userEdited);
    try {
      final read = await FirestoreService.instance
          .getReaderDocumentQuietly(docId)
          .timeout(const Duration(seconds: 10));
      if (read == null) return null;
      return read.$2.any((c) => c.userEdited);
    } catch (_) {
      return null;
    }
  }

  /// Is this document in a study program? `null` is "we could not check".
  /// Read off the programs subscription the Study screen already uses, once:
  /// the reference's `array-contains … limit 1` reads the same fact, and a
  /// user's programs are few.
  static Future<bool?> inStudyProgram(String docId) async {
    try {
      final programs = await FirestoreService.instance
          .subscribeStudyPrograms()
          .first
          .timeout(const Duration(seconds: 10));
      return programs.any((p) => p.documentIds.contains(docId));
    } catch (_) {
      return null;
    }
  }

  /// Owed unless both facts are a definite no.
  static bool owed({required bool? edited, required bool? inStudy}) =>
      edited != false || inStudy != false;

  /// The consequence sentences after the operation's own [lead], in order.
  ///
  /// [editedLine] replaces the edited-passage sentence whole, for an
  /// operation whose own words for it are not "replaced by …" (Re-process,
  /// 5.27.0 — web `SupersessionBody`'s `editedLine`). It covers the definite
  /// case only: a caller holding the chunks — the reader — never has an
  /// unread edit fact, and one that could keeps the "could not check" line.
  static List<String> lines({
    required String lead,
    required bool? edited,
    required bool? inStudy,
    String editedBy = 'a fresh extraction',
    String? editedLine,
  }) =>
      [
        lead,
        if (edited == true)
          editedLine ??
              'Your edits to these passages will be replaced by $editedBy.',
        if (edited == null)
          'We could not check whether these passages were edited. If they '
              'were, your edits will be replaced by $editedBy.',
        if (inStudy == true)
          'This source is in a study program — its schedule for this source '
              'will restart.',
        if (inStudy == null)
          'We could not check whether this source is in a study program. If '
              'it is, its schedule for this source will restart.',
      ];

  /// Run [action] — through the §18 confirm when it is owed, directly when
  /// it is not. [action] returns `null` on success or the sentence to show.
  /// [waitKey] is the cooldown [action]'s request is scoped to (§6.1 Waiting,
  /// ADR-140): inside the confirm a refusal that armed it holds the confirm
  /// for the wait; without one it comes back with `waits: true`.
  /// Write before you move: nothing on the caller's screen changes until this
  /// resolves [SupersessionOutcome.done].
  static Future<SupersessionResult> run(
    BuildContext context, {
    required String docId,
    List<Chunk>? chunks,
    required String title,
    required String lead,
    required String confirmLabel,
    required Future<String?> Function() action,
    Future<bool?> Function(String docId)? studyCheck,
    Future<bool?> Function(String docId)? editCheck,
    String? waitKey,
    bool study = true,
    String? editedBy,
    ValueChanged<bool>? onAsking,
  }) async {
    // An operation that keeps the study schedule does not ask about it
    // (Update from source since 5.12.0, ADR-172).
    final (edited, inStudy) = await (
      (editCheck ?? (id) => anyEdited(id, chunks: chunks))(docId),
      study ? (studyCheck ?? inStudyProgram)(docId) : Future<bool?>.value(false),
    ).wait;
    if (!owed(edited: edited, inStudy: inStudy)) {
      final err = await action();
      return err == null
          ? const SupersessionResult(SupersessionOutcome.done)
          : SupersessionResult(SupersessionOutcome.refused, err,
              Cooldowns.instance.waiting(waitKey));
    }
    if (!context.mounted) {
      return const SupersessionResult(SupersessionOutcome.kept);
    }
    // §6.1 Busy: behind its open confirm nothing has been sent, so the control
    // that opened it draws no mark until the confirm's own button does.
    onAsking?.call(true);
    final ok = await KitConfirm.show(
      context,
      danger: true,
      title: title,
      bodyWidget: SupersessionBody(lines(
        lead: lead,
        edited: edited,
        inStudy: inStudy,
        editedBy: editedBy ?? 'a fresh extraction',
      )),
      confirmLabel: confirmLabel,
      cancelLabel: 'Keep it as it is',
      onConfirm: action,
      waitKey: waitKey,
    );
    if (context.mounted) onAsking?.call(false);
    return SupersessionResult(
        ok == true ? SupersessionOutcome.done : SupersessionOutcome.kept);
  }

  /// Update from source's own wording — one spelling for the reader banner,
  /// the Original section's action and the Sources row. Since 5.12.0
  /// (ADR-172) an update keeps every passage that did not change, with its
  /// study schedule, so study membership no longer makes the confirm owed
  /// ([updateStudy]) and the copy says what it now does.
  static const updateTitle = 'Update from the source?';
  static const updateConfirmLabel = 'Update from source';
  static const updateStudy = false;
  /// [provider] is the integration id (`google_drive`, …).
  static String updateLead(String? provider) =>
      'This source will be updated from '
      '${_providerName[provider] ?? 'its original'}. Passages that changed '
      'there are replaced; the rest are kept as they are.';
  static String updateEditedBy(String? provider) =>
      'the version in ${_providerName[provider] ?? 'the original'}';
  static String providerName(String? provider) =>
      _providerName[provider] ?? '$provider';

  /// Re-process's own wording (5.27.0, ADR-183; reader.md §Re-process), web's
  /// `REPROCESS`. It runs as an update in place — ADR-172's semantics: a
  /// passage whose text comes out the same keeps its id, read marks, shelves
  /// and study schedule, and a run that fails leaves everything standing. So,
  /// like Update from source, only an edited passage is a consequence — study
  /// membership is not one — and the confirm is still ALWAYS shown.
  static const reprocessTitle = 'Re-process this source?';
  static const reprocessLead =
      'This source will be read again from its original. Passages that come '
      'out the same are kept as they are; the rest are rebuilt, pictures '
      'included.';
  static const reprocessEditedLine =
      'Your edits to passages that change will be replaced.';
  static const reprocessConfirmLabel = 'Re-process';
  static const reprocessCancelLabel = 'Keep it as it is';
  static const reprocessBusyLabel = 'Queuing';

  static const _providerName = {
    'google_drive': 'Google Drive',
    'onedrive': 'OneDrive',
    'dropbox': 'Dropbox',
    'notion': 'Notion',
  };
}
