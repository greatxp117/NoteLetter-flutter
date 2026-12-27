// Words typed while a save is on its way stay (web `support-draft-kept.test.js`,
// `quick-add-link-and-uploads.test.js`).
//
// The box empties once the server has taken what was sent. It emptied whatever
// was in it by then: the next message, or the next link, typed while the first
// was still going.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_app/pages/add_source_page.dart';
import 'package:flutter_app/pages/support_page.dart';
import 'package:flutter_app/services/api_service.dart';
import 'package:flutter_app/services/firestore_service.dart';
import 'package:flutter_app/shared/local_flags.dart';
import 'package:flutter_app/state/activity_notifier.dart';
import 'package:flutter_app/state/documents_notifier.dart';
import 'package:flutter_app/state/support_notifier.dart';
import 'package:flutter_app/state/tags_notifier.dart';
import 'package:flutter_app/state/upload_notifier.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit.dart';

import 'sources_harness.dart';

/// Every request held until the test answers it.
class _Held implements HttpClientAdapter {
  final asked = <(Object?, Completer<(int, Object)>)>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    final c = Completer<(int, Object)>();
    asked.add((options.data, c));
    final (status, body) = await c.future;
    return ResponseBody.fromString(jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

/// Support's thread, read and empty.
class _Thread extends SupportNotifier {
  @override
  void start() {}
  @override
  bool get loading => false;
}

void main() {
  late _Held wire;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    LocalFlags.resetForTest();
    KitPageTools.instance.reset();
    ApiService.instance.tokenProvider = () async => 'test-token';
    ApiService.instance.httpClientAdapter = wire = _Held();
    FirestoreService.instance = SourcesStubService();
  });
  tearDown(() {
    ApiService.instance.resetTestSeams();
    FirestoreService.resetInstance();
  });

  Future<void> frames(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> show(WidgetTester tester, Widget page) async {
    tester.view.physicalSize = const Size(1280, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<DocumentsNotifier>(
            create: (_) => DocumentsNotifier()),
        ChangeNotifierProvider<TagsNotifier>(create: (_) => StubTags()),
        ChangeNotifierProvider<ActivityNotifier>(create: (_) => StubActivity()),
        ChangeNotifierProvider<UploadNotifier>(create: (_) => UploadNotifier()),
        ChangeNotifierProvider<SupportNotifier>(create: (_) => _Thread()),
      ],
      child: MaterialApp(theme: AppTheme.light, home: Scaffold(body: page)),
    ));
    await frames(tester);
  }

  Future<void> answer(WidgetTester tester, int status, Object body) async {
    wire.asked.last.$2.complete((status, body));
    await frames(tester);
  }

  final box = find.byType(EditableText).last;
  String words(WidgetTester tester) =>
      tester.widget<EditableText>(box).controller.text;

  Future<void> say(WidgetTester tester, String text) async {
    await tester.enterText(box, text);
    await tester.pump();
  }

  testWidgets('Support: what is written while a message goes stays',
      (tester) async {
    await show(tester, const SupportPage());
    await say(tester, 'The letter came twice.');
    await tester.tap(find.bySemanticsLabel(RegExp('^Send')).last);
    await frames(tester);
    expect(wire.asked, hasLength(1));
    await say(tester, 'And it was in German.');
    await answer(tester, 200, {'ok': true});
    expect(words(tester), 'And it was in German.');
    // What was sent, and only that, leaves the box.
    await tester.tap(find.bySemanticsLabel(RegExp('^Send')).last);
    await frames(tester);
    await answer(tester, 200, {'ok': true});
    expect(words(tester), isEmpty);
  });

  testWidgets('Support: left while a message goes', (tester) async {
    await show(tester, const SupportPage());
    await say(tester, 'The letter came twice.');
    await tester.tap(find.bySemanticsLabel(RegExp('^Send')).last);
    await frames(tester);
    await show(tester, const Text('Elsewhere'));
    await answer(tester, 200, {'ok': true});
    expect(tester.takeException(), isNull);
  });

  testWidgets('Add a source: a link typed while another is added stays, and '
      'Enter twice adds one', (tester) async {
    await show(tester, const AddSourcePage());
    await say(tester, 'https://example.com/one');
    await tester.testTextInput.receiveAction(TextInputAction.go);
    await frames(tester);
    await tester.tap(box);
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.go);
    await frames(tester);
    expect(wire.asked, hasLength(1), reason: 'the same link, added twice');
    await say(tester, 'https://example.com/two');
    await answer(tester, 201, {'docId': 'd1'});
    expect(words(tester), 'https://example.com/two');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
