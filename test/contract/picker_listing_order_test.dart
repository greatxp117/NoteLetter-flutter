// The file picker lists the folder on screen, not the last one to answer.
//
// Two folders opened quickly are two listings out at once, and the slower one
// landed on the newer: the files of one folder under the name of another, and
// "Load more" adding one folder's next page to another's rows.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/models/cloud_file.dart';
import 'package:flutter_app/services/api_service.dart';
import 'package:flutter_app/state/cloud_notifier.dart';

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

Map<String, dynamic> _list(List<String> names, {String? next}) => {
      'items': [
        for (final n in names) {'id': n, 'name': n, 'type': n == 'Books' ? 'folder' : 'file'},
      ],
      'nextPageToken': next,
    };

CloudFile _folder(String id) =>
    CloudFile.fromJson({'id': id, 'name': id, 'type': 'folder'});

void main() {
  late _Held wire;
  late CloudNotifier cloud;
  setUp(() {
    ApiService.instance.tokenProvider = () async => 'test-token';
    ApiService.instance.httpClientAdapter = wire = _Held();
    cloud = CloudNotifier();
  });
  tearDown(() => ApiService.instance.resetTestSeams());

  Future<void> until(int n) async {
    for (var i = 0; i < 1000 && wire.asked.length < n; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(wire.asked, hasLength(n));
  }

  Future<void> answer(int i, int status, Object body) async {
    wire.asked[i].complete((status, body));
    await Future<void>.delayed(const Duration(milliseconds: 40));
  }

  List<String> names() =>
      [for (final f in cloud.listing?.items ?? const <CloudFile>[]) f.name];

  /// The last of the names wanted is on screen: a busy machine takes longer than
  /// [answer]'s pause to land one.
  Future<void> shows(List<String> want) async {
    for (var i = 0; i < 1000 && names().lastOrNull != want.last; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(names(), want);
  }

  test('a folder entered before its parent has answered', () async {
    unawaited(cloud.openPicker('google_drive'));
    await until(1);
    unawaited(cloud.enterFolder(_folder('Books')));
    await until(2);
    await answer(1, 200, _list(['Grace.pdf']));
    await shows(['Grace.pdf']);
    await answer(0, 500, {'error': 'Drive did not answer.'});
    expect(names(), ['Grace.pdf']);
    expect(cloud.browseError, isNull);
  });

  test('the parent answers first: the folder is still being read', () async {
    unawaited(cloud.openPicker('google_drive'));
    await until(1);
    unawaited(cloud.enterFolder(_folder('Books')));
    await until(2);
    await answer(0, 200, _list(['Tax.pdf']));
    expect(names(), isEmpty, reason: 'Root\'s files under Books');
    expect(cloud.browsing, isTrue);
    await answer(1, 200, _list(['Grace.pdf']));
    await shows(['Grace.pdf']);
    expect(cloud.browsing, isFalse);
  });

  test('a next page answered after the reader opened another folder', () async {
    unawaited(cloud.openPicker('google_drive'));
    await until(1);
    await answer(0, 200, _list(['Books', 'Tax.pdf'], next: 'p2'));
    unawaited(cloud.loadMore());
    await until(2);
    unawaited(cloud.enterFolder(_folder('Books')));
    await until(3);
    await answer(2, 200, _list(['Grace.pdf'], next: 'b2'));
    await answer(1, 200, _list(['Old.pdf']));
    expect(names(), ['Grace.pdf']);
    // Its own next page is still to be had.
    expect(cloud.loadingMore, isFalse);
    unawaited(cloud.loadMore());
    await until(4);
    await answer(3, 200, _list(['Mercy.pdf']));
    await shows(['Grace.pdf', 'Mercy.pdf']);
  });

  test('a picker closed before its listing lands holds nothing', () async {
    unawaited(cloud.openPicker('google_drive'));
    await until(1);
    cloud.closePicker();
    await answer(0, 200, _list(['Tax.pdf']));
    expect(cloud.listing, isNull);
    expect(cloud.browsing, isFalse);
  });
}
