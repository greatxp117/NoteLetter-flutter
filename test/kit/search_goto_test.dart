// Search's *Go to* and when the passages search runs (screens/search.md §Go
// to, §When the passages search runs; Xavier 2026-12-21: "Search needs to be
// app wide, ie can pull up the page for a shelf or a guide or anything. This
// might mean only using the vector search when needed").
//
// What each group proves:
//   · the matcher — a whole name beats its start beats its words; an alias
//     names a setting; one strong match holds the pause back; one word waits
//     for Return; punctuation and case are not a difference.
//   · the page — typing draws Go to and makes no request; a pause over two
//     words runs the passages search once; a name that matched outright does
//     not; Return always does; a shelf's row opens its page.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_app/models/document.dart';
import 'package:flutter_app/models/tag.dart';
import 'package:flutter_app/pages/search/go_to.dart';
import 'package:flutter_app/pages/search_page.dart';
import 'package:flutter_app/services/firestore_service.dart';
import 'package:flutter_app/shared/document_window.dart';
import 'package:flutter_app/shared/local_flags.dart';
import 'package:flutter_app/state/documents_notifier.dart';
import 'package:flutter_app/state/search_notifier.dart';
import 'package:flutter_app/state/tags_notifier.dart';
import 'package:flutter_app/theme/app_theme.dart';

class _Reads extends FirestoreService {
  _Reads() : super.stub();

  @override
  String? get currentUid => 'u1';

  @override
  Stream<List<Document>> subscribeDocuments({int limit = documentWindow}) =>
      Stream.value(const [
        Document(
          id: 'doc-braise',
          userId: 'u1',
          title: 'The Craft of Braising',
          type: 'pdf',
          status: DocumentStatus.complete,
          chunkCount: 4,
          viewCount: 1,
          tagIds: [],
        ),
      ]);

  @override
  Stream<List<Tag>> subscribeTags() => Stream.value(const [
    Tag(id: 't-fin', userId: 'u1', title: 'Finance', color: 'ink-300'),
  ]);
}

class _Search extends SearchNotifier {
  final List<String> asked = [];

  @override
  bool get isLoading => false;

  @override
  Future<void> search(
    String query, {
    List<String>? sourceTypes,
    int limit = 10,
  }) async {
    asked.add(query);
    notifyListeners();
  }
}

Future<void> _frames(WidgetTester tester, [int n = 8]) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<GoRouter> _pump(WidgetTester tester, _Search search) async {
  tester.view.physicalSize = const Size(402, 874);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  FirestoreService.instance = _Reads();
  addTearDown(FirestoreService.resetInstance);
  final router = GoRouter(
    initialLocation: '/search',
    routes: [
      GoRoute(
        path: '/search',
        builder: (_, _) => const Scaffold(body: SearchPage()),
      ),
      GoRoute(
        path: '/shelves/:id',
        builder: (_, s) => Text('shelf ${s.pathParameters['id']}'),
      ),
      GoRoute(
        path: '/settings/appearance',
        builder: (_, _) => const Text('appearance page'),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<SearchNotifier>.value(value: search),
        ChangeNotifierProvider(create: (_) => DocumentsNotifier()),
        ChangeNotifierProvider(create: (_) => TagsNotifier()),
      ],
      child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
    ),
  );
  await _frames(tester);
  return router;
}

Finder _row(GoToKind kind, String title) =>
    find.byKey(ValueKey('goto-${kind.name}-$title'));

void main() {
  final all = [
    ...goToPages(aiOn: true),
    ...goToSettings,
    ...goToShelves(const [
      Tag(id: 't-fin', userId: 'u1', title: 'Finance', color: 'ink-300'),
    ]),
  ];

  group('the matcher', () {
    test('a whole name, then its start, then its words; an alias names a '
        'setting', () {
      expect(goToMatches('settings', all).first.title, 'Settings');
      expect(goToMatches('lett', all).first.title, 'Letters');
      expect(goToMatches('theme', all).first.title, 'Appearance');
      expect(goToMatches('dark mode', all).first.title, 'Appearance');
      // The librarian is its setting, not Ask (Xavier, 2026-12-26).
      for (final q in ['librarian', 'mission']) {
        final hit = goToMatches(q, all).first;
        expect(hit.title, 'Your letter’s purpose');
        expect(hit.route, '/letters/settings?at=librarian');
      }
      expect(goToMatches('fin', all).map((g) => g.title), contains('Finance'));
      expect(goToMatches('zzzz', all), isEmpty);
      expect(goToMatches('  ', all), isEmpty);
    });

    test('case, curly quotes and dashes are not a difference', () {
      expect(goToFold('“Letter”—Settings!'), 'letter settings');
      expect(goToMatches('LETTER SETTINGS', all).first.title,
          'Letter settings');
    });

    test('one strong match holds the pause back; one word waits for '
        'Return; two words of a question search on a pause', () {
      expect(goToStrong('appearance', all)?.title, 'Appearance');
      expect(goToStrong('letter settings', all)?.title, 'Letter settings');
      expect(goToSearchesOnPause('letter settings', all), isFalse);
      expect(goToSearchesOnPause('braising', all), isFalse,
          reason: 'one word is usually a name');
      expect(goToSearchesOnPause('notes on habit formation', all), isTrue);
      expect(
        goToStrong('s', all),
        isNull,
        reason: 'the start of several names is no one place',
      );
    });

    test('Ask is not a destination while generative AI is off', () {
      expect(
        goToPages(aiOn: false).map((g) => g.title),
        isNot(contains('Ask')),
      );
    });
  });

  group('the page', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      LocalFlags.resetForTest();
    });

    testWidgets('typing draws Go to and asks nothing; a shelf\'s row opens '
        'its page', (tester) async {
      final search = _Search();
      final router = await _pump(tester, search);
      await tester.enterText(find.byType(TextField), 'fin');
      await _frames(tester, 20);
      expect(find.byKey(const ValueKey('search-goto')), findsOneWidget);
      expect(_row(GoToKind.shelf, 'Finance'), findsOneWidget);
      expect(search.asked, isEmpty, reason: 'no request while typing');
      expect(
        find.text('Press Return to search your passages by meaning.'),
        findsOneWidget,
      );
      await tester.tap(_row(GoToKind.shelf, 'Finance'));
      await _frames(tester);
      expect(router.state.uri.path, '/shelves/t-fin');
      expect(find.text('shelf t-fin'), findsOneWidget);
    });

    testWidgets('a source is found by its title', (tester) async {
      await _pump(tester, _Search());
      await tester.enterText(find.byType(TextField), 'braising');
      await _frames(tester, 20);
      expect(_row(GoToKind.source, 'The Craft of Braising'), findsOneWidget);
    });

    testWidgets('a pause over two words runs the passages search once', (
      tester,
    ) async {
      final search = _Search();
      await _pump(tester, search);
      await tester.enterText(find.byType(TextField), 'notes on habit');
      await tester.pump(const Duration(milliseconds: 300));
      expect(search.asked, isEmpty, reason: 'not before the pause');
      await tester.enterText(find.byType(TextField), 'notes on habit formation');
      await tester.pump(SearchPageTiming.pause);
      await _frames(tester);
      expect(search.asked, ['notes on habit formation']);
    });

    testWidgets('a name matched outright waits for Return; Return asks', (
      tester,
    ) async {
      final search = _Search();
      await _pump(tester, search);
      await tester.enterText(find.byType(TextField), 'letter settings');
      await tester.pump(SearchPageTiming.pause * 2);
      await _frames(tester);
      expect(search.asked, isEmpty);
      expect(_row(GoToKind.setting, 'Letter settings'), findsOneWidget);
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await _frames(tester);
      expect(search.asked, ['letter settings']);
    });
  });
}
