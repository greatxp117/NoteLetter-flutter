import 'dart:async';
import 'package:flutter/material.dart';
import '../../services/api.dart';
import '../../services/api_service.dart';
import '../../services/firestore_service.dart';
import 'reader_ui.dart';
import '../sources/cloud_sync_copy.dart'
    show operationOutcome, destinationLabel;
import '../../theme/app_radius.dart';
import '../../widgets/kit/kit_controls.dart';
import '../../widgets/kit/kit_failure.dart';
import '../../widgets/kit/kit_source_link.dart';
import '../../widgets/kit/kit_text.dart';

/// Reader "Reorganize document" plan sheet (reader.md 1.2.0). Analyze → editable
/// plan (per-section destination + split/copy) → explicit confirm for any split
/// → execute → live progress off the `/reorg_plans/{planId}` subscription.
/// Execution never happens outside this flow (INV-13).
/// A reorganization **from a stored proposal** (4.103.0, ADR-136 —
/// `screens/review.md` §Proposals): the `reorg_plan` task's `result` is
/// `fn_analyze_reorganization`'s body (its `/reorg_plans` draft is the plan's
/// only home), so there is no Reading state; Reorganize is one
/// `fn_resolve_task apply {operations}`, and a 409 STALE offers Run again —
/// `retry`, which closes the sheet: the fresh draft arrives in the inbox.
///
/// [title] is the document's (`subject.title`): from For your review the sheet
/// names its document under its head, with Open source beside it (UI-only at
/// 5.110.0) — "this document" said nothing about which.
class StoredReorg {
  final Map<String, dynamic> result;
  final Future<Map<String, dynamic>> Function(
      List<Map<String, dynamic>> operations) apply;
  final Future<void> Function() rerun;
  final String? title;
  const StoredReorg(
      {required this.result,
      required this.apply,
      required this.rerun,
      this.title});
}

class ReorganizeSheet extends StatefulWidget {
  final String docId;
  final VoidCallback onExecuted;
  final StoredReorg? stored;
  const ReorganizeSheet(
      {super.key,
      required this.docId,
      required this.onExecuted,
      this.stored});

  /// [navigator] as `KitOverlaySheet.show`'s: the stack a pushed Reader
  /// lands on, so its Open source opens ABOVE the sheet. Null, the root's.
  static Future<void> show(
      BuildContext context, String docId, VoidCallback onExecuted,
      {StoredReorg? stored, NavigatorState? navigator}) {
    return showDialog(
      context: navigator?.context ?? context,
      useRootNavigator: navigator == null,
      builder: (_) => ReorganizeSheet(
          docId: docId, onExecuted: onExecuted, stored: stored),
    );
  }

  @override
  State<ReorganizeSheet> createState() => _ReorganizeSheetState();
}

class _Choice {
  String? destKey;
  String? mode;
  bool include;
  _Choice({this.destKey, this.include = true});
}

class _ReorganizeSheetState extends State<ReorganizeSheet> {
  Map<String, dynamic>? _plan;
  String? _error;
  final Map<String, _Choice> _choices = {};
  bool _confirming = false;
  Map<String, dynamic>? _live;
  String _defaultMode = 'split';
  StreamSubscription? _sub;

  /// The apply, and the stored plan's Run again, in flight: Open source is
  /// held for both — leaving would leave their answer behind.
  bool _busy = false;
  bool _rerunning = false;

  @override
  void initState() {
    super.initState();
    FirestoreService.instance.getOrganizationSettings().then((s) {
      if (mounted) setState(() => _defaultMode = s.defaultReorgMode);
    })
        // Deliberately quiet (§14 asks why), and the reference says the same:
        // this only pre-selects a radio the reader is about to choose anyway,
        // and 'split' is the same default the backend applies. Nothing on the
        // sheet states it as a fact.
        .catchError((_) {});
    final stored = widget.stored;
    if (stored != null) {
      _seed(stored.result);
    } else {
      _analyze();
    }
  }

  void _seed(Map<String, dynamic> p) {
    _plan = p;
    for (final s in (p['sections'] as List? ?? [])) {
      final dests = s['destinations'] as List? ?? [];
      _choices[s['section_id']] = _Choice(
        destKey: dests.isNotEmpty ? _destKey(dests[0]) : null,
        include: dests.isNotEmpty,
      );
    }
  }

  /// The stored plan's Run again: `retry` drafts a fresh plan, which arrives
  /// in For your review — so this sheet closes. A refused retry stays here.
  Future<void> _rerun() async {
    setState(() => _rerunning = true);
    try {
      await widget.stored!.rerun();
      if (mounted) Navigator.of(context).pop();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      // Not swallowed: no envelope came back; the sentence is rendered above.
      if (mounted) setState(() => _error = 'That request could not be completed.');
    } finally {
      if (mounted) setState(() => _rerunning = false);
    }
  }

  /// A 409 from execute (the server's sentence): the plan can no longer run —
  /// expired, already executed, or (4.92.0, ADR-126 §12) the document changed
  /// after the plan was made, and the backend wrote it `failed`. Nothing was
  /// moved. The way on is a fresh analysis, offered beside the sentence, and
  /// the stale Reorganize button is disabled — it could only 409 again.
  String? _stale;

  void _reanalyze() {
    setState(() {
      _stale = null;
      _error = null;
      _plan = null;
      _choices.clear();
      _confirming = false;
    });
    _analyze();
  }

  void _analyze() {
    Api.instance.analyzeReorganization(widget.docId).then((p) {
      if (!mounted) return;
      setState(() => _seed(p));
    }).catchError((e) {
      if (mounted) {
        setState(() => _error = e is ApiException ? e.message : 'Analysis failed.');
      }
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  String _destKey(dynamic d) =>
      '${d['kind']}:${d['folder_id'] ?? d['document_id']}';
  String _destLabel(dynamic d) => destinationLabel(d as Map);
  String _pct(dynamic x) => '${(((x ?? 0) as num) * 100).round()}%';

  List<Map<String, dynamic>> get _ops {
    final plan = _plan;
    if (plan == null) return [];
    final out = <Map<String, dynamic>>[];
    for (final s in (plan['sections'] as List? ?? [])) {
      final c = _choices[s['section_id']];
      if (c == null || !c.include || c.destKey == null) continue;
      final dest = (s['destinations'] as List).firstWhere(
          (d) => _destKey(d) == c.destKey,
          orElse: () => null);
      if (dest == null) continue;
      out.add({
        'section_id': s['section_id'],
        'destination': dest,
        'mode': c.mode ?? _defaultMode,
      });
    }
    return out;
  }

  bool get _hasSplit => _ops.any((o) => o['mode'] == 'split');

  Future<void> _execute() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _confirming = false;
    });
    try {
      final stored = widget.stored;
      final res = stored != null
          ? ((await stored.apply(_ops))['plan'] as Map).cast<String, dynamic>()
          : await Api.instance.executeReorganization(_plan!['plan_id'], _ops);
      final planId = res['plan_id'] as String;
      setState(() => _live = {'status': res['status']});
      _sub = FirestoreService.instance.subscribeReorgPlan(planId).listen((p) {
        if (!mounted) return;
        setState(() => _live = p ?? _live);
        if (p?['status'] == 'done') widget.onExecuted();
      }, onError: (e) {
        // INV-24 (ADR-071): without this the sheet sits on "executing" forever
        // for a plan that may well have finished. The stream is the ONLY thing
        // that ever moves `_live` off the execute response.
        if (!mounted) return;
        setState(() => _error =
            e is ApiException ? e.message : 'The plan could not be followed.');
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        if (e.statusCode == 409) {
          _stale = e.message;
        } else {
          _error = e.message;
        }
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'Reorganize failed.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ui = ReaderUi(context);
    return Dialog(
      backgroundColor: ui.dark ? ui.card : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: AppRadius.xlR),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 640),
        child: Padding(
          padding: const EdgeInsets.all(24),
          // scroll-secondary: a dialog over the reader, not the screen's scroll
          child: SingleChildScrollView(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  ui.eyebrow('Reorganize this document'),
                  const SizedBox(height: 12),
                  if (widget.stored?.title case final title?) _source(title),
                  if (_error != null) KitFailureInline(_error!),
                  if (_stale != null) ...[
                    KitFailureInline(_stale!),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      // §6.1 controls, held at the token (F-103): web's
                      // `.proc-retry`. Material's FilledButton drew a held
                      // control in its own disabled grey.
                      child: widget.stored != null
                          ? KitButton.primary('Run again', onPressed: _rerun)
                          : KitButton.primary('Analyze again',
                              onPressed: _reanalyze),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (_plan == null && _error == null)
                    ui.note('Reading the document and drafting a plan…'),
                  if (_live != null)
                    _liveView(ui)
                  else if (_plan != null)
                    _planView(ui),
                ]),
          ),
        ),
      ),
    );
  }

  /// `.ro-src`: the document's title (serif 17/500 at `--fg`) and Open
  /// source beside it, wrapping under it when the line is short; 14 above
  /// the plan.
  Widget _source(String title) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Wrap(
          spacing: 14,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(title,
                style: KitText.title(context,
                    fontSize: 17, weight: FontWeight.w500)),
            KitOpenSource(
              key: const ValueKey('reorg-open-source'),
              docId: widget.docId,
              from: '/review',
              held: _busy || _rerunning,
            ),
          ],
        ),
      );

  Widget _liveView(ReaderUi ui) {
    final status = _live?['status'];
    final failed = status == 'failed';
    final msg = status == 'executing'
        ? 'Reorganizing… sections are being routed to their destinations.'
        // "New documents are in your library" was a claim about every
        // operation; each one's own outcome is listed below instead.
        : status == 'done'
            ? 'Done. A snapshot of the original was kept.'
            : 'Nothing below the snapshot point was lost.';
    // A failed plan's sentence is the worker's, verbatim, as §14's failure
    // line under the note (web ReorganizeSheet). It was spliced into
    // "Failed: {error}. Nothing below…", and the worker's sentence ends in
    // its own full stop (lane organizer's FOUND 6).
    final error = _live?['error'];
    final failure = error is String && error.isNotEmpty
        ? error
        : 'The reorganization did not complete.';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // Once the subscription has failed, `_live` is frozen at whatever it
        // last saw: the progress sentence would be a claim this sheet can no
        // longer back. The failure above it is the only thing it still knows.
        if (_error == null) ui.note(msg),
        if (_error == null && failed)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: KitFailureInline(failure),
          ),
        // Per operation, what LANDED (4.92.0, ADR-126 §6/§10):
        // `executed_operations` is written in the batch that performs each
        // one and kept on failure, and `created_without_artifact` says a
        // document was made with no file at the provider, and why.
        if (_error == null)
          for (final op in (_live?['executed_operations'] as List? ?? const []))
            if (op is Map)
              ui.note('• ${operationOutcome(op, _plan?['sections'] as List? ?? const [])}'),
        if (_error == null) const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerRight,
          child: KitButton.primary('Close',
              onPressed: () => Navigator.of(context).pop()),
        ),
      ]),
    );
  }

  Widget _planView(ReaderUi ui) {
    final sections = _plan!['sections'] as List? ?? [];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ui.note(
          'Each section can be split (moved out of this document — a snapshot is kept) or copied (this document stays intact).'),
      const SizedBox(height: 12),
      ...sections.map((s) => _sectionRow(ui, s)),
      const SizedBox(height: 16),
      if (_confirming)
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: ui.surface,
            borderRadius: AppRadius.mdR,
            border: Border.all(color: ui.primary.withValues(alpha: 0.5)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              'Split removes those sections from this document. A snapshot of the original is kept, but the document itself will change. Continue?',
              style: KitText.ui(context, color: ui.criticalText),
            ),
            const SizedBox(height: 12),
            Row(children: [
              KitButton.danger('Yes, reorganize', onPressed: _execute),
              const SizedBox(width: 8),
              KitButton.ghost('Go back',
                  onPressed: () => setState(() => _confirming = false)),
            ]),
          ]),
        )
      else
        Row(children: [
          // web `.btn-secondary`; held at the token while nothing is chosen
          // or the plan is stale.
          KitButton.secondary(
            'Reorganize ${_ops.length} section${_ops.length == 1 ? '' : 's'}',
            onPressed: _ops.isEmpty || _stale != null
                ? null
                : () => _hasSplit
                    ? setState(() => _confirming = true)
                    : _execute(),
          ),
          const SizedBox(width: 8),
          KitButton.ghost('Cancel',
              onPressed: () => Navigator.of(context).pop()),
        ]),
    ]);
  }

  Widget _sectionRow(ReaderUi ui, dynamic s) {
    final c = _choices[s['section_id']]!;
    final dests = s['destinations'] as List? ?? [];
    final mode = c.mode ?? _defaultMode;
    final chunkCount = (s['chunk_ids'] as List? ?? []).length;
    return Opacity(
      opacity: c.include ? 1 : 0.5,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: AppRadius.mdR,
          border: Border.all(color: ui.border),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Checkbox(
              value: c.include,
              onChanged: (v) => setState(() => c.include = v ?? false),
              activeColor: ui.primary,
            ),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s['title'] ?? 'Section',
                        style: KitText.label(context,
                            weight: FontWeight.w600, color: ui.fg)),
                    Text('${s['summary'] ?? ''} · $chunkCount passage${chunkCount == 1 ? '' : 's'}',
                        style:
                            KitText.small(context, color: ui.muted)),
                  ]),
            ),
          ]),
          if (c.include && dests.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 30, top: 8),
              child: Wrap(
                spacing: 10,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  DropdownButton<String>(
                    value: c.destKey,
                    underline: const SizedBox.shrink(),
                    style: KitText.ui(context, color: ui.fg),
                    dropdownColor: ui.card,
                    items: dests
                        .map<DropdownMenuItem<String>>((d) => DropdownMenuItem(
                              value: _destKey(d),
                              child: Text(
                                  '${d['kind'] == 'folder' ? '📁 ' : '📄 '}${_destLabel(d)} · ${_pct(d['confidence'])}'),
                            ))
                        .toList(),
                    onChanged: (v) => setState(() => c.destKey = v),
                  ),
                  _modeToggle(ui, c, mode),
                ],
              ),
            ),
        ]),
      ),
    );
  }

  Widget _modeToggle(ReaderUi ui, _Choice c, String mode) {
    Widget seg(String label, String value) {
      final on = mode == value;
      return GestureDetector(
        onTap: () => setState(() => c.mode = value),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          color: on ? ui.primary : Colors.transparent,
          child: Text(label,
              style: KitText.small(context, color: on ? ui.accentFg : ui.muted)),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        borderRadius: AppRadius.controlR(24),
        border: Border.all(color: ui.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        seg('Split', 'split'),
        seg('Copy', 'copy'),
      ]),
    );
  }
}
