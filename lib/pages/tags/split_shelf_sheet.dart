/// Split a shelf (contract 2.20.0, ADR-025).
///
/// Auto-created shelves are BROAD by default; specificity is user-initiated,
/// because the right granularity is not a constant — it depends on how much of
/// a subject the reader has, which is knowable only after the documents exist
/// and only by them. A reader with 400 political essays does not want one shelf
/// called Politics.
///
/// Review-before-write, the `fn_suggest_tags` → `fn_approve_tags` shape: the
/// proposal is editable, any part can be skipped, and nothing is written until
/// the reader confirms. That is what keeps the model out of the write path.
///
/// The reference puts this panel inline in the shelf's settings; on a phone it
/// is an overlay sheet over the same screen — the same parts, in the same
/// order, composed from the kit since F-08 (it was Material `TextField`s and a
/// `FilledButton` before).
///
/// **From a stored proposal** (4.102.0, ADR-136 — web `SplitReview.jsx`): the
/// `shelf_split` task's `result` is the proposal (`{parts, rationale,
/// unassignedDocumentIds, …}`; the synchronous `fn_suggest_shelf_split` that
/// once answered the same body was retired in 5.36.0), and the apply is `fn_resolve_task {parts: [{index, title, description}]}` —
/// the DOCUMENTS each part moves are the proposal's and are never sent; the
/// server narrows each to the sources still on the shelf (INV-15 stays
/// strict), reports the ones that left in `skipped.moved_away`, and answers a
/// shelf that no longer divides with 409 STALE, said here (§14.2).
library;

import 'package:flutter/material.dart';

import '../../services/api_service.dart';
import '../../shared/trim_text.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../theme/tokens.dart';
import '../../widgets/kit/kit.dart';
import '../../services/analytics.dart';

/// Offered only at >= 5 documents — ABSENT below that, not disabled, because
/// the endpoint 400s there and a control that cannot work is worse than none.
const splitMinDocuments = 5;

typedef ApplySplit = Future<Map<String, dynamic>> Function(
    List<Map<String, dynamic>> parts);

class SplitShelfSheet extends StatefulWidget {
  const SplitShelfSheet(
      {super.key,
      required this.title,
      required this.proposal,
      required this.apply});

  final String title;
  final Map<String, dynamic> proposal;
  final ApplySplit apply;

  static Future<bool?> showStored(BuildContext context,
          {required String title,
          required Map<String, dynamic> proposal,
          required ApplySplit apply}) =>
      showModalBottomSheet<bool>(
        context: context,
        // Over the whole screen, as KitOverlay's sheet is: on the shell's own
        // navigator it sat between the app header and a live tab bar (kit §30).
        useRootNavigator: true,
        isScrollControlled: true,
        backgroundColor: Tokens.of(context).surface,
        builder: (_) =>
            SplitShelfSheet(title: title, proposal: proposal, apply: apply),
      );

  @override
  State<SplitShelfSheet> createState() => _SplitShelfSheetState();
}

class _SplitShelfSheetState extends State<SplitShelfSheet> {
  bool _saving = false;

  /// A stored apply that moved fewer than proposed: `(created, movedAway)`.
  (int, int)? _summary;
  String? _error;
  String? _rationale;
  int _documentCount = 0;
  int _unassigned = 0;

  /// The editable proposal. `skip` keeps a part visible but out of the write —
  /// its documents simply stay on the parent.
  final List<_Part> _parts = [];

  @override
  void initState() {
    super.initState();
    _seed(widget.proposal);
  }

  @override
  void dispose() {
    for (final p in _parts) {
      p.title.dispose();
      p.description.dispose();
    }
    super.dispose();
  }

  void _seed(Map<String, dynamic> res) {
    _documentCount = (res['documentCount'] as num?)?.toInt() ?? 0;
    _unassigned = (res['unassignedDocumentIds'] as List?)?.length ?? 0;
    _rationale = res['rationale'] as String?;
    final parts = (res['parts'] as List?) ?? const [];
    _parts
      ..clear()
      ..addAll([
        for (var i = 0; i < parts.length; i++)
          () {
            final m = (parts[i] as Map).cast<String, dynamic>();
            return _Part(
              index: i,
              title: TextEditingController(text: m['title'] as String? ?? ''),
              description: TextEditingController(
                  text: m['description'] as String? ?? ''),
              color: m['color'] as String?,
              documentIds:
                  ((m['documentIds'] as List?) ?? const []).cast<String>(),
            );
          }(),
      ]);
  }

  Future<void> _apply() async {
    final kept = _parts.where((p) => !p.skip).toList();
    if (kept.length < 2) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final res = await widget.apply([
        for (final p in kept)
          {
            'index': p.index,
            'title': trimText(p.title.text),
            'description': trimText(p.description.text),
          }
      ]);
      // That a shelf was split, and nothing about into what: every part carries
      // a title the reader wrote.
      Analytics.track('shelf_split');
      if (!mounted) return;
      final away =
          (((res['skipped'] as Map?)?['moved_away'] as List?) ?? const [])
              .length;
      if (away > 0) {
        setState(() {
          _saving = false;
          _summary = (((res['created'] as List?) ?? const []).length, away);
        });
        return;
      }
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      // Surfaced inline (§14.2), never swallowed — the ADR-022 lesson: a client
      // that does not show its errors makes a validator and a working system
      // indistinguishable. The message is the SERVER's, verbatim.
      setState(() {
        _error = _message(e);
        _saving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final kept = _parts.where((p) => !p.skip).length;
    final moving = _parts
        .where((p) => !p.skip)
        .fold<int>(0, (n, p) => n + p.documentIds.length);

    return Padding(
      padding: EdgeInsets.only(
          left: AppSpacing.s5,
          right: AppSpacing.s5,
          top: AppSpacing.s5,
          bottom: MediaQuery.of(context).viewInsets.bottom + AppSpacing.s5),
      child: KitScrollView.secondary(
        reason: 'a sheet over the shelf, not the screen\'s scroll',
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Split “${widget.title}”', style: KitText.h4(context)),
            const SizedBox(height: 6),
            if (_summary != null) ...[
              Text(
                'Created ${_summary!.$1} ${_summary!.$1 == 1 ? 'shelf' : 'shelves'}. '
                '${_summary!.$2} ${_summary!.$2 == 1 ? 'source had' : 'sources had'} '
                'left “${widget.title}” since this was suggested and '
                '${_summary!.$2 == 1 ? 'was' : 'were'} not moved.',
                style: KitText.reviewLede(context),
              ),
              const SizedBox(height: AppSpacing.s4),
              Align(
                alignment: Alignment.centerRight,
                child: KitButton.primary('Done',
                    onPressed: () => Navigator.pop(context, true)),
              ),
            ] else if (_parts.isEmpty) ...[
              // A 200 with no parts is "this shelf already looks coherent",
              // not a failure — so there is nothing to confirm.
              KitRowNote(_rationale ??
                  'This shelf already looks coherent — nothing to split.'),
              const SizedBox(height: AppSpacing.s4),
              Align(
                alignment: Alignment.centerRight,
                child: KitButton.ghost('Close',
                    onPressed: () => Navigator.pop(context, false)),
              ),
            ] else ...[
              KitRowNote(
                'Every part is editable, and any part can be skipped — its '
                'volumes stay where they are. The shelf itself is kept either '
                'way.',
              ),
              if (_documentCount > 200) ...[
                const SizedBox(height: 6),
                KitRowNote('This proposal covers the 200 most recent of '
                    '$_documentCount volumes.'),
              ],
              const SizedBox(height: 14),
              for (final part in _parts) _partCard(part),
              if (_unassigned > 0)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.s1),
                  child: KitRowNote(
                      '${_unassigned == 1 ? '1 volume stays' : '$_unassigned volumes stay'} '
                      'on “${widget.title}”.'),
                ),
              const SizedBox(height: 14),
              // States what will happen before it happens, in volumes rather
              // than parts, because that is what the reader is deciding about.
              KitRowNote(
                kept < 2
                    ? 'Keep at least two parts to split.'
                    : '${moving == 1 ? '1 volume moves' : '$moving volumes move'} into '
                        '$kept new shelves. “${widget.title}” is kept.',
              ),
              if (_error != null) ...[
                const SizedBox(height: AppSpacing.s2),
                KitFailureInline(_error!),
              ],
              const SizedBox(height: AppSpacing.s3),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  KitButton.ghost('Cancel',
                      onPressed: _saving
                          ? null
                          : () => Navigator.pop(context, false)),
                  const SizedBox(width: AppSpacing.s2),
                  KitButton.primary(
                    _saving ? 'Splitting' : 'Create $kept shelves',
                    busy: _saving,
                    onPressed: (_saving || kept < 2) ? null : _apply,
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _partCard(_Part part) {
    final n = part.documentIds.length;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.s3),
      child: Opacity(
        opacity: part.skip ? 0.45 : 1,
        child: KitCard(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      color: AppColors.shelfColor(part.color, dark: Tokens.of(context).isDark) ??
                          Tokens.of(context).fgSubtle,
                      shape: BoxShape.circle,
                      border: Border.all(
                          color: Tokens.of(context).border, width: 0.5),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: KitTextField(
                      controller: part.title,
                      placeholder: 'Name for this shelf',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 7),
              KitTextField(
                controller: part.description,
                placeholder: 'What belongs on this shelf…',
              ),
              const SizedBox(height: 7),
              Row(
                children: [
                  Expanded(
                    child: KitRowNote(
                        n == 1 ? '1 volume' : '$n volumes'),
                  ),
                  KitButton.ghost(
                    part.skip ? 'Include' : 'Skip',
                    onPressed: _saving
                        ? null
                        : () => setState(() => part.skip = !part.skip),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The server's own sentence where there is one (§14.2) — never a generic line
/// substituted for it, and never a Dart `Exception: …` prefix shown to a
/// reader.
String _message(Object e) =>
    e is ApiException ? e.message : 'That request could not be completed.';

class _Part {
  _Part({
    required this.index,
    required this.title,
    required this.description,
    required this.color,
    required this.documentIds,
  });

  /// The part's place in the stored proposal — what the apply names it by.
  final int index;
  final TextEditingController title;
  final TextEditingController description;
  final String? color;
  final List<String> documentIds;
  bool skip = false;
}
