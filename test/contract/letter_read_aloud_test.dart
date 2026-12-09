/// The letter, read aloud (5.100.0, ADR-293; screens/letters.md §Listen) and
/// the widget's links (screens/widget.md §Deep links) — F-215.
///
/// Listen is offered only where the reader's `readAloud` is on AND the record
/// carries the script the build writes beside it; the latest letter's card,
/// the opened letter and the widget's link all ask the one predicate. The
/// switch writes `{readAloud}` on its own and never rides Save.
library;

import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Uint8List;
import 'package:flutter_test/flutter_test.dart';
import 'package:visibility_detector/visibility_detector.dart';

import 'package:flutter_app/models/newsletter.dart';
import 'package:flutter_app/models/newsletter_settings.dart';
import 'package:flutter_app/pages/letters/letter_listen.dart';
import 'package:flutter_app/router.dart';
import 'package:flutter_app/services/analytics.dart';
import 'package:flutter_app/services/api_service.dart';
import 'package:flutter_app/services/firestore_service.dart';
import 'package:flutter_app/services/now_playing.dart';
import 'package:flutter_app/state/settings_notifier.dart';
import 'package:flutter_app/theme/app_theme.dart';

import '../kit/now_playing_fake.dart';
import 'letters_harness.dart';

/// Answers every request as the test says, after [gate], and keeps what was
/// sent.
class _Api implements HttpClientAdapter {
  _Api(this.status, this.body, {this.gate});
  final int status;
  final Object body;
  final Future<void>? gate;
  final sent = <(String, Object?)>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    sent.add((options.path, options.data));
    if (gate != null) await gate;
    return ResponseBody.fromString(jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType]
    });
  }

  @override
  void close({bool force = false}) {}
}

const _script = 'NoteLetter, number 4.\n\nOn braising.';

/// The settings document as stored after a write.
class _SettingsRead extends FirestoreService {
  _SettingsRead(this.stored) : super.stub();
  final NewsletterSettings stored;
  int reads = 0;
  @override
  String? get currentUid => 'u1';
  @override
  Future<NewsletterSettings> getNewsletterSettings() async {
    reads++;
    return stored;
  }
}

Newsletter _letter([Map<String, dynamic> extra = const {}]) =>
    Newsletter.fromJson('nl-1', {
      'user_id': 'u1',
      'kind': 'daily',
      'status': 'sent',
      'subject': 'Your NoteLetter — On braising',
      'html_body': '<p>A passage about braising.</p>',
      'chunk_ids': ['a'],
      'narration_text': _script,
      ...extra,
    });

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // The letter plays in the app's player (component-kit §45, 5.102.0),
  // whose engine is faked: a fresh player per test, every source accepted.
  late FakeEngine engine;
  setUp(() {
    ApiService.instance.tokenProvider = () async => 'test-token';
    VisibilityDetectorController.instance.updateInterval = Duration.zero;
    engine = FakeEngine();
    installFakePlayer(engine);
  });
  tearDown(() => ApiService.instance.resetTestSeams());

  group('offersListen: the one predicate every surface asks', () {
    test('is the switch AND the script', () {
      expect(offersListen(true, _letter()), isTrue);
      expect(offersListen(false, _letter()), isFalse);
      expect(offersListen(null, _letter()), isFalse, reason: 'unread is off');
      expect(offersListen(true, null), isFalse);
    });

    test('is never offered on a letter with no script', () {
      final older = Newsletter.fromJson('nl-0', {
        'user_id': 'u1',
        'status': 'sent',
        'html_body': '<p>x</p>',
      });
      expect(older.narrationText, isNull);
      expect(offersListen(true, older), isFalse,
          reason: 'built before 5.100.0: kind absent, no script');
      expect(offersListen(true, _letter({'narration_text': '  '})), isFalse);
      expect(offersListen(true, _letter({'kind': 'scripture'})), isFalse);
    });
  });

  group('readAloud in the settings model', () {
    test('reads true only for true; absent is off', () {
      expect(NewsletterSettings.fromJson({'readAloud': true}).readAloud, isTrue);
      expect(NewsletterSettings.fromJson({}).readAloud, isFalse);
      expect(NewsletterSettings.fromJson({'readAloud': 'yes'}).readAloud,
          isFalse);
    });

    test('Save never sends it: only its own switch writes it', () {
      final s = NewsletterSettings.fromJson({'readAloud': true});
      expect(s.toJson().containsKey('readAloud'), isFalse);
      expect(s.copyWith(frequency: 'weekly').readAloud, isTrue);
    });
  });

  group('the widget\'s links (screens/widget.md §Deep links)', () {
    test('each link is the route it names, with no scheme left', () {
      expect(widgetLinkLocation(Uri.parse('noteletter://app/search')),
          '/search?focus=1',
          reason: 'only the link focuses the field; the rail does not');
      expect(widgetLinkLocation(Uri.parse('noteletter://app/letters/latest')),
          '/letters/latest');
      expect(
          widgetLinkLocation(
              Uri.parse('noteletter://app/letters/latest?listen=1')),
          '/letters/latest?listen=1');
      expect(
          widgetLinkLocation(Uri.parse('noteletter://app/reader/d1?p=c1')),
          '/reader/d1?p=c1');
    });

    test('anything else is left to the router', () {
      expect(widgetLinkLocation(Uri.parse('/search')), isNull);
      expect(widgetLinkLocation(Uri.parse('https://noteletter.com/search')),
          isNull);
      expect(
          widgetLinkLocation(
              Uri.parse('noteletter://cloud-connect?claim=x&provider=notion')),
          isNull,
          reason: 'the consent\'s return is the auth session\'s (ADR-159)');
    });

    test('the latest letter is the reference\'s `letter` screen', () {
      expect(Analytics.screenName('/letters/latest'), 'letter');
    });
  });

  group('the letter\'s player', () {
    Future<void> pump(WidgetTester tester, Widget w) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(body: SingleChildScrollView(child: w)),
      ));
      await tester.pump();
    }

    testWidgets('one secondary button until pressed, then asks for exactly '
        'this letter and holds', (tester) async {
      final release = Completer<void>();
      final api = _Api(200, {'audio_url': 'https://x.test/l.mp3', 'cached': true},
          gate: release.future);
      ApiService.instance.httpClientAdapter = api;
      await pump(tester, LetterListen(letter: _letter()));
      expect(find.text('Listen to this letter'), findsOneWidget);
      expect(api.sent, isEmpty, reason: 'nothing is asked until it is pressed');

      await tester.tap(find.text('Listen to this letter'));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      expect(api.sent.single.$1, endsWith('/fn_letter_audio'));
      expect(api.sent.single.$2, {'newsletterId': 'nl-1'});
      expect(find.text('Preparing the narration…'), findsOneWidget);

      release.complete();
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      expect(engine.loaded, ['https://x.test/l.mp3']);
      expect(engine.playing, isTrue, reason: 'pressed, it plays');
      expect(find.text('THE LETTER, READ ALOUD'), findsOneWidget);
      expect(find.text('On braising'), findsOneWidget);
    });

    testWidgets('started from the card, it asks on arrival', (tester) async {
      final api = _Api(200, {'audio_url': 'https://x.test/l.mp3', 'cached': true},
          gate: Completer<void>().future);
      ApiService.instance.httpClientAdapter = api;
      await pump(tester, LetterListen(letter: _letter(), autoStart: true));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      expect(api.sent.single.$2, {'newsletterId': 'nl-1'});
      expect(find.text('Preparing the narration…'), findsOneWidget);
    });

    testWidgets('a refusal says the server\'s sentence and keeps the button',
        (tester) async {
      ApiService.instance.httpClientAdapter = _Api(403, {
        'error': 'Listening to the letter is part of the paid plan.',
        'error_code': 'PLAN_LIMIT',
      });
      await pump(tester, LetterListen(letter: _letter()));
      await tester.tap(find.text('Listen to this letter'));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      expect(find.text('Listening to the letter is part of the paid plan.'),
          findsOneWidget);
      expect(find.text('Listen to this letter'), findsOneWidget);
    });

    testWidgets('a 200 without a URL is a failure, never a queue',
        (tester) async {
      ApiService.instance.httpClientAdapter = _Api(200, {'cached': true});
      await pump(tester, LetterListen(letter: _letter()));
      await tester.tap(find.text('Listen to this letter'));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      expect(find.text('This recording could not be loaded.'), findsOneWidget);
    });
  });

  group('the Read aloud switch\'s write', () {
    tearDown(FirestoreService.resetInstance);

    test('sends {readAloud} alone, and the setting moves on the re-read',
        () async {
      final api = _Api(200, {'updated': true});
      ApiService.instance.httpClientAdapter = api;
      FirestoreService.instance =
          _SettingsRead(NewsletterSettings.fromJson({'readAloud': true}));
      final s = SettingsNotifier();
      expect(await s.setReadAloud(true), isNull);
      expect(api.sent.single.$1, endsWith('/fn_newsletter_settings'));
      expect(api.sent.single.$2, {'readAloud': true});
      expect(s.newsletter?.readAloud, isTrue);
    });

    test('a refusal is the server\'s sentence, and nothing moves', () async {
      ApiService.instance.httpClientAdapter = _Api(403, {
        'error': 'Listening to the letter is part of the paid plan.',
        'error_code': 'PLAN_LIMIT',
      });
      final read = _SettingsRead(NewsletterSettings.fromJson({}));
      FirestoreService.instance = read;
      final s = SettingsNotifier();
      expect(await s.setReadAloud(true),
          'Listening to the letter is part of the paid plan.');
      expect(read.reads, 0, reason: 'a refused write is not re-read as moved');
      expect(s.newsletter?.readAloud ?? false, isFalse);
    });
  });

  group('Listen on Letters', () {
    final pending = Completer<void>();
    Future<void> letters(WidgetTester tester, {required bool readAloud,
        Newsletter? letter, bool openLatest = false, bool listen = false,
        List<Newsletter>? archive}) async {
      ApiService.instance.httpClientAdapter =
          _Api(200, {'audio_url': 'https://x.test/l.mp3'}, gate: pending.future);
      await pumpLetters(
        tester,
        LettersReads(letters: archive ?? [letter ?? _letter()]),
        settings: LettersSettings(
            NewsletterSettings.fromJson({'enabled': true, 'readAloud': readAloud})),
        openLatest: openLatest,
        listen: listen,
      );
    }

    testWidgets('the widget\'s link opens the latest letter, playing',
        (tester) async {
      // Newest first: a failed build, then the letter the link must open.
      final failed = Newsletter.fromJson('nl-2', {
        'user_id': 'u1',
        'status': 'error',
        'subject': null,
      });
      await letters(tester,
          readAloud: true,
          archive: [failed, _letter()],
          openLatest: true,
          listen: true);
      expect(find.byType(LetterListen), findsOneWidget);
      expect(find.text('On braising'), findsWidgets);
      expect(find.text('Preparing the narration…'), findsOneWidget);
    });

    testWidgets('the link without listen opens it waiting for a press',
        (tester) async {
      await letters(tester, readAloud: true, openLatest: true);
      expect(find.text('Listen to this letter'), findsOneWidget);
    });

    testWidgets('the link with no letter yet leaves the list, which says so',
        (tester) async {
      await letters(tester,
          readAloud: true, archive: const [], openLatest: true, listen: true);
      expect(find.byType(LetterListen), findsNothing);
      expect(find.text('No letter yet'), findsOneWidget);
    });

    testWidgets('the card\'s Listen opens the letter with its player asking',
        (tester) async {
      await letters(tester, readAloud: true);
      final listen = find.byKey(const ValueKey('d-letters-listen'));
      expect(listen, findsOneWidget);
      await tester.ensureVisible(listen);
      await tester.tap(listen);
      await lettersFrames(tester);
      expect(find.byType(LetterListen), findsOneWidget);
      expect(find.text('Preparing the narration…'), findsOneWidget);
    });

    testWidgets('not offered with the switch off', (tester) async {
      await letters(tester, readAloud: false);
      expect(find.byKey(const ValueKey('d-letters-listen')), findsNothing);
      final read = find.byKey(const ValueKey('d-letters-read'));
      await tester.ensureVisible(read);
      await tester.tap(read);
      await lettersFrames(tester);
      expect(find.byType(LetterListen), findsNothing);
    });

    testWidgets('not offered on a letter built before scripts',
        (tester) async {
      final older = Newsletter.fromJson('nl-0', {
        'user_id': 'u1',
        'status': 'sent',
        'subject': 'Your NoteLetter — Older',
        'html_body': '<p>x</p>',
      });
      await letters(tester, readAloud: true, letter: older);
      expect(find.byKey(const ValueKey('d-letters-listen')), findsNothing);
    });

    // §45: the Now playing bar's title opens the letter it plays — its card
    // showing the app's player where it is, never pressed again.
    testWidgets('the bar\'s title opens the letter that plays, its card '
        'showing the player', (tester) async {
      final np = installFakePlayer(engine);
      await np.start(NowPlayingItem(
        kind: NowPlayingKind.letter,
        id: 'nl-1',
        url: 'https://x.test/l.mp3',
        title: 'On braising',
        artist: letterReadAloud,
      ));
      np.markOpenIntent();
      await letters(tester, readAloud: true);
      await lettersFrames(tester);
      expect(find.byType(LetterListen), findsOneWidget);
      expect(find.text('THE LETTER, READ ALOUD'), findsOneWidget);
      expect(find.text('Listen to this letter'), findsNothing);
      expect(find.text('Preparing the narration…'), findsNothing,
          reason: 'held already: nothing is asked again');
      expect(engine.loaded, ['https://x.test/l.mp3']);
      expect(np.takeOpenIntent('letter:'), isNull, reason: 'taken once');
    });

    testWidgets('Read the letter opens it waiting for its own press',
        (tester) async {
      await letters(tester, readAloud: true);
      final read = find.byKey(const ValueKey('d-letters-read'));
      await tester.ensureVisible(read);
      await tester.tap(read);
      await lettersFrames(tester);
      expect(find.text('Listen to this letter'), findsOneWidget);
    });
  });
}
