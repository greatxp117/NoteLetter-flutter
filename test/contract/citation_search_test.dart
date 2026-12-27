import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_app/models/document.dart';
import 'package:flutter_app/models/tag.dart';
import 'package:flutter_app/pages/search_page.dart';
import 'package:flutter_app/services/api_service.dart';
import 'package:flutter_app/services/firestore_service.dart';
import 'package:flutter_app/shared/document_window.dart';
import 'package:flutter_app/shared/local_flags.dart';
import 'package:flutter_app/state/documents_notifier.dart';
import 'package:flutter_app/state/search_notifier.dart';
import 'package:flutter_app/state/tags_notifier.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit.dart';

/// Verse search asks the server (`spec/screens/search.md` §Citation echo): with
/// the setting on, a citation typed into Search is looked up instead of
/// searched for. The page is the real one over the real notifier, and nothing
/// here loads the parser's canon: that is the page's to do.
class _Reads extends FirestoreService {
  _Reads() : super.stub();

  @override
  String? get currentUid => 'u1';

  @override
  Stream<List<Document>> subscribeDocuments({int limit = documentWindow}) =>
      Stream.value(const []);

  @override
  Stream<List<Tag>> subscribeTags() => Stream.value(const []);
}

class _Server implements HttpClientAdapter {
  final List<RequestOptions> sent = [];

  List<String> get asked => [for (final r in sent) r.path.split('/').last];

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    sent.add(options);
    final body = options.path.endsWith('fn_scripture_lookup')
        ? {
            'parsed': true,
            'reference': 'Matthew 6:9–11',
            'book': 'Matthew',
            'granularity': 'passage',
            'edition': 'World English Bible',
            'found': 0,
            'verses': [
              {'chapter': 6, 'verse': 9, 'text': 'Pray like this.'},
            ],
            'parallels': const [],
            'results': const [],
          }
        : {'results': const []};
    return ResponseBody.fromString(jsonEncode(body), 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  Future<_Server> ask(WidgetTester tester, String query,
      {required bool scripture}) async {
    KitPageTools.instance.reset();
    SharedPreferences.setMockInitialValues({'nl-scripture': scripture});
    LocalFlags.resetForTest();
    addTearDown(LocalFlags.resetForTest);
    final server = _Server();
    ApiService.instance
      ..httpClientAdapter = server
      ..tokenProvider = () async => 'test-token';
    FirestoreService.instance = _Reads();
    addTearDown(FirestoreService.resetInstance);
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => SearchNotifier()),
        ChangeNotifierProvider(create: (_) => DocumentsNotifier()),
        ChangeNotifierProvider(create: (_) => TagsNotifier()),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(body: SearchPage()),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.enterText(find.byType(TextField), query);
    await tester.testTextInput.receiveAction(TextInputAction.search);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    return server;
  }

  testWidgets('on: a citation is looked up, and is not searched for',
      (tester) async {
    final server = await ask(tester, 'Matthew 6:9-11', scripture: true);
    expect(server.asked, ['fn_scripture_lookup']);
    expect(server.sent.single.data, {'reference': 'Matthew 6:9-11'});
    expect(find.text('Matthew 6:9–11, verse by verse.'), findsOneWidget);
  });

  testWidgets('on: words that are no citation are searched for',
      (tester) async {
    final server = await ask(tester, 'job 3 interviews', scripture: true);
    expect(server.asked, ['fn_search_notes']);
  });

  testWidgets('off: a citation is an ordinary search', (tester) async {
    final server = await ask(tester, 'Matthew 6:9-11', scripture: false);
    expect(server.asked, ['fn_search_notes']);
  });
}
