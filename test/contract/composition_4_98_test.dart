/// The 4.98.0 composition tandem (ADR-131; CHANGELOG 4.98.0 tandem 3c–3g):
/// the §Composition lines rewritten to what web draws, asserted where a frame
/// cannot reach — a processing row per state, the letter row at both widths,
/// the header badge's scale and the sync chips' spelling.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:flutter_app/models/document.dart';
import 'package:flutter_app/pages/sources/browse_section.dart';
import 'package:flutter_app/pages/sources/folder_contents.dart';
import 'package:flutter_app/state/activity_notifier.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit.dart';

Document _doc(String status, Map<String, dynamic> extra) =>
    Document.fromJson('doc-1', {
      'user_id': 'u1',
      'title': 'Field notes',
      'type': 'pdf',
      'status': status,
      ...extra,
    });

Future<void> _pumpRow(WidgetTester tester, Document doc) async {
  await tester.pumpWidget(ChangeNotifierProvider(
    create: (_) => ActivityNotifier(),
    child: MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
          body: SingleChildScrollView(child: ProcessingRow(doc: doc))),
    ),
  ));
  // Bounded: a working row's spinner and bar never settle.
  await tester.pump(const Duration(milliseconds: 100));
}

Future<void> _at(WidgetTester tester, double width, Widget child) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light, home: Scaffold(body: Center(child: child))));
}

void main() {
  // The card was retired 2026-12-13 (`source-row-object`): a processing
  // document is a register row (§22, `.lx-proc`) led by its cover, its stage
  // the row's mono word, its title over when it came in.
  group('sources.md: a processing document is a register row, its stage a word',
      () {
    KitLibStage stage(WidgetTester tester) =>
        tester.widget<KitLibStage>(find.byType(KitLibStage));

    testWidgets('queued: the stage is the word, the cover leads',
        (tester) async {
      await _pumpRow(tester, _doc('queued', {'created_at': 1765584000000}));
      expect(find.byType(KitProcCard), findsNothing);
      expect(find.byType(KitLibProcRow), findsOneWidget);
      expect(find.byType(KitCoverLead), findsOneWidget);
      expect((stage(tester).label, stage(tester).tone),
          ('Queued', KitProcTone.wait));
      expect(find.textContaining('Added '), findsOneWidget,
          reason: 'the title sits over when it came in');
      expect(find.text('Cancel'), findsOneWidget);
    });

    // 5.3.0 (ADR-161; copy ruled 2026-10-13). A `queued` run past its stored
    // deadline never started: Stalled, failure tone, Retry — and its own
    // sentence, not the one for a run that stopped.
    testWidgets('a queued run past its deadline is Stalled, with Retry',
        (tester) async {
      final past = DateTime.now().millisecondsSinceEpoch - 60000;
      await _pumpRow(tester, _doc('queued', {'processing_stalls_at': past}));
      expect((stage(tester).label, stage(tester).tone),
          ('Stalled', KitProcTone.fail));
      expect(
          find.text('Indexing never started. Waiting will not help — Retry '
              'to start it.'),
          findsOneWidget);
      expect(find.textContaining('stopped before it finished'), findsNothing);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('Remove'), findsOneWidget);
      expect(find.text('Cancel'), findsNothing);
    });

    testWidgets('a queued run before its deadline still waits', (tester) async {
      final ahead = DateTime.now().millisecondsSinceEpoch + 3600000;
      await _pumpRow(tester, _doc('queued', {'processing_stalls_at': ahead}));
      expect((stage(tester).label, stage(tester).tone),
          ('Queued', KitProcTone.wait));
      expect(find.text('Retry'), findsNothing);
    });

    testWidgets('a stalled processing run keeps its own sentence',
        (tester) async {
      final past = DateTime.now().millisecondsSinceEpoch - 60000;
      await _pumpRow(tester, _doc('processing',
          {'processing_stage': 'embedding', 'processing_stalls_at': past}));
      expect(stage(tester).label, 'Stalled');
      expect(
          find.text('Indexing stopped before it finished. Waiting will not '
              'help — Retry to start it again.'),
          findsOneWidget);
    });

    testWidgets('extracting works', (tester) async {
      await _pumpRow(tester,
          _doc('processing', {'processing_stage': 'extraction'}));
      expect((stage(tester).label, stage(tester).tone),
          ('Extracting text', KitProcTone.work));
      expect(find.byType(KitLibBar), findsOneWidget);
    });

    testWidgets('error: Couldn’t be read, the detail sentence, Retry first '
        'and Remove last', (tester) async {
      await _pumpRow(tester, _doc('error', {
        'error_message': 'Extraction failed.',
        'chunk_count': 4,
      }));
      expect((stage(tester).label, stage(tester).tone),
          (failedWord, KitProcTone.fail));
      expect(find.text('Extraction failed.'), findsOneWidget);
      final acts = tester
          .widgetList<KitLibAct>(find.byType(KitLibAct))
          .map((a) => a.label)
          .toList();
      expect(acts.first, 'Retry');
      expect(acts.last, 'Remove');
      expect(find.text('Cancel'), findsNothing);
    });
  });

  group('letters.md: an archive row is a letter row', () {
    Widget row() => const SizedBox(
          width: 900,
          child: KitLetterRow(
            number: 3,
            title: 'On quiet rooms',
            lede: 'Three passages found each other today.',
            figures: '3 passages · ~4 min',
            date: 'Sep 10',
            badge: 'Sent on request',
            settled: true,
          ),
        );

    testWidgets('wide: number, subject over lede, figures, date, badge',
        (tester) async {
      await _at(tester, 1200, row());
      for (final s in [
        '3',
        'On quiet rooms',
        'Three passages found each other today.',
        '3 passages · ~4 min',
        'Sep 10',
        'Sent on request',
      ]) {
        expect(find.text(s), findsOneWidget, reason: s);
      }
    });

    testWidgets('phone: the figures hide; the date stands at the end of the '
        'title\'s line, the badge under it', (tester) async {
      await _at(tester, 390, row());
      expect(find.text('3 passages · ~4 min'), findsNothing);
      expect(find.text('3'), findsOneWidget);
      final title = tester.getRect(find.text('On quiet rooms'));
      final date = tester.getRect(find.text('Sep 10'));
      final badge = tester.getRect(find.text('Sent on request'));
      expect(date.left, greaterThan(title.right));
      expect(date.top, lessThan(badge.top));
      expect(badge.top, greaterThan(title.bottom));
    });
  });

  test('sync type chips are spelled as web: PDF / Word / PowerPoint', () {
    expect(['pdf', 'docx', 'pptx', 'notion'].map(cloudTypeLabel),
        ['PDF', 'Word', 'PowerPoint', 'Notion page']);
    expect(cloudTypeLabel('odt'), 'ODT');
  });
}
