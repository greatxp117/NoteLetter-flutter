// For your review's second round (UI-only at 5.114.0, Xavier 2026-12-13;
// spec/features/source-row-object.md), mirroring web
// tests/contract/source-row-object.test.js: a source that needs you is a §22
// register row led by its cover, its title over when and where it came in;
// its stage says Couldn’t be read, never Error; its actions run in the order a
// reader decides, Remove last. The page's groups are one ledger
// (KitCloudScope), the task rows the same register row, a task's shelf its
// §35 label — and that label's name line box is taller than 1, so g, y and p
// keep their descenders.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:flutter_app/models/background_task.dart';
import 'package:flutter_app/models/document.dart';
import 'package:flutter_app/models/import_job.dart';
import 'package:flutter_app/models/organization_suggestion.dart';
import 'package:flutter_app/pages/review_page.dart';
import 'package:flutter_app/pages/sources/browse_section.dart';
import 'package:flutter_app/pages/sources/source_sheet.dart';
import 'package:flutter_app/shared/picture_copy.dart';
import 'package:flutter_app/state/activity_notifier.dart';
import 'package:flutter_app/state/cloud_notifier.dart';
import 'package:flutter_app/state/documents_notifier.dart';
import 'package:flutter_app/state/org_notifier.dart';
import 'package:flutter_app/state/review_inbox.dart';
import 'package:flutter_app/state/tags_notifier.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit.dart';

import 'sources_harness.dart' show QuietCloud, StubActivity, StubTags;

final _now = DateTime(2026, 12, 13, 12);
int _day(int month, int day) => DateTime(2026, month, day, 9).millisecondsSinceEpoch;

Document _doc(String id, String status, [Map<String, dynamic> extra = const {}]) =>
    Document.fromJson(id, {
      'user_id': 'u',
      'title': 'scan-2026-07-02.png',
      'type': 'image',
      'status': status,
      'error_message': 'No readable text was found.',
      'gcs_path': 'u/$id.png',
      ...extra,
    });

Future<void> _row(WidgetTester tester, Document d,
    {bool dismissible = false, ProcessingLook look = ProcessingLook.row}) async {
  tester.view.physicalSize = const Size(1200, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ChangeNotifierProvider(
    create: (_) => ActivityNotifier(),
    child: MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: SingleChildScrollView(
          child: ProcessingRow(doc: d, dismissible: dismissible, look: look),
        ),
      ),
    ),
  ));
  // Bounded: a working row's bar never settles.
  await tester.pump(const Duration(milliseconds: 100));
}

List<String> _acts(WidgetTester tester) => [
      for (final a in tester.widgetList<KitLibAct>(find.byType(KitLibAct))) a.label,
    ];

void main() {
  group('a source that needs you leads with its object', () {
    testWidgets('the cover lead, then the title over its arrival line',
        (tester) async {
      final d = _doc('a', 'error',
          {'created_at': _day(7, 2), 'upload_origin': 'computer'});
      await _row(tester, d);
      final row = tester.widget<KitLibProcRow>(find.byType(KitLibProcRow));
      expect(row.lead, isA<KitCoverLead>());
      expect(row.title, 'scan-2026-07-02.png');
      expect(row.sub, arrivalLine(d));
      expect(row.sub, endsWith(' · from your computer'));
      expect(row.word, kitTypeLabel('image'));
      final lead = tester.getTopLeft(find.byType(KitCoverLead));
      final title = tester.getTopLeft(find.text('scan-2026-07-02.png'));
      final sub = tester.getTopLeft(find.text(row.sub!));
      expect(lead.dx, lessThan(title.dx), reason: 'the object leads');
      expect(title.dy, lessThan(sub.dy), reason: 'the title over its line');
    });

    testWidgets('says Couldn’t be read, never Error', (tester) async {
      for (final status in ['error', 'skipped']) {
        await _row(tester, _doc('a', status));
        final stage = tester.widget<KitLibStage>(find.byType(KitLibStage));
        expect((stage.label, stage.tone), (failedWord, KitProcTone.fail),
            reason: status);
        expect(find.text('Error'), findsNothing);
      }
    });

    testWidgets(
        'orders the actions as a reader decides: the fix, the source, '
        'Dismiss, Remove', (tester) async {
      final d = _doc('a', 'error');
      await _row(tester, d, dismissible: true);
      expect(_acts(tester), ['Retry', SourceSheet.labelFor(d), 'Dismiss', 'Remove']);
      await _row(tester, d);
      expect(_acts(tester), ['Retry', SourceSheet.labelFor(d), 'Remove'],
          reason: 'the Library tray offers no Dismiss');
    });

    testWidgets('a row still being read carries the object and the line too',
        (tester) async {
      final d = _doc('b', 'processing', {
        'processing_stage': 'extraction',
        'created_at': DateTime.now().millisecondsSinceEpoch,
        'source_url': 'https://www.example.com/a',
      });
      await _row(tester, d);
      final row = tester.widget<KitLibProcRow>(find.byType(KitLibProcRow));
      expect(row.lead, isA<KitCoverLead>());
      expect(row.sub, 'Added today · from example.com');
    });
  });

  // Xavier 2026-12-14: Grid's failed slip said Couldn’t be read twice, on the
  // stamp and again as the stage under it, once the row's stage took the
  // stamp's word. A stamped slip says its state once (web
  // source-row-object.test.js, 'a stamped slip in Grid says its state once').
  group('a stamped slip in Grid says its state once', () {
    final stamped = <String, (Document, String)>{
      'error': (_doc('e', 'error'), failedWord),
      'skipped': (_doc('s', 'skipped', {'skip_reason': 'faces'}), failedWord),
      'stalled': (
        _doc('t', 'processing', {
          'processing_stage': 'extraction',
          'processing_stalls_at': 1000,
          'error_message': null,
        }),
        'Stalled'
      ),
      'a copy': (
        _doc('c', 'skipped', {
          'skip_reason': 'already_in_library',
          'error_message': 'This picture is already in your library as “x”.',
        }),
        'Already in your library'
      ),
    };
    for (final MapEntry(key: k, value: (d, word)) in stamped.entries) {
      testWidgets('$k: the stamp, and no stage word under it', (tester) async {
        await _row(tester, d, look: ProcessingLook.arrival);
        final slip = tester.widget<KitArrivalSlip>(find.byType(KitArrivalSlip));
        expect(slip.stamp, word);
        expect(find.byType(KitLibStage), findsNothing);
        expect(find.text(word.toUpperCase()), findsOneWidget);
        expect(find.text(word), findsNothing);
      });
    }

    testWidgets('a slip still being read keeps its bar and its stage',
        (tester) async {
      await _row(tester, _doc('q', 'queued', {'error_message': null}),
          look: ProcessingLook.arrival);
      final slip = tester.widget<KitArrivalSlip>(find.byType(KitArrivalSlip));
      expect(slip.stamp, isNull);
      expect(find.byType(KitLibStage), findsOneWidget);
    });
  });

  group('the arrival line says only what the document records', () {
    test('names the origin most specific first', () {
      expect(
          arrivalLine(_doc('a', 'error', {'created_at': _day(7, 2), 'source_capture': {'source': 'camera_roll'}}),
              now: _now),
          'Added Jul 2 · from your camera roll');
      expect(
          arrivalLine(_doc('a', 'error', {'created_at': _day(7, 2), 'cloud_placement': {'provider': 'google_drive'}}),
              now: _now),
          'Added Jul 2 · from Google Drive');
      expect(
          arrivalLine(_doc('a', 'error', {'created_at': _day(7, 2), 'upload_origin': 'share_sheet'}),
              now: _now),
          'Added Jul 2 · shared from your phone');
    });

    test('a source that says nothing of its origin is its date; no date is no line', () {
      expect(arrivalLine(_doc('a', 'error', {'created_at': _day(7, 2)}), now: _now),
          'Added Jul 2');
      expect(arrivalLine(_doc('a', 'error', {'upload_origin': 'computer'}), now: _now),
          isNull);
      expect(
          arrivalLine(_doc('a', 'error', {'created_at': _day(7, 2), 'source_url': 'not a url'}),
              now: _now),
          'Added Jul 2');
    });
  });

  group('For your review is one ledger', () {
    BackgroundTask task(String status) => BackgroundTask.fromJson('t', {
          'kind': 'shelf_delete',
          'status': status,
          'subject': {'type': 'shelf', 'id': 's', 'title': 'Gardening', 'color': 'sage-500'},
          'capture': {'member_count': 4, 'sources': []},
          'result': {'scanned': 3, 'shelves': 1, 'proposals': [{'documentId': 'd1', 'tagId': 'x'}]},
        });

    testWidgets('a task is a register row; its shelf is its §35 label',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: TaskReviewRow(
            task: task('awaiting_review'),
            now: DateTime.now(),
            onReview: (_) {},
            resolve: (id, a) async {},
          ),
        ),
      ));
      expect(find.byType(KitLibProcRow), findsOneWidget);
      expect(find.byType(KitReviewRow), findsNothing);
      expect(
          find.descendant(of: find.byType(KitShelfTag), matching: find.text('Gardening')),
          findsOneWidget);
      expect(_acts(tester), ['Review', 'Dismiss']);
    });

    testWidgets('every group draws its rows in the ledger, ruled', (tester) async {
      tester.view.physicalSize = const Size(1200, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final inbox = ReviewInbox(
        docs: () => Stream.value([_doc('a', 'error'), _doc('b', 'skipped')]),
        holds: () => Stream.value(const [
          ImportJob(id: 'j1', provider: 'dropbox', status: 'awaiting_review',
              providerFileName: 'Report.pdf', mimeType: 'application/pdf'),
        ]),
        suggestions: () => Stream.value(const <OrganizationSuggestion>[]),
        tasks: () => Stream.value([task('awaiting_review')]),
      );
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider<ReviewInbox>(create: (_) => inbox),
          ChangeNotifierProvider<CloudNotifier>(create: (_) => QuietCloud()),
          ChangeNotifierProvider<OrgNotifier>(create: (_) => OrgNotifier()),
          ChangeNotifierProvider<ActivityNotifier>(create: (_) => StubActivity()),
          ChangeNotifierProvider<TagsNotifier>(create: (_) => StubTags()),
          ChangeNotifierProvider<DocumentsNotifier>(create: (_) => DocumentsNotifier()),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: ReviewPage()),
        ),
      ));
      await tester.pump();
      await tester.pump();
      expect(find.byType(KitReviewRow), findsNothing);
      // A held file is an import's own row in the Library's ledger, never a
      // card of its own (web `:is(.lx-cloud,.dp-review) .proc-row`).
      for (final row in find.byType(KitProcCard).evaluate()) {
        expect(KitCloudScope.maybeOf(row), isNotNull);
      }
      expect(
          KitCloudScope.maybeOf(tester.element(find.textContaining('Report.pdf').first)),
          isNotNull);
      expect(find.byType(ProcessingRow), findsNWidgets(2));
      expect(find.byType(KitLibProcRow), findsNWidgets(3),
          reason: 'two sources and one task');
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  testWidgets('the label’s name line box is taller than 1, so g, y, p keep '
      'their descenders', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: const Scaffold(
        body: Center(child: KitShelfTag(title: 'Typography', color: Color(0xFF5A8F6A))), // literal-ok: a test's shelf colour
      ),
    ));
    final text = tester.widget<Text>(
        find.descendant(of: find.byType(KitShelfTag), matching: find.text('Typography')));
    final h = text.style?.height ??
        DefaultTextStyle.of(tester.element(find.text('Typography'))).style.height;
    expect(h, greaterThanOrEqualTo(1.25));
  });
}
