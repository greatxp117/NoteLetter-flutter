// A passage is shelved by its own words (F-242; contract 5.115.0, ADR-310;
// features/passage-shelves.md, data-model.md §/chunks, library.md §A shelf,
// reader.md §Per-chunk shelves; web tests/contract/passage-shelves.test.js).
//
// 1. The read rule: ((source shelves ∪ auto_tag_ids) − removed) ∪ added — the
//    backend's `passage_shelves.effective_shelf_ids`, one rule.
// 2. The shelf page's *Passages from other sources*: the passages on the shelf
//    or one below it whose source is on neither; a removed shelf and an
//    unknown source drop out; ordered by source title, then passage order;
//    absent when there are none, §14.2 when refused, and each row is kit
//    §43's echo opening the reader AT the passage.
// 3. The reader's chips draw an auto shelf as inherited, and taking it off
//    writes it into `removed`.
// The muted sentence is asserted where the switch is (kit/shelf_letter_test).
//
// The two queries themselves are not provable here (`fake_cloud_firestore`
// cannot resolve against this SDK): their grouping is, and web's suite asserts
// the query shape the port copies.
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:flutter_app/models/chunk.dart';
import 'package:flutter_app/models/document.dart';
import 'package:flutter_app/models/tag.dart';
import 'package:flutter_app/pages/reader/chunk_shelves.dart';
import 'package:flutter_app/pages/reader/passage_shelves.dart';
import 'package:flutter_app/pages/tags/shelf_page.dart';
import 'package:flutter_app/services/api_service.dart';
import 'package:flutter_app/services/firestore_service.dart';
import 'package:flutter_app/shared/shelf_passages.dart';
import 'package:flutter_app/state/documents_notifier.dart';
import 'package:flutter_app/state/tags_notifier.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit.dart';
import '../support/shelf_passages_reads.dart';

Document _doc(String id, String title, String type, List<String> tags) =>
    Document(
        id: id,
        userId: 'u1',
        title: title,
        type: type,
        status: DocumentStatus.complete,
        createdAt: 1757000000000,
        chunkCount: 3,
        tagIds: tags);

final _docs = [
  _doc('d-bible', 'Notes on John', 'note', ['bible']),
  _doc('d-acts', 'Acts, slowly', 'pdf', ['bible']),
  _doc('d-mass', 'The Roman Missal', 'pdf', ['mass']),
];

Chunk _chunk(String id, String doc, int index,
        {List<String> auto = const [], Map<String, dynamic>? overrides}) =>
    Chunk(
        chunkId: id,
        documentId: doc,
        chunkIndex: index,
        text: 'Passage $id.',
        sourceType: 'pdf',
        autoTagIds: auto,
        tagOverrides: overrides);

const _shelves = [
  Tag(id: 'mass', userId: 'u1', title: 'Mass', letterMode: 'muted'),
  Tag(id: 'eucharist', userId: 'u1', title: 'Eucharist', parentTagId: 'mass'),
  Tag(id: 'bible', userId: 'u1', title: 'Bible'),
];

class _Tags extends TagsNotifier {
  @override
  void start() {}
  @override
  bool get loading => false;
  @override
  String? get error => null;
  @override
  List<Tag> get tags => _shelves;
}

class _Docs extends DocumentsNotifier {
  @override
  void start() {}
  @override
  bool get loading => false;
  @override
  String? get error => null;
  @override
  List<Document> get documents => _docs;
  @override
  List<Document> get complete => _docs;
}

class _Recorder implements HttpClientAdapter {
  final List<RequestOptions> sent = [];
  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    sent.add(options);
    return ResponseBody.fromString(jsonEncode({'updated': 1}), 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType]
    });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  group('the read rule', () {
    test('is ((source ∪ auto) − removed) ∪ added', () {
      final ids = effectiveChunkShelves([
        'bible',
        'prayer'
      ], {
        'added': ['latin'],
        'removed': ['mary', 'bible'],
      }, autoTagIds: [
        'mass',
        'mary'
      ]);
      expect(ids.toSet(), {'latin', 'mass', 'prayer'});
      // The source's order, then the passage's own, then the reader's.
      expect(ids, ['prayer', 'mass', 'latin']);
    });

    test('is the source shelves for a passage with neither', () {
      expect(effectiveChunkShelves(['bible'], null), ['bible']);
    });

    test('auto_tag_ids is read; absent is none, and a non-string is dropped',
        () {
      Chunk read(Object? auto) => Chunk.fromJson({
            'chunk_id': 'c',
            'document_id': 'd',
            'chunk_index': 0,
            'text': '',
            'source_type': 'pdf',
            if (auto != null) 'auto_tag_ids': auto,
          });
      expect(read(['mass', 7, 'mary']).autoTagIds, ['mass', 'mary']);
      expect(read(null).autoTagIds, isEmpty);
      expect(read(['mass']).withChunkRead().autoTagIds, ['mass']);
    });
  });

  group('passages from other sources', () {
    test('keeps a passage on the shelf (or one below) whose source is on '
        'neither, in source then passage order', () {
      final rows = passagesFromOtherSources([
        _chunk('b2', 'd-bible', 2, auto: ['mass']),
        _chunk('b1', 'd-bible', 1, auto: ['eucharist']), // a sub-shelf of Mass
        _chunk('a0', 'd-acts', 0, overrides: {
          'added': ['mass'],
          'removed': <String>[],
        }),
        _chunk('b3', 'd-bible', 3, auto: ['mass'], overrides: {
          'added': <String>[],
          'removed': ['mass'],
        }),
        _chunk('m0', 'd-mass', 0, auto: ['mass']), // its source is on Mass
        _chunk('x0', 'd-gone', 0, auto: ['mass']), // a source not in the list
        _chunk('b2', 'd-bible', 2, auto: ['mass']), // read by both queries
      ], _docs, {'mass', 'eucharist'});
      expect(rows.map((r) => r.chunkId), ['a0', 'b1', 'b2']);
      final a0 = rows.first;
      expect((a0.docId, a0.chunkId, a0.chunkIndex, a0.excerpt, a0.type,
          a0.title), ('d-acts', 'a0', 0, 'Passage a0.', 'pdf', 'Acts, slowly'));
    });

    test('draws an echo excerpt: cut at a word under 240, markers kept, '
        'on-screen text out', () {
      final cut = passageExcerpt('${'word ' * 80}end');
      expect(cut.length, lessThanOrEqualTo(kPassageExcerptMax + 1));
      expect(cut.endsWith('word…'), isTrue);
      expect(passageExcerpt('Kneel <b>here</b> &amp; pray [On screen: LOUD] now.'),
          'Kneel here & pray now.');
      expect(passageExcerpt('[On screen: ONLY THIS]'), '[On screen: ONLY THIS]');
      // A marker cut short is closed, so it still draws as §17.2.
      final open = passageExcerpt('${'a' * 200} [Image: ${'b ' * 40}]');
      expect(open.endsWith('…]'), isTrue);
    });

    test('the shelf ids go to the queries in groups of at most 30', () {
      final ids = [for (var i = 0; i < 31; i++) 's$i', 's3'];
      final groups = shelfIdGroups(ids);
      expect(kShelfPassageIdsPerQuery, 30);
      expect(groups.map((g) => g.length), [30, 1]);
      expect(groups.expand((g) => g).toSet(), ids.toSet());
    });
  });

  group('the shelf page', () {
    tearDown(FirestoreService.resetInstance);

    Future<ShelfPassagesReads> open(WidgetTester tester,
        {List<Chunk> rows = const [], Object? error}) async {
      final reads = ShelfPassagesReads(rows: rows, error: error);
      FirestoreService.instance = reads;
      tester.view.physicalSize = const Size(1280, 4000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider<TagsNotifier>(create: (_) => _Tags()),
          ChangeNotifierProvider<DocumentsNotifier>(create: (_) => _Docs()),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: ShelfPage(shelfId: 'mass')),
        ),
      ));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      return reads;
    }

    testWidgets('lists them as echo rows that open the reader at the passage, '
        'read once for the subtree', (tester) async {
      final reads = await open(tester, rows: [
        _chunk('b1', 'd-bible', 1, auto: ['eucharist']),
        _chunk('m0', 'd-mass', 0, auto: ['mass']),
      ]);
      expect(find.text('Passages from other sources'), findsOneWidget);
      expect(find.text('1 PASSAGE'), findsOneWidget);
      final rows = tester.widgetList<KitEchoRow>(find.byType(KitEchoRow));
      expect(rows, hasLength(1));
      final echo = rows.single.echo;
      expect((echo.docId, echo.chunkId, echo.query, echo.title),
          ('d-bible', 'b1', 'p=b1', 'Notes on John'));
      expect(find.text('Passage b1.'), findsOneWidget);
      expect(reads.asked, [
        {'mass', 'eucharist'}
      ]);
    });

    testWidgets('absent when there are none', (tester) async {
      await open(tester, rows: [_chunk('m0', 'd-mass', 0, auto: ['mass'])]);
      expect(find.text('Passages from other sources'), findsNothing);
      expect(find.byType(KitEchoRow), findsNothing);
    });

    testWidgets('a refused read says so in the section, never an empty one',
        (tester) async {
      await open(tester, error: Exception('refused'));
      expect(find.text('Passages from other sources'), findsOneWidget);
      expect(
          find.textContaining('Passages from other sources could not be read — '),
          findsOneWidget);
      expect(find.byType(KitEchoRow), findsNothing);
    });
  });

  group('the reader\'s chips', () {
    setUp(() => ApiService.instance.tokenProvider = () async => 'test-token');
    tearDown(() => ApiService.instance.resetTestSeams());

    testWidgets('an auto shelf is drawn inherited, and taking it off writes '
        'it into removed', (tester) async {
      final rec = _Recorder();
      ApiService.instance.httpClientAdapter = rec;
      final saved = <Map<String, dynamic>>[];
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => PassageShelves(
              docId: 'd-bible',
              chunkId: 'b1',
              docTagIds: const ['bible'],
              autoTagIds: const ['mass'],
              shelves: _shelves,
              tagOverrides: saved.isEmpty ? null : saved.last,
              onSaved: (next) => setState(() => saved.add(next)),
            ),
          ),
        ),
      ));
      await tester.pump();
      List<(String, bool)> chips() => [
            for (final e in find.byType(KitShelfChipEditor).evaluate())
              for (final c in (e.widget as KitShelfChipEditor).chips)
                (c.shelf.title, c.inherited),
          ];
      expect(chips(), [('Bible', true), ('Mass', true)]);
      await tester.tap(find.bySemanticsLabel('Take this passage off Mass'));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      final body = rec.sent.single.data as Map;
      expect(body['overrides'], [
        {
          'chunkId': 'b1',
          'addedTagIds': <String>[],
          'removedTagIds': ['mass']
        },
      ]);
      expect(chips(), [('Bible', true)]);
    });
  });
}
