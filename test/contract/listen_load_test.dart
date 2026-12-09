import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:visibility_detector/visibility_detector.dart';

import 'package:flutter_app/models/document.dart';
import 'package:flutter_app/pages/reader/listen_panel.dart';
import 'package:flutter_app/pages/reader/reader_prefs.dart';
import 'package:flutter_app/services/api_service.dart';
import 'package:flutter_app/theme/app_theme.dart';

import '../kit/now_playing_fake.dart';

/// Answers each endpoint as the test says, after [gate], and keeps what was
/// asked.
class _Api implements HttpClientAdapter {
  _Api(this.answers, {this.gate});
  final Map<String, (int, Object)> answers;
  final Future<void>? gate;
  final sent = <String>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    final name = options.path.split('/').last;
    sent.add(name);
    if (gate != null) await gate;
    final (status, body) = answers[name] ?? (500, {'error': 'unreachable'});
    return ResponseBody.fromString(jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType]
    });
  }

  @override
  void close({bool force = false}) {}
}

/// The Listen panel's narration and recordings (TODO D, 2026-09-22; F-184;
/// F-199; 5.102.0, ADR-295, F-219).
///
/// Two defects, one panel, before 5.102.0. The model never read `audio_url`,
/// so a narration that already existed was never loaded and the reader was
/// offered "Generate audio" — a paid call — over audio web and iOS play. And
/// `setSourceUrl` ran unawaited, so a URL that could not be loaded drew 0:00
/// and nothing else.
///
/// Since 5.102.0 the panel is a VIEW of the app's player (component-kit §45):
/// it waits on Play, a URL to be signed is asked for at the press and never
/// before (reader.md §The app's player), and a URL that will not load is asked
/// for again once before the sentence is said (§45 rule 2). The player's
/// engine is faked (`test/kit/now_playing_fake.dart`).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeEngine engine;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    // The card's visibility (§45) is reported at once, with no timer left.
    VisibilityDetectorController.instance.updateInterval = Duration.zero;
    ReaderPrefs.resetForTest();
    ApiService.instance.tokenProvider = () async => 'test-token';
    engine = FakeEngine(length: const Duration(seconds: 192));
    installFakePlayer(engine);
  });
  tearDown(() => ApiService.instance.resetTestSeams());

  Document doc(Map<String, dynamic> extra) => Document.fromJson('d1', {
        'title': 'A narrated source',
        'type': 'pdf',
        'status': 'complete',
        ...extra,
      });

  test('the model reads audio_url', () {
    expect(doc({'audio_url': 'https://x.test/n.mp3'}).audioUrl,
        'https://x.test/n.mp3');
    expect(doc({}).audioUrl, isNull);
  });

  Future<void> pump(WidgetTester tester, Document d) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: SingleChildScrollView(
          child: ListenPanel(docId: 'd1', doc: d, paras: const ['One line.']),
        ),
      ),
    ));
    await settle(tester);
  }

  Finder play() => find.byTooltip('Play');

  testWidgets('an existing narration waits on Play, not offered for '
      'generation; one that will not load is asked for once, then said',
      (tester) async {
    engine.refuse.add('https://x.test/dead.mp3');
    final api = _Api({'fn_generate_audio': (503, {'error': 'Busy'})});
    ApiService.instance.httpClientAdapter = api;
    await pump(tester, doc({'audio_url': 'https://x.test/dead.mp3'}));
    expect(find.text('Generate audio'), findsNothing);
    expect(find.text('No narration yet.'), findsNothing);
    expect(engine.loaded, isEmpty, reason: 'nothing loads until Play');
    expect(find.text('This recording could not be loaded.'), findsNothing);

    await tester.tap(play());
    await settle(tester);
    expect(engine.loaded, ['https://x.test/dead.mp3']);
    expect(api.sent, ['fn_generate_audio'],
        reason: 'the narration\'s endpoint, asked again once (§45 rule 2)');
    // …and a source that cannot be loaded says so in the player.
    expect(find.text('This recording could not be loaded.'), findsOneWidget);
  });

  testWidgets('with no narration, generation is still offered', (tester) async {
    await pump(tester, doc({}));
    expect(find.text('Generate audio'), findsOneWidget);
    expect(find.text('This recording could not be loaded.'), findsNothing);
  });

  // F-184 (reader.md §Listen: "never offer TTS for a document that has its own
  // audio"; web ListenPanel / docAudio.js). An uploaded recording (`audio`,
  // ADR-046) or video (`video`, ADR-049) has `source_audio_url` null BY
  // DESIGN; its URL is minted per request by fn_get_raw_document_url, and
  // since 5.102.0 read from its `audio_url` (`signed_url` answers a backend
  // that predates the key).
  for (final type in ['audio', 'video']) {
    for (final (key, label) in [
      ('audio_url', 'audio_url'),
      ('signed_url', 'a backend before audio_url'),
    ]) {
      testWidgets('an uploaded $type plays itself ($label) and is never '
          'offered narration', (tester) async {
        final release = Completer<void>();
        final api = _Api({
          'fn_get_raw_document_url': (200, {key: 'https://x.test/memo.m4a'}),
        }, gate: release.future);
        ApiService.instance.httpClientAdapter = api;
        await pump(tester, doc({'type': type}));
        expect(api.sent, isEmpty, reason: 'nothing signed by opening Listen');
        expect(find.text('Generate audio'), findsNothing);
        expect(find.text('No narration yet.'), findsNothing);

        await tester.tap(play());
        await settle(tester);
        expect(api.sent.single, 'fn_get_raw_document_url');
        expect(engine.loaded, isEmpty, reason: 'its URL is still out');
        release.complete();
        await settle(tester);
        expect(engine.loaded, ['https://x.test/memo.m4a'],
            reason: 'the recording itself is what plays');
        expect(engine.playing, isTrue);
        expect(find.text('Generate audio'), findsNothing);
      });
    }
  }

  // ADR-295: a short video whose reading kept its track plays it from
  // `audio_url` — never `signed_url`, which is no original of its own.
  testWidgets('a short video plays its kept track from audio_url',
      (tester) async {
    final api = _Api({
      'fn_get_raw_document_url': (200, {
        'signed_url': 'https://x.test/not-an-original.mp4',
        'audio_url': 'https://x.test/audio/sources/d1.mp3',
      }),
    });
    ApiService.instance.httpClientAdapter = api;
    await pump(tester,
        doc({'type': 'tiktok', 'source_audio_path': 'audio/sources/d1.mp3'}));
    expect(find.text('Generate audio'), findsNothing);
    await tester.tap(play());
    await settle(tester);
    expect(engine.loaded, ['https://x.test/audio/sources/d1.mp3']);
  });

  testWidgets('a recording whose URL does not come back says so, and still '
      'offers no narration', (tester) async {
    ApiService.instance.httpClientAdapter = _Api({
      'fn_get_raw_document_url': (200, {'signed_url': null, 'audio_url': null}),
    });
    await pump(tester, doc({'type': 'audio'}));
    await tester.tap(play());
    await settle(tester);
    expect(find.text('This recording could not be loaded.'), findsOneWidget);
    expect(find.text('Generate audio'), findsNothing);
    expect(engine.loaded, isEmpty);
  });

  // F-199 (web eca03fc; reader.md §Listen follow-along): the eyebrow and the
  // note say WHOSE audio it is — keyed to hasOwnAudio, never to
  // source_audio_url alone, which an uploaded recording carries as null by
  // design (web ListenPanel read "Listen · 3:12 narration" over "Hear the
  // source read aloud" for the reader's own recording, and F-184 mirrored it).
  group('whose audio it is', () {
    const recording = 'The recording itself, at your pace. The transcript '
        'follows along — tap any line to jump there.';
    const episode = 'The original episode, at your pace. The transcript '
        'follows along — tap any line to jump there.';
    const narration = 'Hear the source read aloud, at your pace. The '
        'transcript follows along — tap any line to jump there.';

    for (final type in ['audio', 'video']) {
      testWidgets('an uploaded $type: the recording itself, never narration',
          (tester) async {
        ApiService.instance.httpClientAdapter = _Api({
          'fn_get_raw_document_url': (200, {'audio_url': 'https://x.test/memo.m4a'}),
        });
        // Its stored length is the card's before Play (reader.md §The app's
        // player): nothing is signed to measure it.
        await pump(tester, doc({'type': type, 'duration_seconds': 192}));
        expect(find.text(recording), findsOneWidget);
        expect(find.text('LISTEN · 3:12'), findsOneWidget);
        expect(find.text(narration), findsNothing);

        await tester.tap(play());
        await settle(tester);
        expect(engine.loaded, ['https://x.test/memo.m4a']);
        expect(find.text('LISTEN · 3:12'), findsOneWidget);
        expect(find.textContaining('NARRATION'), findsNothing);
        expect(find.text(recording), findsOneWidget);
      });
    }

    testWidgets('a podcast: the original episode', (tester) async {
      engine.probes['https://x.test/ep.mp3'] = const Duration(seconds: 192);
      await pump(tester,
          doc({'type': 'podcast', 'source_audio_url': 'https://x.test/ep.mp3'}));
      expect(find.text('LISTEN · 3:12'), findsOneWidget);
      expect(find.text(episode), findsOneWidget);
    });

    testWidgets('a narrated source: narration, read aloud', (tester) async {
      engine.probes['https://x.test/n.mp3'] = const Duration(seconds: 192);
      await pump(tester, doc({'audio_url': 'https://x.test/n.mp3'}));
      expect(find.text('LISTEN · 3:12 NARRATION'), findsOneWidget);
      expect(find.text(narration), findsOneWidget);
    });
  });
}

/// Bounded pumps: the answers and the player's handshake are microtasks.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}
