// Where a source is has one answer (web `tests/contract/one-source-phase.test.js`),
// and a study session still being made claims no questions and hides none.
//
// Each screen kept its own set of statuses, and they had drifted: a stalled
// run was "being read" on Home, in the Library and on a pin while For your
// review asked about it, and a failed source was "being read" on Add a source.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_app/models/document.dart';
import 'package:flutter_app/models/study.dart';
import 'package:flutter_app/pages/add_source_page.dart';
import 'package:flutter_app/pages/letters/pinned_sources.dart';
import 'package:flutter_app/pages/sources/browse_section.dart';
import 'package:flutter_app/pages/study_page.dart';
import 'package:flutter_app/services/firestore_service.dart';
import 'package:flutter_app/shared/local_flags.dart';
import 'package:flutter_app/shared/stalled.dart';
import 'package:flutter_app/state/activity_notifier.dart';
import 'package:flutter_app/state/documents_notifier.dart';
import 'package:flutter_app/state/review_inbox.dart';
import 'package:flutter_app/state/tags_notifier.dart';
import 'package:flutter_app/state/upload_notifier.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit.dart';

import 'home_harness.dart';
import 'sources_harness.dart';

final _now = DateTime.now();
int _at(Duration from) => _now.add(from).millisecondsSinceEpoch;

Document _src(String id, String? status, {int? stalls, String? error}) =>
    Document.fromJson(id, {
      'user_id': 'u1',
      'title': id,
      'type': 'article',
      'status': status,
      'chunk_count': 3,
      'created_at': _at(Duration.zero),
      'processing_stalls_at': ?stalls,
      'error_message': ?error,
    });

final _ready = _src('ready', 'complete');
final _moving =
    _src('moving', 'processing', stalls: _at(const Duration(hours: 1)));
final _stalled =
    _src('stalled', 'processing', stalls: _at(const Duration(minutes: -1)));

Map<String, dynamic> _items(List<String> qids) => {
      'items': [
        {
          'kind': 'new',
          'questions': [
            for (final q in qids) {'qid': q, 'question': '?', 'answer': '!'},
          ],
        },
      ],
    };

final _sent = StudySession.fromJson('s1', {
  'status': 'sent',
  'program_title': 'Stoic ethics',
  'generated_at': _at(const Duration(hours: -1)),
  'new_count': 2,
  'review_count': 0,
  ..._items(['a', 'b']),
});
StudySession _making(String id, {bool counted = false}) =>
    StudySession.fromJson(id, {
      'status': 'generating',
      'program_title': 'Stoic ethics',
      'generated_at': _at(Duration.zero),
      'items': <Object>[],
      if (counted) ...{'new_count': 2, ..._items(['a', 'b'])},
    });

/// The newest `limit` sessions, and no more, as Firestore answers it.
class _Study extends FirestoreService {
  _Study(this.sessions) : super.stub();
  final List<StudySession> sessions;
  @override
  String? get currentUid => 'u1';
  @override
  Stream<List<StudyProgram>> subscribeStudyPrograms() => Stream.value([
        StudyProgram.fromJson('p1', const {
          'title': 'Stoic ethics',
          'enabled': true,
          'status': 'active',
        }),
      ]);
  @override
  Stream<List<StudySession>> subscribeStudySessions(
          {String? programId, int limit = 30}) =>
      Stream.value(sessions.take(limit).toList());
}

/// Every link lands as the four sources of the test.
class _Added extends UploadNotifier {
  _Added(this.ids);
  final List<String> ids;
  @override
  List<String> addedSince(int mark) => ids;
}

void main() {
  setUp(() {
    KitPageTools.instance.reset();
    SharedPreferences.setMockInitialValues(
        {'nl-onboard-dismissed': true, 'nl-source-view': 'list'});
    LocalFlags.resetForTest();
    LocalFlags.onboardDismissed.value = true;
  });
  tearDown(FirestoreService.resetInstance);

  Future<void> away(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  }

  group('a run that stalled is not still arriving', () {
    testWidgets('on Home', (tester) async {
      await pumpHome(tester, HomeReads(docs: [_ready, _moving]),
          inbox: homeInbox());
      expect(find.text('volume being read'), findsOneWidget);
      await pumpHome(tester, HomeReads(docs: [_ready, _stalled]),
          inbox: homeInbox());
      expect(find.textContaining('being read'), findsNothing);
      await away(tester);
    });

    testWidgets('in the Library', (tester) async {
      Future<void> library(List<Document> docs) async {
        tester.view.physicalSize = const Size(1280, 3200);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(const SizedBox.shrink());
        await pumpSources(
            tester, SourcesStubService(documents: Stream.value(docs)));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
      }

      await library([_ready, _moving]);
      expect(find.textContaining('one more is being read now'), findsOneWidget);
      await library([_ready, _stalled]);
      expect(find.textContaining('being read now'), findsNothing);
      expect(find.textContaining('1 needs you'), findsOneWidget);
      await away(tester);
    });

    test('on a pin: its row says so, and it is not promised to the next letter',
        () {
      expect([
        for (final r in planPinnedRows([_stalled, _ready], 1)) r.note
      ], [
        'stalled — it keeps its place',
        null
      ]);
      expect(planPinnedRows([_moving], 1).single.note,
          'still being read — it keeps its place');
      expect(pinnedSentence([_stalled], 2),
          'It has stalled, so the next letter goes without it.');
      // No cap is needed to say it.
      expect(pinnedSentence([_stalled, _stalled], null),
          'They have all stalled, so the next letter goes without them.');
      expect(pinnedSentence([_stalled, _src('f', 'error')], null),
          'None of them will be carried. One couldn’t be read. One has '
          'stalled.');
      expect(
          pinnedSentence([_stalled, _ready], 2),
          'One source will be carried, ahead of everything else. One has '
          'stalled.');
      expect(
          pinnedSentence(
              [_stalled, _ready, _stalled, _src('f', 'error'), _ready], 2),
          '2 sources will be carried, ahead of everything else. One couldn’t '
          'be read. 2 have stalled.');
    });
  });

  testWidgets('Add a source counts as being read only what is', (tester) async {
    final docs = [
      _ready,
      _moving,
      _src('bad', 'error', error: 'No text.'),
      _src('dup', 'skipped'),
      _stalled,
    ];
    Future<void> pump(List<Document> added) async {
      FirestoreService.instance =
          SourcesStubService(documents: Stream.value(docs));
      tester.view.physicalSize = const Size(1280, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider<DocumentsNotifier>(
              create: (_) => DocumentsNotifier()),
          ChangeNotifierProvider<TagsNotifier>(create: (_) => StubTags()),
          ChangeNotifierProvider<ActivityNotifier>(
              create: (_) => StubActivity()),
          ChangeNotifierProvider<UploadNotifier>(
              create: (_) => _Added([for (final d in added) d.id])),
        ],
        child: MaterialApp(
            theme: AppTheme.light, home: const Scaffold(body: AddSourcePage())),
      ));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    String? figure(String term) => [
          for (final f in tester.widgetList<KitFigures>(find.byType(KitFigures)))
            for (final (t, value) in f.rows)
              if (t == term) value,
        ].firstOrNull;

    await pump(docs);
    expect(find.text('1 of 5 ready'), findsOneWidget);
    expect(figure('Being read'), '1');
    expect(figure('Needs you'), '3');
    // Nothing needing the reader is no figure at all.
    await pump([_ready, _moving]);
    expect(figure('Being read'), '1');
    expect(figure('Needs you'), isNull);
    await away(tester);
  });

  group('a study session still being made', () {
    Future<void> study(WidgetTester tester, List<StudySession> sessions) async {
      FirestoreService.instance = _Study(sessions);
      tester.view.physicalSize = const Size(1280, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(MaterialApp(
          theme: AppTheme.light, home: const Scaffold(body: StudyPage())));
      await pumpFrames(tester);
    }

    testWidgets('says so, and claims no count of questions', (tester) async {
      for (final row in [_making('s2'), _making('s2', counted: true)]) {
        await study(tester, [row]);
        expect(find.text('Still being made'), findsOneWidget);
        for (final claim in ['No questions', 'answered', '2 new']) {
          expect(find.textContaining(claim), findsNothing, reason: claim);
        }
      }
      await away(tester);
    });

    testWidgets('does not hide the questions already waiting on Study',
        (tester) async {
      await study(tester, [_making('s2'), _making('s3'), _sent]);
      expect(find.byType(KitStudyToday), findsOneWidget);
      expect(find.textContaining('Nothing waiting today'), findsNothing);
      await away(tester);
    });

    testWidgets('nor on Home', (tester) async {
      await pumpHome(
          tester,
          HomeReads(
              docs: [_ready], sessions: [_making('s2'), _making('s3'), _sent]),
          inbox: homeInbox());
      expect(find.textContaining('questions waiting'), findsWidgets);
      // One that came out empty still means nothing waits.
      await pumpHome(
          tester,
          HomeReads(docs: [
            _ready
          ], sessions: [
            StudySession.fromJson('s4', const {'status': 'empty'}),
            _sent,
          ]),
          inbox: homeInbox());
      expect(find.textContaining('questions waiting'), findsNothing);
      await away(tester);
    });
  });

  test('docPhase is one table', () {
    final at = DateTime.fromMillisecondsSinceEpoch(100);
    String phase(String? status, [int? stalls]) =>
        docPhase(_src('d', status, stalls: stalls), at).name;
    expect([
      for (final s in [
        'pending_upload', 'queued', 'processing', 'complete', 'error',
        'skipped', 'from_later', null, //
      ])
        phase(s),
    ], [
      'uploading', 'moving', 'moving', 'ready', 'failed', 'skipped', 'moving',
      'moving', //
    ]);
    expect([
      phase('queued', 99),
      phase('processing', 99),
      phase('processing', 101),
      phase('error', 99),
      phase('from_later', 99),
    ], ['stalled', 'stalled', 'moving', 'failed', 'moving']);
  });

  test('the inbox and the Library ask the same of a source', () {
    final docs = [
      _ready,
      _moving,
      _stalled,
      _src('f', 'error'),
      _src('s', 'skipped'),
      _src('u', 'pending_upload'),
      _src('later', 'a_status_from_later'),
    ];
    expect([
      for (final d in docs)
        if (sourceNeedsReview(d, _now)) d.id,
    ], ['stalled', 'f', 's']);
    expect(procSummary(docs.sublist(1), _now), '3 indexing · 3 need you');
  });

  test('a source drawn under another status keeps every other field', () {
    // Read from the file: a field added to Document and not to `withStatus`
    // would be null on a page while its source is read again, and only then.
    final file = File('lib/models/document.dart').readAsStringSync();
    final takes = RegExp(r'\n  (?:const )?Document\(\{(.*?)\}\)', dotAll: true)
        .firstMatch(file)!
        .group(1)!;
    final copy = file.substring(file.indexOf('Document withStatus('));
    Set<String> names(String pattern, String of) => {
          for (final m in RegExp(pattern, multiLine: true).allMatches(of))
            m.group(1)!,
        };
    final fields = names(r'this\.(\w+)', takes);
    expect(fields.length, greaterThan(40));
    expect(names(r'^\s+(\w+): ', copy.substring(0, copy.indexOf('    );'))),
        fields);
  });
}
