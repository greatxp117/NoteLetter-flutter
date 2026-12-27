// A question belongs to the conversation it was asked in.
//
// Asked in an open conversation, it followed the reader into the next one:
// *New conversation* drew the last question in an empty page with the box
// held, a refusal offered to ask it again THERE, and its answer pulled the
// reader back out of whatever they had opened since (screens/ask.md §States;
// ADR-097, ADR-101).
import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_app/models/ask_thread.dart';
import 'package:flutter_app/pages/chat_page.dart';
import 'package:flutter_app/services/api_service.dart';
import 'package:flutter_app/services/firestore_service.dart';
import 'package:flutter_app/state/chat_notifier.dart';
import 'package:flutter_app/state/tags_notifier.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit.dart';

import 'sources_harness.dart' show StubTags;

class _Store extends FirestoreService {
  _Store() : super.stub();
  final messages = <String, StreamController<List<AskMessage>>>{};

  @override
  String? get currentUid => 'u1';

  @override
  Stream<List<AskThread>> subscribeAskThreads({int limit = 100}) =>
      Stream.value(const [
        AskThread(id: 'a', title: 'Grace', preview: '', updatedAt: 2),
        AskThread(id: 'b', title: 'Mercy', preview: '', updatedAt: 1),
      ]);

  @override
  Stream<List<AskMessage>> subscribeAskMessages(String threadId) {
    final c = messages[threadId] = StreamController<List<AskMessage>>();
    Timer.run(() => c.add(const []));
    return c.stream;
  }
}

class _Turns implements HttpClientAdapter {
  final asked = <(Map, Completer<(int, Object)>)>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    final c = Completer<(int, Object)>();
    asked.add((options.data as Map, c));
    final (status, body) = await c.future;
    return ResponseBody.fromString(jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

const _q = 'What did I read about grace?';

void main() {
  late _Turns wire;
  late ChatNotifier ask;
  late GoRouter router;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FirestoreService.instance = _Store();
    ApiService.instance.tokenProvider = () async => 'test-token';
    ApiService.instance.httpClientAdapter = wire = _Turns();
  });
  tearDown(() {
    FirestoreService.resetInstance();
    ApiService.instance.resetTestSeams();
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
  }

  Future<void> open(WidgetTester tester, String at) async {
    tester.view.physicalSize = const Size(1280, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    KitPageTools.instance.reset();
    ask = ChatNotifier();
    addTearDown(ask.dispose);
    // The app's four, in its order: one page for each form, as the router
    // keys them.
    router = GoRouter(initialLocation: at, routes: [
      GoRoute(path: '/', builder: (_, _) => const Text('Home')),
      GoRoute(path: '/reader', builder: (_, _) => const Text('A source')),
      GoRoute(path: '/ask', builder: (_, _) => const Scaffold(body: ChatPage())),
      GoRoute(
          path: '/ask/shelf/:id',
          builder: (_, s) => Scaffold(
              body: ChatPage(scopeTagId: s.pathParameters['id']))),
      GoRoute(
          path: '/ask/thread/:id',
          builder: (_, s) =>
              Scaffold(body: ChatPage(threadId: s.pathParameters['id']))),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<ChatNotifier>.value(value: ask),
        ChangeNotifierProvider<TagsNotifier>(create: (_) => StubTags()),
      ],
      child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
    ));
    await settle(tester);
  }

  final box = find.byKey(const ValueKey('ask-field'));

  Future<void> send(WidgetTester tester) async {
    await tester.tap(box);
    await tester.enterText(box, _q);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await settle(tester);
    expect(wire.asked, hasLength(1), reason: 'the question was not sent');
  }

  Future<void> answer(WidgetTester tester, int status, Object body) async {
    wire.asked.last.$2.complete((status, body));
    await settle(tester);
  }

  String at() => router.state.uri.toString();

  testWidgets('New conversation while it is out: an empty page with the box '
      'free, and the answer does not pull the reader back', (tester) async {
    await open(tester, '/ask/thread/a');
    await send(tester);
    router.go('/ask');
    await settle(tester);
    expect(find.text(_q), findsNothing);
    expect(ask.sending, isFalse, reason: 'the box is held for another page');
    await answer(tester, 200, {'threadId': 'a', 'message': <String, Object>{}});
    expect(at(), '/ask');
  });

  testWidgets('refused after the reader left: said, and not drawn in the new '
      'place', (tester) async {
    await open(tester, '/ask/thread/a');
    await send(tester);
    router.go('/ask/thread/b');
    await settle(tester);
    expect(find.text(_q), findsNothing);
    await answer(tester, 500, {'error': 'Ask failed.'});
    expect(find.text(_q), findsNothing);
    expect(ask.sentError, isNull);
    expect(
        find.descendant(
            of: find.bySubtype<SnackBar>(), matching: find.text('Ask failed.')),
        findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await settle(tester);
  });

  testWidgets('asked of the library, then a shelf opened: not that shelf\'s '
      'question', (tester) async {
    await open(tester, '/ask');
    await send(tester);
    router.go('/ask/shelf/s1');
    await settle(tester);
    expect(find.text(_q), findsNothing);
    await answer(tester, 200, {'threadId': 'n', 'message': <String, Object>{}});
    expect(at(), '/ask/shelf/s1');
  });

  testWidgets('the turn\'s own move keeps it: a new conversation goes to its '
      'thread with the question on screen', (tester) async {
    await open(tester, '/ask');
    await send(tester);
    await answer(tester, 200, {'threadId': 'n', 'message': <String, Object>{}});
    expect(at(), '/ask/thread/n');
    expect(find.text(_q), findsOneWidget);
  });

  testWidgets('left for another screen while it is out: nobody is moved, and '
      'the box is free on the way back', (tester) async {
    await open(tester, '/ask');
    await send(tester);
    router.go('/');
    await settle(tester);
    await answer(tester, 200, {'threadId': 'n', 'message': <String, Object>{}});
    expect(at(), '/');
    router.go('/ask');
    await settle(tester);
    expect(at(), '/ask');
    expect(ask.sending, isFalse);
  });

  testWidgets('a source opened over Ask while it is out: the answer does not '
      'close it', (tester) async {
    await open(tester, '/ask');
    await send(tester);
    unawaited(router.push('/reader'));
    await settle(tester);
    await answer(tester, 200, {'threadId': 'n', 'message': <String, Object>{}});
    expect(find.text('A source'), findsOneWidget);
    router.pop();
    await settle(tester);
    expect(at(), '/ask');
    expect(ask.sending, isFalse, reason: 'the box is held for good');
  });

  testWidgets('a refusal goes with its conversation, not with the reader',
      (tester) async {
    await open(tester, '/ask/thread/a');
    await send(tester);
    await answer(tester, 500, {'error': 'Ask failed.'});
    expect(find.text('Ask failed.'), findsOneWidget);
    router.go('/ask');
    await settle(tester);
    expect(find.text('Ask failed.'), findsNothing);
    expect(find.text(_q), findsNothing);
  });
}
