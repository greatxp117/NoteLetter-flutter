/// The passage being heard (5.123.0, ADR-315; screens/letters.md §Listen),
/// mirroring web's tests/contract/letter-heard-passage.test.js — F-259.
///
/// While a letter plays its card names the source of the passage being read,
/// and *More from this source* / *Less from this source* set that source's own
/// Priority: one fn_update_document {sourcePriority}, lit once it is answered.
library;

import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Uint8List;
import 'package:flutter_test/flutter_test.dart';
import 'package:visibility_detector/visibility_detector.dart';

import 'package:flutter_app/models/document.dart';
import 'package:flutter_app/models/newsletter.dart';
import 'package:flutter_app/models/newsletter_settings.dart';
import 'package:flutter_app/pages/letters/heard_passage.dart';
import 'package:flutter_app/pages/letters/letter_listen.dart';
import 'package:flutter_app/services/api_service.dart';
import 'package:flutter_app/services/firestore_service.dart';
import 'package:flutter_app/services/now_playing.dart';
import 'package:flutter_app/state/settings_notifier.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit.dart';

import '../kit/now_playing_fake.dart';
import 'home_harness.dart' show loadHomeFonts;

class _Api implements HttpClientAdapter {
  int status = 200;
  Object body = const {'updated': ['source_priority']};
  Future<void>? gate;
  final sent = <(String, Object?)>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    sent.add((options.path, options.data));
    final (s, b, g) = (status, body, gate);
    if (g != null) await g;
    return ResponseBody.fromString(jsonEncode(b), s, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType]
    });
  }

  @override
  void close({bool force = false}) {}
}

class _Reads extends FirestoreService {
  _Reads(this.docs) : super.stub();
  final Map<String, Document?> docs;
  final asked = <String>[];
  @override
  String? get currentUid => 'u1';
  @override
  Future<Document?> findOwnDocument(String docId) async {
    asked.add(docId);
    return docs[docId];
  }

  @override
  Future<NewsletterSettings> getNewsletterSettings() async =>
      NewsletterSettings.fromJson({'readAloud': true, 'readAloudWhy': false});
}

Document _doc(String id, {double priority = 0.5, Object? stamp}) =>
    Document.fromJson(id, {
      'user_id': 'u1',
      'title': id,
      'type': 'article',
      'status': 'complete',
      'source_priority': priority,
      'source_priority_set_at': ?stamp,
    });

const _answer = [
  {'chunk_id': 'c2', 'document_id': 'd2', 'title': 'Patience', 'source': 'Braising Basics', 'starts_at': 20},
  {'chunk_id': 'c1', 'document_id': 'd1', 'title': 'The long game', 'source': 'Deep Work', 'starts_at': 95.5},
];
final _passages = HeardPassage.listFrom(_answer);
const _s = Duration(seconds: 1);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Api api;
  late _Reads reads;

  setUp(() {
    ApiService.instance.tokenProvider = () async => 'test-token';
    api = _Api();
    ApiService.instance.httpClientAdapter = api;
    reads = _Reads({'d1': _doc('d1'), 'd2': _doc('d2')});
    FirestoreService.instance = reads;
  });
  tearDown(() {
    ApiService.instance.resetTestSeams();
    FirestoreService.resetInstance();
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
  }

  Future<void> at(WidgetTester tester, int seconds,
      {double width = 390}) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: SingleChildScrollView(
          child: SizedBox(
            width: width,
            child:
                LetterHeardPassage(passages: _passages, time: _s * seconds),
          ),
        ),
      ),
    ));
    await settle(tester);
  }

  final more = find.byKey(const ValueKey('heard-high'));
  final less = find.byKey(const ValueKey('heard-low'));
  bool lit(WidgetTester tester, Finder f) =>
      tester.widget<KitHeardAction>(f).on;
  bool held(WidgetTester tester, Finder f) =>
      tester.widget<KitHeardAction>(f).onPressed == null;

  test('the passage is the last one that has begun, none during the opening',
      () {
    expect([
      for (final ms in [0, 19900, 20000, 95400, 95500, 9999000])
        HeardPassage.indexAt(_passages, Duration(milliseconds: ms))
    ], [-1, -1, 0, 0, 1, 1]);
  });

  test('an answer with no list, or an entry with no start, places nothing', () {
    expect(HeardPassage.listFrom(null), isEmpty);
    expect(HeardPassage.listFrom([{'document_id': 'd'}]), isEmpty);
  });

  testWidgets('it names the place and the source, and moves on with the voice',
      (tester) async {
    await at(tester, 3);
    expect(find.text('UP FIRST'), findsOneWidget);
    expect(find.text('Braising Basics'), findsOneWidget);
    await at(tester, 30);
    expect(find.text('PASSAGE 1 OF 2'), findsOneWidget);
    await at(tester, 100);
    expect(find.text('PASSAGE 2 OF 2'), findsOneWidget);
    expect(find.text('Deep Work'), findsOneWidget);
    expect(reads.asked, ['d2', 'd1'], reason: 'each source once');
  });

  testWidgets('More sends High, and lights only once it is answered',
      (tester) async {
    final gate = Completer<void>();
    api.gate = gate.future;
    await at(tester, 30);
    await tester.tap(more);
    await settle(tester);
    expect(api.sent.single.$1, endsWith('/fn_update_document'));
    expect(api.sent.single.$2, {'docId': 'd2', 'sourcePriority': 0.8});
    expect(lit(tester, more), isFalse);
    expect(held(tester, more) && held(tester, less), isTrue);
    gate.complete();
    await settle(tester);
    expect(lit(tester, more), isTrue);
    expect(find.textContaining('Priority High.'), findsOneWidget);
  });

  testWidgets('Less sends Low, and the lit one again is the default',
      (tester) async {
    await at(tester, 30);
    await tester.tap(less);
    await settle(tester);
    expect(api.sent.last.$2, {'docId': 'd2', 'sourcePriority': 0.2});
    expect(lit(tester, less), isTrue);
    await tester.tap(less);
    await settle(tester);
    expect(api.sent.last.$2, {'docId': 'd2', 'sourcePriority': null});
    expect(lit(tester, less) || lit(tester, more), isFalse);
  });

  testWidgets('it opens lit for a priority chosen anywhere else',
      (tester) async {
    reads.docs['d2'] = _doc('d2', priority: 0.8, stamp: 1760000000000);
    await at(tester, 30);
    expect(lit(tester, more), isTrue);
  });

  testWidgets('a refusal is said under the buttons, and nothing lights',
      (tester) async {
    api
      ..status = 503
      ..body = {'error': 'The service is unavailable.', 'error_code': 'X'};
    await at(tester, 30);
    await tester.tap(more);
    await settle(tester);
    expect(find.text('The service is unavailable.'), findsOneWidget);
    expect(lit(tester, more), isFalse);
  });

  testWidgets('an answer landing after the next passage began is its own '
      'source\'s', (tester) async {
    final gate = Completer<void>();
    api
      ..gate = gate.future
      ..status = 503
      ..body = {'error': 'The service is unavailable.', 'error_code': 'X'};
    await at(tester, 30);
    await tester.tap(more);
    await at(tester, 100);
    expect(held(tester, more), isFalse, reason: 'Deep Work\'s own');
    gate.complete();
    await settle(tester);
    expect(find.text('Braising Basics: The service is unavailable.'),
        findsOneWidget);
    expect(lit(tester, more), isFalse);
  });

  testWidgets('a source no longer in the library has nothing to press',
      (tester) async {
    reads.docs['d2'] = null;
    await at(tester, 30);
    expect(find.text('Braising Basics'), findsOneWidget);
    expect(more, findsNothing);
  });

  testWidgets('both buttons keep their whole label on a phone', (tester) async {
    await loadHomeFonts();
    await at(tester, 30, width: 320);
    expect(tester.takeException(), isNull);
    for (final label in ['More from this source', 'Less from this source']) {
      final box = tester.renderObject<RenderBox>(find.text(label));
      expect(box.size.width,
          greaterThanOrEqualTo(box.getMaxIntrinsicWidth(double.infinity) - .5));
    }
  });

  group('on the letter\'s player', () {
    late FakeEngine engine;
    setUp(() {
      VisibilityDetectorController.instance.updateInterval = Duration.zero;
      engine = FakeEngine(length: const Duration(seconds: 200));
      installFakePlayer(engine);
    });

    Future<void> play(WidgetTester tester, Object? passages) async {
      api.body = {
        'audio_url': 'https://x.test/l.mp3',
        'cached': true,
        'passages': ?passages,
      };
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: SingleChildScrollView(
            child: LetterListen(
              autoStart: true,
              letter: Newsletter.fromJson('nl-1', {
                'user_id': 'u1',
                'kind': 'daily',
                'status': 'sent',
                'subject': 'Your NoteLetter — On braising',
                'narration_text': 'x',
              }),
            ),
          ),
        ),
      ));
      await settle(tester);
    }

    testWidgets('it follows the audio\'s own clock', (tester) async {
      await play(tester, _answer);
      expect(find.text('UP FIRST'), findsOneWidget);
      engine.tick(const Duration(seconds: 96));
      await settle(tester);
      expect(find.text('PASSAGE 2 OF 2'), findsOneWidget);
    });

    testWidgets('a letter whose passages cannot be placed says nothing of them',
        (tester) async {
      await play(tester, const <Object>[]);
      expect(find.text('THE LETTER, READ ALOUD'), findsOneWidget);
      expect(find.byType(LetterHeardPassage), findsNothing);
    });
  });

  group('readAloudWhy', () {
    test('absent is on, and Save never sends it', () {
      expect(NewsletterSettings.fromJson({}).readAloudWhy, isTrue);
      final off = NewsletterSettings.fromJson({'readAloudWhy': false});
      expect(off.readAloudWhy, isFalse);
      expect(off.copyWith(frequency: 'weekly').readAloudWhy, isFalse);
      expect(off.toJson().containsKey('readAloudWhy'), isFalse);
    });

    test('its switch sends it alone and moves on the re-read', () async {
      final s = SettingsNotifier();
      expect(await s.setReadAloudWhy(false), isNull);
      expect(api.sent.single.$1, endsWith('/fn_newsletter_settings'));
      expect(api.sent.single.$2, {'readAloudWhy': false});
      expect(s.newsletter?.readAloudWhy, isFalse);
    });
  });
}
