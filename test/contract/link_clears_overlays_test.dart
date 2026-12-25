// A link from outside opens its page, not the page under a sheet
// (screens/widget.md §Deep links). The link arrives as the platform sends it:
// `pushRouteInformation` on `flutter/navigation`, the observers asked in turn.
import 'package:flutter/cupertino.dart' show CupertinoSheetRoute;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:flutter_app/router.dart';
import 'package:flutter_app/widgets/support_shell.dart';

Future<void> _link(WidgetTester tester, String url) async {
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    'flutter/navigation',
    const JSONMethodCodec().encodeMethodCall(
      MethodCall('pushRouteInformation', {'location': url}),
    ),
    (_) {},
  );
  await tester.pumpAndSettle();
}

/// [clears] false is the control: the app as it was.
Future<BuildContext> _app(WidgetTester tester, {bool clears = true}) async {
  late BuildContext page;
  final router = GoRouter(
    redirect: (_, state) => widgetLinkLocation(state.uri),
    routes: [
      // The app's own nesting: the support shell's stack holds the tabs and
      // the reader, and the letter's sheet is pushed on it.
      ShellRoute(
        navigatorKey: supportShellNavigatorKey,
        builder: (_, _, child) => Scaffold(body: child),
        routes: [
          ShellRoute(
            builder: (_, _, child) => child,
            routes: [
              GoRoute(
                path: '/',
                builder: (context, _) {
                  page = context;
                  return const Text('home');
                },
              ),
              GoRoute(path: '/search', builder: (_, _) => const Text('search')),
            ],
          ),
          GoRoute(
            path: '/reader/:id',
            builder: (_, state) => Text('reader ${state.pathParameters['id']}'),
          ),
        ],
      ),
    ],
  );
  final links = LinkClearsOverlays(router);
  if (clears) {
    links.attach();
    addTearDown(links.detach);
  }
  addTearDown(router.dispose);
  await tester.pumpWidget(MaterialApp.router(routerConfig: router));
  await tester.pumpAndSettle();
  return page;
}

/// A sheet on the root's stack, or, [letter], on the support shell's
/// (`showLetterSheet`).
Future<void> _sheet(
  WidgetTester tester,
  BuildContext page,
  Widget child, {
  bool letter = false,
}) async {
  if (letter) {
    supportShellNavigatorKey.currentState!.push(
      CupertinoSheetRoute<void>(scrollableBuilder: (_, _) => child),
    );
  } else {
    showModalBottomSheet<void>(
      context: page,
      useRootNavigator: true,
      builder: (_) => child,
    );
  }
  await tester.pumpAndSettle();
  expect(find.byWidget(child), findsOneWidget);
}

void main() {
  for (final (url, lands) in const [
    ('noteletter://app/search', 'search'),
    ('https://noteletter.com/reader/d1?p=c1', 'reader d1'),
  ]) {
    testWidgets('$url closes an open letter and shows its page', (tester) async {
      final page = await _app(tester);
      await _sheet(tester, page, const Text('the letter'), letter: true);
      await _link(tester, url);
      expect(find.text('the letter'), findsNothing);
      expect(find.text(lands), findsOneWidget);
    });
  }

  testWidgets('two overlays, one over the other, both close', (tester) async {
    final page = await _app(tester);
    await _sheet(tester, page, const Text('the letter'), letter: true);
    await _sheet(tester, page, const Text('its menu'));
    await _link(tester, 'noteletter://app/search');
    expect(find.text('its menu'), findsNothing);
    expect(find.text('the letter'), findsNothing);
  });

  testWidgets('a source opened from the letter goes, and the letter under it',
      (tester) async {
    final page = await _app(tester);
    await _sheet(tester, page, const Text('the letter'), letter: true);
    GoRouter.of(page).push('/reader/d9');
    await tester.pumpAndSettle();
    expect(find.text('reader d9'), findsOneWidget);
    await _link(tester, 'noteletter://app/search');
    expect(find.text('reader d9'), findsNothing);
    expect(find.text('the letter'), findsNothing);
    expect(find.text('search'), findsOneWidget);
  });

  testWidgets('a sheet that is holding stays, the page under it', (tester) async {
    final page = await _app(tester);
    await _sheet(tester, page, const Text('the letter'), letter: true);
    await _sheet(
      tester,
      page,
      const PopScope(canPop: false, child: Text('a draft')),
    );
    await _link(tester, 'noteletter://app/search');
    expect(find.text('a draft'), findsOneWidget);
    expect(find.text('the letter'), findsOneWidget);
    expect(find.text('search'), findsOneWidget);
  });

  testWidgets('any other route the platform sends closes nothing',
      (tester) async {
    final page = await _app(tester);
    await _sheet(tester, page, const Text('the letter'), letter: true);
    await _link(tester, '/search');
    expect(find.text('the letter'), findsOneWidget);
  });

  testWidgets('control: without it the page opens under the letter',
      (tester) async {
    final page = await _app(tester, clears: false);
    await _sheet(tester, page, const Text('the letter'), letter: true);
    await _link(tester, 'noteletter://app/search');
    expect(find.text('the letter'), findsOneWidget);
    expect(find.text('search'), findsOneWidget);
  });
}
