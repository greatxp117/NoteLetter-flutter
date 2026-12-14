/// **Favorite a passage** (5.110.0, ADR-303; `screens/reader.md` §Favorite a
/// passage, `screens/search.md` §Score explainer) — web's `ManuscriptPanel`
/// `toggleFavorite`, `tests/contract/passage-favorite.test.js` and the
/// explainer's favorite rows in `search-score-explainer.test.js`.
///
/// 1. Every Manuscript passage at rest carries Favorite at the START of its
///    foot — read or not — and none while editing.
/// 2. The state drawn is the STORED one: `favorited_at` draws it on.
/// 3. A press sends the state WANTED (never a toggle).
/// 4. Write before you move: *Saving…* and held while the call is out; the
///    star turns only on the answer, and the answer's `favoritedAt` lands. A
///    refusal draws the server's sentence as §14.2 and nothing turns.
/// 5. Search: a favorite's Source-priority row draws its bar and says why,
///    never *default*, which would name the 0.80 as the source's.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' show Tristate;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_app/models/cohesive_reading.dart';
import 'package:flutter_app/models/document.dart';
import 'package:flutter_app/models/search_result.dart';
import 'package:flutter_app/pages/reader/manuscript_panel.dart';
import 'package:flutter_app/pages/search/score_explainer.dart';
import 'package:flutter_app/services/api_service.dart';
import 'package:flutter_app/services/firestore_service.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit_busy_mark.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixtures.dart';
import 'package:flutter_app/widgets/kit/kit_icon.dart';

const _stamp = 1765380000000;

/// Each `fn_set_passage_favorite` call, answered when the test says so.
class _Backend implements HttpClientAdapter {
  final List<(Map<String, dynamic>, Completer<(int, Object?)>)> calls = [];

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    expect(options.uri.path, endsWith('/fn_set_passage_favorite'));
    final c = Completer<(int, Object?)>();
    calls.add(((options.data as Map).cast<String, dynamic>(), c));
    final (status, body) = await c.future;
    return ResponseBody.fromString(jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType]
    });
  }

  /// Answers the last call as the server would: the stored state.
  void answer({int? at}) {
    final (body, c) = calls.last;
    c.complete((200, {'chunkId': body['chunkId'], 'favoritedAt': at}));
  }

  @override
  void close({bool force = false}) {}
}

/// Answers the dwell's writes with nothing, so no passage turns read here.
class _NoReads extends FirestoreService {
  _NoReads() : super.stub();
  @override
  Future<List<String>> logChunksRead(String documentId, List<String> ids) =>
      Completer<List<String>>().future;
}

Chunk _chunk(String id, int index, String text,
        {int viewCount = 0, int? favoritedAt}) =>
    Chunk.fromJson({
      'chunk_id': id,
      'document_id': 'doc-1',
      'chunk_index': index,
      'text': text,
      'html': '<p>$text</p>',
      'view_count': viewCount,
      'favorited_at': ?favoritedAt,
    });

final _chunks = [
  _chunk('c1', 0, 'One worth keeping.'),
  _chunk('c2', 1, 'Already a favorite.', viewCount: 1, favoritedAt: _stamp),
];

Map<String, dynamic> _body(String suite, String id) {
  final s = loadSuite('api/$suite')!;
  final c = (s['cases'] as List).firstWhere((c) => (c as Map)['id'] == id)
      as Map;
  return ((c['response'] as Map)['body'] as Map).cast<String, dynamic>();
}

void main() {
  late _Backend backend;

  setUp(() {
    backend = _Backend();
    ApiService.instance
      ..tokenProvider = (() async => 'test-token')
      ..httpClientAdapter = backend;
    FirestoreService.instance = _NoReads();
    ManuscriptPanel.debugPauseDwell = true;
  });
  tearDown(() {
    ApiService.instance.resetTestSeams();
    FirestoreService.resetInstance();
    ManuscriptPanel.debugPauseDwell = false;
  });

  Widget panel(List<Chunk> chunks) => MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: SingleChildScrollView(
            child: ManuscriptPanel(
              docId: 'doc-1',
              doc: Document.fromJson('doc-1', {
                'user_id': 'u1',
                'title': 'Two passages',
                'type': 'article',
                'status': 'complete',
              }),
              chunks: chunks,
              onSaved: () async {},
              onChunksRead: (_) {},
            ),
          ),
        ),
      );

  Future<void> pump(WidgetTester tester, [List<Chunk>? chunks]) async {
    await tester.binding.setSurfaceSize(const Size(1000, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(panel(chunks ?? _chunks));
    await tester.pump();
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 30));
  }

  /// Dio's interceptors and the adapter run across a few timer turns; a
  /// bounded loop, since the busy mark animates (no pumpAndSettle).
  Future<void> flush(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  Finder fav(String id) => find.byKey(ValueKey('ms-fav-$id'));
  bool isOn(WidgetTester tester, String id) {
    final icon = tester.widget<KitIcon>(
        find.descendant(of: fav(id), matching: find.byType(KitIcon)));
    final on = icon.icon == Icons.star_rounded;
    final toggled = tester
        .getSemantics(fav(id))
        .flagsCollection
        .isToggled;
    expect(toggled == Tristate.isTrue, on,
        reason: '$id: the pressed state and the star agree');
    return on;
  }

  String label(WidgetTester tester, String id) => tester
      .widget<Text>(find.descendant(of: fav(id), matching: find.byType(Text)))
      .data!;

  group('the reader', () {
    testWidgets('sits at the start of every passage foot at rest, read or '
        'not', (tester) async {
      await pump(tester);
      for (final id in ['c1', 'c2']) {
        expect(fav(id), findsOneWidget, reason: '$id: no Favorite');
        expect(label(tester, id), 'Favorite');
      }
      // On the unread passage, Favorite opens the line Mark as read ends.
      final mark = find.byKey(const ValueKey('ms-readmark-c1'));
      expect(tester.getTopLeft(fav('c1')).dx,
          lessThan(tester.getTopLeft(mark).dx));
      expect(tester.getCenter(fav('c1')).dy,
          moreOrLessEquals(tester.getCenter(mark).dy, epsilon: 1));
      // On the read one it keeps the start, where it stood.
      expect(tester.getTopLeft(fav('c2')).dx,
          moreOrLessEquals(tester.getTopLeft(fav('c1')).dx));
      await unmount(tester);
    });

    testWidgets('draws the STORED state: on for a chunk with favorited_at, '
        'the offer otherwise', (tester) async {
      await pump(tester);
      expect(isOn(tester, 'c1'), isFalse);
      expect(isOn(tester, 'c2'), isTrue);
      await unmount(tester);
    });

    testWidgets('sends the state wanted, and turns only when the answer '
        'arrives', (tester) async {
      await pump(tester);
      await tester.tap(fav('c1'));
      await flush(tester);
      expect(backend.calls.single.$1, {'chunkId': 'c1', 'favorite': true});
      // In flight: held, saying so, and NOT yet on.
      expect(find.descendant(of: fav('c1'), matching: find.text('Saving')),
          findsOneWidget);
      expect(tester.getSemantics(fav('c1')).flagsCollection.isEnabled,
          Tristate.isFalse);
      expect(find.descendant(of: fav('c1'), matching: find.byType(KitIcon)),
          findsOneWidget,
          reason: 'a leading glyph stays: the star keeps its place');
      final busy =
          find.descendant(of: fav('c1'), matching: find.byType(KitBusyMark));
      expect(busy, findsOneWidget);
      expect(
          tester.getTopLeft(busy).dx,
          greaterThanOrEqualTo(tester
              .getTopRight(find.descendant(
                  of: fav('c1'), matching: find.text('Saving')))
              .dx),
          reason: 'the quill ellipsis follows the label (kit §6.1)');
      await tester.tap(fav('c1'), warnIfMissed: false);
      await flush(tester);
      expect(backend.calls, hasLength(1), reason: 'held while it flies');

      backend.answer(at: _stamp);
      await flush(tester);
      expect(isOn(tester, 'c1'), isTrue);
      expect(label(tester, 'c1'), 'Favorite');
      await unmount(tester);
    });

    // The dwell rule's fold-in hands the panel NEW chunks whenever a passage
    // turns read, still carrying the favorited_at read at open. A confirmed
    // answer must outlive that refresh, in both directions.
    testWidgets('a confirmed answer survives a new chunks prop that still '
        'carries the old state', (tester) async {
      await pump(tester);
      await tester.tap(fav('c1'));
      await flush(tester);
      backend.answer(at: _stamp);
      await flush(tester);
      await tester.tap(fav('c2'));
      await flush(tester);
      expect(backend.calls.last.$1, {'chunkId': 'c2', 'favorite': false});
      backend.answer(at: null);
      await flush(tester);

      await tester.pumpWidget(panel([
        for (final c in _chunks) c.withChunkRead(),
      ]));
      await tester.pump();
      expect(isOn(tester, 'c1'), isTrue);
      expect(isOn(tester, 'c2'), isFalse);
      await unmount(tester);
    });

    testWidgets('a refusal draws the server\'s sentence beside the control, '
        'and nothing turns', (tester) async {
      await pump(tester);
      await tester.tap(fav('c1'));
      await flush(tester);
      backend.calls.single.$2.complete((
        404,
        _body('passage-favorite', 'passage-favorite:missing-passage'),
      ));
      await flush(tester);
      expect(find.text('This passage no longer exists.'), findsOneWidget);
      expect(isOn(tester, 'c1'), isFalse);
      expect(label(tester, 'c1'), 'Favorite');
      expect(tester.getSemantics(fav('c1')).flagsCollection.isEnabled,
          Tristate.isTrue);

      // A second press clears the sentence while it tries again.
      await tester.tap(fav('c1'));
      await flush(tester);
      expect(find.text('This passage no longer exists.'), findsNothing);
      backend.answer(at: _stamp);
      await flush(tester);
      expect(isOn(tester, 'c1'), isTrue);
      await unmount(tester);
    });

    testWidgets('is not offered while editing', (tester) async {
      await pump(tester);
      await tester.tap(find.text('Edit text'));
      await tester.pump();
      expect(find.text('Favorite'), findsNothing);
      await unmount(tester);
    });
  });

  group('the answers', () {
    test('a chunk reads favorited_at; absent is not a favorite', () {
      expect(_chunks[1].favoritedAt, _stamp);
      expect(_chunks[0].favoritedAt, isNull);
      expect(_chunks[1].withChunkRead().favoritedAt, _stamp,
          reason: 'the dwell fold-in keeps it');
    });

    test('search and the cohesive reading carry `favorite`', () {
      final raw = ((_body('search', 'search:recipes-query')['results'] as List)
              .first as Map)
          .cast<String, dynamic>();
      expect(raw['favorite'], isFalse);
      expect(SearchResult.fromJson(raw).favorite, isFalse);
      expect(SearchResult.fromJson({...raw, 'favorite': true}).favorite,
          isTrue);
      final sections =
          _body('search-cohesive', 'cohesive:normal')['sections'] as List;
      final p = (((sections.first as Map)['passages'] as List).first as Map)
          .cast<String, dynamic>();
      expect(CohesivePassage.fromJson(p).favorite, isFalse);
      expect(CohesivePassage.fromJson({...p, 'favorite': true}).favorite,
          isTrue);
    });
  });

  group('the score explainer', () {
    Future<void> open(WidgetTester tester,
        {required bool? set, required bool favorite, double sp = 0.8}) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Center(
            child: SearchScoreAnchor(
              score: 0.9142,
              cosine: 0.9428,
              sourcePriority: sp,
              sourcePrioritySet: set,
              favorite: favorite,
              child: const Text('0.91'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('0.91'));
      await tester.pump(const Duration(milliseconds: 200));
    }

    const hint = 'You favorited this passage, so it counts at least as High.';

    testWidgets('a favorite on an unweighted source draws the bar at 0.80 and '
        'says why — never default', (tester) async {
      await open(tester, set: false, favorite: true);
      expect(find.textContaining('default ·'), findsNothing);
      expect(find.text(hint), findsOneWidget);
      expect(find.text('0.1600'), findsOneWidget,
          reason: 'the contribution is the measured 0.2 × 0.80');
    });

    testWidgets('a favorite on a weighted source says why too',
        (tester) async {
      await open(tester, set: true, favorite: true, sp: 1.0);
      expect(find.text(hint), findsOneWidget);
      expect(find.text('The weight you gave this source.'), findsNothing);
    });

    testWidgets('not a favorite: the rows as before', (tester) async {
      await open(tester, set: false, favorite: false, sp: 0.5);
      expect(find.text('default · 0.50'), findsOneWidget);
      expect(find.text(hint), findsNothing);
    });
  });
}
