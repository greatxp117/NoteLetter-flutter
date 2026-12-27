// The car's screens, the half that decides (features/carplay.md;
// lib/services/carplay.dart): what they show and say, and what each press
// does. The half that draws is ios/RunnerTests/CarScreensTests.swift.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_app/models/document.dart';
import 'package:flutter_app/models/newsletter.dart';
import 'package:flutter_app/models/newsletter_settings.dart';
import 'package:flutter_app/pages/reader/reader_prefs.dart';
import 'package:flutter_app/services/api_service.dart';
import 'package:flutter_app/services/carplay.dart';
import 'package:flutter_app/services/firestore_service.dart';
import 'package:flutter_app/services/now_playing.dart';
import 'package:flutter_app/services/source_weights.dart';

import '../kit/now_playing_fake.dart';

class _Api implements HttpClientAdapter {
  int status = 200;
  final Map<String, Future<void>> gates = {};
  final sent = <(String, Object?)>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    sent.add((options.path, options.data));
    final gate = gates.entries
        .where((g) => '${options.uri} ${options.data}'.contains(g.key))
        .firstOrNull;
    final code = status;
    if (gate != null) await gate.value;
    final body = code != 200
        ? {'error': 'Refused.', 'requestId': 'r'}
        : options.path.contains('letter_audio')
        ? {
            'audio_url': 'https://audio/${options.uri.hashCode}.mp3',
            'passages': [
              {
                'document_id': 'walden',
                'title': 'Solitude',
                'source': 'Walden',
                'starts_at': 10,
              },
              {
                'document_id': 'rilke',
                'title': 'Love the questions',
                'source': 'Letters to a Young Poet',
                'starts_at': 60,
              },
            ],
          }
        : {
            'updated': ['source_priority'],
          };
    return ResponseBody.fromString(
      jsonEncode(body),
      code,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _Reads extends FirestoreService {
  _Reads() : super.stub();
  StreamController<List<Newsletter>> letters = StreamController.broadcast();
  Object settings = NewsletterSettings.fromJson({'readAloud': true});
  Map<String, Document?> docs = {};
  int settingsReads = 0;

  @override
  String? get currentUid => 'u1';
  @override
  Stream<List<Newsletter>> subscribeNewsletters({int limit = 30}) =>
      letters.stream;
  @override
  Future<NewsletterSettings> getNewsletterSettings() async {
    settingsReads++;
    final s = settings;
    return s is NewsletterSettings ? s : throw s;
  }

  @override
  Future<Document?> findOwnDocument(String docId) async => docs[docId];
}

Newsletter _letter(String id, {String? script = 'Read me.'}) =>
    Newsletter.fromJson(id, {
      'user_id': 'u1',
      'subject': 'Your NoteLetter — On $id',
      'generated_at': DateTime(2026, 12, 24, 7).millisecondsSinceEpoch,
      'narration_text': ?script,
    });

Document _doc(String id, double priority) => Document.fromJson(id, {
  'user_id': 'u1',
  'title': id,
  'type': 'article',
  'status': 'complete',
  'source_priority': priority,
  if (priority != 0.5) 'source_priority_set_at': 1,
});

/// The reader's session, as `AuthNotifier` is to the app.
class _Session extends ChangeNotifier {
  String? uid = 'u1';
  void become(String? next) {
    uid = next;
    notifyListeners();
  }
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  late _Reads reads;
  late _Api api;
  late FakeEngine engine;
  late NowPlaying np;
  late _Session session;
  late List<Map<Object?, Object?>> told;
  late bool carWaiting;

  Future<void> settle() => Future<void>.delayed(Duration.zero).then(
    (_) => Future<void>.delayed(const Duration(milliseconds: 5)),
  );

  /// What the native side asks, through the real channel.
  Future<Object?> press(String method, [Object? argument]) {
    final done = Completer<Object?>();
    binding.defaultBinaryMessenger.handlePlatformMessage(
      CarPlay.channel.name,
      CarPlay.channel.codec.encodeMethodCall(MethodCall(method, argument)),
      (reply) => done.complete(CarPlay.channel.codec.decodeEnvelope(reply!)),
    );
    return done.future;
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    reads = _Reads();
    FirestoreService.instance = reads;
    api = _Api();
    ApiService.instance.httpClientAdapter = api;
    ApiService.instance.tokenProvider = () async => 'test-token';
    engine = FakeEngine(length: const Duration(seconds: 120));
    np = NowPlaying(engine: engine);
    SourceWeights.instance = SourceWeights();
    ReaderPrefs.current.value = const ReaderPrefs();
    session = _Session();
    told = [];
    carWaiting = true;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(CarPlay.channel, (
      call,
    ) async {
      if (call.method == 'ready') return {'connected': carWaiting};
      told.add(call.arguments as Map<Object?, Object?>);
      return null;
    });
    await CarPlay(
      session: session,
      reader: () => session.uid,
      player: np,
      tryAgain: const Duration(milliseconds: 50),
    ).start();
    await settle();
  });

  tearDown(() async {
    ApiService.instance.resetTestSeams();
    await press('disconnected');
    FirestoreService.resetInstance();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      CarPlay.channel,
      null,
    );
  });

  Map now() => told.last['now'] as Map;
  String message() => (told.last['message'] as Map)['title'] as String;
  List rows() => told.last['letters'] as List;

  Future<void> ready() async {
    reads.letters.add([
      _letter('n2'),
      _letter('unread', script: null),
      _letter('n1'),
    ]);
    await settle();
  }

  test('the letters that can be listened to, newest first, dated', () async {
    expect(message(), 'Opening your letters…');
    await ready();
    expect(told.last.containsKey('message'), isFalse);
    expect(rows(), [
      {
        'id': 'n2',
        'title': 'On n2',
        'date': 'Thursday, December 24',
        'playing': false,
      },
      {
        'id': 'n1',
        'title': 'On n1',
        'date': 'Thursday, December 24',
        'playing': false,
      },
    ]);
  });

  test('says how things stand when there is nothing to play', () async {
    reads.letters.add([_letter('x', script: null)]);
    await settle();
    expect(message(), 'No letters to play yet.');

    session.become(null);
    await settle();
    expect(message(), 'NoteLetter is signed out.');

    reads.settings = NewsletterSettings.fromJson({'readAloud': false});
    session.become('u2');
    await settle();
    await ready();
    expect(message(), 'Read aloud is off.');

    reads.settings = StateError('permission-denied');
    session.become('u3');
    await settle();
    await ready();
    expect(message(), 'Your letters could not be read.');
  });

  test('a letters read that is refused says so; one refused later keeps what '
      'was read', () async {
    reads.letters.addError(StateError('permission-denied'));
    await settle();
    expect(message(), 'Your letters could not be read.');
    await ready();
    expect(rows().length, 2);
    reads.letters.addError(StateError('unavailable'));
    await settle();
    expect(rows().length, 2);
  });

  test('a read that was refused is asked again while the car is there',
      () async {
    reads.settings = StateError('unavailable');
    session.become('u4');
    await settle();
    await ready();
    expect(message(), 'Your letters could not be read.');
    reads.settings = NewsletterSettings.fromJson({'readAloud': true});
    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(told.last.containsKey('message'), isFalse);
    expect(rows().length, 2);
    // Out of the car nothing is asked.
    reads.settings = StateError('unavailable');
    session.become('u5');
    await settle();
    await press('disconnected');
    final asked = reads.settingsReads;
    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(reads.settingsReads, asked);
  });

  test('no sentence asks for the phone', () {
    final src = File('lib/services/carplay.dart').readAsStringSync();
    for (final s in RegExp(r"'([A-Z][^']+[.…])'").allMatches(src)) {
      expect(
        s.group(1)!.toLowerCase(),
        isNot(matches(r'phone|open the app|unlock|tap|sign in')),
      );
    }
  });

  test('playing one starts the app’s own player, and names the source being '
      'read', () async {
    await ready();
    expect(await press('play', 'n2'), isNull);
    expect(np.item?.key, 'letter:n2');
    expect(np.playing, isTrue);
    expect((rows().first as Map)['playing'], isTrue);
    expect(now()['passages'], [
      {'source': 'Walden', 'title': 'Solitude'},
      {'source': 'Letters to a Young Poet', 'title': 'Love the questions'},
    ]);
    expect(now()['at'], -1);
    expect(np.systemArtist, 'Walden');
    engine.tick(const Duration(seconds: 61));
    await settle();
    expect(now()['at'], 1);
    expect(np.systemArtist, 'Letters to a Young Poet');
    // Out of the car the entry is the letter's again.
    await press('disconnected');
    expect(np.systemArtist, 'The letter, read aloud');
    expect(np.playing, isTrue, reason: 'leaving the car is not a stop');
  });

  test('a letter that cannot be played is said, never opened', () async {
    await ready();
    api.status = 502;
    expect(await press('play', 'n2'), 'This letter could not be played.');
    expect(np.item, isNull);
    expect(await press('play', 'nobody'), 'This letter could not be played.');
  });

  test('a second press while the first is narrated wins', () async {
    await ready();
    final gate = Completer<void>();
    api.gates['n2'] = gate.future;
    final first = press('play', 'n2');
    await settle();
    expect(await press('play', 'n1'), isNull);
    gate.complete();
    expect(await first, isNull);
    await settle();
    expect(np.item?.key, 'letter:n1');
  });

  test('More and Less are the source’s own priority, lit once saved', () async {
    reads.docs = {'walden': _doc('walden', 0.2), 'rilke': _doc('rilke', 0.5)};
    await ready();
    await press('play', 'n2');
    await settle();
    expect(now()['canChoose'], isTrue);
    expect(now()['choice'], 'low');
    engine.tick(const Duration(seconds: 61));
    await settle();
    expect(now()['choice'], isNull);
    api.sent.clear();
    expect(await press('choose', 'high'), isNull);
    expect(api.sent.single.$1, contains('fn_update_document'));
    expect((api.sent.single.$2 as Map)['sourcePriority'], 0.8);
    expect((api.sent.single.$2 as Map).values, contains('rilke'));
    await settle();
    expect(now()['choice'], 'high');
    // The phone's card reads the same one.
    expect(SourceWeights.instance.chosen('rilke'), 'high');

    api.status = 500;
    expect(await press('choose', 'low'), 'That could not be saved.');
    await settle();
    expect(now()['choice'], 'high');
  });

  test('a source that has left the library is offered no choice', () async {
    await ready();
    await press('play', 'n2');
    await settle();
    expect(now()['canChoose'], isFalse);
  });

  test('a passage is gone to from its row, and played', () async {
    await ready();
    await press('play', 'n2');
    await np.pause();
    await press('passage', 1);
    expect(np.time, const Duration(seconds: 60));
    expect(np.playing, isTrue);
  });

  test('the speed goes round the reader’s own rates', () async {
    final seen = <double>[];
    for (var i = 0; i < ReaderPrefs.rates.length; i++) {
      await press('rate');
      seen.add(ReaderPrefs.current.value.rate);
    }
    expect(seen, [1.25, 1.5, 1.75, 2.0, 0.75, 1.0]);
  });

  test('the player’s clock alone tells the car nothing', () async {
    await ready();
    await press('play', 'n2');
    engine.tick(const Duration(seconds: 11));
    await settle();
    final n = told.length;
    for (var s = 12; s < 40; s++) {
      engine.tick(Duration(seconds: s));
    }
    await settle();
    expect(told.length, n);
  });

  test('another reader’s letters go with them', () async {
    await ready();
    expect(rows().length, 2);
    session.become('u2');
    await settle();
    expect(message(), 'Opening your letters…');
    expect(rows(), isEmpty);
  });

  test('nothing is read with no car, and nothing after it has gone', () async {
    await press('disconnected');
    final n = reads.settingsReads;
    told.clear();
    session.become('u9');
    await ready();
    expect(told, isEmpty);
    expect(reads.settingsReads, n);
    expect(reads.letters.hasListener, isFalse);
    await press('connected');
    await settle();
    expect(reads.settingsReads, n + 1);
    expect(reads.letters.hasListener, isTrue);
  });
}
