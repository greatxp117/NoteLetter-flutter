// The landing's film as a thing to press (lib/site/landing_film.dart, ADR-317):
// its clock and its bar, over either cut.
//
// Web's are Film.jsx and filmHandle.js. It plays once, while any of it is in the
// window; it can be paused, asked for again and scrubbed; and a reader who asked
// for less motion finds it at rest on its last still.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_app/site/bands.dart';
import 'package:flutter_app/site/landing_copy.dart';
import 'package:flutter_app/site/landing_depth.dart';
import 'package:flutter_app/site/landing_film.dart';
import 'package:flutter_app/site/landing_parts.dart';
import 'package:flutter_app/site/landing_reel.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/theme/tokens.dart';
import 'package:flutter_test/flutter_test.dart';

const _phone = Size(402, 874);

void main() {
  final press = find.byKey(const ValueKey('film-press')), track = find.byKey(const ValueKey('film-track'));
  final scroll = ScrollController();

  Future<LandingFilmState> pump(WidgetTester tester, {Size size = _phone, bool still = false}) async {
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: still), child: child!),
      home: Scaffold(
        body: SingleChildScrollView(
          controller: scroll,
          child: TokenScope.over(
            BandTokens.of(Band.paper, dark: false),
            child: Builder(builder: (context) => Column(children: [LandingFilm(lp: Lp.of(context), onSignUp: () {}), const SizedBox(height: 3000)])),
          ),
        ),
      ),
    ));
    await tester.pump();
    return tester.state<LandingFilmState>(find.byType(LandingFilm));
  }

  // It runs by itself, so nothing here settles.
  Future<void> run(WidgetTester tester, double seconds) async {
    for (var i = 0; i < seconds * 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  testWidgets('the portrait cut in a window that is narrow and tall, the wide one in any other', (tester) async {
    for (final (size, tall) in [(_phone, true), (const Size(320, 568), true), (const Size(744, 1133), true), (const Size(874, 402), false), (const Size(820, 1180), false), (const Size(1366, 1024), false)]) {
      await pump(tester, size: size);
      expect(find.byType(LandingDepth), tall ? findsOneWidget : findsNothing, reason: '$size');
      expect(find.byType(LandingReel), tall ? findsNothing : findsOneWidget, reason: '$size');
      // the picture and its bar share the window with the menu, but for a phone on its side, whose window is shorter than any film
      if (size.height > size.width / 2) expect(tester.getRect(press).bottom, lessThanOrEqualTo(size.height), reason: '$size');
      expect(tester.takeException(), isNull, reason: '$size');
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a window that is turned gets the other cut, from its start', (tester) async {
    final film = await pump(tester);
    await run(tester, 3);
    expect(film.clock.t, greaterThan(2));
    tester.view.physicalSize = const Size(874, 402) * 2;
    await tester.pump();
    await tester.pump();
    expect(find.byType(LandingReel), findsOneWidget);
    expect(film.clock.t, lessThan(.5));
    expect(film.clock.playing, isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('it plays by itself, stops at a press, goes on at the next', (tester) async {
    final handle = tester.ensureSemantics();
    final clock = (await pump(tester)).clock;
    expect(find.bySemanticsLabel(LandingCopy.pause), findsOneWidget);
    await run(tester, 2);
    final t = clock.t;
    expect(t, closeTo(2, .2));
    await tester.tap(press);
    await run(tester, 1);
    expect(clock.t, closeTo(t, .06), reason: 'paused');
    expect(find.bySemanticsLabel(LandingCopy.play), findsOneWidget);
    await tester.tap(press);
    await run(tester, 1);
    expect(clock.t, closeTo(t + 1, .2), reason: 'from where it was');
    handle.dispose();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('it plays once: it stops on its last frame, and asked again starts from the top', (tester) async {
    final handle = tester.ensureSemantics();
    final clock = (await pump(tester)).clock;
    clock.seek(clock.total - 1);
    await run(tester, 2);
    expect(clock.ended, isTrue);
    expect(clock.t, closeTo(clock.total, .02));
    expect(tester.binding.transientCallbackCount, 0, reason: 'nothing is left running');
    expect(find.bySemanticsLabel(LandingCopy.again), findsOneWidget);
    await tester.tap(press);
    await run(tester, 1);
    expect(clock.t, closeTo(1, .2));
    handle.dispose();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('it holds while none of it is in the window', (tester) async {
    final clock = (await pump(tester)).clock;
    await run(tester, 1);
    scroll.jumpTo(tester.getRect(track).bottom + 200);
    await tester.pump();
    final t = clock.t;
    await run(tester, 2);
    expect(clock.t, t);
    scroll.jumpTo(0);
    await run(tester, 1);
    expect(clock.t, greaterThan(t + .8));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('its bar scrubs: at a press, and under a finger, which holds it', (tester) async {
    final clock = (await pump(tester)).clock;
    final box = tester.getRect(track);
    await tester.tapAt(Offset(box.left + box.width / 2, box.center.dy));
    await tester.pump();
    expect(clock.t, closeTo(clock.total / 2, .2));
    final drag = await tester.startGesture(Offset(box.left + box.width / 4, box.center.dy));
    await drag.moveBy(const Offset(30, 0));
    await drag.moveBy(Offset(box.width / 4 - 30, 0));
    await tester.pump();
    final t = clock.t;
    expect(t, closeTo(clock.total / 2, .3));
    await run(tester, 1);
    expect(clock.t, t, reason: 'held under the finger');
    await drag.up();
    await run(tester, 1);
    expect(clock.t, closeTo(t + 1, .2), reason: 'let go, it plays on');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('its bar is a slider to a screen reader, a second a step', (tester) async {
    final handle = tester.ensureSemantics();
    final clock = (await pump(tester)).clock;
    clock
      ..play(false)
      ..seek(12.4);
    await tester.pump();
    final slider = find.semantics.byLabel(LandingCopy.position);
    expect(tester.getSemantics(find.bySemanticsLabel(LandingCopy.position)).value, '12 seconds of ${clock.total.floor()}');
    tester.semantics.increase(slider);
    await tester.pump();
    expect(clock.t, closeTo(13.4, 1e-9));
    tester.semantics.decrease(slider);
    tester.semantics.decrease(slider);
    await tester.pump();
    expect(clock.t, closeTo(11.4, 1e-9));
    handle.dispose();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('and to a keyboard: a second an arrow, a chapter a page', (tester) async {
    final clock = (await pump(tester)).clock;
    clock.play(false);
    Focus.of(tester.element(track)).requestFocus();
    await tester.pump();
    Future<void> key(LogicalKeyboardKey k) async {
      await tester.sendKeyEvent(k);
      await tester.pump();
    }

    await key(LogicalKeyboardKey.home);
    await key(LogicalKeyboardKey.arrowRight);
    expect(clock.t, 1);
    await key(LogicalKeyboardKey.pageDown);
    expect(clock.t, clock.chapters[1].key, reason: 'at rest, a chapter\'s still');
    clock.play(true);
    await key(LogicalKeyboardKey.pageDown);
    expect(clock.t, closeTo(clock.chapters[2].at, .1), reason: 'playing, its start');
    await key(LogicalKeyboardKey.end);
    expect(clock.t, closeTo(clock.total, .1));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('less motion: at rest on the last still, and a press plays it from the top', (tester) async {
    for (final size in [_phone, const Size(1366, 1024)]) {
      final clock = (await pump(tester, size: size, still: true)).clock;
      final (_, _, at) = size == _phone ? LandingDepth.film : LandingReel.film;
      expect(clock.t, at);
      expect(clock.playing, isFalse);
      expect(tester.binding.transientCallbackCount, 0);
      await tester.tap(press);
      await run(tester, 1);
      expect(clock.t, closeTo(1, .2));
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('its bar can be in the window with the picture gone by: asked to play, the page goes back up to it', (tester) async {
    final clock = (await pump(tester)).clock;
    clock.play(false);
    scroll.jumpTo(tester.getRect(press).top - 200);
    await tester.pump();
    await tester.tap(press);
    await run(tester, 2);
    expect(scroll.offset, 0);
    expect(clock.playing, isTrue);
    await tester.pumpWidget(const SizedBox());
  });
}
