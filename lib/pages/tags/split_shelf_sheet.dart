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
import '../../theme/app_radius.dart';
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
      required this.apply,
      this.onBusy});

  final String title;
  final Map<String, dynamic> proposal;
  final ApplySplit apply;

  /// Held while the apply is out, so the §15 sheet cannot be dismissed
  /// under it (web's `onBusy`).
  final ValueChanged<bool>? onBusy;

  /// The stored proposal's review in a §15 sheet, as web's `ShelfForm`
  /// draws `SplitReview` (Xavier 2026-12-14, found by the `review-split`
  /// frame): *Split {shelf}* under the stack glyph, *Nothing changes until
  /// you create the shelves.* It had been a bare bottom sheet whose ground
  /// was read once at open, so a theme change while it was open left the
  /// light theme's text on the dark ground.
  static Future<void> showStored(BuildContext context,
      {required String title,
      required Map<String, dynamic> proposal,
      required ApplySplit apply,
      NavigatorState? navigator}) {
    final holding = ValueNotifier<bool>(false);
    return KitOverlaySheet.show(
      context,
      icon: KitStackGlyph.icon,
      title: 'Split $title',
      subtitle: 'Nothing changes until you create the shelves.',
      width: 560,
      holding: holding,
      navigator: navigator,
      builder: (_) => SplitShelfSheet(
        title: title,
        proposal: proposal,
        apply: apply,
        onBusy: (b) => holding.value = b,
      ),
    ).whenComplete(holding.dispose);
  }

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

  /// The parts the apply sends: kept, and named (web's `chosen`).
  List<_Part> get _chosen => [
        for (final p in _parts)
          if (!p.skip && trimText(p.title.text).isNotEmpty) p
      ];

  void _busy(bool b) {
    _saving = b;
    widget.onBusy?.call(b);
  }

  Future<void> _apply() async {
    final kept = _chosen;
    if (kept.length < 2 || _saving) return;
    setState(() {
      _busy(true);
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
          _busy(false);
          _summary = (((res['created'] as List?) ?? const []).length, away);
        });
        return;
      }
      _busy(false);
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      // Surfaced inline (§14.2), never swallowed — the ADR-022 lesson: a client
      // that does not show its errors makes a validator and a working system
      // indistinguishable. The message is the SERVER's, verbatim.
      setState(() {
        _error = _message(e);
        _busy(false);
      });
    }
  }

  /// `.qa-body`'s inset, as the re-shelve review's (the §15 sheet scrolls
  /// its body and leaves the inset to it).
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
        child: _body(context),
      );

  Widget _body(BuildContext context) {
    final lede = KitText.reviewLede(context);
    final em = KitText.reviewEm(context);
    final title = widget.title;

    // `.bf-review`: one column, 14 apart.
    Widget column(List<Widget> children) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const SizedBox(height: 14),
              children[i],
            ],
          ],
        );

    final summary = _summary;
    if (summary != null) {
      final (created, away) = summary;
      return column([
        Text.rich(
          TextSpan(children: [
            const TextSpan(text: 'Created '),
            TextSpan(text: '$created', style: em),
            TextSpan(
                text: ' ${created == 1 ? 'shelf' : 'shelves'}. $away '
                    '${away == 1 ? 'source had' : 'sources had'} left '),
            TextSpan(text: title, style: em),
            TextSpan(
                text: ' since this was suggested and '
                    '${away == 1 ? 'was' : 'were'} not moved.'),
          ]),
          style: lede,
        ),
        _actions([
          KitButton.primary('Done', onPressed: () => Navigator.pop(context)),
        ]),
      ]);
    }

    if (_parts.isEmpty) {
      // A proposal with no parts is "this shelf already looks coherent",
      // not a failure — so there is nothing to confirm.
      return column([
        Text(_rationale ?? 'This shelf already looks coherent — nothing to split.',
            style: _hint(context)),
        _actions([
          KitButton.ghost('Close', onPressed: () => Navigator.pop(context)),
        ]),
      ]);
    }

    final chosen = _chosen.length;
    final moving = _chosen.fold<int>(0, (n, p) => n + p.documentIds.length);
    final stay = _documentCount - moving;
    final covered =
        _parts.fold<int>(0, (n, p) => n + p.documentIds.length) + _unassigned;
    final unconsidered = _documentCount - covered;

    return column([
      Text.rich(
        TextSpan(children: [
          TextSpan(text: title, style: em),
          TextSpan(
              text: ' could become '
                  '${kitCounted(_parts.length, 'shelf', 'shelves')}.'),
        ]),
        style: lede,
      ),
      if (_rationale != null && _rationale!.isNotEmpty)
        Text(_rationale!, style: _hint(context)),
      for (final part in _parts) _partBox(part),
      // States what will happen before it happens, in volumes rather than
      // parts, because that is what the reader is deciding about.
      Text(
        '$moving of $_documentCount '
        '${_documentCount == 1 ? 'volume moves' : 'volumes move'}; '
        '$stay stay${stay == 1 ? 's' : ''} on “$title”, which is kept either '
        'way — you can delete it separately afterward.'
        '${unconsidered <= 0 ? '' : unconsidered == 1 ? ' The oldest volume wasn’t considered and stays where it is.' : ' The $unconsidered oldest volumes weren’t considered and stay where they are.'}',
        style: _hint(context),
      ),
      if (_error != null) KitFailureInline(_error!),
      _actions([
        KitButton.primary(
          _saving
              ? 'Splitting'
              : 'Create ${kitCounted(chosen, 'shelf', 'shelves')}',
          busy: _saving,
          onPressed: (_saving || chosen < 2) ? null : _apply,
        ),
        KitButton.ghost('Not now',
            onPressed: _saving ? null : () => Navigator.pop(context)),
      ]),
    ]);
  }

  /// `.ss-split-hint` — sans 13/1.5 at `--fg-muted`.
  static TextStyle _hint(BuildContext context) =>
      KitText.ui(context, color: Tokens.of(context).fgMuted, height: 19.5);

  /// `.split-actions` — the primary, then Not now, 8 apart.
  Widget _actions(List<Widget> buttons) =>
      Wrap(spacing: 8, runSpacing: 8, children: buttons);

  /// `.split-part`: the name on its §35 label, its count and Skip on one
  /// line, the description under it — `--surface`, a hairline, 11/12 in.
  Widget _partBox(_Part part) {
    final t = Tokens.of(context);
    final n = part.documentIds.length;
    final live = !part.skip && !_saving;
    return Opacity(
      opacity: part.skip ? 0.45 : 1,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(
          color: t.surface,
          border: Border.all(color: t.border),
          borderRadius: AppRadius.smR,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                // The part's name is written on its own §35 label, in the
                // colour the new shelf gets (2026-12-13).
                Expanded(
                  child: KitShelfNameField(
                    controller: part.title,
                    color: AppColors.shelfColor(part.color, dark: t.isDark), // pair-ok: a shelf's stored colour is a fixed data token
                    placeholder: 'Name for this shelf',
                    enabled: live,
                    semanticsLabel: 'Name for part ${part.index + 1}',
                  ),
                ),
                const SizedBox(width: 9),
                Text(n == 1 ? '1 volume' : '$n volumes',
                    style: KitText.monoMeta(context,
                        fontSize: 10, letterSpacing: 0.06)),
                const SizedBox(width: 9),
                _Drop(
                  part.skip ? 'Include' : 'Skip',
                  onTap: _saving
                      ? null
                      : () => setState(() => part.skip = !part.skip),
                ),
              ],
            ),
            const SizedBox(height: 7),
            KitTextField(
              controller: part.description,
              face: KitFieldFace.sans,
              maxLines: 6,
              enabled: live,
              placeholder: 'What belongs on this shelf…',
            ),
          ],
        ),
      ),
    );
  }
}

/// `.split-part-drop` — Skip / Include: sans 12 at `--fg-muted` in a
/// hairline box, 3/9 in, the small radius.
class _Drop extends StatelessWidget {
  const _Drop(this.label, {this.onTap});
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Semantics(
      button: true,
      enabled: onTap != null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Opacity(
          opacity: onTap == null ? AppSpacing.heldOpacity : 1,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
            decoration: BoxDecoration(
              border: Border.all(color: t.border),
              borderRadius: AppRadius.xsR,
            ),
            child: Text(label, style: KitText.small(context, height: 18)),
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
