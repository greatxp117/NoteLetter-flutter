// Kit §40, Phone: two swipes to the right, told apart by where the finger
// lands. Xavier, 2026-12-22: "a swipe from the edge should open the menu as
// currently, but a swipe back, not from the edge, should go back in the
// navigation tree, which does not happen." The platform's back gesture began in
// the menu's own 20 points, so inside the shell the menu always won and nothing
// went back.
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit.dart';

const _phone = Size(390, 844);

Widget _dPage(String title, {String? back, VoidCallback? onBack, Widget? child}) =>
    KitDPage(
      folio: 'F',
      title: title,
      back: back == null ? null : KitDBackControl(back, onTap: onBack ?? () {}),
      child: child ?? const SizedBox(height: 1600),
    );

/// The app's shape: a shell whose Scaffold carries the menu, a destination,
/// and pages pushed over it inside the shell.
Future<GoRouter> _boot(
  WidgetTester tester, {
  String at = '/list',
  Widget? pushed,
  Future<bool> Function()? mayLeave,
}) async {
  tester.view.physicalSize = _phone;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: at,
    routes: [
      ShellRoute(
        builder: (_, _, child) => Scaffold(
          drawer: const Drawer(child: Text('the menu')),
          body: child,
        ),
        routes: [
          GoRoute(path: '/list', builder: (_, _) => _dPage('The list')),
          GoRoute(
            path: '/one',
            onExit: mayLeave == null ? null : (_, _) => mayLeave(),
            pageBuilder: (c, s) => KitPushPage(
              key: s.pageKey,
              child: Builder(
                builder: (c) =>
                    pushed ??
                    _dPage('One', back: 'The list', onBack: () => c.go('/list')),
              ),
            ),
          ),
        ],
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    MaterialApp.router(theme: AppTheme.light, routerConfig: router),
  );
  await tester.pumpAndSettle();
  return router;
}

/// A finger from [from] by [by], in steps, let go at rest (no flick).
Future<void> _swipe(WidgetTester tester, Offset from, Offset by,
    {PointerDeviceKind kind = PointerDeviceKind.touch}) async {
  final g = await tester.startGesture(from, kind: kind);
  var ms = 0;
  for (var i = 0; i < 10; i++) {
    await g.moveBy(by / 10, timeStamp: Duration(milliseconds: ms += 40));
    await tester.pump(const Duration(milliseconds: 40));
  }
  await g.moveBy(Offset.zero, timeStamp: Duration(milliseconds: ms += 300));
  await g.up(timeStamp: Duration(milliseconds: ms += 10));
  await tester.pumpAndSettle();
}

String _path(GoRouter r) => r.state.uri.path;

void main() {
  final phones = TargetPlatformVariant(const {
    TargetPlatform.iOS,
    TargetPlatform.android,
  });

  testWidgets('from the middle, a pushed page goes back', (tester) async {
    final r = await _boot(tester);
    r.push('/one');
    await tester.pumpAndSettle();
    expect(_path(r), '/one');
    await _swipe(tester, const Offset(120, 420), const Offset(240, 0));
    expect(_path(r), '/list');
    expect(find.text('the menu'), findsNothing);
  }, variant: phones);

  testWidgets('from the edge the menu opens, and nothing goes back',
      (tester) async {
    final r = await _boot(tester);
    r.push('/one');
    await tester.pumpAndSettle();
    await _swipe(tester, const Offset(6, 420), const Offset(300, 0));
    expect(find.text('the menu'), findsOneWidget);
    expect(_path(r), '/one');
  }, variant: phones);

  testWidgets('the page follows the finger, and a short drag puts it back',
      (tester) async {
    final r = await _boot(tester);
    r.push('/one');
    await tester.pumpAndSettle();
    final title = find.text('One').first;
    final x = tester.getTopLeft(title).dx;
    final g = await tester.startGesture(const Offset(120, 420));
    await g.moveBy(const Offset(30, 0));
    await tester.pump();
    await g.moveBy(const Offset(60, 0));
    await tester.pump();
    expect(tester.getTopLeft(title).dx, greaterThan(x + 50));
    expect(find.text('The list'), findsWidgets, reason: 'the page beneath');
    // Held still, then let go short of halfway.
    await g.moveBy(Offset.zero, timeStamp: const Duration(seconds: 1));
    await g.up(timeStamp: const Duration(seconds: 1, milliseconds: 10));
    await tester.pumpAndSettle();
    expect(_path(r), '/one');
    expect(tester.getTopLeft(title).dx, closeTo(x, .5));
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('left, up and a mouse go nowhere', (tester) async {
    final r = await _boot(tester);
    r.push('/one');
    await tester.pumpAndSettle();
    await _swipe(tester, const Offset(300, 420), const Offset(-240, 0));
    expect(_path(r), '/one');
    await _swipe(tester, const Offset(120, 700), const Offset(20, -300));
    expect(_path(r), '/one');
    await _swipe(tester, const Offset(120, 420), const Offset(240, 0),
        kind: PointerDeviceKind.mouse);
    expect(_path(r), '/one');
  }, variant: phones);

  testWidgets('a page with nothing beneath it goes where its back control '
      'says; one with no back control stays', (tester) async {
    final r = await _boot(tester, at: '/one');
    expect(r.canPop(), isFalse);
    await _swipe(tester, const Offset(120, 420), const Offset(240, 0));
    expect(_path(r), '/list');
    await _swipe(tester, const Offset(120, 420), const Offset(240, 0));
    expect(_path(r), '/list');
    expect(find.text('the menu'), findsNothing);
  }, variant: phones);

  testWidgets('a page that will not be left yet comes back under the finger',
      (tester) async {
    var asked = 0;
    final r = await _boot(tester, mayLeave: () async {
      asked++;
      return false;
    });
    r.push('/one');
    await tester.pumpAndSettle();
    final title = find.text('One').first;
    final x = tester.getTopLeft(title).dx;
    await _swipe(tester, const Offset(120, 420), const Offset(250, 0));
    expect(asked, 1);
    expect(_path(r), '/one');
    expect(tester.getTopLeft(title).dx, closeTo(x, .5));
    expect(Navigator.of(tester.element(title)).userGestureInProgress, isFalse);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('a sideways scroller and a shielded surface keep their drag',
      (tester) async {
    final r = await _boot(
      tester,
      pushed: _dPage(
        'One',
        back: 'The list',
        child: Column(children: [
          SizedBox(
            height: 120,
            child: ListView(
              key: const ValueKey('strip'),
              scrollDirection: Axis.horizontal,
              controller: ScrollController(initialScrollOffset: 300),
              children: [for (var i = 0; i < 20; i++) const SizedBox(width: 90)],
            ),
          ),
          const KitSwipeShield(
            child: SizedBox(
                key: ValueKey('map'), height: 200, width: double.infinity),
          ),
        ]),
      ),
    );
    r.push('/one');
    await tester.pumpAndSettle();
    for (final k in ['strip', 'map']) {
      final c = tester.getCenter(find.byKey(ValueKey(k)));
      await _swipe(tester, Offset(120, c.dy), const Offset(240, 0));
      expect(_path(r), '/one', reason: k);
    }
  }, variant: phones);
}
