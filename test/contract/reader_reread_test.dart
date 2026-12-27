// The reader follows a source that is read AGAIN (web
// `tests/contract/reader-reread.test.js`, the same cases).
//
// Re-process, a content-form change and Update from source each re-read the
// source a moment after their 202, while it was still queued, and nothing read
// it after that: the actions went away with no word, the old passages stayed,
// and "Its content will refresh when processing finishes" was never true.
//
// Now the source's row in the documents subscription is watched: held and said
// while it moves, loaded once when it settles, and never over unsaved words.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:visibility_detector/visibility_detector.dart';

import 'package:flutter_app/models/activity_item.dart';
import 'package:flutter_app/models/chunk.dart';
import 'package:flutter_app/models/document.dart';
import 'package:flutter_app/pages/reader/manuscript_panel.dart';
import 'package:flutter_app/pages/reader/source_freshness.dart';
import 'package:flutter_app/pages/reader/speed_read_panel.dart';
import 'package:flutter_app/router.dart';
import 'package:flutter_app/services/api_service.dart';
import 'package:flutter_app/services/firestore_service.dart';
import 'package:flutter_app/shared/leave_guard.dart';
import 'package:flutter_app/state/documents_notifier.dart';
import 'package:flutter_app/state/review_inbox.dart';
import 'package:flutter_app/state/tags_notifier.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit.dart';

import 'home_harness.dart' show HomeReads, homeInbox;
import 'sources_harness.dart' show StubTags;

const _moving = 'This source is being read again. Its content will refresh '
    'when processing finishes.';
const _movingUnseen = 'This source is being read again. Open it again later '
    'to see the new text.';
const _readAgain = 'This source was read again. Discard your edits to load '
    'the new text.';

Document _doc([Map<String, dynamic> over = const {}, String id = 'doc-1']) =>
    Document.fromJson(id, {
      'user_id': 'u1',
      'title': 'The Desert Fathers',
      'type': 'article',
      'status': 'complete',
      'source_url': 'https://example.org/a',
      'word_count': 40,
      'processed_at': 1000,
      ...over,
    });

Chunk _passage(String id, String text, int i) => Chunk.fromJson({
      'chunk_id': id,
      'document_id': 'doc-1',
      'chunk_index': i,
      'text': text,
      'html': '<p>$text</p>',
    });

final _old = [
  _passage('c1', 'The old first passage.', 0),
  _passage('c2', 'The old second passage.', 1),
];
final _new = [
  _passage('c3', 'The new first passage.', 0),
  _passage('c4', 'The new second passage.', 1),
];

/// What a read finds now, and how many there have been.
class _Reads extends HomeReads {
  Document doc = _doc();
  List<Chunk> chunks = _old;
  int reads = 0;
  bool refuse = false;

  /// Answers held until the test gives them, oldest first.
  bool hold = false;
  final held = <Completer<void>>[];

  @override
  Future<(Document, List<Chunk>, Future<ReadLogged?>)?> getReaderDocument(
    String docId,
  ) async {
    final (d, c) = await _answer();
    return (d, c, Future<ReadLogged?>.value(null));
  }

  @override
  Future<(Document, List<Chunk>)?> getReaderDocumentQuietly(String docId) =>
      _answer();

  Future<(Document, List<Chunk>)> _answer() async {
    reads++;
    final found = (doc, chunks);
    if (hold) {
      final c = Completer<void>();
      held.add(c);
      await c.future;
    }
    if (refuse) throw StateError('unavailable');
    return found;
  }

  @override
  Future<List<String>> logChunksRead(String documentId, List<String> ids) async =>
      const [];

  @override
  Stream<List<ActivityItem>> subscribeSourceActivity(String docId,
          {int limit = 100}) =>
      const Stream.empty();
}

/// The shell's documents subscription, at the test's word.
class _Docs extends DocumentsNotifier {
  _Docs(this._rows);
  List<Document> _rows;

  @override
  List<Document> get documents => List.unmodifiable(_rows);

  void show(List<Document> rows) {
    _rows = rows;
    notifyListeners();
  }
}

/// The functions, by name; anything unnamed never answers.
class _Api implements HttpClientAdapter {
  final answers = <String, Future<(int, Object)> Function()>{};
  final asked = <String>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    final name = options.path.split('/').last.split('?').first;
    asked.add(name);
    final answer = answers[name];
    if (answer == null) return Completer<ResponseBody>().future;
    final (status, body) = await answer();
    return ResponseBody.fromString(jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

(int, Object) _refused(String message) => (
      400,
      {'success': false, 'error': message, 'error_code': 'VALIDATION_ERROR'}
    );

void main() {
  late _Reads reads;
  late _Docs docs;
  late _Api api;

  setUpAll(() =>
      VisibilityDetectorController.instance.updateInterval = Duration.zero);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ApiService.instance.tokenProvider = () async => 'test-token';
    ApiService.instance.httpClientAdapter = api = _Api();
    FirestoreService.instance = reads = _Reads();
  });
  tearDown(() {
    ApiService.instance.resetTestSeams();
    FirestoreService.resetInstance();
    SourceFreshness.resetCacheForTest();
    LeaveGuard.clear();
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<GoRouter> open(WidgetTester tester, List<Document> rows) async {
    tester.view.physicalSize = const Size(1000, 6000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    KitPageTools.instance.reset();
    GoRoute? reader;
    void walk(List<RouteBase> routes) {
      for (final r in routes) {
        if (r is GoRoute && r.path == '/reader/:docId') reader = r;
        walk(r.routes);
      }
    }

    walk(appRoutes());
    final router = GoRouter(initialLocation: '/reader/doc-1', routes: [
      GoRoute(path: '/sources', builder: (_, _) => const Text('the Library')),
      GoRoute(path: '/review', builder: (_, _) => const Text('the review')),
      reader!,
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<DocumentsNotifier>(
            create: (_) => docs = _Docs(rows)),
        ChangeNotifierProvider<TagsNotifier>(create: (_) => StubTags(const [])),
        ChangeNotifierProvider<ReviewInbox>(create: (_) => homeInbox()),
      ],
      child: MaterialApp.router(
        theme: AppTheme.light,
        routerConfig: router,
        builder: (_, child) => Material(child: child),
      ),
    ));
    await settle(tester);
    return router;
  }

  Future<void> show(WidgetTester tester, List<Document> rows) async {
    docs.show(rows);
    await settle(tester);
  }

  /// The words on the manuscript's sheet, at rest and in its fields. The
  /// first letter of the sheet is a drop cap, a run of its own.
  String text(WidgetTester tester) {
    final panel = find.byType(ManuscriptPanel);
    final out = StringBuffer();
    for (final w in tester.widgetList<RichText>(
        find.descendant(of: panel, matching: find.byType(RichText)))) {
      out.writeln(w.text.toPlainText());
    }
    for (final w in tester.widgetList<EditableText>(
        find.descendant(of: panel, matching: find.byType(EditableText)))) {
      out.writeln(w.controller.text);
    }
    return out.toString();
  }

  Finder button(String label) =>
      find.widgetWithText(KitButton, label).hitTestable();
  bool held(WidgetTester tester, String label) =>
      tester.widget<KitButton>(button(label)).onPressed == null;

  Finder field() => find
      .descendant(
          of: find.byType(ManuscriptPanel), matching: find.byType(TextField))
      .first;

  Future<void> typeInto(WidgetTester tester, String words) async {
    await tester.tap(find.text('Edit text'));
    await settle(tester);
    await tester.enterText(field(), words);
    await settle(tester);
  }

  Future<void> reprocess(WidgetTester tester) async {
    // At this width the sheet is folded, so its row is pressed by hand.
    tester
        .widget<KitAlsoButton>(find.widgetWithText(KitAlsoButton, 'Re-process'))
        .onTap!();
    await settle(tester);
    await tester.tap(button('Re-process'));
    await settle(tester);
  }

  group('a source read again while it is open', () {
    testWidgets(
        'says so, holds editing over the old passages, then loads the new '
        'ones and its actions', (tester) async {
      api.answers['fn_update_document'] = () async => (202, {'ok': true});
      await open(tester, [_doc()]);
      expect(text(tester), contains('old first passage.'));
      await reprocess(tester);

      // Mid-run, the passages are gone.
      reads
        ..doc = _doc({'status': 'processing'})
        ..chunks = const [];
      await show(tester, [_doc({'status': 'queued'})]);
      await show(tester, [_doc({'status': 'processing'})]);
      expect(find.text(_moving), findsWidgets);
      expect(text(tester), contains('old first passage.'));
      expect(held(tester, 'Edit text'), isTrue);
      expect(find.widgetWithText(KitAlsoButton, 'Re-process'), findsNothing);

      reads
        ..doc = _doc({'processed_at': 2000})
        ..chunks = _new;
      final before = reads.reads;
      await show(tester, [_doc({'processed_at': 2000})]);
      expect(text(tester), contains('new first passage.'));
      expect(reads.reads, before + 1);
      expect(find.text(_moving), findsNothing);
      expect(held(tester, 'Edit text'), isFalse);
      expect(find.widgetWithText(KitAlsoButton, 'Re-process'), findsOneWidget);
    });

    testWidgets('loads once when a run came and went between two looks',
        (tester) async {
      await open(tester, [_doc()]);
      reads
        ..doc = _doc({'processed_at': 2000})
        ..chunks = _new;
      final before = reads.reads;
      await show(tester, [_doc({'processed_at': 2000})]);
      expect(text(tester), contains('new first passage.'));
      await show(tester, [_doc({'processed_at': 2000, 'view_count': 3})]);
      expect(reads.reads, before + 1);
    });

    testWidgets(
        'opened by its address mid-run, loads the end of a run the list never '
        'saw moving', (tester) async {
      reads.doc = _doc({'status': 'processing'});
      await open(tester, const []);
      reads
        ..doc = _doc({'processed_at': 2000})
        ..chunks = _new;
      await show(tester, [_doc({'processed_at': 2000})]);
      expect(text(tester), contains('new first passage.'));
    });

    testWidgets('a run that ends while the page is first read is read again',
        (tester) async {
      reads
        ..doc = _doc({'status': 'processing'})
        ..hold = true;
      await open(tester, [_doc({'status': 'processing'})]);
      reads
        ..doc = _doc({'processed_at': 2000})
        ..chunks = _new
        ..hold = false;
      await show(tester, [_doc({'processed_at': 2000})]);
      reads.held.single.complete();
      await settle(tester);
      expect(text(tester), contains('new first passage.'));
    });

    testWidgets('a list that agrees with the page loads nothing again',
        (tester) async {
      await open(tester, const []);
      final before = reads.reads;
      await show(tester, [_doc()]);
      expect(reads.reads, before);
    });

    testWidgets('loads what a run that failed left behind', (tester) async {
      await open(tester, [_doc()]);
      await show(tester, [_doc({'status': 'processing'})]);
      reads.doc = _doc({'status': 'error'});
      final before = reads.reads;
      await show(tester, [_doc({'status': 'error'})]);
      expect(reads.reads, before + 1);
      expect(find.text(_moving), findsNothing);
    });

    testWidgets(
        'never replaces unsaved words: it says so, and Discard loads the new '
        'text', (tester) async {
      await open(tester, [_doc()]);
      await typeInto(tester, 'My own words.');
      expect(find.text('Text edited'), findsOneWidget);
      await show(tester, [_doc({'status': 'processing'})]);
      expect(tester.widget<TextField>(field()).readOnly, isTrue);
      expect(held(tester, 'Save & re-index'), isTrue);

      reads
        ..doc = _doc({'processed_at': 2000})
        ..chunks = _new;
      await show(tester, [_doc({'processed_at': 2000})]);
      expect(text(tester), contains('My own words.'));
      expect(find.text(_readAgain), findsOneWidget);

      await tester.tap(button('Discard'));
      await settle(tester);
      expect(text(tester), contains('new first passage.'));
      expect(text(tester), isNot(contains('My own words.')));
    });

    testWidgets('only the latest read lands', (tester) async {
      api.answers['fn_update_document'] = () async => (202, {'ok': true});
      await open(tester, const []);
      reads.hold = true;
      await reprocess(tester); // no row: reads what the server holds, the old text
      reads
        ..doc = _doc({'processed_at': 2000})
        ..chunks = _new;
      await show(tester, [_doc({'processed_at': 2000})]);
      expect(reads.held, hasLength(2));
      reads.held[1].complete();
      await settle(tester);
      reads.held[0].complete();
      await settle(tester);
      expect(text(tester), contains('new first passage.'));
    });

    testWidgets('stops promising when the run is past its own stall moment',
        (tester) async {
      await open(tester, [_doc()]);
      await show(tester, [
        _doc({
          'status': 'processing',
          'processing_stalls_at': DateTime.now().millisecondsSinceEpoch - 1000,
        }),
      ]);
      expect(find.text(_moving), findsNothing);
      expect(find.textContaining('Indexing stopped before it finished'),
          findsWidgets);
      await tester.tap(find.text('For your review'));
      await settle(tester);
      expect(find.text('the review'), findsOneWidget);
    });

    testWidgets(
        'a source outside the held documents still opens, edits and re-reads '
        'after its 202', (tester) async {
      api.answers['fn_update_document'] = () async => (202, {'ok': true});
      await open(tester, [_doc(const {}, 'another')]);
      expect(held(tester, 'Edit text'), isFalse);
      final before = reads.reads;
      reads.doc = _doc({'status': 'queued'});
      await reprocess(tester);
      expect(reads.reads, before + 1);
      // Nothing will tell this page when it is done, so it does not promise.
      expect(find.text(_movingUnseen), findsWidgets);
      expect(find.text(_moving), findsNothing);
    });

    testWidgets('a re-read that is refused says so and offers it again',
        (tester) async {
      await open(tester, [_doc()]);
      await show(tester, [_doc({'status': 'processing'})]);
      reads
        ..doc = _doc({'processed_at': 2000})
        ..chunks = _new
        ..refuse = true;
      await show(tester, [_doc({'processed_at': 2000})]);
      expect(find.text('This source could not be loaded.'), findsOneWidget);
      reads.refuse = false;
      await tester.tap(find.text('Try again'));
      await settle(tester);
      expect(text(tester), contains('new first passage.'));
    });

    testWidgets('a refused re-read never takes unsaved words with it',
        (tester) async {
      api.answers['fn_update_document'] = () async => (202, {'ok': true});
      await open(tester, const []);
      await typeInto(tester, 'My own words.');
      reads.refuse = true;
      await reprocess(tester); // no row, so the page reads
      expect(text(tester), contains('My own words.'));
      expect(find.textContaining('This source could not be loaded.'),
          findsOneWidget);
    });

    testWidgets('the new text still waits when another read has landed',
        (tester) async {
      api.answers['fn_set_read_state'] = () async => (200, {'ok': true});
      await open(tester, [_doc()]);
      await typeInto(tester, 'My own words.');
      reads
        ..doc = _doc({'processed_at': 2000})
        ..chunks = _new;
      await show(tester, [_doc({'processed_at': 2000})]);
      expect(find.text(_readAgain), findsOneWidget);
      tester
          .widget<KitReaderFinish>(find.byType(KitReaderFinish))
          .onPressed!();
      await settle(tester);
      expect(find.text(_readAgain), findsOneWidget);
    });

    testWidgets('the speed reader reads the new words', (tester) async {
      tester.view.physicalSize = const Size(1000, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      Widget panel(List<String> paras) => MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(body: SpeedReadPanel(paras: paras)));
      await tester.pumpWidget(panel(const ['Antony']));
      expect(find.textContaining('Antony', findRichText: true), findsWidgets);
      await tester.pumpWidget(panel(const ['Macarius']));
      await tester.pump();
      expect(find.textContaining('Macarius', findRichText: true), findsWidgets);
    });

    testWidgets('the newer-version notice does not come back after its update',
        (tester) async {
      Map<String, dynamic> cloud([Map<String, dynamic> over = const {}]) => {
            'source_integration': {'job_id': 'j', 'provider': 'google_drive'},
            ...over,
          };
      var newer = true;
      api.answers['fn_check_source_freshness'] = () async => (
            200,
            {
              'checked': true,
              'provider': 'google_drive',
              'newer_at_provider': newer,
            }
          );
      final queued = Completer<(int, Object)>();
      api.answers['fn_update_from_source'] = () => queued.future;
      reads.doc = _doc(cloud());
      await open(tester, [_doc(cloud())]);
      expect(find.text('Update from source'), findsOneWidget);
      await tester.tap(find.text('Update from source'));
      await settle(tester);
      // The row moves before the answer lands.
      await show(tester, [_doc(cloud({'status': 'queued'}))]);
      queued.complete((202, {'ok': true}));
      await settle(tester);
      newer = false;
      reads
        ..doc = _doc(cloud({'processed_at': 2000}))
        ..chunks = _new;
      await show(tester, [_doc(cloud({'processed_at': 2000}))]);
      expect(find.textContaining('A newer version of this file'), findsNothing);
    });
  });

  group('while the manuscript is saving', () {
    late Completer<(int, Object)> save;

    Future<GoRouter> saving(WidgetTester tester) async {
      // Made in the test's own zone, so its answer lands when time is pumped.
      save = Completer<(int, Object)>();
      api.answers['fn_update_content'] = () => save.future;
      final router = await open(tester, [_doc()]);
      await typeInto(tester, 'Corrected.');
      await tester.tap(button('Save & re-index'));
      await settle(tester);
      expect(api.asked.where((n) => n == 'fn_update_content'), hasLength(1));
      return router;
    }

    testWidgets('the passages take no more words, and their controls are held',
        (tester) async {
      await saving(tester);
      expect(tester.widget<TextField>(field()).readOnly, isTrue);
      expect(
          tester
              .widget<IconButton>(find.ancestor(
                  of: find.byTooltip('Remove passage').first,
                  matching: find.byType(IconButton)))
              .onPressed,
          isNull);
      final panel = find.byType(ManuscriptPanel);
      int fields() => tester
          .widgetList(
              find.descendant(of: panel, matching: find.byType(TextField)))
          .length;
      final asSent = fields();
      for (final label in ['Merge up', 'Split here']) {
        final c = find.textContaining(label);
        if (c.evaluate().isEmpty) continue;
        await tester.tap(c.first, warnIfMissed: false);
        await settle(tester);
        expect(fields(), asSent, reason: '$label moved a passage mid-save');
      }
      save.complete(_refused('Not now.'));
      await settle(tester);
      expect(find.text('Not now.'), findsOneWidget);
      expect(tester.widget<TextField>(field()).readOnly, isFalse);
      expect(text(tester), contains('Corrected.'));
    });

    testWidgets(
        'the row that moves as it is saved does not bring the old words back',
        (tester) async {
      await saving(tester);
      reads
        ..chunks = [_passage('c1', 'Corrected.', 0), _old[1]]
        ..hold = true;
      save.complete((200, {'ok': true}));
      await settle(tester);
      await show(tester, [_doc({'word_count': 41})]);
      expect(text(tester), contains('Corrected.'));
      expect(text(tester), isNot(contains('old first passage.')));
      reads.held.last.complete();
      await settle(tester);
      expect(text(tester), contains('orrected.'));
      expect(text(tester), isNot(contains('old first passage.')));
      expect(find.text('Text edited'), findsNothing);
    });

    testWidgets(
        'a leave waits for the answer: saved, it goes, and nothing says the '
        'edits were not sent', (tester) async {
      final router = await saving(tester);
      router.go('/sources');
      await settle(tester);
      expect(find.text('Discard your edits?'), findsNothing);
      expect(find.text('the Library'), findsNothing);
      reads.chunks = [_passage('c1', 'Corrected.', 0), _old[1]];
      save.complete((200, {'ok': true}));
      await settle(tester);
      expect(find.text('the Library'), findsOneWidget);
    });

    testWidgets('refused, the leave asks', (tester) async {
      final router = await saving(tester);
      router.go('/sources');
      await settle(tester);
      expect(find.text('Discard your edits?'), findsNothing);
      save.complete(_refused('Not now.'));
      await settle(tester);
      expect(find.text('Discard your edits?'), findsOneWidget);
      expect(find.text('the Library'), findsNothing);
    });

    testWidgets('saved, and only the read after it refused: not "Failed to save"',
        (tester) async {
      await saving(tester);
      reads.refuse = true;
      save.complete((200, {'ok': true}));
      await settle(tester);
      expect(find.text('Failed to save.'), findsNothing);
      expect(find.text('This source could not be loaded.'), findsOneWidget);
    });
  });
}
