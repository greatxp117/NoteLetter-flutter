// screens/review.md §Proposals (4.103.0, ADR-136): the syllabus plan editor
// and the reorganize sheet over a stored proposal. The editor sends the
// reader's EDITED plan (camelCase, as the decision is closed to) and drops what
// cannot be applied with a sentence; the reorganize sheet reads nothing, applies
// the operations through the seam, and answers a 409 STALE with Run again —
// `retry` — which closes the sheet.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/pages/reader/reorganize_sheet.dart';
import 'package:flutter_app/pages/study/syllabus_plan_editor.dart';
import 'package:flutter_app/services/api_service.dart';
import 'package:flutter_app/services/firestore_service.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit.dart' show KitFailureInline;

import '../contract/sources_harness.dart' show SourcesStubService;

/// The plan's record as the sheet's subscription last delivered it.
class _PlanFailed extends SourcesStubService {
  _PlanFailed(this.error);
  final String? error;

  @override
  Stream<Map<String, dynamic>?> subscribeReorgPlan(String planId) =>
      Stream.value({
        'plan_id': planId,
        'status': 'failed',
        'error': ?error,
      });
}

const _proposal = {
  'units': [
    {'topic': 'Espresso extraction basics', 'startsOn': '2026-01-05'},
    {'topic': 'Sourdough hydration', 'startsOn': null},
  ],
  'assessments': [
    {'title': 'Midterm', 'on': '2026-02-01', 'assessmentKind': 'exam', 'cumulative': false},
    {'title': 'Reflection paper', 'on': '2026-03-01', 'assessmentKind': 'paper', 'cumulative': false},
  ],
  'skipped': [
    {'label': 'Thanksgiving', 'on': '2026-01-15', 'reason': 'non_teaching'},
  ],
  'notes': '',
};

void main() {
  group('syllabus plan editor', () {
    Future<List<List<List<Map<String, dynamic>>>>> mount(WidgetTester tester,
        {Map<String, dynamic> proposal = _proposal}) async {
      tester.view.physicalSize = const Size(1000, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final sent = <List<List<Map<String, dynamic>>>>[];
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: SingleChildScrollView(
            child: SyllabusPlanEditor(
              proposal: proposal,
              onApply: (u, a) => sent.add([u, a]),
              onDiscard: () {},
              discardLabel: 'Not now',
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      return sent;
    }

    testWidgets('seeds from the stored result and applies the edited plan',
        (tester) async {
      final sent = await mount(tester);
      // The date as the reference's field writes it (F-235: `<input
      // type="date">`, en-US), read from `startsOn` in camelCase.
      expect(find.text('01/05/2026'), findsOneWidget, reason: 'startsOn read in camelCase');
      expect(find.text('mm/dd/yyyy'), findsOneWidget,
          reason: 'a topic with no date says so in the field');
      expect(find.text('A paper I hand in'), findsOneWidget);
      expect(find.textContaining('Thanksgiving · 2026-01-15 — a week that teaches nothing'),
          findsOneWidget);
      await tester.enterText(find.byType(TextField).at(1), '  ');
      await tester.pump();
      await tester.tap(find.text('Apply this plan'));
      await tester.pump();
      expect(sent.single[0], [
        {'topic': 'Espresso extraction basics', 'startsOn': '2026-01-05'},
      ], reason: 'an emptied topic is not sent');
      expect(sent.single[1], [
        {'title': 'Midterm', 'on': '2026-02-01', 'assessmentKind': 'exam', 'cumulative': false},
        {'title': 'Reflection paper', 'on': '2026-03-01', 'assessmentKind': 'paper', 'cumulative': false},
      ]);
    });

    testWidgets('nothing read: the sentence, and Apply waits for a topic',
        (tester) async {
      final sent = await mount(tester,
          proposal: const {'units': [], 'assessments': [], 'skipped': [], 'notes': 'A photograph.'});
      expect(find.textContaining('Nothing usable could be read'), findsOneWidget);
      expect(find.textContaining('A photograph.'), findsOneWidget);
      await tester.tap(find.text('Apply this plan'));
      await tester.pump();
      expect(sent, isEmpty);
    });
  });

  group('reorganize sheet from a stored plan', () {
    const plan = {
      'plan_id': 'p1',
      'document_id': 'd1',
      'status': 'draft',
      'sections': [
        {
          'section_id': 's1',
          'title': 'Kitchen notes',
          'summary': '',
          'destinations': [
            {'kind': 'document', 'document_id': 'd2', 'title': 'Kitchen', 'score': 0.9},
          ],
        },
      ],
    };

    // Lane organizer's FOUND 6 (2026-11-11): the failed-plan line read
    // "Failed: {error}. Nothing below…", and the worker's error is a sentence
    // that ends in its own full stop — "…not saved.. Nothing below". Web
    // (ReorganizeSheet.jsx) says the note, then the worker's sentence as §14's
    // failure line, verbatim, or "The reorganization did not complete."
    for (final (error, line) in [
      (
        'The file “Kitchen.md” was written, but its document was not saved.',
        'The file “Kitchen.md” was written, but its document was not saved.',
      ),
      (null, 'The reorganization did not complete.'),
    ]) {
      testWidgets('a failed plan: the note, then the worker\'s sentence as its '
          'failure line (${error == null ? 'none' : 'a sentence'})',
          (tester) async {
        FirestoreService.instance = _PlanFailed(error);
        addTearDown(FirestoreService.resetInstance);
        tester.view.physicalSize = const Size(1000, 1400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        late BuildContext host;
        await tester.pumpWidget(MaterialApp(
          theme: AppTheme.light,
          home: Builder(builder: (c) {
            host = c;
            return const Scaffold();
          }),
        ));
        ReorganizeSheet.show(host, 'd1', () {},
            stored: StoredReorg(
              result:
                  (jsonDecode(jsonEncode(plan)) as Map).cast<String, dynamic>(),
              apply: (ops) async => {
                'plan': {'plan_id': 'p1', 'status': 'executing'},
              },
              rerun: () async {},
            ));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Reorganize 1 section'));
        await tester.pumpAndSettle();
        if (find.text('Yes, reorganize').evaluate().isNotEmpty) {
          await tester.tap(find.text('Yes, reorganize'));
          await tester.pumpAndSettle();
        }
        expect(find.text('Nothing below the snapshot point was lost.'),
            findsOneWidget);
        expect(find.widgetWithText(KitFailureInline, line), findsOneWidget);
        expect(find.textContaining('..'), findsNothing,
            reason: 'no sentence ends in two full stops');
        expect(find.textContaining('Failed:'), findsNothing);
      });
    }

    testWidgets('a 409 STALE offers Run again, which retries and closes',
        (tester) async {
      FirestoreService.instance = SourcesStubService();
      addTearDown(FirestoreService.resetInstance);
      tester.view.physicalSize = const Size(1000, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final applied = <List<Map<String, dynamic>>>[];
      var reran = 0;
      late BuildContext host;
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Builder(builder: (c) {
          host = c;
          return const Scaffold();
        }),
      ));
      ReorganizeSheet.show(host, 'd1', () {},
          stored: StoredReorg(
            // As Firestore delivers it: untyped lists, never a const literal's.
            result: (jsonDecode(jsonEncode(plan)) as Map).cast<String, dynamic>(),
            apply: (ops) async {
              applied.add(ops);
              throw const ApiException(409,
                  'This document changed after the plan was made — analyze it again.',
                  errorCode: 'STALE');
            },
            rerun: () async => reran++,
          ));
      await tester.pumpAndSettle();
      expect(find.textContaining('Reading the document'), findsNothing,
          reason: 'a stored plan reads nothing');
      await tester.tap(find.text('Reorganize 1 section'));
      await tester.pumpAndSettle();
      if (find.text('Yes, reorganize').evaluate().isNotEmpty) {
        await tester.tap(find.text('Yes, reorganize'));
        await tester.pumpAndSettle();
      }
      expect(applied.single.single['section_id'], 's1');
      expect(find.textContaining('analyze it again'), findsOneWidget);
      await tester.tap(find.text('Run again'));
      await tester.pumpAndSettle();
      expect(reran, 1);
      expect(find.text('Run again'), findsNothing, reason: 'the sheet closed');
    });
  });
}
