// Two searches out at once: the screen shows the LAST one asked, whichever
// answers first.
//
// Search asks again 650 ms after the typing pauses, so "grace" and "grace and
// works" are often both out. The slower first answer landed on the second
// question: its passages, or its failure, under words the reader had already
// changed.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/services/api_service.dart';
import 'package:flutter_app/state/search_notifier.dart';

/// Every request held until the test answers it.
class _Held implements HttpClientAdapter {
  final asked = <Completer<(int, Object)>>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    final c = Completer<(int, Object)>();
    asked.add(c);
    final (status, body) = await c.future;
    return ResponseBody.fromString(jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

Map<String, dynamic> _passages(String of) => {
      'results': [
        {
          'chunk': {'chunk_id': of, 'document_id': 'd', 'text': of},
          'document': {'title': of},
          'similarity': 0.9,
        },
      ],
    };

void main() {
  late _Held wire;
  late SearchNotifier search;
  setUp(() {
    ApiService.instance.tokenProvider = () async => 'test-token';
    ApiService.instance.httpClientAdapter = wire = _Held();
    search = SearchNotifier();
  });
  tearDown(() => ApiService.instance.resetTestSeams());

  Future<void> until(bool Function() done) async {
    for (var i = 0; i < 1000 && !done(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  Future<void> answer(int i, int status, Object body) async {
    wire.asked[i].complete((status, body));
    await Future<void>.delayed(const Duration(milliseconds: 40));
  }

  String? shown() => search.results.firstOrNull?.chunk.chunkId;

  test('passages: the first answer, arriving last, changes nothing', () async {
    unawaited(search.search('grace'));
    unawaited(search.search('grace and works'));
    await until(() => wire.asked.length == 2);
    await answer(1, 200, _passages('second'));
    await until(() => shown() == 'second');
    expect(shown(), 'second');
    expect(search.isLoading, isFalse);
    await answer(0, 200, _passages('first'));
    expect(shown(), 'second');
  });

  test('passages: the first answer, arriving first, is not the answer either',
      () async {
    unawaited(search.search('grace'));
    unawaited(search.search('grace and works'));
    await until(() => wire.asked.length == 2);
    await answer(0, 500, {'error': 'Search is unavailable.'});
    expect(search.error, isNull, reason: 'the second is still out');
    expect(search.isLoading, isTrue);
    await answer(1, 200, _passages('second'));
    await until(() => shown() == 'second');
    expect(shown(), 'second');
    expect(search.isLoading, isFalse);
  });

  test('the field cleared while a search is out: nothing comes back', () async {
    unawaited(search.search('grace'));
    await until(() => wire.asked.length == 1);
    search.clear();
    await answer(0, 200, _passages('first'));
    expect(search.results, isEmpty);
  });

  test('the reading: the last breadth asked, not the last to answer',
      () async {
    Map<String, dynamic> reading(String q) =>
        {'query': q, 'groups': <Object>[], 'kept': 1};
    unawaited(search.synthesize('grace', breadth: 'tight'));
    unawaited(search.synthesize('works', breadth: 'broad'));
    await until(() => wire.asked.length == 2);
    await answer(1, 200, reading('works'));
    await until(() => search.reading != null);
    await answer(0, 500, {'error': 'The reading could not be built.'});
    expect(search.reading?.query, 'works');
    expect(search.cohesiveError, isNull);
    // Out of the mode with one still being built.
    unawaited(search.synthesize('hope'));
    await until(() => wire.asked.length == 3);
    search.clearCohesive();
    await answer(2, 200, reading('hope'));
    expect(search.reading, isNull);
  });

  test('a citation: the last one looked up', () async {
    Map<String, dynamic> found(String r) =>
        {'parsed': true, 'reference': r, 'results': <Object>[]};
    final first = search.lookupScripture('John 3:16');
    final second = search.lookupScripture('John 4:1');
    await until(() => wire.asked.length == 2);
    await answer(1, 200, found('John 4:1'));
    expect(await second, isTrue);
    final held = search.scripture;
    expect(held, isNotNull);
    await answer(0, 200, {'parsed': false});
    expect(await first, isTrue,
        reason: 'an answer nobody is waiting for starts no search');
    expect(search.scripture, same(held));
    expect(search.rejectedAsCitation('John 3:16'), isFalse);
  });
}
