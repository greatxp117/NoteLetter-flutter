// The purpose reminder (screens/letters.md §Your librarian, *The reminder*;
// Xavier, 2026-12-24: "build reminders in the app for those who haven't written
// their purpose"). Web's twin is tests/contract/purpose-reminder.test.js.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_app/models/newsletter_settings.dart';
import 'package:flutter_app/models/scripture_newsletter_settings.dart';
import 'package:flutter_app/models/newsletter.dart';
import 'package:flutter_app/pages/letter_settings_page.dart';
import 'package:flutter_app/services/firestore_service.dart';
import 'package:flutter_app/shared/local_flags.dart';
import 'package:flutter_app/state/newsletter_notifier.dart';
import 'package:flutter_app/state/scripture_letter_notifier.dart';
import 'package:flutter_app/state/settings_notifier.dart';
import 'package:flutter_app/state/tags_notifier.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit.dart';

import '../contract/home_harness.dart';
import '../contract/letters_harness.dart';
import '../contract/sources_harness.dart' show StubTags;

const _title = 'What are you reading toward?';
const _phone = Size(390, 844);

NewsletterSettings _on([String purpose = '']) =>
    NewsletterSettings(enabled: true, purposeText: purpose);

final _band = find.byType(KitPurposeBand);

Future<void> _flags([Map<String, Object> stored = const {}]) async {
  SharedPreferences.setMockInitialValues(stored);
  LocalFlags.resetForTest();
  await LocalFlags.ensureLoaded();
}

/// Home under a router, so *Write it* has somewhere to go.
Future<List<String>> _home(
  WidgetTester tester,
  SettingsNotifier settings, {
  bool empty = false,
  Size size = const Size(1280, 2400),
  Brightness brightness = Brightness.light,
}) async {
  final opened = <String>[];
  await pumpHome(
    tester,
    HomeReads(docs: empty ? const [] : [homeDoc('a')]),
    settings: settings,
    inbox: homeInbox(),
    size: size,
    brightness: brightness,
    wrap: (page) => RepaintBoundary(
      key: const ValueKey('frame'),
      child: Router.withConfig(config: _router(page, opened)),
    ),
  );
  await pumpFrames(tester);
  return opened;
}

GoRouter _router(Widget page, List<String> opened) {
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => page),
      GoRoute(
        path: '/letters/settings',
        builder: (_, s) {
          opened.add(s.uri.toString());
          return const SizedBox.shrink();
        },
      ),
    ],
  );
  addTearDown(router.dispose);
  return router;
}

class _Reads extends LettersReads {
  @override
  Future<NewsletterSettings> getNewsletterSettings() async => _on();
  @override
  Future<Newsletter?> getLatestLetter() async => null;
  @override
  Future<ScriptureNewsletterSettings?> getScriptureNewsletterSettings() async =>
      const ScriptureNewsletterSettings();
}

void main() {
  setUpAll(loadHomeFonts);
  setUp(_flags);

  group('when it is due', () {
    test('a week from Not now, and a stamp from the future is no rest', () async {
      final now = DateTime(2026, 12, 24);
      expect(LocalFlags.purposeResting(now), isFalse);
      await LocalFlags.restPurpose(now);
      expect(LocalFlags.purposeResting(now), isTrue);
      const second = Duration(seconds: 1);
      expect(
        LocalFlags.purposeResting(now.add(LocalFlags.purposeRest - second)),
        isTrue,
      );
      expect(
        LocalFlags.purposeResting(now.add(LocalFlags.purposeRest)),
        isFalse,
      );
      expect(LocalFlags.purposeResting(now.subtract(second)), isFalse);
      // Kept across a launch.
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt('nl-purpose-rest'), now.millisecondsSinceEpoch);
    });

    test('the letter on and a purpose absent or blank', () {
      bool missing(NewsletterSettings? s, {bool failed = false}) =>
          HomeSettings(s, failed: failed).purposeMissing;
      expect(missing(_on()), isTrue);
      expect(missing(_on('  \n ')), isTrue);
      expect(missing(_on('Read Augustine slowly.')), isFalse);
      expect(missing(const NewsletterSettings(enabled: false)), isFalse);
      expect(missing(null), isFalse);
      expect(missing(_on(), failed: true), isFalse);
    });
  });

  group('on Home', () {
    testWidgets('under the letter, and Write it opens the field itself', (
      tester,
    ) async {
      final opened = await _home(tester, HomeSettings(_on()));
      expect(_band, findsOneWidget);
      expect(find.text(_title), findsOneWidget);
      expect(
        find.text(
          'Your letter has no purpose to choose by, so it mostly picks what '
          'you added last. A sentence is enough.',
          findRichText: true,
        ),
        findsOneWidget,
      );
      final letter = tester.getRect(find.byKey(const ValueKey('ed-letter')));
      final band = tester.getRect(_band);
      expect(band.top, greaterThanOrEqualTo(letter.bottom));
      expect(
        band.bottom,
        lessThan(tester.getTopLeft(find.text('Recently added').last).dy),
      );
      await tester.tap(find.byKey(const ValueKey('purpose-write')));
      await pumpFrames(tester);
      expect(Uri.parse(opened.first).queryParameters, {
        'from': '/',
        'at': 'librarian',
      });
    });

    testWidgets('not with a purpose, with the letter off, over an empty '
        'library, or while the read is out or refused', (tester) async {
      for (final (s, empty) in [
        (HomeSettings(_on('x')), false),
        (HomeSettings(const NewsletterSettings(enabled: false)), false),
        (HomeSettings(_on()), true),
        (HomeSettings(null), false),
        (HomeSettings(_on(), failed: true), false),
      ]) {
        await _home(tester, s, empty: empty);
        expect(_band, findsNothing);
      }
    });

    testWidgets('Not now rests it here and on Letters', (tester) async {
      await _home(tester, HomeSettings(_on()));
      await tester.tap(find.byKey(const ValueKey('purpose-rest')));
      await pumpFrames(tester);
      expect(_band, findsNothing);
      await pumpLetters(
        tester,
        LettersReads(),
        settings: LettersSettings(_on()),
      );
      expect(_band, findsNothing);
    });

    testWidgets('on a phone the two buttons share the row, half each', (
      tester,
    ) async {
      await _home(tester, HomeSettings(_on()), size: _phone);
      final rest = tester.getRect(find.byKey(const ValueKey('purpose-rest')));
      final write = tester.getRect(find.byKey(const ValueKey('purpose-write')));
      expect(rest.top, write.top);
      expect((rest.width - write.width).abs(), lessThan(1));
      expect(write.left - rest.right, 8);
    });
  });

  testWidgets('on Letters, under the latest letter', (tester) async {
    await pumpLetters(tester, LettersReads(), settings: LettersSettings(_on()));
    expect(_band, findsOneWidget);
    expect(
      tester.getRect(_band).top,
      greaterThanOrEqualTo(tester.getRect(find.byType(KitLatestLetter)).bottom),
    );
    await pumpLetters(
      tester,
      LettersReads(),
      settings: LettersSettings(_on('Read Augustine slowly.')),
    );
    expect(_band, findsNothing);
  });

  testWidgets('?at=librarian lands on the field, focused and on screen', (
    tester,
  ) async {
    tester.view.physicalSize = _phone;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    FirestoreService.instance = _Reads();
    addTearDown(FirestoreService.resetInstance);
    final router = GoRouter(
      initialLocation: '/letters/settings',
      routes: [
        GoRoute(
          path: '/letters/settings',
          builder: (_, _) => Scaffold(
            body: LetterSettingsPage(
              accountEmail: () => 'reader@example.com',
              at: 'librarian',
            ),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => SettingsNotifier()),
          ChangeNotifierProvider(create: (_) => ScriptureLetterNotifier()),
          ChangeNotifierProvider<TagsNotifier>(create: (_) => StubTags(const [])),
          ChangeNotifierProvider(create: (_) => NewsletterNotifier()),
        ],
        child: MaterialApp.router(
          theme: AppTheme.light,
          routerConfig: router,
        ),
      ),
    );
    await pumpFrames(tester, 12);
    final field = find.descendant(
      of: find.byKey(const ValueKey('lset-purpose')),
      matching: find.byType(EditableText),
    );
    expect(tester.widget<EditableText>(field).focusNode.hasFocus, isTrue);
    final r = tester.getRect(field);
    expect(r.top, greaterThan(0));
    expect(r.bottom, lessThan(_phone.height));
    expect(field.hitTestable(), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });

  // The frames, for the pair (NL_FRAMES=<dir>): never a golden.
  final out = Platform.environment['NL_FRAMES'];
  for (final b in Brightness.values) {
    testWidgets('frame ${b.name}', skip: out == null, (tester) async {
      await _home(tester, HomeSettings(_on()), size: _phone, brightness: b);
      await tester.ensureVisible(_band);
      await pumpFrames(tester);
      await tester.runAsync(() async {
        final o = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(const ValueKey('frame')),
        );
        final png = await (await o.toImage(
          pixelRatio: 2,
        )).toByteData(format: ui.ImageByteFormat.png);
        File('$out/purpose-home.flutter.${b.name}.png')
            .writeAsBytesSync(png!.buffer.asUint8List());
      });
    });
  }
}
