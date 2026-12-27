import 'dart:async';
import 'package:flutter/material.dart';
import '../../services/api.dart';
import '../../services/api_service.dart';
import '../../services/firestore_service.dart';
import 'reader_ui.dart';
import 'supersession_confirm.dart' show SupersessionBody;
import '../sources/cloud_sync_copy.dart'
    show operationOutcome, destinationLabel;
import '../../theme/app_radius.dart';
import '../../widgets/kit/kit_controls.dart';
import '../../widgets/kit/kit_d_parts.dart' show KitD, KitSlideOption, KitSlideSwitch;
import '../../widgets/kit/kit_failure.dart';
import '../../widgets/kit/kit_headers.dart' show SectionHeader;
import '../../widgets/kit/kit_overlay.dart' show KitScrimPanel;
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

  /// Over §15's scrim — tinted and blurred, as web's `.qs-backdrop` — in
  /// web's own panel ([KitScrimPanel], F-235). [navigator] as
  /// `KitOverlaySheet.show`'s: the stack a pushed Reader lands on, so its
  /// Open source opens ABOVE the sheet. Null, the root's.
  static Future<void> show(
      BuildContext context, String docId, VoidCallback onExecuted,
      {StoredReorg? stored, NavigatorState? navigator}) {
    return KitScrimPanel.show(
      context,
      navigator: navigator,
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
    // Web's panel: `--surface` (it was `Colors.white` in light, a second
    // spelling of the ground), `--r-xl`, padding 24, 680 by 80% of the
    // screen, scrolling whole.
    return KitScrimPanel(
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            // `.lib-section-h` (`margin: 32px 0 14px`) around the eyebrow.
            const SectionHeader('Reorganize this document'),
            if (widget.stored?.title case final title?) _source(title),
            // Of two margins that meet the larger is kept, as in a browser:
            // the 14 over each of these is the title's.
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: KitFailureInline(_error!),
              ),
            if (_stale != null) ...[
              KitFailureInline(_stale!),
              // §6.1 controls, held at the token (F-103): web's `.proc-retry`.
              _action(widget.stored != null
                  ? KitButton.primary('Run again', onPressed: _rerun)
                  : KitButton.primary('Analyze again', onPressed: _reanalyze)),
              const SizedBox(height: 12),
            ],
            if (_plan == null && _error == null)
              const KitProcNote('Reading the document and drafting a plan…',
                  padding: EdgeInsets.only(bottom: 13)),
            if (_live != null)
              _liveView()
            else if (_plan != null)
              _planView(ui),
          ]),
    );
  }

  /// `.ro-src`: the document's title (serif `name` 17 at `--fg`) and Open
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
                style: KitText.title(context, role: SerifRole.name, fontSize: 17)
                    .copyWith(height: 24 / 17)),
            KitOpenSource(
              key: const ValueKey('reorg-open-source'),
              docId: widget.docId,
              from: '/review',
              held: _busy || _rerunning,
            ),
          ],
        ),
      );

  /// `.proc-error-actions` with one button in it: at the trailing edge on a
  /// phone (web's 720 rule), at the start of the line wider.
  Widget _action(KitButton button) => Align(
        alignment: KitD.phone(context)
            ? Alignment.centerRight
            : Alignment.centerLeft,
        child: button,
      );

  Widget _liveView() {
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
    // Per operation, what LANDED (4.92.0, ADR-126 §6/§10):
    // `executed_operations` is written in the batch that performs each one and
    // kept on failure, and `created_without_artifact` says a document was made
    // with no file at the provider, and why.
    final landed = [
      if (_error == null)
        for (final op in (_live?['executed_operations'] as List? ?? const []))
          if (op is Map)
            operationOutcome(op, _plan?['sections'] as List? ?? const []),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // Once the subscription has failed, `_live` is frozen at whatever it
        // last saw: the progress sentence would be a claim this sheet can no
        // longer back. The failure above it is the only thing it still knows.
        if (_error == null)
          KitProcNote(msg, padding: const EdgeInsets.symmetric(vertical: 13)),
        if (_error == null && failed) KitFailureInline(failure),
        for (final (i, line) in landed.indexed)
          KitProcNote('• $line',
              padding: EdgeInsets.only(top: i == 0 && failed ? 8 : 0)),
        _action(KitButton.primary('Close',
            onPressed: () => Navigator.of(context).pop())),
      ]),
    );
  }

  /// The plan, as web's (F-235): the note with *split* and *copied* in
  /// bold, then one `.proc-row` card per section — its checkbox, the serif
  /// title over the summary line and, while chosen, the destination
  /// select and §34's Split · Copy switch beneath — 10 apart, then the
  /// actions 16 under.
  Widget _planView(ReaderUi ui) {
    final sections = _plan!['sections'] as List? ?? [];
    // `.proc-error-actions`: 6 apart; on a phone they wrap to the trailing
    // edge (web's 720 rule), wider they start the line.
    final actionsAt = KitD.phone(context) ? WrapAlignment.end : WrapAlignment.start;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // `.proc-note`, `margin: 6px 0 14px`; the list's own 12 collapses
      // into the 14 above it.
      const KitProcNoteMarked(
          'Each section can be *split* (moved out of this document — a '
          'snapshot is kept) or *copied* (this document stays intact).',
          padding: EdgeInsets.only(bottom: 14)),
      for (var i = 0; i < sections.length; i++) ...[
        if (i > 0) const SizedBox(height: 10),
        _sectionRow(sections[i]),
      ],
      const SizedBox(height: 16),
      if (_confirming)
        // §18's recorded ARMING variant (reader.md §Reorganize action), as
        // web draws it: in the flow, on --surface-raised inside a
        // --border-strong edge, the consequence in `.confirm-body`'s muted
        // sans 14/1.55. A consequence is not a failure (§14: not everything
        // red is one), so the danger control is the only red here (F-236).
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: ui.surface,
            borderRadius: AppRadius.mdR,
            border: Border.all(color: ui.tokens.borderStrong),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              'Split removes those sections from this document. A snapshot of the original is kept, but the document itself will change. Continue?',
              style: SupersessionBody.type(context),
            ),
            const SizedBox(height: 12),
            // `.proc-error-actions`, as the unarmed pair below: a Row here
            // overflowed a phone's panel by 100 (F-236's test found it).
            Wrap(spacing: 6, runSpacing: 6, alignment: actionsAt, children: [
              KitButton.danger('Yes, reorganize', onPressed: _execute),
              KitButton.ghost('Go back',
                  onPressed: () => setState(() => _confirming = false)),
            ]),
          ]),
        )
      else
        Wrap(spacing: 6, runSpacing: 6, alignment: actionsAt, children: [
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
          KitButton.ghost('Cancel',
              onPressed: () => Navigator.of(context).pop()),
        ]),
    ]);
  }

  /// One section: `.proc-row` ([KitProcChoiceRow]). The destination is a
  /// select at its own width whose options are grouped Folders · Documents
  /// (web's `<optgroup>`; the 📁/📄 in each option are gone), and the mode is
  /// §34's switch — a local choice, so it moves at once.
  Widget _sectionRow(dynamic s) {
    final c = _choices[s['section_id']]!;
    final dests = s['destinations'] as List? ?? [];
    final mode = c.mode ?? _defaultMode;
    final chunkCount = (s['chunk_ids'] as List? ?? []).length;
    final title = (s['title'] as String?) ?? 'Section';
    final byKey = {for (final d in dests) _destKey(d): d};
    return KitProcChoiceRow(
      value: c.include,
      onChanged: (v) => setState(() => c.include = v),
      title: title,
      checkLabel: 'Include $title',
      subtitle:
          '${s['summary'] ?? ''} · $chunkCount passage${chunkCount == 1 ? '' : 's'}',
      controls: [
        if (c.include && dests.isNotEmpty && c.destKey != null) ...[
          KitInlineSelect<String>(
            value: c.destKey!,
            semanticsLabel: 'Destination',
            groups: [
              for (final (kind, label) in const [
                ('folder', 'Folders'),
                ('document', 'Documents'),
              ])
                if (dests.any((d) => (d['kind'] == 'folder') == (kind == 'folder')))
                  (
                    label,
                    [
                      for (final d in dests)
                        if ((d['kind'] == 'folder') == (kind == 'folder'))
                          _destKey(d),
                    ],
                  ),
            ],
            label: (k) =>
                '${_destLabel(byKey[k])} · ${_pct(byKey[k]?['confidence'])}',
            onChanged: (v) => setState(() => c.destKey = v),
          ),
          KitSlideSwitch<String>(
            label: 'Mode',
            value: mode,
            options: const [
              KitSlideOption('split', 'Split'),
              KitSlideOption('copy', 'Copy'),
            ],
            onChanged: (m) => setState(() => c.mode = m),
          ),
        ],
      ],
    );
  }
}
