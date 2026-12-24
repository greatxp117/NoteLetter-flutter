/// A setting has one home (component-kit.md §28; Xavier, 2026-12-23), web's
/// `tests/contract/one-home.test.js` on this client.
///
/// Four pages had grown a gear whose panel was a copy of settings that live
/// elsewhere: Source details repeated Summary style, Library settings was two
/// of Settings' groups, and Home and Letters each repeated Letter settings.
/// Nothing failed, because every copy wrote the right key. Held here:
///   1. only a shelf's page has a settings button, for *Edit shelf*;
///   2. each stored setting is written from its one page (and onboarding,
///      where a reader first meets them);
///   3. a source's Shelves and Priority stand on its sheet, between its
///      sections and its catalog card, and a source not read yet offers
///      neither;
///   4. a settings page opened by a link names the page the link was on.
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_app/models/activity_item.dart';
import 'package:flutter_app/models/chunk.dart';
import 'package:flutter_app/models/document.dart';
import 'package:flutter_app/pages/reader_page.dart';
import 'package:flutter_app/services/api_service.dart';
import 'package:flutter_app/services/firestore_service.dart';
import 'package:flutter_app/shared/local_flags.dart';
import 'package:flutter_app/shared/reader_origin.dart';
import 'package:flutter_app/state/documents_notifier.dart';
import 'package:flutter_app/state/review_inbox.dart';
import 'package:flutter_app/state/tags_notifier.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit.dart';

import 'home_harness.dart' show HomeReads, homeInbox;
import 'sources_harness.dart' show StubTags;

Map<String, String> _lib() => {
  for (final f in Directory('lib').listSync(recursive: true))
    if (f is File && f.path.endsWith('.dart'))
      f.path.substring('lib/'.length): f.readAsStringSync(),
};

class _Reads extends HomeReads {
  _Reads(this.doc);
  final Document doc;

  @override
  Future<(Document, List<Chunk>, Future<ReadLogged?>)?> getReaderDocument(
    String docId,
  ) async => (doc, const <Chunk>[], Future<ReadLogged?>.value(null));

  @override
  Stream<List<ActivityItem>> subscribeSourceActivity(
    String docId, {
    int limit = 100,
  }) => const Stream.empty();
}

/// The sections' own calls, unanswered: nothing here reads one.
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

Document _doc([Map<String, dynamic> extra = const {}]) =>
    Document.fromJson('doc-1', {
      'user_id': 'u1',
      'title': 'Four photographs',
      'type': 'article',
      'status': 'complete',
      'word_count': 40,
      'source_priority': 0.5,
      ...extra,
    });

/// At 1000 wide: no rail, whose own reads this file is not about.
Future<void> _open(WidgetTester tester, Document doc) async {
  tester.view.physicalSize = const Size(1000, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  FirestoreService.instance = _Reads(doc);
  addTearDown(FirestoreService.resetInstance);
  KitPageTools.instance.reset();
  final router = GoRouter(
    initialLocation: '/reader/doc-1',
    routes: [
      GoRoute(
        path: '/reader/:id',
        builder: (_, _) => const ReaderPage(docId: 'doc-1'),
      ),
    ],
  );
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<DocumentsNotifier>(
          create: (_) => DocumentsNotifier(),
        ),
        ChangeNotifierProvider<TagsNotifier>(create: (_) => StubTags(const [])),
        ChangeNotifierProvider<ReviewInbox>(create: (_) => homeInbox()),
      ],
      child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
    ),
  );
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// What the page's sheet holds, in the order it stands: a label's words, or a
/// part's type.
List<String> _sheet(WidgetTester tester) {
  final body = tester.widget<KitDPage>(find.byType(KitDPage)).sheet!.body;
  return [
    for (final w in (body as Column).children)
      w is KitDLabel ? w.text : '${w.runtimeType}',
  ];
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    LocalFlags.resetForTest();
    ApiService.instance.tokenProvider = () async => 'test-token';
    ApiService.instance.httpClientAdapter = _Silent();
  });
  tearDown(() => ApiService.instance.resetTestSeams());

  group('a setting has one home', () {
    final files = _lib();
    List<String> holding(RegExp re) => [
      for (final e in files.entries)
        if (re.hasMatch(e.value)) e.key,
    ]..sort();

    test('only a shelf hands its page a settings button', () {
      expect(files.length, greaterThan(100), reason: 'the walk read nothing');
      expect(
        holding(RegExp(r'settings:\s*(\w+\s*\?\s*)?KitPageSettings\(')),
        ['pages/tags/shelf_page.dart'],
      );
    });

    test('each stored setting is written from one page, and from onboarding',
        () {
      expect(
        holding(RegExp(r'\.setScheduledDelivery\(')),
        ['pages/letter_settings_page.dart'],
      );
      expect(
        holding(RegExp(r'\bSummariesSection\(')),
        ['pages/settings/summaries_section.dart', 'pages/settings_page.dart'],
      );
      expect(
        holding(RegExp(r'\bSourcesSection\(')),
        ['pages/settings/sources_section.dart', 'pages/settings_page.dart'],
      );
    });
  });

  group('the source page', () {
    testWidgets('sets Shelves and Priority between its sections and its '
        'catalog card', (tester) async {
      await _open(tester, _doc());
      final l = _sheet(tester);
      final at = l.indexOf('KitContents');
      expect(at, greaterThan(0), reason: '$l');
      expect(l.sublist(at, at + 5), [
        'KitContents',
        'Shelves',
        'KitShelfChipEditor',
        'SourcePriorityRow',
        'KitFigures',
      ], reason: '$l');
      expect(KitPageTools.instance.settings, isNull);
    });

    testWidgets('offers neither until the source has been read',
        (tester) async {
      await _open(tester, _doc({'status': 'processing'}));
      expect(_sheet(tester), contains('KitContents'));
      expect(_sheet(tester), isNot(contains('Shelves')));
      expect(_sheet(tester), isNot(contains('SourcePriorityRow')));
    });
  });

  group('the way back from a settings page', () {
    test('names the page the link was on', () {
      expect(settingsFrom('/letters/settings', '/'), '/letters/settings?from=%2F');
      expect(namedOrigin('/')?.label, 'Home');
      expect(
        namedOrigin('/reader/doc-1', documents: [_doc()])?.label,
        'Four photographs',
      );
    });

    test('names nothing it was not told: the page falls back to its parent', () {
      expect(namedOrigin(null), isNull);
      expect(namedOrigin('settings'), isNull);
      expect(namedOrigin('https://example.com'), isNull);
      expect(namedOrigin('//example.com'), isNull);
    });
  });
}
