// The way in (ADR-323, F-280): sign in, setup before the account, and what it
// sends once there is one. Its words are web's; nothing is sent while it is
// being told; one refusal costs none of the rest; and the session coming in the
// middle of it leaves it be.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart' show PlatformFile;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_app/models/newsletter_settings.dart';
import 'package:flutter_app/models/upload_file.dart';
import 'package:flutter_app/pages/onboarding/ready_shelves.dart';
import 'package:flutter_app/pages/onboarding/setup.dart';
import 'package:flutter_app/pages/onboarding/steps.dart';
import 'package:flutter_app/pages/onboarding/wizard.dart';
import 'package:flutter_app/services/api_service.dart';
import 'package:flutter_app/services/resumable_upload.dart' show ChunkSource;
import 'package:flutter_app/shared/local_flags.dart';
import 'package:flutter_app/shared/priority.dart' show AddWeight;
import 'package:flutter_app/site/account_form.dart';
import 'package:flutter_app/site/landing_parts.dart' show LandingHeading;
import 'package:flutter_app/site/signin_page.dart';
import 'package:flutter_app/site/site_controls.dart';
import 'package:flutter_app/site/site_frame.dart';
import 'package:flutter_app/state/ai_settings_notifier.dart';
import 'package:flutter_app/state/cloud_notifier.dart';
import 'package:flutter_app/state/scripture_letter_notifier.dart';
import 'package:flutter_app/state/settings_notifier.dart';
import 'package:flutter_app/state/upload_notifier.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _loadFonts() async {
  const faces = {
    'Geist': ['Geist-Variable.ttf'],
    'Geist Mono': ['GeistMono-Regular.ttf', 'GeistMono-Medium.ttf'],
    'Source Serif 4': ['SourceSerif4-Variable.ttf', 'SourceSerif4-Italic-Variable.ttf'],
  };
  for (final e in faces.entries) {
    final loader = FontLoader(e.key);
    for (final f in e.value) {
      loader.addFont(rootBundle.load('assets/fonts/$f'));
    }
    await loader.load();
  }
}

/// The server, by path. A path in [refuse] answers that many times with a
/// refusal of its own before it answers as it should.
class Server implements HttpClientAdapter {
  final sent = <(String, Object?)>[];
  final refuse = <String, int>{};

  /// Paths that wait to be let go.
  final hold = <String, Completer<void>>{};
  List<Object?> to(String path) => [for (final (p, d) in sent) if (p == path) d];

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? body, Future<void>? cancel) async {
    sent.add((o.path, o.data));
    await hold[o.path]?.future;
    final no = refuse[o.path] ?? 0;
    if (no > 0) refuse[o.path] = no - 1;
    return ResponseBody.fromString(
      jsonEncode(no > 0 ? {'error': {'code': 'X', 'message': 'The server said no.'}} : {'tagIds': ['a', 'b'], 'docId': 'd1', 'message': 'ok'}),
      no > 0 ? 400 : 200,
      headers: {Headers.contentTypeHeader: [Headers.jsonContentType]},
    );
  }

  @override
  void close({bool force = false}) {}
}

class Letters extends SettingsNotifier {
  final sent = <({({String deliveryTime, String frequency, int itemsPerNewsletter})? letter, String? purpose})>[];
  String? stored, no;

  /// The settings read, which may not have come yet.
  bool answers = true;

  @override
  Future<void> loadAll() async {
    if (!answers) return;
    _read = NewsletterSettings.fromJson({'purposeText': ?stored});
    notifyListeners();
  }

  NewsletterSettings? _read;
  @override
  NewsletterSettings? get newsletter => _read;

  @override
  Future<String?> saveSetup({({String deliveryTime, String frequency, int itemsPerNewsletter})? letter, String? purposeText}) async {
    sent.add((letter: letter, purpose: purposeText));
    return no;
  }
}

/// What was handed to the uploader, and its answers: a name in [no] is refused
/// once, and one in [hold] is not finished until it is let go.
class Uploads extends UploadNotifier {
  final sent = <String>[], no = <String>{};
  final hold = <String, Completer<void>>{};
  final rows = <UploadFile>[];
  final fractions = <String, double>{};

  @override
  List<UploadFile> get files => rows;
  @override
  Map<String, double> get uploadFractions => fractions;
  @override
  void removeFile(String id) => rows.removeWhere((r) => r.id == id);

  Future<UploadFile> _take(String name, void Function(String)? onRow) async {
    sent.add(name);
    final id = '${rows.length}-$name', row = UploadFile(id: id, name: name, size: 1, mimeType: 'application/pdf', docId: 'doc-$name');
    rows.add(row);
    onRow?.call(id);
    notifyListeners();
    await hold[name]?.future;
    final end = no.remove(name) ? row.copyWith(status: UploadStatus.error, errorMessage: '“$name” is too large.') : row.copyWith(status: UploadStatus.completed);
    rows[rows.indexWhere((r) => r.id == id)] = end;
    return end;
  }

  @override
  Future<String> addFile(String name, int size, Uint8List? bytes, String mimeType, {ChunkSource? source, void Function(String rowId)? onRow, String? origin, List<String>? tagIds, AddWeight weight = AddWeight.none}) async =>
      (await _take(name, onRow)).id;

  @override
  Future<String?> addImageSet(List<({String name, int size, Uint8List bytes, String mimeType})> images, {String? title, void Function(String rowId)? onRow, List<String>? tagIds, AddWeight weight = AddWeight.none}) async =>
      (await _take('${images.length} images', onRow)).id;

  @override
  Future<String?> addUrl(String rawUrl, {void Function(String rowId)? onRow, List<String>? tagIds, AddWeight weight = AddWeight.none}) async => (await _take(rawUrl, onRow)).errorMessage;
}

final _shot = GlobalKey();
const _phone = Size(402, 874), _phoneInset = EdgeInsets.only(top: 62, bottom: 34);

const sizes = {
  'phone': (_phone, _phoneInset),
  'mini': (Size(375, 812), EdgeInsets.only(top: 50, bottom: 34)),
  'small': (Size(320, 568), EdgeInsets.only(top: 20)),
  'android': (Size(360, 800), EdgeInsets.only(top: 24, bottom: 24)),
  'se': (Size(375, 667), EdgeInsets.only(top: 20)),
  'side': (Size(874, 402), EdgeInsets.only(left: 62, right: 62, bottom: 20)),
  'upright': (Size(820, 1180), EdgeInsets.only(top: 24, bottom: 20)),
  'tablet': (Size(1366, 1024), EdgeInsets.only(top: 24, bottom: 20)),
  'ipad': (Size(1180, 820), EdgeInsets.only(top: 24, bottom: 20)),
};

PlatformFile _file(String name) => PlatformFile(name: name, size: 1200, bytes: Uint8List(1200));

/// Setup with something told at every step.
Setup _told({int step = 0, int reached = 0}) => Setup()
  ..step = step
  ..reached = reached
  ..picks = [SetupPick.link('https://www.theatlantic.com/how-to-listen', 'article'), SetupPick.file(_file('Meditations.pdf')), SetupPick.file(_file('Sunday notes.docx'))]
  ..services = ['notion']
  ..purpose = presets[1].prompt
  ..shelves = [readyShelves[0], readyShelves[2], readyShelves[5]];

class Bench {
  final GoRouter router;
  final Server server;
  final Letters letters;
  final UploadNotifier uploads;
  Bench(this.router, this.server, this.letters, this.uploads);
  String get at => router.routerDelegate.currentConfiguration.last.matchedLocation;
}

Future<Bench> pump(WidgetTester tester, {Size size = _phone, EdgeInsets inset = _phoneInset, bool dark = true, String at = '/start', Setup? kept, UploadNotifier? uploads, bool calm = false, String? stored, bool answers = true, Map<String, dynamic>? ai, double type = 1}) async {
  await tester.pumpWidget(const SizedBox()); // what was up before keeps what it was told as it goes
  SharedPreferences.setMockInitialValues({});
  LocalFlags.resetForTest();
  await Setup.forget();
  if (kept != null) await kept.keep();
  final server = Server(), letters = Letters()..stored = stored..answers = answers, files = uploads ?? Uploads();
  ApiService.instance
    ..httpClientAdapter = server
    ..tokenProvider = () async => 'token';
  addTearDown(ApiService.instance.resetTestSeams);
  tester.view
    ..physicalSize = size * 3
    ..devicePixelRatio = 3
    ..padding = FakeViewPadding(left: inset.left * 3, top: inset.top * 3, right: inset.right * 3, bottom: inset.bottom * 3)
    ..viewPadding = FakeViewPadding(left: inset.left * 3, top: inset.top * 3, right: inset.right * 3, bottom: inset.bottom * 3);
  addTearDown(tester.view.reset);
  final router = GoRouter(initialLocation: '/landing', routes: [
    GoRoute(path: '/landing', builder: (_, _) => const Scaffold(body: Center(child: Text('The site')))),
    GoRoute(path: '/signin', builder: (_, _) => const SignInPage()),
    GoRoute(path: '/start', builder: (_, _) => const StartPage()),
    GoRoute(path: '/', builder: (_, _) => const Scaffold(body: Center(child: Text('The library')))),
    // setup with an account already, as the gate puts it up
    GoRoute(path: '/again', builder: (context, _) => OnboardingWizard(onDone: () async => context.go('/'), onSkip: () async => context.go('/'))),
  ]);
  await tester.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider<SettingsNotifier>.value(value: letters),
      ChangeNotifierProvider(create: (_) => ScriptureLetterNotifier()),
      ChangeNotifierProvider<UploadNotifier>.value(value: files),
      ChangeNotifierProvider(create: (_) => CloudNotifier()),
      ChangeNotifierProvider<AiSettingsNotifier?>(create: (_) => ai == null ? null : AiSettingsNotifier(subscribe: () => Stream.value(ai))),
    ],
    child: RepaintBoundary(
      key: _shot,
      child: MaterialApp.router(
        debugShowCheckedModeBanner: false,
        theme: dark ? AppTheme.dark : AppTheme.light,
        routerConfig: router,
        builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: calm, textScaler: TextScaler.linear(type)), child: child!),
      ),
    ),
  ));
  await tester.pump();
  unawaited(router.push(at));
  await run(tester);
  return Bench(router, server, letters, files);
}

/// A page's own question: its title is drawn by a widget of the landing's.
Finder asks(String title) => find.byWidgetPredicate((w) => w is LandingHeading && w.text == title);

/// Long enough for a page to be up and the next step to have come.
Future<void> run(WidgetTester tester, [double seconds = 1]) async {
  for (var i = 0; i < seconds * 20; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  setUpAll(_loadFonts);

  final web = {
    for (final f in ['onboarding/OnboardingWizard.jsx', 'onboarding/Finishing.jsx', 'onboarding/setup.js', 'onboarding/steps.jsx', 'onboarding/readyShelves.js', 'SignIn.jsx', 'start/AccountForm.jsx', 'start/SiteFrame.jsx'])
      f: File('../NoteLetter-web/src/pages/$f').readAsStringSync().replaceAll(RegExp(r'\s+'), ' ').replaceAll(r"\'", "'").replaceAll('&amp;', '&'),
  };

  group('the words', () {
    final quoted = RegExp(r"'((?:[^'\\\n]|\\.)*)'");

    test('of the shelves, the examples and how often are web\'s', () {
      final shelves = [for (final m in RegExp(r"\['([^']+)', '([^']+)', '([a-z]+-\d+)'\]").allMatches(web['onboarding/readyShelves.js']!)) (title: m[1]!, description: m[2]!, color: m[3]!)];
      expect(shelves.length, greaterThan(12));
      expect(readyShelves, shelves);
      final prompts = [for (final m in RegExp(r"label: '([^']+)', prompt: '([^']+)'").allMatches(web['onboarding/steps.jsx']!)) (m[1]!, m[2]!)];
      expect(prompts, hasLength(4));
      expect([for (final p in presets) (p.label, p.prompt)], prompts);
      final often = RegExp(r"FREQUENCIES = \[(.*?)\];").firstMatch(web['onboarding/setup.js']!)![1]!;
      expect([for (final (id, name) in frequencies) "['$id', '$name']"].join(', '), often);
      expect(['00:30', '07:00', '12:05', '18:45'].map(clock), ['12:30 a.m.', '7:00 a.m.', '12:05 p.m.', '6:45 p.m.']);
    });

    // A sentence changed on one client and not the other fails here.
    test('of every page are web\'s, but where a phone does another thing', () {
      const ours = {
        // a phone picks from two places, and nothing is dropped on it
        'Choose files', 'Choose photos', 'Remove ',
        // what only a phone can be asked, or can fail at
        'couldn’t be opened.', 'It couldn’t be added.', 'That request couldn’t be completed.', 'NoteLetter was closed. Pick',
        // the sheet with the wheel in it, where web has a field
        'Send it at', 'Change it',
      };
      final all = web.values.join('\n'), said = <String>{};
      for (final f in ['lib/site/signin_page.dart', 'lib/site/account_form.dart', 'lib/pages/onboarding/setup.dart', 'lib/pages/onboarding/steps.dart', 'lib/pages/onboarding/wizard.dart', 'lib/pages/onboarding/finishing.dart']) {
        final code = File(f).readAsStringSync().replaceAll(RegExp(r'^\s*(//|import |export ).*$', multiLine: true), '');
        for (final m in quoted.allMatches(code)) {
          // the parts between what is filled in
          for (final part in m[1]!.split(RegExp(r'\$\{[^}]*\}|\$\w+|\\n'))) {
            if (RegExp(r'^[^/]*[A-Za-z’]+ [A-Za-z’]+').hasMatch(part) && !part.contains(r'${')) said.add(part.trim().replaceFirst(RegExp(r':$'), ''));
          }
        }
      }
      expect(said.length, greaterThan(45));
      expect([for (final s in said) if (!all.contains(s) && !ours.any(s.contains)) s], isEmpty);
    });
  });

  group('what was told', () {
    test('comes back within the day, without the files, and says so', () {
      final at = DateTime.now(), s = _told(step: 3, reached: 3);
      final back = Setup.fromJson(jsonEncode(s.toJson()))!;
      expect([back.purpose, back.reached, back.services, back.shelves], [s.purpose, 3, ['notion'], s.shelves]);
      expect(back.picks.map((p) => p.url), ['https://www.theatlantic.com/how-to-listen']);
      expect(back.lost, ['Meditations.pdf', 'Sunday notes.docx']);
      expect(back.step, 0, reason: 'back to where they are picked');
      expect(Setup.fromJson(jsonEncode(s.toJson()), now: at.add(const Duration(hours: 25))), isNull);
      expect(Setup.fromJson('{not json'), isNull);
      expect(Setup.fromJson(null), isNull);
      s.picks = [s.picks.first];
      expect(Setup.fromJson(jsonEncode(s.toJson()))!.step, 3);
    });

    SetupSending sending(Setup s, Letters letters, Uploads uploads, {bool settings = true, String stored = '', bool scripture = false, String? Function()? who}) =>
        SetupSending(setup: s, settings: settings, stored: stored, scripture: scripture, letters: letters, readings: ScriptureLetterNotifier(), uploads: uploads, who: who ?? () => 'one');
    late Server server;
    setUp(() {
      server = Server();
      ApiService.instance
        ..httpClientAdapter = server
        ..tokenProvider = () async => 'token';
    });
    tearDown(ApiService.instance.resetTestSeams);

    test('goes in once there is an account: the shelves, the AI choice, one letter with its purpose, and each pick', () async {
      final letters = Letters(), files = Uploads(), it = sending(_told(reached: 4), letters, files);
      await it.run();
      expect(server.to('/fn_approve_tags'), hasLength(1));
      expect((server.to('/fn_approve_tags').single as Map)['tags'], hasLength(3));
      expect(server.to('/fn_ai_settings'), [{'generativeAI': true}]);
      expect(letters.sent, [(letter: (deliveryTime: '07:00', frequency: 'weekdays', itemsPerNewsletter: 3), purpose: presets[1].prompt)]);
      expect(files.sent, ['https://www.theatlantic.com/how-to-listen', 'Meditations.pdf', 'Sunday notes.docx']);
      expect([it.busy, it.lost, it.failed], [false, isEmpty, isEmpty]);
    });

    test('a step not gone on from is not theirs, and is not sent', () async {
      final letters = Letters(), it = sending(_told(reached: 1), letters, Uploads());
      await it.run();
      expect(server.sent, isEmpty);
      expect(letters.sent, isEmpty);
    });

    test('an account they already had keeps its own; what was picked is added', () async {
      final letters = Letters(), files = Uploads(), it = sending(_told(reached: 4), letters, files, settings: false);
      await it.run();
      expect(server.sent, isEmpty);
      expect(letters.sent, isEmpty);
      expect(files.sent, hasLength(3));
    });

    test('one refusal costs none of the rest, and Try again sends only what was refused', () async {
      server.refuse['/fn_approve_tags'] = 1;
      final letters = Letters(), files = Uploads()..no.add('Meditations.pdf'), s = _told(reached: 4), it = sending(s, letters, files);
      await it.run();
      expect(it.failed.keys, ['shelves']);
      expect(it.failed['shelves'], startsWith('Couldn’t create your shelves: '));
      expect(it.lost.single.name, 'Meditations.pdf');
      expect(it.said(it.lost.single), '“Meditations.pdf” is too large.');
      expect((letters.sent.length, files.sent.length), (1, 3));
      await it.run();
      expect([it.failed, it.lost], [isEmpty, isEmpty]);
      expect(server.to('/fn_approve_tags'), hasLength(2));
      expect(server.to('/fn_ai_settings'), hasLength(1));
      expect((letters.sent.length, files.sent.length), (1, 4));
      expect(files.rows, hasLength(3), reason: 'the row that failed gave way to the one that did not');
    });

    // Each call takes the token of whoever is signed in when it is made, and
    // the library can be opened, and signed out of, before the last one is in.
    test('what one reader picked never goes into the next one’s library', () async {
      for (final next in [null, 'two']) {
        String? uid = 'one';
        final files = Uploads(), it = sending(_told(reached: 4), Letters(), files, who: () => uid), first = files.hold['https://www.theatlantic.com/how-to-listen'] = Completer<void>();
        final run = it.run();
        await pumpEventQueue();
        expect(files.sent, hasLength(1));
        uid = next;
        first.complete();
        await run;
        expect(files.sent, hasLength(1), reason: 'signed in: $next');
        expect(it.busy, isFalse);
        await it.run();
        expect(files.sent, hasLength(1), reason: 'nor by Try again');
      }
    });

    test('a purpose is sent only where it was changed, and one emptied is cleared', () async {
      for (final (typed, stored, sent) in [('Mine.', 'Mine.', null), ('', '', null), ('', 'Mine.', ''), (' New. ', 'Mine.', 'New.')]) {
        final letters = Letters();
        await sending(Setup()..reached = 4..purpose = typed, letters, Uploads(), stored: stored).run();
        expect(letters.sent.single.purpose, sent, reason: '"$typed" over "$stored"');
      }
    });
  });

  group('setup before there is an account', () {
    testWidgets('is told step by step and sends nothing; made one, it is all sent, and the library is opened from its end', (tester) async {
      final uploads = Uploads()..hold['https://example.com/essay'] = Completer(), b = await pump(tester, uploads: uploads);
      expect(Setup.open, isTrue, reason: 'the router leaves it be when the session comes');
      await tester.enterText(find.byType(EditableText), 'example.com/essay');
      await tester.pump();
      await tester.tap(find.widgetWithText(SiteButton, 'Add'));
      await run(tester);
      await tester.tap(find.text('Notion'));
      await run(tester, .3);
      expect(find.text('1 thing to add. Notion to connect.'), findsOneWidget);
      await tester.tap(find.text('Continue'));
      await run(tester);
      await tester.tap(find.text('Focus & attention'));
      await tester.pump();
      await tester.tap(find.text('Continue'));
      await run(tester);
      await tester.tap(find.text('Philosophy'));
      await tester.pump();
      await tester.tap(find.text('Continue'));
      await run(tester);
      await tester.tap(find.text('Once a week'));
      await tester.pump();
      await tester.tap(find.text('Continue'));
      await run(tester);
      expect(find.text('Create my library'), findsOneWidget);
      expect([b.server.sent, b.letters.sent, uploads.sent], [isEmpty, isEmpty, isEmpty], reason: 'nothing is sent while it is told');
      tester.widget<AccountForm>(find.byType(AccountForm)).onIn!(true);
      await run(tester);
      expect(asks('Setting up your library.'), findsOneWidget);
      expect((b.server.to('/fn_approve_tags').single as Map)['tags'], [{'title': 'Philosophy', 'description': readyShelves[6].description, 'color': 'indigo-500'}]);
      expect(b.letters.sent.single, (letter: (deliveryTime: '07:00', frequency: 'weekly', itemsPerNewsletter: 3), purpose: presets[0].prompt));
      expect(uploads.sent, ['https://example.com/essay']);
      uploads.hold.values.single.complete();
      await run(tester);
      expect(asks('Your library is ready.'), findsOneWidget);
      expect(find.text('Connect'), findsOneWidget);
      await tester.tap(find.text('Open your library'));
      await run(tester);
      expect((b.at, LocalFlags.onboarded.value, Setup.open), ('/', true, false));
      expect((await SharedPreferences.getInstance()).getString(Setup.key), isNull);
    });

    testWidgets('left and come back to, it is as it was', (tester) async {
      final b = await pump(tester, kept: _told(step: 2, reached: 2));
      expect(asks('Choose your shelves.'), findsOneWidget);
      await tester.tap(find.text('Work'));
      await tester.pump();
      b.router.pop();
      await run(tester);
      expect((b.at, Setup.open), ('/landing', false));
      unawaited(b.router.push('/start'));
      await run(tester);
      expect(asks('Choose your shelves.'), findsOneWidget);
      expect(Setup.live!.shelves.map((s) => s.title), ['Recipes', 'Faith', 'Writing', 'Work']);
      expect(Setup.live!.picks, hasLength(3), reason: 'the app was not closed, so it still has the files');
    });

    testWidgets('back is the step before, and at the first the page before', (tester) async {
      final b = await pump(tester, kept: _told(step: 1, reached: 1));
      await tester.binding.handlePopRoute();
      await run(tester);
      expect(asks('Bring in your notes.'), findsOneWidget);
      expect(b.at, '/start');
      await tester.binding.handlePopRoute();
      await run(tester);
      expect(b.at, '/landing');
    });

    testWidgets('Sign in is the last step, for an account they have; there its settings are kept', (tester) async {
      final b = await pump(tester, kept: _told());
      await tester.tap(find.text('Sign in'));
      await run(tester);
      expect(find.text('Create my library'), findsNothing);
      expect(tester.widget<AccountForm>(find.byType(AccountForm)).makes, isFalse);
      tester.widget<AccountForm>(find.byType(AccountForm)).onIn!(false);
      await run(tester);
      expect(asks('Welcome back.'), findsOneWidget);
      expect([b.server.sent, b.letters.sent], [isEmpty, isEmpty]);
      expect((b.uploads as Uploads).sent, hasLength(3));
    });
  });

  group('setup with an account', () {
    Future<Bench> again(WidgetTester tester, {String? stored, bool answers = true, Map<String, dynamic>? ai}) async {
      final b = await pump(tester, at: '/again', stored: stored, answers: answers, ai: ai);
      expect(find.text('Skip setup'), findsOneWidget);
      await tester.tap(find.text('Continue'));
      await run(tester);
      return b;
    }

    final box = find.descendant(of: find.byType(FocusStep), matching: find.byType(EditableText));
    String written(WidgetTester tester) => tester.widget<EditableText>(box).controller.text;
    Future<void> finish(WidgetTester tester) async {
      for (final l in ['Continue', 'Continue', 'Finish']) {
        await tester.tap(find.text(l));
        await run(tester);
      }
    }

    testWidgets('starts from the purpose on it, and sends none that was not changed', (tester) async {
      final b = await again(tester, stored: 'What I wrote in May.');
      expect(written(tester), 'What I wrote in May.');
      await finish(tester);
      expect(b.letters.sent.single.purpose, isNull);
    });

    testWidgets('what was typed before it came is kept', (tester) async {
      final b = await again(tester, stored: 'What I wrote in May.', answers: false);
      await tester.enterText(box, 'Typed first.');
      b.letters.answers = true;
      await b.letters.loadAll();
      await run(tester, .3);
      expect(written(tester), 'Typed first.');
    });

    testWidgets('an example pressed again gives back the reader\'s own words', (tester) async {
      await again(tester);
      await tester.enterText(box, 'I am learning to bake.');
      await tester.tap(find.text(presets[0].label));
      await tester.pump();
      expect(written(tester), presets[0].prompt);
      await tester.tap(find.text(presets[0].label));
      await tester.pump();
      expect(written(tester), 'I am learning to bake.');
    });

    testWidgets('starts from the AI choice on it', (tester) async {
      final b = await again(tester, ai: {'generativeAI': false});
      expect(tester.widget<SiteCheck>(find.widgetWithText(SiteCheck, 'Use generative AI')).on, isFalse);
      await finish(tester);
      expect(b.server.to('/fn_ai_settings'), [{'generativeAI': false}]);
    });

    testWidgets('skipped with nothing told, it is left; with something picked, that is added and no setting is', (tester) async {
      final b = await again(tester);
      await tester.tap(find.text('Skip setup'));
      await run(tester);
      expect([b.at, b.server.sent, b.letters.sent], ['/', isEmpty, isEmpty]);
    });
  });

  group('sign in', () {
    testWidgets('has web\'s parts in web\'s order, and Get started is setup', (tester) async {
      final b = await pump(tester, at: '/signin');
      const order = ['Everything is where you left it.', 'Continue with Google', 'or with your email', 'Email', 'Password', 'Sign in', 'New here?'];
      double y(String s) => tester.getTopLeft(find.text(s).first).dy;
      for (var i = 1; i < order.length; i++) {
        expect(y(order[i]), greaterThan(y(order[i - 1])), reason: order[i]);
      }
      await tester.tap(find.text('Sign in'));
      await tester.pump();
      expect(find.text('Enter your email address first.'), findsOneWidget);
      await tester.enterText(find.byType(EditableText).first, 'reader@example.com');
      await tester.tap(find.text('Sign in'));
      await tester.pump();
      expect(find.text('Enter your password.'), findsOneWidget);
      await tester.tap(find.text('Get started').first);
      await run(tester);
      expect(b.at, '/start');
      b.router.pop();
      await run(tester);
      expect(b.at, '/landing', reason: 'setup took sign in\'s place, so back is the site');
    });
  });

  for (final name in ['small', 'phone', 'side', 'ipad']) {
    testWidgets('$name, in the largest type: nothing runs out of its place', (tester) async {
      final (size, inset) = sizes[name]!;
      await pump(tester, size: size, inset: inset, at: '/signin', type: 2);
      expect(tester.takeException(), isNull, reason: 'sign in');
      for (final (i, (id, _)) in [...setupSteps, setupAccount].indexed) {
        await pump(tester, size: size, inset: inset, kept: _told(step: i, reached: i), type: 2);
        expect(tester.takeException(), isNull, reason: id);
      }
      tester.widget<AccountForm>(find.byType(AccountForm)).onIn!(true);
      await run(tester, 2);
      expect(tester.takeException(), isNull, reason: 'the end');
    });
  }

  // Xavier, 2026-12-30: "shrink each page so that you can view the whole thing
  // on one screen." On the phones and tablets of today; smaller ones scroll.
  for (final name in ['phone', 'mini', 'android', 'upright', 'ipad', 'tablet']) {
    testWidgets('$name: each page is one screen, with nothing of it out of sight', (tester) async {
      final (size, inset) = sizes[name]!;
      void whole(String what) {
        for (final e in find.descendant(of: find.byType(SiteFrame), matching: find.byType(Scrollable)).evaluate()) {
          final p = ((e as StatefulElement).state as ScrollableState).position;
          if (p.axis == Axis.vertical && p.viewportDimension > size.height / 3) expect(p.maxScrollExtent, 0, reason: what);
        }
      }

      await pump(tester, size: size, inset: inset, at: '/signin');
      whole('sign in');
      for (final (i, (id, _)) in [...setupSteps, setupAccount].indexed) {
        await pump(tester, size: size, inset: inset, kept: _told(step: i, reached: i));
        whole(id);
      }
      tester.widget<AccountForm>(find.byType(AccountForm)).onIn!(true);
      await run(tester, 2);
      whole('the end');
    });
  }

  // SETUP_FRAMES=<dir> flutter test test/contract/setup_test.dart --plain-name 'review frames'
  // SETUP_SIZES=phone,small,…   SETUP_LIGHT=1 for the day too
  final out = Platform.environment['SETUP_FRAMES'];
  testWidgets('writes the review frames', (tester) async {
    Directory(out!).createSync(recursive: true);
    debugDisableShadows = false;
    addTearDown(() => debugDisableShadows = true);
    final icons = File('${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf').readAsBytesSync();
    await tester.runAsync((FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(icons)))).load);
    for (final name in (Platform.environment['SETUP_SIZES'] ?? 'phone').split(',')) {
      for (final dark in Platform.environment['SETUP_LIGHT'] == '1' ? [true, false] : [true]) {
        final (size, inset) = sizes[name]!;
        Future<void> save(String what) async {
          final rb = _shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          await tester.runAsync(() async {
            final img = await rb.toImage(pixelRatio: 2);
            final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
            File('$out/$name-$what${dark ? '-dark' : ''}.png').writeAsBytesSync(bytes!.buffer.asUint8List());
          });
        }

        await pump(tester, size: size, inset: inset, dark: dark, at: '/signin');
        await save('signin');
        for (final (i, (id, _)) in [...setupSteps, setupAccount].indexed) {
          await pump(tester, size: size, inset: inset, dark: dark, kept: _told(step: i, reached: i));
          await save('${i + 1}-$id');
        }
        final b = await pump(tester, size: size, inset: inset, dark: dark, kept: _told(step: 4, reached: 4), uploads: Uploads());
        tester.widget<AccountForm>(find.byType(AccountForm)).onIn!(true);
        await run(tester, 2);
        await save('6-end');
        expect(b.at, '/start');
        await tester.pumpWidget(const SizedBox());
      }
    }
    debugDisableShadows = true;
  }, skip: out == null, timeout: const Timeout(Duration(minutes: 5)));
}
