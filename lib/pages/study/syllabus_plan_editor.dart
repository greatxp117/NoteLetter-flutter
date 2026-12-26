/// The syllabus plan editor (`screens/study.md` §Syllabus; web
/// `pages/study/SyllabusPlanEditor.jsx`). From 4.103.0 (ADR-136) the read runs
/// in the background and this editor opens over the stored proposal from For
/// your review: edits live here until **Apply this plan**, which hands the
/// edited `units` and `assessments` to [onApply] — the stored proposal is never
/// rewritten.
library;

import 'package:flutter/material.dart';

import '../../widgets/kit/kit.dart';

class SyllabusPlanEditor extends StatefulWidget {
  /// The `syllabus_plan` task's `result`: `{units, assessments, skipped, notes}`.
  final Map<String, dynamic> proposal;
  final bool busy;
  final void Function(List<Map<String, dynamic>> units,
      List<Map<String, dynamic>> assessments) onApply;
  final VoidCallback onDiscard;
  final String discardLabel;

  const SyllabusPlanEditor({
    super.key,
    required this.proposal,
    required this.onApply,
    required this.onDiscard,
    this.busy = false,
    this.discardLabel = 'Discard',
  });

  @override
  State<SyllabusPlanEditor> createState() => _SyllabusPlanEditorState();
}

class _Unit {
  final TextEditingController topic;
  String? startsOn;
  _Unit(String t, this.startsOn) : topic = TextEditingController(text: t);
}

class _Assessment {
  final TextEditingController title;
  String? on;
  String kind;
  bool cumulative;
  _Assessment(String t, this.on, this.kind, this.cumulative)
      : title = TextEditingController(text: t);
}

class _SyllabusPlanEditorState extends State<SyllabusPlanEditor> {
  late final List<_Unit> _units = [
    for (final u in (widget.proposal['units'] as List?) ?? const [])
      if (u is Map) _Unit('${u['topic'] ?? ''}', u['startsOn'] as String?),
  ];
  late final List<_Assessment> _tests = [
    for (final a in (widget.proposal['assessments'] as List?) ?? const [])
      if (a is Map)
        _Assessment('${a['title'] ?? ''}', a['on'] as String?,
            (a['assessmentKind'] as String?) ?? 'exam', a['cumulative'] == true),
  ];
  late final List<Map> _skipped = [
    for (final s in (widget.proposal['skipped'] as List?) ?? const [])
      if (s is Map) s,
  ];

  @override
  void dispose() {
    for (final u in _units) {
      u.topic.dispose();
    }
    for (final a in _tests) {
      a.title.dispose();
    }
    super.dispose();
  }

  static String _iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// What Apply would send, and what it would leave out — said before it is
  /// pressed (web `pending`).
  ({
    List<Map<String, dynamic>> units,
    List<Map<String, dynamic>> assessments,
    List<String> leftOut
  }) get _pending {
    final units = [
      for (final u in _units)
        if (u.topic.text.trim().isNotEmpty)
          {'topic': u.topic.text.trim(), 'startsOn': u.startsOn},
    ];
    final assessments = <Map<String, dynamic>>[];
    final leftOut = <String>[];
    for (final a in _tests) {
      final title = a.title.text.trim();
      if (title.isEmpty || a.on == null) {
        leftOut.add(title.isEmpty ? 'An assessment' : title);
      } else {
        assessments.add({
          'title': title,
          'on': a.on,
          'assessmentKind': a.kind,
          'cumulative': a.cumulative,
        });
      }
    }
    return (units: units, assessments: assessments, leftOut: leftOut);
  }

  /// Web's `.st-card` (F-235): the editor is one card — the sentence, the
  /// topics as `.st-plan-row`s of sunken UI-sans fields with the date beside
  /// (under, on a phone) and the bordered remove, the add row, the
  /// assessments, the fine print, and Apply — not KitTextField's mono data
  /// face laid on the sheet with a text-button date.
  @override
  Widget build(BuildContext context) {
    final notes = (widget.proposal['notes'] as String?) ?? '';
    final pending = _pending;
    final busy = widget.busy;

    Widget field(TextEditingController c, String placeholder) => KitTextField(
        controller: c,
        placeholder: placeholder,
        enabled: !busy,
        sunken: true,
        face: KitFieldFace.ui,
        wraps: true,
        onChanged: (_) => setState(() {}));

    return KitCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // `.st-sec-p`, `margin: 0 0 10px`.
          KitFormLede(
              'Here’s what the syllabus says. Nothing takes effect until you '
              'apply it — edit anything that was read wrong.'
              '${notes.isEmpty ? '' : ' The reader’s note: “$notes”.'}',
              tight: true),
          const SizedBox(height: 2),
          if (_units.isEmpty)
            const KitFineNote(
                'Nothing usable could be read from this document — add topics '
                'by hand, or pick another document.'),
          for (var i = 0; i < _units.length; i++)
            KitStudyPlanRow(
              key: ValueKey('syl-unit-$i'),
              number: '${i + 1}',
              ruled: i > 0,
              name: field(_units[i].topic, 'Topic'),
              fields: [
                KitDateField(
                    value: _units[i].startsOn,
                    semanticsLabel: 'Starts on',
                    onChanged: busy
                        ? null
                        : (v) => setState(() => _units[i].startsOn = v)),
              ],
              remove: KitRowIconButton(Icons.close,
                  label: 'Remove topic',
                  onPressed: busy
                      ? null
                      : () => setState(() => _units.removeAt(i).topic.dispose())),
            ),
          // `.st-form-foot`, `borderTop: 0, paddingTop: 6, marginTop: 4`.
          KitFormFoot(bare: true, top: 10, leading: [
            KitButton.ghost('Topic',
                icon: Icons.add,
                onPressed: busy
                    ? null
                    : () => setState(() => _units.add(_Unit('', null)))),
            KitButton.ghost('Assessment',
                icon: Icons.add,
                onPressed: busy
                    ? null
                    : () => setState(() => _tests.add(_Assessment(
                        'Exam', _iso(DateTime.now()), 'exam', false)))),
          ]),
          if (_tests.isEmpty)
            const KitFineNote(
                'No dated assessments were read from this syllabus. If it has '
                'any, add them — a test is what marks the end of a unit and '
                'pulls its material forward in the week before.',
                top: 2),
          for (var i = 0; i < _tests.length; i++)
            KitStudyPlanRow(
              key: ValueKey('syl-test-$i'),
              number: '✳',
              ruled: i > 0,
              inline: 2,
              name: field(_tests[i].title, 'Assessment'),
              fields: [
                KitDateField(
                    value: _tests[i].on,
                    semanticsLabel: 'On',
                    onChanged: busy
                        ? null
                        : (v) => setState(() => _tests[i].on = v)),
                KitInlineSelect<String>(
                  sunken: true,
                  value: _tests[i].kind,
                  groups: const [(null, ['exam', 'paper'])],
                  label: (k) =>
                      k == 'paper' ? 'A paper I hand in' : 'A test I sit',
                  onChanged: busy
                      ? null
                      : (k) => setState(() => _tests[i].kind = k),
                ),
                if (_tests[i].kind == 'exam')
                  KitFieldCheck(
                    value: _tests[i].cumulative,
                    label: 'covers everything so far',
                    onChanged: busy
                        ? null
                        : (v) => setState(() => _tests[i].cumulative = v),
                  ),
              ],
              remove: KitRowIconButton(Icons.close,
                  label: 'Remove assessment',
                  onPressed: busy
                      ? null
                      : () => setState(() => _tests.removeAt(i).title.dispose())),
            ),
          const KitFineNote(
              'Only a test you sit ends a unit — handing in a paper doesn’t '
              'mean you’ve moved past the material, so papers are kept for '
              'reference and do nothing else.',
              top: 8),
          // skipped[] reports rows understood and deliberately NOT used —
          // never collapsed away, and worded as a decision the reader may
          // reverse.
          if (_skipped.isNotEmpty) ...[
            const KitFineNote(
                'Left out of the plan — add anything back that shouldn’t '
                'have been:',
                top: 10,
                bottom: 4),
            for (final s in _skipped)
              KitFineEntry(
                  '${s['label'] ?? ''}',
                  '${s['on'] != null ? ' · ${s['on']}' : ''} — '
                      '${skipReasonCopy(s['reason'] as String?)}'),
          ],
          if (pending.leftOut.isNotEmpty) ...[
            const KitFineNote('Applying now would leave this out:',
                top: 10, bottom: 4),
            for (final l in pending.leftOut)
              KitFineEntry(l, ' — it needs both a name and a date.'),
          ],
          // `.st-form-foot`, `borderTop: 0, paddingTop: 8` under its own 32.
          KitFormFoot(bare: true, top: 40, leading: [
            KitButton.primary(busy ? 'Applying' : 'Apply this plan',
                busy: busy,
                onPressed: busy || pending.units.isEmpty
                    ? null
                    : () => widget.onApply(pending.units, pending.assessments)),
            KitButton.ghost(widget.discardLabel,
                onPressed: busy ? null : widget.onDiscard),
          ]),
        ],
      ),
    );
  }
}

/// What the syllabus parse understood and deliberately did NOT use, in words
/// (2.37.0, ADR-037) — web `skipReasonCopy` (`pages/study/schedule.js`), copy
/// for copy. The `reason` vocabulary is OPEN: an unknown value still renders
/// its label and date, with the generic "left out".
///
/// Until 4.112.0 every row here was this client's own paraphrase ("not a
/// teaching week" where `screens/study.md` quotes "a week that teaches
/// nothing"), and `assessment` (ADR-149) fell to the generic line.
String skipReasonCopy(String? reason) => switch (reason) {
      'non_teaching' => 'a week that teaches nothing',
      'exam_unit_unmatched' =>
        'this exam named a topic that isn’t in the plan',
      'exam_no_units' => 'none of the topics this exam covers matched the plan',
      'over_cap' => 'the plan was already full — add it by hand if you need it',
      // 4.112.0 (ADR-149): a unit whose topic names a sitting is dropped from
      // the units; the assessment itself is kept, which is where the reader
      // finds it.
      'assessment' => 'an exam or quiz, not a week of material — it is with '
          'the assessments when the syllabus dates it',
      _ => 'left out',
    };
