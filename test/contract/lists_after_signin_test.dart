// Signing out and in again, for the lists held above the screens.
//
// Firestore refuses a listener when its reader signs out, and a refused
// listener never answers again. Five of these notifiers kept it, saw a
// subscription and opened no other: after the next sign-in the conversations,
// the support thread, the imports, the suggestions and the inbox stayed as the
// refusal left them until the app was restarted. What the last reader's lists
// held stayed as well, under the next reader (INV-24, INV-02).
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import 'package:flutter_app/models/activity_item.dart';
import 'package:flutter_app/models/ask_thread.dart';
import 'package:flutter_app/models/background_task.dart';
import 'package:flutter_app/models/document.dart';
import 'package:flutter_app/models/import_job.dart';
import 'package:flutter_app/models/organization_settings.dart';
import 'package:flutter_app/models/organization_suggestion.dart';
import 'package:flutter_app/models/support.dart';
import 'package:flutter_app/models/tag.dart';
import 'package:flutter_app/pages/chat_page.dart';
import 'package:flutter_app/pages/support_page.dart';
import 'package:flutter_app/services/api_service.dart';
import 'package:flutter_app/services/firestore_service.dart';
import 'package:flutter_app/shared/document_window.dart';
import 'package:flutter_app/state/activity_notifier.dart';
import 'package:flutter_app/state/chat_notifier.dart';
import 'package:flutter_app/state/cloud_notifier.dart';
import 'package:flutter_app/state/documents_notifier.dart';
import 'package:flutter_app/state/integrations_read.dart';
import 'package:flutter_app/state/org_notifier.dart';
import 'package:flutter_app/state/review_inbox.dart';
import 'package:flutter_app/state/support_notifier.dart';
import 'package:flutter_app/state/tags_notifier.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit.dart';

import 'sources_harness.dart' show StubTags;

/// Every subscription the test holds, by name, in the order it was opened.
class _Live extends FirestoreService {
  _Live() : super.stub();

  String? uid = 'u1';
  @override
  String? get currentUid => uid;

  final opened = <String, List<StreamController<dynamic>>>{};
  Stream<T> _open<T>(String name) {
    final c = StreamController<T>();
    (opened[name] ??= []).add(c);
    return c.stream;
  }

  void refuseAll() {
    for (final list in opened.values) {
      for (final c in list) {
        if (c.hasListener) {
          c.addError(FirebaseException(
              plugin: 'cloud_firestore', code: 'permission-denied'));
        }
      }
    }
  }

  @override
  Stream<List<AskThread>> subscribeAskThreads({int limit = 100}) =>
      _open('threads');
  @override
  Stream<List<AskMessage>> subscribeAskMessages(String threadId) =>
      _open('messages');
  @override
  Stream<SupportThread?> subscribeSupportThread() => _open('support');
  @override
  Stream<List<SupportMessage>> subscribeSupportMessages() =>
      _open('supportMessages');
  @override
  Stream<List<ImportJob>> subscribeCloudImportJobs({int limit = 50}) =>
      _open('jobs');
  @override
  Stream<List<OrganizationSuggestion>> subscribeOrganizationSuggestions() =>
      _open('suggestions');
  @override
  Stream<List<Document>> subscribeAttentionDocuments({int limit = 500}) =>
      _open('attention');
  @override
  Stream<List<ImportJob>> subscribeHeldImportJobs({int limit = 500}) =>
      _open('holds');
  @override
  Stream<List<BackgroundTask>> subscribeBackgroundTasks({int limit = 200}) =>
      _open('tasks');
  @override
  Stream<List<Document>> subscribeDocuments({int limit = documentWindow}) =>
      _open('documents');
  @override
  Stream<List<Tag>> subscribeTags() => _open('tags');
  @override
  Stream<List<ActivityItem>> subscribeActivity({int maxItems = 100}) =>
      _open('activity');
  @override
  Future<OrganizationSettings> getOrganizationSettings() async =>
      const OrganizationSettings();
}

/// The integrations read, answered when the test says so.
class _Integrations implements HttpClientAdapter {
  final asked = <Completer<Object>>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    final c = Completer<Object>();
    asked.add(c);
    return ResponseBody.fromString(jsonEncode(await c.future), 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

const _refused = 'could not read';

AskThread _thread(String title) =>
    AskThread(id: title, title: title, preview: '', updatedAt: 1);

const _suggestion = OrganizationSuggestion(
    id: 's1',
    provider: 'dropbox',
    type: 'move',
    confidence: 0.9,
    reason: 'r',
    status: 'pending');

Future<void> _turn() => Future<void>.delayed(const Duration(milliseconds: 40));

void main() {
  late _Live live;
  setUp(() {
    FirestoreService.instance = live = _Live();
    ApiService.instance.tokenProvider = () async => 'test-token';
    ApiService.instance.httpClientAdapter = _Integrations();
  });
  tearDown(() {
    FirestoreService.resetInstance();
    ApiService.instance.resetTestSeams();
  });

  test('the support thread is read again, and the last reader\'s is gone',
      () async {
    final n = SupportNotifier();
    addTearDown(n.dispose);
    n.start();
    live.opened['support']!.last.add(const SupportThread(
        id: 'u1', lastSender: SupportSender.support, unreadForUser: 2));
    live.opened['supportMessages']!.last.add([
      const SupportMessage(id: 'm', sender: SupportSender.user, body: 'mine'),
    ]);
    await _turn();
    expect(n.unreadForUser, 2);

    live.refuseAll();
    await _turn();
    expect(n.subError, contains(_refused));

    live.uid = 'u2';
    n.start();
    expect(n.unreadForUser, 0, reason: 'the last reader\'s unread count');
    expect(n.messages, isEmpty);
    expect(live.opened['support'], hasLength(2));
    expect(live.opened['supportMessages'], hasLength(2));
    live.opened['support']!.last.add(null);
    live.opened['supportMessages']!.last.add(<SupportMessage>[]);
    await _turn();
    expect(n.subError, isNull);
    expect(n.loading, isFalse);
  });

  test('the imports and the services are read again, and the last reader\'s '
      'are gone', () async {
    final wire = _Integrations();
    ApiService.instance.httpClientAdapter = wire;
    final n = CloudNotifier();
    addTearDown(n.dispose);
    n.start();
    live.opened['jobs']!.last.add([
      const ImportJob(
          id: 'j1',
          provider: 'dropbox',
          providerFileName: 'theirs.pdf',
          status: 'processing'),
    ]);
    await _turn();
    wire.asked.last.complete({
      'integrations': [
        {'provider': 'dropbox', 'token_valid': true},
      ],
    });
    await _turn();
    expect(n.jobs, hasLength(1));
    expect(n.integrations, hasLength(1));
    // A second read, still out when the account changes.
    unawaited(n.loadIntegrations());
    await _turn();
    final late = wire.asked.last;

    live.refuseAll();
    await _turn();
    expect(n.jobsError, contains(_refused));
    live.uid = 'u2';
    n.start();
    expect(n.jobs, isEmpty);
    expect(n.integrations, isEmpty);
    expect(n.integrationsLoaded, isFalse);
    expect(live.opened['jobs'], hasLength(2));

    live.opened['jobs']!.last.add(<ImportJob>[]);
    late.complete({
      'integrations': [
        {'provider': 'dropbox', 'token_valid': true},
      ],
    });
    await _turn();
    expect(n.jobsError, isNull);
    expect(n.integrations, isEmpty,
        reason: 'the last reader\'s services, answered late');
  });

  test('the suggestions are read again, and the last reader\'s are gone',
      () async {
    final n = OrgNotifier();
    addTearDown(n.dispose);
    n.start();
    live.opened['suggestions']!.last.add([_suggestion]);
    await _turn();
    expect(n.suggestions, hasLength(1));
    live.refuseAll();
    await _turn();
    expect(n.suggestionsError, contains(_refused));
    live.uid = 'u2';
    n.start();
    expect(n.suggestions, isEmpty);
    expect(live.opened['suggestions'], hasLength(2));
    live.opened['suggestions']!.last.add(<OrganizationSuggestion>[]);
    await _turn();
    expect(n.suggestionsError, isNull);
  });

  test('For your review counts again without a press', () async {
    final n = ReviewInbox();
    addTearDown(n.dispose);
    void answer() {
      live.opened['attention']!.last.add(<Document>[]);
      live.opened['holds']!.last.add(<ImportJob>[]);
      live.opened['suggestions']!.last.add([_suggestion]);
      live.opened['tasks']!.last.add(<BackgroundTask>[]);
    }

    n.start();
    answer();
    await _turn();
    expect(n.view.count, 1);
    live.refuseAll();
    await _turn();
    expect(n.view.count, isNull);
    live.uid = 'u2';
    n.start();
    expect(n.view.suggestions, isEmpty);
    for (final part in ['attention', 'holds', 'suggestions', 'tasks']) {
      expect(live.opened[part], hasLength(2), reason: part);
    }
    answer();
    await _turn();
    expect(n.view.count, 1);
  });

  test('sources, shelves and the feed: the next reader starts with nothing of '
      'the last one\'s', () async {
    final docs = DocumentsNotifier(), tags = TagsNotifier();
    final feed = ActivityNotifier();
    for (final n in [docs, tags, feed]) {
      addTearDown(n.dispose);
    }
    void start() {
      docs.start();
      tags.start();
      feed.start();
    }

    start();
    live.opened['documents']!.last.add([
      Document.fromJson('d1', const {'user_id': 'u1', 'title': 'Theirs'}),
    ]);
    live.opened['tags']!.last.add([Tag(id: 't1', userId: 'u1', title: 'Theirs')]);
    live.opened['activity']!.last.add([
      const ActivityItem(
          id: 'e1',
          kind: 'event',
          type: 'ingest_complete',
          status: 'complete',
          title: 'Theirs',
          createdAt: 5),
    ]);
    await _turn();
    expect([docs.documents.length, tags.tags.length, feed.items.length],
        [1, 1, 1]);
    // Signed out and in as another: before their first answer, and with it
    // refused, nothing of the last reader's is there to draw.
    live.refuseAll();
    await _turn();
    live.uid = 'u2';
    start();
    expect([docs.documents.length, tags.tags.length, feed.items.length],
        [0, 0, 0]);
    expect([docs.loading, tags.loading, feed.answered], [true, true, false]);
    expect([docs.error, tags.error, feed.error], [null, null, null]);
    await _turn();
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
  }

  Future<void> show(WidgetTester tester, Widget page,
      List<SingleChildWidget> providers) async {
    tester.view.physicalSize = const Size(1280, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    KitPageTools.instance.reset();
    await tester.pumpWidget(MultiProvider(
      key: UniqueKey(),
      providers: [
        ...providers,
        ChangeNotifierProvider<TagsNotifier>(create: (_) => StubTags()),
      ],
      child: MaterialApp.router(
        theme: AppTheme.light,
        routerConfig: GoRouter(routes: [
          GoRoute(path: '/', builder: (_, _) => Scaffold(body: page)),
        ]),
      ),
    ));
    await settle(tester);
  }

  testWidgets('Ask: the conversations are read again on the next visit, and '
      'the last reader\'s are gone', (tester) async {
    final n = ChatNotifier();
    addTearDown(n.dispose);
    final provider = ChangeNotifierProvider<ChatNotifier>.value(value: n);
    await show(tester, const ChatPage(), [provider]);
    live.opened['threads']!.last.add([_thread('Theirs')]);
    await settle(tester);
    expect(find.text('Theirs'), findsWidgets);

    live.refuseAll();
    await settle(tester);
    live.uid = 'u2';
    await show(tester, const ChatPage(), [provider]);
    expect(live.opened['threads'], hasLength(2));
    expect(find.text('Theirs'), findsNothing);
    expect(find.text('Your conversations could not be loaded.'), findsNothing);
    live.opened['threads']!.last.add([_thread('Mine')]);
    await settle(tester);
    expect(find.text('Mine'), findsWidgets);
  });

  testWidgets('Ask: a refused list offers Try again, which reads it again',
      (tester) async {
    final n = ChatNotifier();
    addTearDown(n.dispose);
    await show(tester, const ChatPage(),
        [ChangeNotifierProvider<ChatNotifier>.value(value: n)]);
    live.refuseAll();
    await settle(tester);
    expect(find.text('Your conversations could not be loaded.'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await settle(tester);
    expect(live.opened['threads'], hasLength(2));
    live.opened['threads']!.last.add([_thread('Mine')]);
    await settle(tester);
    expect(find.text('Mine'), findsWidgets);
    expect(find.text('Your conversations could not be loaded.'), findsNothing);
  });

  testWidgets('Support: a refused thread offers Try again, which reads it '
      'again', (tester) async {
    final n = SupportNotifier();
    addTearDown(n.dispose);
    n.start();
    live.opened['supportMessages']!.last.addError(
        FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'));
    live.opened['support']!.last.add(null);
    await show(tester, const SupportPage(),
        [ChangeNotifierProvider<SupportNotifier>.value(value: n)]);
    live.opened['support']!.last.addError(
        FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'));
    await settle(tester);
    expect(find.text('Your support thread could not be read.'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await settle(tester);
    live.opened['support']!.last.add(null);
    live.opened['supportMessages']!.last.add([
      const SupportMessage(
          id: 'm', sender: SupportSender.user, body: 'Where is my letter?'),
    ]);
    await settle(tester);
    expect(find.text('Your support thread could not be read.'), findsNothing);
    expect(find.textContaining('Where is my letter?'), findsOneWidget);
  });

  tearDownAll(() => IntegrationsRead.instance.publish(const []));
}
