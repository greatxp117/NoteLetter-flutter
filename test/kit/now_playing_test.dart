/// The app's player (component-kit §45, 5.102.0, ADR-295; F-219) — web's
/// `tests/contract/now-playing.test.js`, ported.
///
/// Until 5.102.0 each Listen card made its own player: leaving the source or
/// the letter stopped it, and nothing told the platform what was playing, so
/// the lock screen had no title, no artwork and no controls of ours. And a
/// reel — a short video with a real voice — was offered a synthesized
/// narration of its own transcript.
library;

import 'dart:async';
import 'dart:convert';

import 'package:audio_service/audio_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:visibility_detector/visibility_detector.dart';

import 'package:flutter_app/models/document.dart';
import 'package:flutter_app/pages/reader/listen_panel.dart';
import 'package:flutter_app/pages/reader/reader_prefs.dart';
import 'package:flutter_app/pages/reader/reading_cost.dart';
import 'package:flutter_app/services/api_service.dart';
import 'package:flutter_app/services/now_playing.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit.dart';

import 'now_playing_fake.dart';

/// Answers each endpoint as the test says, and keeps what was asked.
class _Api implements HttpClientAdapter {
  _Api(this.answers);
  final Map<String, (int, Object)> answers;
  final sent = <String>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    final name = options.path.split('/').last;
    sent.add(name);
    final (status, body) = answers[name] ?? (404, {'error': 'no route'});
    return ResponseBody.fromString(jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType]
    });
  }

  @override
  void close({bool force = false}) {}
}

/// Lets what is already answered run.
Future<void> _turn() => Future<void>.delayed(const Duration(milliseconds: 5));

const _reelAudio = 'https://storage.test/audio/sources/reel1.mp3?sig';

Document _reel([Map<String, dynamic> extra = const {}]) =>
    Document.fromJson('reel1', {
      'type': 'instagram',
      'status': 'complete',
      'title': 'Three sourdough mistakes',
      'author': 'bakeschool',
      'thumbnail_url': 'https://cdn.test/thumb.jpg',
      'duration_seconds': 12,
      'source_url': 'https://www.instagram.com/reel/Cx/',
      'source_audio_path': 'audio/sources/reel1.mp3',
      ...extra,
    });

const _lines = ['Welcome back to the bakery.', 'Watch the fold.'];
const _starts = [1.0, 5.0];

NowPlayingItem _letterItem({String url = 'https://x.test/l.mp3'}) =>
    NowPlayingItem(
      kind: NowPlayingKind.letter,
      id: 'nl-1',
      url: url,
      title: 'On braising',
      artist: letterReadAloud,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeEngine engine;
  late FakeSystem system;
  late NowPlaying np;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ReaderPrefs.resetForTest();
    VisibilityDetectorController.instance.updateInterval = Duration.zero;
    ApiService.instance.tokenProvider = () async => 'test-token';
    engine = FakeEngine();
    system = FakeSystem();
    np = installFakePlayer(engine, system: system);
  });
  tearDown(() {
    ApiService.instance.resetTestSeams();
    ReaderPrefs.resetForTest();
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  Future<void> pumpPanel(WidgetTester tester, Document doc,
      {List<Widget> before = const [],
      List<Widget> after = const [],
      double width = 1024}) async {
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Column(children: [
          ...before,
          Expanded(
            child: SingleChildScrollView(
              child: ListenPanel(
                docId: doc.id,
                doc: doc,
                paras: _lines,
                lineStarts: _starts,
                player: np,
              ),
            ),
          ),
          ...after,
        ]),
      ),
    ));
    await settle(tester);
  }

  Finder playIn(Type panel) => find.descendant(
      of: find.byType(panel), matching: find.byTooltip('Play'));

  group('a short video plays its own track (ADR-295)', () {
    test('a kept track is its own audio; YouTube stays narrated', () {
      for (final type in ['instagram', 'tiktok', 'social_video']) {
        expect(hasOwnAudio(_reel({'type': type})), isTrue, reason: type);
      }
      expect(hasOwnAudio(_reel({'source_audio_path': null})), isFalse,
          reason: 'a reel read before 5.102.0 kept no track');
      expect(
          hasOwnAudio(Document.fromJson('y', {
            'type': 'youtube',
            'status': 'complete',
            'duration_seconds': 600,
          })),
          isFalse);
      expect(_reel().sourceAudioPath, 'audio/sources/reel1.mp3');
    });

    testWidgets('Play asks for its audio_url and plays it; no narration is '
        'offered', (tester) async {
      final api = _Api({
        'fn_get_raw_document_url': (200, {'signed_url': null, 'audio_url': _reelAudio}),
      });
      ApiService.instance.httpClientAdapter = api;
      await pumpPanel(tester, _reel());
      expect(find.text('Generate audio'), findsNothing);
      expect(find.textContaining('The original recording'), findsOneWidget);
      expect(api.sent, isEmpty, reason: 'nothing signed by opening Listen');

      await tester.tap(playIn(ListenPanel));
      await settle(tester);
      expect(api.sent, ['fn_get_raw_document_url']);
      expect(engine.loaded, [_reelAudio]);
      expect(engine.playing, isTrue);
      expect(api.sent, isNot(contains('fn_generate_audio')));
    });

    testWidgets('a tapped line starts it at that line', (tester) async {
      ApiService.instance.httpClientAdapter = _Api({
        'fn_get_raw_document_url': (200, {'audio_url': _reelAudio}),
      });
      await pumpPanel(tester, _reel());
      await tester.tap(find.text('Watch the fold.'));
      await settle(tester);
      expect(engine.loaded, [_reelAudio]);
      expect(engine.seeks.last.inMilliseconds, 5100);
    });
  });

  group('the card before Play', () {
    testWidgets('a narration says the length its file reports, not -0:00',
        (tester) async {
      engine.probes['https://x.test/n.mp3'] = const Duration(seconds: 12);
      await pumpPanel(
          tester,
          Document.fromJson('p1', {
            'type': 'pdf',
            'status': 'complete',
            'title': 'A narrated source',
            'audio_url': 'https://x.test/n.mp3',
          }));
      expect(engine.probed, ['https://x.test/n.mp3']);
      expect(engine.loaded, isEmpty, reason: 'probed, never played');
      expect(find.text('-0:12'), findsOneWidget);
      expect(find.text('Listen · 0:12 narration'), findsOneWidget);
    });

    testWidgets('a reel\'s card reads its stored length and asks nothing',
        (tester) async {
      final api = _Api({});
      ApiService.instance.httpClientAdapter = api;
      await pumpPanel(tester, _reel());
      expect(engine.probed, isEmpty);
      expect(api.sent, isEmpty);
      expect(find.text('-0:12'), findsOneWidget);
      expect(find.text('Listen · 0:12'), findsOneWidget);
    });
  });

  group('the app\'s player outlives the card', () {
    testWidgets('opening another source\'s Listen never interrupts what '
        'plays; its Play replaces it', (tester) async {
      ApiService.instance.httpClientAdapter = _Api({
        'fn_get_raw_document_url': (200, {'audio_url': _reelAudio}),
      });
      await np.start(_letterItem());
      await pumpPanel(tester, _reel());
      expect(engine.loaded, ['https://x.test/l.mp3']);
      expect(np.isCurrent('letter:nl-1'), isTrue);
      // The reel's card waits, with its stored length, and its Play.
      expect(find.text('-0:12'), findsOneWidget);
      expect(playIn(ListenPanel), findsOneWidget);
      await tester.tap(playIn(ListenPanel));
      await settle(tester);
      expect(engine.loaded, ['https://x.test/l.mp3', _reelAudio]);
      expect(np.isCurrent('doc:reel1'), isTrue);
    });

    testWidgets('leaving the card leaves the audio playing', (tester) async {
      ApiService.instance.httpClientAdapter = _Api({
        'fn_get_raw_document_url': (200, {'audio_url': _reelAudio}),
      });
      await pumpPanel(tester, _reel());
      await tester.tap(playIn(ListenPanel));
      await settle(tester);
      await tester.pumpWidget(const SizedBox());
      await settle(tester);
      expect(np.item?.key, 'doc:reel1');
      expect(engine.playing, isTrue);
      expect(engine.calls, isNot(contains('release')));
    });
  });

  group('the bar (§45)', () {
    Future<List<NowPlayingItem>> pumpBar(WidgetTester tester,
        {double width = 1024, Widget? above}) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final opened = <NowPlayingItem>[];
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: KitNowPlayingFoot(
            player: np,
            onOpen: opened.add,
            child: above ?? const SizedBox.expand(),
          ),
        ),
      ));
      await settle(tester);
      return opened;
    }

    final bar = find.byKey(const ValueKey('np-bar'));

    testWidgets('stands in for a card that is not on screen, and opens, '
        'plays and closes the item', (tester) async {
      final opened = await pumpBar(tester);
      expect(bar, findsNothing, reason: 'nothing held');
      await np.start(_letterItem());
      await settle(tester);
      expect(bar, findsOneWidget);
      expect(find.text('The letter, read aloud'), findsOneWidget);
      expect(find.text('On braising'), findsOneWidget);
      expect(find.byKey(const ValueKey('np-seal')), findsOneWidget,
          reason: 'no artwork: the seal');
      expect(find.bySemanticsLabel('Open On braising'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('np-open')));
      await settle(tester);
      expect(opened.single.key, 'letter:nl-1');

      expect(find.byTooltip('Pause'), findsOneWidget);
      await tester.tap(find.byTooltip('Pause'));
      await settle(tester);
      expect(engine.playing, isFalse);
      expect(find.byTooltip('Play'), findsOneWidget);

      await tester.tap(find.byTooltip('Close'));
      await settle(tester);
      expect(bar, findsNothing);
      expect(np.item, isNull);
      expect(engine.calls.last, 'release');
      expect(system.item, isNull);
      expect(system.clears, greaterThan(0));
    });

    testWidgets('the rule is the elapsed fraction; the artwork is the '
        'thumbnail', (tester) async {
      await pumpBar(tester);
      await np.start(NowPlayingItem(
        kind: NowPlayingKind.source,
        id: 'reel1',
        url: _reelAudio,
        title: 'Three sourdough mistakes',
        artist: 'bakeschool',
        artwork: 'https://cdn.test/thumb.jpg',
      ));
      engine.tick(const Duration(seconds: 4));
      await settle(tester);
      expect(find.text('Now reading'), findsOneWidget);
      expect(find.byKey(const ValueKey('np-art')), findsOneWidget);
      final fill = tester
          .widget<FractionallySizedBox>(find.byKey(const ValueKey('np-fill')));
      expect(fill.widthFactor, closeTo(4 / 12, 1e-9));
    });

    testWidgets('Back 15 above 680 only', (tester) async {
      await pumpBar(tester, width: 1024);
      await np.start(_letterItem());
      engine.tick(const Duration(seconds: 10));
      await settle(tester);
      expect(find.byTooltip('Back 15s'), findsOneWidget);
      await tester.tap(find.byTooltip('Back 15s'));
      await settle(tester);
      expect(np.time, Duration.zero, reason: 'clamped at the start');

      await pumpBar(tester, width: 680);
      expect(bar, findsOneWidget);
      expect(find.byTooltip('Back 15s'), findsNothing);
    });

    testWidgets('a failure is the card\'s sentence in the title\'s place',
        (tester) async {
      await pumpBar(tester);
      engine.refuse.add('https://x.test/dead.mp3');
      await np.start(_letterItem(url: 'https://x.test/dead.mp3'));
      await settle(tester);
      expect(find.text(listenLoadFailed), findsOneWidget);
      expect(find.byType(KitFailureInline), findsOneWidget);
      expect(find.byKey(const ValueKey('np-title')), findsNothing);
    });

    testWidgets('stands down while the item\'s own card is on screen',
        (tester) async {
      ApiService.instance.httpClientAdapter = _Api({
        'fn_get_raw_document_url': (200, {'audio_url': _reelAudio}),
      });
      await pumpBar(tester,
          above: SingleChildScrollView(
            child: ListenPanel(
                docId: 'reel1',
                doc: _reel(),
                paras: _lines,
                lineStarts: _starts,
                player: np),
          ));
      await tester.tap(playIn(ListenPanel));
      await settle(tester);
      expect(np.isCurrent('doc:reel1'), isTrue);
      expect(np.cardOnScreen, isTrue);
      expect(bar, findsNothing);

      // The card goes (the reader left): the bar stands in for it.
      await pumpBar(tester);
      expect(np.cardOnScreen, isFalse);
      expect(bar, findsOneWidget);
    });
  });

  group('the system player (§45)', () {
    test('is told what plays, and cleared on close', () async {
      engine.length = const Duration(seconds: 120);
      await np.start(NowPlayingItem(
        kind: NowPlayingKind.source,
        id: 'reel1',
        url: _reelAudio,
        title: 'Three sourdough mistakes',
        artist: 'bakeschool',
        artwork: 'https://cdn.test/thumb.jpg',
      ));
      expect(system.item?.title, 'Three sourdough mistakes');
      expect(system.item?.artist, 'bakeschool');
      expect(system.duration, const Duration(seconds: 120));
      expect(system.playing, isTrue);
      await np.stop();
      expect(system.item, isNull);
    });

    test('the handler names the title, the source, NoteLetter and the '
        'artwork, and answers play, pause, seek, ±15 s and stop', () async {
      engine.length = const Duration(seconds: 120);
      final handler = NowPlayingHandler(np);
      np.system = handler;
      await np.start(NowPlayingItem(
        kind: NowPlayingKind.source,
        id: 'reel1',
        url: _reelAudio,
        title: 'Three sourdough mistakes',
        artist: 'bakeschool',
        artwork: 'https://cdn.test/thumb.jpg',
      ));
      final m = handler.mediaItem.value!;
      expect(m.title, 'Three sourdough mistakes');
      expect(m.artist, 'bakeschool');
      expect(m.album, 'NoteLetter');
      expect(m.artUri.toString(), 'https://cdn.test/thumb.jpg');
      expect(m.duration, const Duration(seconds: 120));
      final s = handler.playbackState.value;
      expect(s.playing, isTrue);
      expect(s.systemActions, contains(MediaAction.seek));
      expect(s.controls.map((c) => c.action), [
        MediaAction.rewind,
        MediaAction.pause,
        MediaAction.fastForward,
        MediaAction.stop,
      ]);

      await handler.seek(const Duration(seconds: 42));
      expect(np.time, const Duration(seconds: 42));
      expect(engine.seeks.last, const Duration(seconds: 42));
      await handler.rewind();
      expect(np.time, const Duration(seconds: 27));
      await handler.fastForward();
      expect(np.time, const Duration(seconds: 42));
      await handler.pause();
      expect(handler.playbackState.value.playing, isFalse);
      await handler.play();
      expect(handler.playbackState.value.playing, isTrue);

      await handler.stop();
      expect(np.item, isNull);
      expect(handler.mediaItem.value, isNull);
      expect(handler.playbackState.value.processingState,
          AudioProcessingState.idle);
    });

    test('a letter is named as the letter read aloud', () async {
      final handler = NowPlayingHandler(np);
      np.system = handler;
      await np.start(_letterItem());
      expect(handler.mediaItem.value!.title, 'On braising');
      expect(handler.mediaItem.value!.artist, 'The letter, read aloud');
      expect(handler.mediaItem.value!.album, 'NoteLetter');
    });

    test('sign-out and an account switch stop it and clear the entry',
        () async {
      await np.start(_letterItem());
      expect(system.item, isNotNull);
      await np.accountChanged();
      expect(np.item, isNull);
      expect(system.item, isNull);
      expect(engine.calls.last, 'release');
    });
  });

  group('the player\'s rules', () {
    test('a lapsed URL is asked for once, and plays on where it was',
        () async {
      var asked = 0;
      engine.refuse.add('https://x.test/old.mp3');
      await np.start(
          NowPlayingItem(
            kind: NowPlayingKind.letter,
            id: 'nl-1',
            url: 'https://x.test/old.mp3',
            title: 'On braising',
            refresh: () async {
              asked++;
              return 'https://x.test/fresh.mp3';
            },
          ),
          at: 30);
      expect(asked, 1);
      expect(engine.loaded, ['https://x.test/old.mp3', 'https://x.test/fresh.mp3']);
      expect(engine.seeks.last, const Duration(seconds: 12),
          reason: 'where it was, within the fresh source\'s length');
      expect(engine.playing, isTrue);
      expect(np.error, isNull);
      expect(np.item?.url, 'https://x.test/fresh.mp3');
    });

    test('a second failure is the sentence, after one re-ask', () async {
      var asked = 0;
      engine.refuse.addAll(['https://x.test/a.mp3', 'https://x.test/b.mp3']);
      await np.start(NowPlayingItem(
        kind: NowPlayingKind.source,
        id: 'd1',
        url: 'https://x.test/a.mp3',
        title: 'A source',
        refresh: () async {
          asked++;
          return 'https://x.test/b.mp3';
        },
      ));
      expect(asked, 1);
      expect(np.error, listenLoadFailed);
      expect(np.playing, isFalse);
    });

    test('one failure reported twice is one failure: it plays on, and says '
        'nothing', () async {
      engine.length = const Duration(seconds: 120);
      final fresh = Completer<String?>();
      await np.start(NowPlayingItem(
        kind: NowPlayingKind.source,
        id: 'd1',
        url: 'https://x.test/a.mp3',
        title: 'A source',
        refresh: () => fresh.future,
      ));
      engine.tick(const Duration(seconds: 40));
      engine.fail();
      engine.fail();
      await _turn();
      expect(np.error, isNull, reason: 'the fresh link is still on its way');
      fresh.complete('https://x.test/b.mp3');
      await _turn();
      expect(engine.playing, isTrue);
      expect(np.error, isNull);
    });

    test('a load that works takes the last failure\'s sentence with it',
        () async {
      engine.refuse.add('https://x.test/a.mp3');
      final fresh = Completer<String?>();
      final started = np.start(NowPlayingItem(
        kind: NowPlayingKind.source,
        id: 'd1',
        url: 'https://x.test/a.mp3',
        title: 'A source',
        refresh: () => fresh.future,
      ));
      await _turn();
      // Play pressed again while the fresh link is on its way: that load is
      // refused as well, and then the link comes.
      await np.resume();
      expect(np.error, listenLoadFailed);
      fresh.complete('https://x.test/b.mp3');
      await started;
      expect(engine.playing, isTrue);
      expect(np.error, isNull);
    });

    test('moved while it loads: it starts where the reader moved it', () async {
      engine.length = const Duration(seconds: 120);
      final slow = engine.slow = Completer<void>();
      final started = np.start(_letterItem(), at: 10);
      await _turn();
      await np.seek(60);
      slow.complete();
      await started;
      expect(np.time, const Duration(seconds: 60));
      expect(engine.position, const Duration(seconds: 60));
      expect(engine.playing, isTrue);
    });

    test('paused while it loads: it does not start', () async {
      final slow = engine.slow = Completer<void>();
      final started = np.start(_letterItem());
      await _turn();
      await np.pause();
      slow.complete();
      await started;
      expect(engine.playing, isFalse);
      // Play still plays it.
      await np.resume();
      expect(engine.playing, isTrue);
    });

    test('a URL that lapses mid-play is asked for again at its position',
        () async {
      engine.length = const Duration(seconds: 120);
      await np.start(NowPlayingItem(
        kind: NowPlayingKind.source,
        id: 'd1',
        url: 'https://x.test/a.mp3',
        title: 'A source',
        refresh: () async => 'https://x.test/b.mp3',
      ));
      engine.tick(const Duration(seconds: 50));
      engine.fail();
      await pumpEventQueue();
      expect(engine.loaded.last, 'https://x.test/b.mp3');
      expect(engine.seeks.last, const Duration(seconds: 50));
      expect(engine.playing, isTrue);
    });

    // F-219's device run: the lock screen's seek to 5 s, then +15 s — and the
    // engine's report for the FIRST seek landed after the second, leaving
    // the paused player at 5 s while the audio sat at 20 s.
    test('a late report from an earlier seek never undoes a newer one',
        () async {
      engine.length = const Duration(seconds: 90);
      await np.start(_letterItem());
      await np.pause();
      engine.echoSeeks = false;
      await np.seek(5);
      await np.skip(15);
      expect(np.time, const Duration(seconds: 20));
      engine.tick(const Duration(seconds: 5));
      expect(np.time, const Duration(seconds: 20),
          reason: 'the first seek\'s report, arriving late');
      expect(system.position, const Duration(seconds: 20));
      await np.skip(-15);
      expect(np.time, const Duration(seconds: 5),
          reason: '−15 s counts from where the audio is');
      // The engine there: its reports are taken again.
      engine.tick(const Duration(milliseconds: 5200));
      expect(np.time, const Duration(milliseconds: 5200));
      engine.tick(const Duration(seconds: 7));
      expect(np.time, const Duration(seconds: 7));
    });

    test('a seek the engine never makes does not freeze the clock', () async {
      engine.length = const Duration(seconds: 90);
      await np.start(_letterItem());
      engine.echoSeeks = false;
      await np.seek(60);
      for (var i = 0; i < 4; i++) {
        engine.tick(Duration(seconds: 2 + i));
        expect(np.time, const Duration(seconds: 60), reason: 'drop ${i + 1}');
      }
      engine.tick(const Duration(seconds: 6));
      expect(np.time, const Duration(seconds: 6),
          reason: 'after four, the engine is believed');
    });

    test('the end is not a close: Play starts it again from the beginning',
        () async {
      await np.start(_letterItem());
      engine.complete();
      expect(np.item, isNotNull);
      expect(np.playing, isFalse);
      expect(np.time, const Duration(seconds: 12));
      expect(system.ended, isTrue);
      await np.toggle();
      expect(engine.seeks.last, Duration.zero);
      expect(engine.playing, isTrue);
      expect(engine.loaded.length, 1, reason: 'no URL asked for again');
    });

    test('the rate is the reader\'s Speed, on every load and every change',
        () async {
      await ReaderPrefs.set(const ReaderPrefs(rate: 1.5));
      await np.start(_letterItem());
      expect(engine.rates.last, 1.5);
      await ReaderPrefs.set(const ReaderPrefs(rate: 2));
      expect(engine.rates.last, 2);
      expect(system.rate, 2);
    });

    test('the bar\'s title leaves an intent the screen it opens takes once',
        () async {
      await np.start(_letterItem());
      var told = 0;
      np.openIntents.addListener(() => told++);
      np.markOpenIntent();
      expect(told, 1);
      expect(np.takeOpenIntent('doc:'), isNull);
      expect(np.takeOpenIntent('letter:'), 'nl-1');
      expect(np.takeOpenIntent('letter:'), isNull);
    });
  });
}
