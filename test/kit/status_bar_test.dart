// Component kit §30 (Xavier 2026-12-11, on his iPhone: "the status bar text
// should be white"). Where the shell is drawn the top of the screen is the plum
// chrome, so the status bar's glyphs are light in both themes; the shell's
// header is not a Material AppBar, so nothing said so and iOS drew black glyphs
// on plum. A page outside the shell is on --bg and its glyphs follow the theme,
// which the app's root has to say: a style once set stays until a region says
// otherwise, so signing out from the shell would leave white glyphs on paper.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_app/app.dart';
import 'package:flutter_app/state/review_inbox.dart';
import 'package:flutter_app/state/theme_notifier.dart';
import 'package:flutter_app/theme/app_spacing.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/theme/tokens.dart';
import 'package:flutter_app/widgets/app_layout.dart';
import 'package:flutter_app/widgets/kit/kit.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<GoRouter> pumpApp(WidgetTester tester, Size size,
      {Brightness platform = Brightness.light}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.platformBrightnessTestValue = platform;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final router = GoRouter(routes: [
      GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: Text('signed out'))),
      GoRoute(
          path: '/library',
          builder: (_, _) => const AppLayout(child: Text('library'))),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<ThemeNotifier>(create: (_) => ThemeNotifier()),
        ChangeNotifierProvider<ReviewInbox>(
            create: (_) => ReviewInbox(
                  docs: () => Stream.value(const []),
                  holds: () => Stream.value(const []),
                  suggestions: () => Stream.value(const []),
                  tasks: () => Stream.value(const []),
                )),
      ],
      child: NoteLetterApp(router: router),
    ));
    await tester.pumpAndSettle();
    return router;
  }

  void expectLightGlyphs(String why) {
    final s = SystemChrome.latestStyle;
    expect(s?.statusBarBrightness, Brightness.dark, reason: 'iOS: $why');
    expect(s?.statusBarIconBrightness, Brightness.light, reason: 'Android: $why');
  }

  void expectDarkGlyphs(String why) {
    final s = SystemChrome.latestStyle;
    expect(s?.statusBarBrightness, Brightness.light, reason: 'iOS: $why');
    expect(s?.statusBarIconBrightness, Brightness.dark, reason: 'Android: $why');
  }

  // The phone's layout. The wide one keeps the plum chrome at the top (its
  // `onChrome` in AppLayout); its rail needs the whole app's notifiers to
  // build here.
  {
    testWidgets('on a phone the shell is the page\'s paper to the top, so its '
        'glyphs follow the theme (§30.1, ADR-309), as a page on --bg does',
        (tester) async {
      final router = await pumpApp(tester, const Size(390, 844));
      expectDarkGlyphs('a light page outside the shell: dark glyphs on paper');
      router.go('/library');
      await tester.pumpAndSettle();
      expectDarkGlyphs('the shell: the phone\'s bar is on the page\'s paper, '
          'no plum chrome at the top');
      router.go('/');
      await tester.pumpAndSettle();
      expectDarkGlyphs('signed out again: the glyphs went back to the page\'s');
    });
  }

  // The wide shell stood 8 from the top of the screen whatever was there: on an
  // iPad the clock and the battery were white on the pane's white paper.
  testWidgets('wider than 1024 the frame starts under the status bar, on plum, '
      'and nothing inside clears it again', (tester) async {
    tester.view
      ..physicalSize = const Size(1032, 1376)
      ..devicePixelRatio = 1.0
      ..padding = const FakeViewPadding(top: 24, bottom: 20)
      ..viewPadding = const FakeViewPadding(top: 24, bottom: 20);
    addTearDown(tester.view.reset);
    late EdgeInsets inPane, inRail;
    const rail = ValueKey('rail'), pane = ValueKey('pane');
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: KitShell(
          rail: Builder(key: rail, builder: (context) {
            inRail = MediaQuery.paddingOf(context);
            return const SizedBox.expand();
          }),
          child: Builder(key: pane, builder: (context) {
            inPane = MediaQuery.paddingOf(context);
            return const SizedBox.expand();
          }),
        ),
      ),
    ));
    expect(tester.getTopLeft(find.byKey(rail)), const Offset(0, 24));
    expect(tester.getTopLeft(find.byKey(pane)),
        const Offset(AppSpacing.railWidth, 24 + AppSpacing.shellInset));
    expect(inRail.top, 0);
    expect(inPane, const EdgeInsets.only(bottom: 20));
    final ground = tester.widget<ColoredBox>(find
        .descendant(of: find.byType(KitShell), matching: find.byType(ColoredBox))
        .first);
    expect(ground.color, Tokens.light.chrome);
    expect(tester.getRect(find.byWidget(ground)),
        const Rect.fromLTWH(0, 0, 1032, 1376));
  });

  // An Android tablet's taskbar covered the reader's card's Activity row.
  for (final (name, inset, foot, handed) in [
    ('a taskbar of buttons', 56.0, 56.0, 0.0),
    ('three buttons', 48.0, 48.0, 0.0),
    ('a swipe handle', 24.0, 0.0, 24.0),
  ]) {
    testWidgets('wider than 1024 the frame, over $name, ends '
        '${foot == 0 ? 'at the foot of the screen' : 'above it'}', (tester) async {
      tester.view
        ..physicalSize = const Size(1280, 800)
        ..devicePixelRatio = 1.0
        ..padding = FakeViewPadding(top: 40, bottom: inset)
        ..viewPadding = FakeViewPadding(top: 40, bottom: inset);
      addTearDown(tester.view.reset);
      late EdgeInsets inPane, inRail;
      const rail = ValueKey('rail'), pane = ValueKey('pane');
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: KitShell(
            rail: Builder(key: rail, builder: (context) {
              inRail = MediaQuery.paddingOf(context);
              return const SizedBox.expand();
            }),
            child: Builder(key: pane, builder: (context) {
              inPane = MediaQuery.paddingOf(context);
              return const SizedBox.expand();
            }),
          ),
        ),
      ));
      expect(tester.getRect(find.byKey(rail)).bottom, 800 - foot);
      expect(tester.getRect(find.byKey(pane)).bottom,
          800 - foot - AppSpacing.shellInset);
      expect(inRail.bottom, handed);
      expect(inPane.bottom, handed);
    });
  }

  testWidgets('in the dark theme a page on --bg has light glyphs too',
      (tester) async {
    final router = await pumpApp(tester, const Size(390, 844),
        platform: Brightness.dark);
    expectLightGlyphs('a dark page');
    router.go('/library');
    await tester.pumpAndSettle();
    expectLightGlyphs('the shell');
  });
}
