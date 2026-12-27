// A page opened for one thing and then for another is the OTHER thing's page.
//
// go_router keys a page by its route pattern, so `/reader/a` then `/reader/b`
// updated one page in place: the second address stood over the first source's
// title, text, shelves and open edits, and its controls wrote to the second.
// Driven through the app's own route table ([appRoutes]); a table written here
// would be the wire nobody connected.
import 'dart:async';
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
import 'package:flutter_app/models/import_job.dart';
import 'package:flutter_app/models/study.dart';
import 'package:flutter_app/pages/reader/manuscript_panel.dart';
import 'package:flutter_app/pages/sources/service_page.dart';
import 'package:flutter_app/router.dart';
import 'package:flutter_app/services/api_service.dart';
import 'package:flutter_app/services/firestore_service.dart';
import 'package:flutter_app/shared/leave_guard.dart';
import 'package:flutter_app/state/cloud_notifier.dart';
import 'package:flutter_app/state/documents_notifier.dart';
import 'package:flutter_app/state/org_notifier.dart';
import 'package:flutter_app/state/review_inbox.dart';
import 'package:flutter_app/state/tags_notifier.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit.dart';

import 'home_harness.dart' show HomeReads, homeInbox;
import 'sources_harness.dart' show QuietCloud, StubTags;

GoRoute _route(String path) {
  GoRoute? found;
  void walk(List<RouteBase> routes) {
    for (final r in routes) {
      if (r is GoRoute && r.path == path) found = r;
      walk(r.routes);
    }
  }

  walk(appRoutes());
  return found!;
}

class _Reads extends HomeReads {
  final sessionsAsked = <String>[];

  /// A source whose read never answers.
  String? unread;

  @override
  Future<(Document, List<Chunk>, Future<ReadLogged?>)?> getReaderDocument(
    String docId,
  ) async => docId == unread ? await Completer<Never>().future : (
    Document.fromJson(docId, {
      'user_id': 'u1',
      'title': 'Source $docId',
      'type': 'article',
      'status': 'complete',
      'word_count': 40,
    }),
    [
      Chunk.fromJson({
        'chunk_id': '$docId-1',
        'document_id': docId,
        'chunk_index': 0,
        'text': 'The first passage of $docId.',
        'html': '<p>The first passage of $docId.</p>',
      }),
    ],
    Future<ReadLogged?>.value(null),
  );

  @override
  Future<List<String>> logChunksRead(
    String documentId,
    List<String> chunkIds,
  ) async => const [];

  @override
  Stream<List<ActivityItem>> subscribeSourceActivity(
    String docId, {
    int limit = 100,
  }) => const Stream.empty();

  @override
  Stream<StudySession?> subscribeStudySession(String id) {
    sessionsAsked.add(id);
    return Stream.value(StudySession(
      id: id,
      programId: 'p',
      programTitle: 'Session $id',
      status: 'sent',
      items: const [],
      responses: const {},
    ));
  }

  @override
  Stream<List<ImportJob>> subscribeCloudImportJobs({int limit = 50}) =>
      Stream.value(const []);

  @override
  Stream<List<StudyProgram>> subscribeStudyPrograms() => Stream.value([
    for (final id in ['a', 'b'])
      StudyProgram(
        id: id,
        title: 'Program $id',
        documentIds: const ['d1'],
        enabled: true,
        status: 'active',
      ),
  ]);
}

class _Org extends OrgNotifier {
  @override
  void start() {}
}

class _Silent implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) => Completer<ResponseBody>().future;

  @override
  void close({bool force = false}) {}
}

void main() {
  late _Reads reads;
  setUpAll(() =>
      VisibilityDetectorController.instance.updateInterval = Duration.zero);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ApiService.instance.tokenProvider = () async => 'test-token';
    ApiService.instance.httpClientAdapter = _Silent();
    FirestoreService.instance = reads = _Reads();
  });
  tearDown(() {
    ApiService.instance.resetTestSeams();
    FirestoreService.resetInstance();
    LeaveGuard.clear();
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<GoRouter> open(WidgetTester tester, String path, String at) async {
    tester.view.physicalSize = const Size(1000, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    KitPageTools.instance.reset();
    final router = GoRouter(initialLocation: at, routes: [
      GoRoute(path: '/sources', builder: (_, _) => const Text('the Library')),
      _route(path),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<DocumentsNotifier>(
            create: (_) => DocumentsNotifier()),
        ChangeNotifierProvider<TagsNotifier>(create: (_) => StubTags(const [])),
        ChangeNotifierProvider<ReviewInbox>(create: (_) => homeInbox()),
        ChangeNotifierProvider<CloudNotifier>(create: (_) => QuietCloud()),
        ChangeNotifierProvider<OrgNotifier>(create: (_) => _Org()),
      ],
      child: MaterialApp.router(
        theme: AppTheme.light,
        routerConfig: router,
        // The shell's own paper, which the pages' fields stand on.
        builder: (_, child) => Material(child: child),
      ),
    ));
    await settle(tester);
    return router;
  }

  testWidgets('the reader: the second source, not the first under its address',
      (tester) async {
    final router = await open(tester, '/reader/:docId', '/reader/a');
    expect(find.text('Source a'), findsWidgets);
    router.go('/reader/b');
    await settle(tester);
    expect(find.text('Source b'), findsWidgets);
    expect(find.text('Source a'), findsNothing);
  });

  group('two sources open, one over the other, the first with unsaved edits',
      () {
    const ask = 'Discard your edits?';

    Future<GoRouter> editingAUnderB(WidgetTester tester) async {
      final router = await open(tester, '/reader/:docId', '/reader/a');
      await tester.tap(find.text('Edit text'));
      await settle(tester);
      await tester.enterText(
          find
              .descendant(
                  of: find.byType(ManuscriptPanel),
                  matching: find.byType(TextField))
              .first,
          'Retyped.');
      await settle(tester);
      expect(find.text('Text edited'), findsOneWidget);
      router.push('/reader/b');
      await settle(tester);
      expect(find.text('Source b'), findsWidgets);
      return router;
    }

    testWidgets('leaving the second asks nothing: it holds no edits',
        (tester) async {
      final router = await editingAUnderB(tester);
      router.pop();
      await settle(tester);
      expect(find.text(ask), findsNothing);
      expect(find.text('Text edited'), findsOneWidget);
    });

    testWidgets('back on the first, leaving it asks', (tester) async {
      final router = await editingAUnderB(tester);
      router.pop();
      await settle(tester);
      router.go('/sources');
      await settle(tester);
      expect(find.text(ask), findsOneWidget,
          reason: 'the second source took the first one\'s guard with it');
      await tester.tap(find.text('Stay and keep editing'));
      await settle(tester);
      expect(find.text('Text edited'), findsOneWidget);
    });

    testWidgets('leaving both at once asks for the first', (tester) async {
      final router = await editingAUnderB(tester);
      router.go('/sources');
      await settle(tester);
      expect(find.text(ask), findsOneWidget);
    });

    testWidgets('leaving the second while it is still read asks nothing',
        (tester) async {
      reads.unread = 'b';
      final router = await open(tester, '/reader/:docId', '/reader/a');
      LeaveGuard.register((_) async => throw StateError('the first was asked'),
          page: () => const ValueKey('/reader/:docId'));
      router.push('/reader/b');
      await settle(tester);
      router.pop();
      await settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('Source a'), findsWidgets);
    });
  });

  testWidgets('a study session: the second one is asked for, and drawn',
      (tester) async {
    final router =
        await open(tester, '/study/session/:sessionId', '/study/session/a');
    expect(reads.sessionsAsked, ['a']);
    router.go('/study/session/b');
    await settle(tester);
    expect(reads.sessionsAsked, ['a', 'b']);
    expect(find.textContaining('Session b'), findsWidgets);
    expect(find.textContaining('Session a'), findsNothing);
  });

  testWidgets('a study program: the form is the second one\'s', (tester) async {
    final router = await open(tester, '/study/:programId', '/study/a');
    String title() => tester
        .widgetList<EditableText>(find.byType(EditableText))
        .first
        .controller
        .text;
    expect(title(), 'Program a');
    router.go('/study/b');
    await settle(tester);
    expect(title(), 'Program b',
        reason: 'Save sends this title to the program in the address');
  });

  testWidgets('a service: nothing of the first one\'s page is kept',
      (tester) async {
    final router =
        await open(tester, '/sources/:provider', '/sources/google_drive');
    State page() =>
        tester.state(find.byType(ServicePage, skipOffstage: false));
    final first = page();
    router.go('/sources/notion');
    await settle(tester);
    expect(identical(page(), first), isFalse,
        reason: 'its sync settings form keeps the first service\'s choices');
  });
}
