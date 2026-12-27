// features/proposal-open-source.md (UI-only at 5.110.0; QUEUE F-228): every
// source a proposal's review names opens from it — Open source, the kit's
// quiet action with the book as a §6.4.3 link — and the way back lands on the
// same review as the reader left it. Flutter holds nothing: the Reader is
// PUSHED onto the stack that holds the sheet (the spec's *A native client*),
// so Back pops to the sheet with its checks intact. Mirrors web
// tests/contract/proposal-open-source.test.js: each review draws Open source
// with its source's address and holds it while its own write is out.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:flutter_app/models/background_task.dart';
import 'package:flutter_app/models/tag.dart';
import 'package:flutter_app/pages/review/task_review.dart';
import 'package:flutter_app/pages/tags/reshelve_sheet.dart';
import 'package:flutter_app/pages/tags/shelf_sheet.dart';
import 'package:flutter_app/services/firestore_service.dart';
import 'package:flutter_app/theme/app_spacing.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit.dart';

import '../contract/sources_harness.dart' show SourcesStubService;

StoredBackfill _backfill(
        [Future<Map<String, dynamic>> Function(List<String>)? apply]) =>
    StoredBackfill(
      key: 'tsk:1',
      result: {
        'scanned': 9,
        'candidates': [
          {'documentId': 'd1', 'title': 'Pasta Fundamentals', 'reason': 'Pasta.'},
          {'documentId': 'd2', 'title': 'A field guide to rye', 'reason': 'Rye.'},
        ],
      },
      apply: apply ?? (_) async => const {'filed': 0, 'skipped': {}},
    );

/// The app's composition, in miniature: the support shell's navigator holds
/// the rail-and-pane shell (For your review inside it) and the Reader beside
/// it. `overlay_root_navigator_test.dart` holds the app's own table to this
/// shape.
GoRouter _router(GlobalKey<NavigatorState> shell,
        {required bool onShellStack}) =>
    GoRouter(
      initialLocation: '/review',
      routes: [
        ShellRoute(
          navigatorKey: shell,
          builder: (_, _, child) => child,
          routes: [
            ShellRoute(
              builder: (_, _, child) => Scaffold(body: child),
              routes: [
                GoRoute(
                  path: '/review',
                  builder: (context, _) => Center(
                    child: TextButton(
                      onPressed: () => showShelfSheet(
                        context,
                        canBackfill: true,
                        land: null,
                        navigator: onShellStack ? shell.currentState : null,
                        backfillFor: BackfillFor('t-1', 'Recipes',
                            stored: _backfill()),
                      ),
                      child: const Text('Review'),
                    ),
                  ),
                ),
              ],
            ),
            GoRoute(
              path: '/reader/:docId',
              builder: (context, state) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () => context.pop(),
                    child: Text('reader ${state.pathParameters['docId']} '
                        'from ${state.uri.queryParameters['from']}'),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );

bool _checked(WidgetTester tester, String id) => tester
    .widget<KitCheckRow>(find.byKey(ValueKey('backfill-row-$id'),
        skipOffstage: false))
    .value;

KitPassageAction _action(WidgetTester tester, String key) =>
    tester.widget<KitPassageAction>(find.descendant(
        of: find.byKey(ValueKey(key)),
        matching: find.byType(KitPassageAction)));

void main() {
  group('the way back', () {
    Future<GoRouter> open(WidgetTester tester, {required bool onShellStack}) async {
      tester.view.physicalSize = const Size(900, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final router = _router(GlobalKey<NavigatorState>(),
          onShellStack: onShellStack);
      await tester.pumpWidget(
          MaterialApp.router(theme: AppTheme.light, routerConfig: router));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Review'));
      await tester.pumpAndSettle();
      expect(find.byType(ShelfBackfillReview), findsOneWidget);
      return router;
    }

    testWidgets(
        'Open source pushes the Reader ABOVE the sheet, and Back returns to '
        'the same review with its checks as they were', (tester) async {
      final router = await open(tester, onShellStack: true);
      await tester.tap(find.byKey(const ValueKey('backfill-row-d1')));
      await tester.pumpAndSettle();
      expect(_checked(tester, 'd1'), isFalse);

      await tester.tap(find.byKey(const ValueKey('backfill-open-d2')));
      await tester.pumpAndSettle();
      expect(find.text('reader d2 from /review'), findsOneWidget,
          reason: 'the source page opens, naming For your review');
      expect(router.state.matchedLocation, '/reader/d2');
      expect(find.byType(ShelfBackfillReview), findsNothing,
          reason: 'the Reader is on top, not under the sheet');
      expect(find.byType(ShelfBackfillReview, skipOffstage: false),
          findsOneWidget,
          reason: 'the sheet is on the stack below the Reader, not closed');

      await tester.tap(find.text('reader d2 from /review'));
      await tester.pumpAndSettle();
      expect(router.state.matchedLocation, '/review');
      expect(find.byType(ShelfBackfillReview), findsOneWidget,
          reason: 'Back pops to the review');
      expect(_checked(tester, 'd1'), isFalse,
          reason: 'the unchecked source is still unchecked');
      expect(_checked(tester, 'd2'), isTrue);
      expect(find.text('File 1 source'), findsOneWidget);
    });

    testWidgets('why the stack: on the root navigator the Reader opens UNDER '
        'the sheet', (tester) async {
      final router = await open(tester, onShellStack: false);
      await tester.tap(find.byKey(const ValueKey('backfill-open-d2')));
      await tester.pumpAndSettle();
      expect(router.state.matchedLocation, '/reader/d2');
      expect(find.byType(ShelfBackfillReview), findsOneWidget,
          reason: 'the root sheet still covers the Reader it pushed');
    });
  });

  group('each review draws Open source with its source', () {
    Future<void> mount(WidgetTester tester, Widget child) async {
      tester.view.physicalSize = const Size(900, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ));
      await tester.pump();
    }

    testWidgets('backfill: on every candidate, beneath its reason, held while '
        'Filing', (tester) async {
      final pending = Completer<Map<String, dynamic>>();
      await mount(
          tester,
          ShelfBackfillReview(
            tagId: 't-1',
            title: 'Recipes',
            onDone: () {},
            onCancel: () {},
            stored: _backfill((_) => pending.future),
          ));
      for (final id in ['d1', 'd2']) {
        final link = tester.widget<KitSourceLink>(find.descendant(
            of: find.byKey(ValueKey('backfill-open-$id')),
            matching: find.byType(KitSourceLink)));
        expect(link.docId, id);
        expect(link.query, 'from=%2Freview');
        expect(_action(tester, 'backfill-open-$id').label, 'Open source');
        expect(_action(tester, 'backfill-open-$id').icon,
            KitPassageAction.openSource(onTap: () {}).icon,
            reason: 'the book, as Search and Ask');
        expect(_action(tester, 'backfill-open-$id').onTap, isNotNull);
      }
      // Beneath the reason, inside the row.
      expect(
          tester.getTopLeft(find.byKey(const ValueKey('backfill-open-d1'))).dy,
          greaterThan(tester.getBottomLeft(find.text('Pasta.')).dy));

      await tester.tap(find.text('File 2 sources'));
      await tester.pump();
      expect(_action(tester, 'backfill-open-d1').onTap, isNull,
          reason: 'held while the review\'s own write is out');
      final faded = tester.widget<Opacity>(find.descendant(
          of: find.byKey(const ValueKey('backfill-open-d1')),
          matching: find.byType(Opacity)));
      expect(faded.opacity, AppSpacing.heldOpacity);
      pending.complete(const {'filed': 2, 'skipped': {}});
      await tester.pump();
    });

    testWidgets('re-shelve: on every source row, held while Filing',
        (tester) async {
      final pending = Completer<Map<String, dynamic>>();
      await mount(
          tester,
          ShelfReshelveReview(
            title: 'Weeknight dinners',
            sources: const [
              ReshelveItem('d1', 'Pasta Fundamentals'),
              ReshelveItem('d3', 'A field guide to rye'),
            ],
            shelves: const [
              Tag(id: 't-r', userId: 'u', title: 'Recipes', color: 'brick-500'),
            ],
            onDone: () {},
            stored: StoredReshelve(
              key: 'tsk:2',
              result: const {
                'scanned': 2,
                'shelves': 1,
                'proposals': [
                  {'documentId': 'd1', 'tagId': 't-r', 'reason': 'Cooking.'},
                ],
              },
              unconsidered: 0,
              apply: (_) => pending.future,
            ),
          ));
      for (final id in ['d1', 'd3']) {
        final link = tester.widget<KitSourceLink>(find.descendant(
            of: find.byKey(ValueKey('reshelve-open-$id')),
            matching: find.byType(KitSourceLink)));
        expect(link.docId, id, reason: 'every captured source, placed or not');
        expect(_action(tester, 'reshelve-open-$id').onTap, isNotNull);
      }
      await tester.tap(find.text('File 1 source'));
      await tester.pump();
      expect(_action(tester, 'reshelve-open-d1').onTap, isNull);
      pending.complete(const {'filed': 1, 'skipped': {}});
      await tester.pump();
    });

    Future<BuildContext> host(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1000, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      late BuildContext ctx;
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Builder(builder: (c) {
          ctx = c;
          return const Scaffold();
        }),
      ));
      return ctx;
    }

    testWidgets('syllabus: at the end of the sheet\'s sub-line, on the '
        'syllabus', (tester) async {
      final ctx = await host(tester);
      unawaited(openTaskReview(
          ctx,
          BackgroundTask.fromJson('tsk-s', {
            'kind': 'syllabus_plan',
            'status': 'awaiting_review',
            'subject': {'type': 'program', 'id': 'p1', 'title': 'Coffee course'},
            'params': {
              'document_id': 'doc-syl',
              'document_title': 'Course syllabus',
            },
            'result': {
              'units': [
                {'topic': 'Espresso extraction basics', 'startsOn': '2026-01-05'},
              ],
              'assessments': [],
              'skipped': [],
              'notes': '',
            },
          })));
      await tester.pumpAndSettle();
      final sub = find.byWidgetPredicate((w) =>
          w is Text &&
          w.textSpan != null &&
          w.textSpan!.toPlainText().startsWith(
              'Read from Course syllabus. Nothing changes until you apply it. '));
      expect(sub, findsOneWidget, reason: 'the sub-line, then the control');
      final open = find.byKey(const ValueKey('syllabus-open-source'));
      expect(find.descendant(of: sub, matching: open), findsOneWidget,
          reason: 'Open source ends the sub-line');
      expect(
          tester
              .widget<KitSourceLink>(
                  find.descendant(of: open, matching: find.byType(KitSourceLink)))
              .docId,
          'doc-syl');
    });

    testWidgets('reorganization: the sheet names its document, with Open '
        'source beside it', (tester) async {
      FirestoreService.instance = SourcesStubService();
      addTearDown(FirestoreService.resetInstance);
      final ctx = await host(tester);
      unawaited(openTaskReview(
          ctx,
          // As Firestore delivers it: untyped lists, never a literal's.
          BackgroundTask.fromJson('tsk-r', jsonDecode(jsonEncode({
            'kind': 'reorg_plan',
            'status': 'awaiting_review',
            'subject': {
              'type': 'document',
              'id': 'doc-pasta',
              'title': 'Pasta Fundamentals',
            },
            'params': {},
            'result': {
              'plan_id': 'p',
              'document_id': 'doc-pasta',
              'status': 'draft',
              'sections': [
                {
                  'section_id': 's1',
                  'title': 'Fresh dough',
                  'summary': 'Flour.',
                  'chunk_ids': ['a'],
                  'destinations': [
                    {'kind': 'document', 'document_id': 'x', 'title': 'Quarterly budget', 'confidence': 0.4},
                  ],
                },
              ],
            },
          })) as Map<String, dynamic>)));
      await tester.pumpAndSettle();
      expect(find.text('Pasta Fundamentals'), findsOneWidget,
          reason: '"this document" did not say which');
      final open = find.byKey(const ValueKey('reorg-open-source'));
      expect(
          tester
              .widget<KitSourceLink>(
                  find.descendant(of: open, matching: find.byType(KitSourceLink)))
              .docId,
          'doc-pasta');
      expect(
          tester.getTopLeft(open).dy,
          lessThan(tester.getTopLeft(find.text('Fresh dough')).dy),
          reason: 'under the head, above the plan');
    });
  });
}
