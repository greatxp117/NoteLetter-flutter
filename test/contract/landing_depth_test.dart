// Plate I in depth on a phone — the portrait cut (lib/site/landing_depth.dart,
// F-192, ADR-178 addendum 22) on the landing's first ground (ADR-317).
//
//   - every moment of it draws, in both themes, with no overflow and no
//     exception, and it names no chapter;
//   - the way in cannot be pressed until the film brings it in;
//   - the mark comes down out of the page's menu, which has it already, and is
//     never seen over the film's first scene, where the page's quill waits;
//   - the letter covers neither the title over it nor the shelf under it.
//
// Its clock and its bar are landing_film_test.dart's.
//
// With DEPTH_FRAMES=<dir> it also writes the film's frames there as PNGs, at
// the moments in DEPTH_AT (player seconds, comma-separated; default: each
// chapter's still), and with DEPTH_DARK=1 in the dark too — the review frames:
//   DEPTH_FRAMES=/tmp/f flutter test test/contract/landing_depth_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_app/site/bands.dart';
import 'package:flutter_app/site/depth_score.dart';
import 'package:flutter_app/site/landing_depth.dart';
import 'package:flutter_app/site/landing_film.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/theme/tokens.dart';
import 'package:flutter_app/widgets/kit/kit_shell.dart' show KitLogo;
import 'package:flutter_test/flutter_test.dart';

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

void main() {
  setUpAll(_loadFonts);
  final shot = GlobalKey(), cta = find.byKey(const ValueKey('cta'));
  var pressed = 0;

  /// Its clock, at rest on the frame less motion opens on.
  Future<FilmClock> pump(WidgetTester tester, {bool dark = false, double width = 402}) async {
    tester.view.physicalSize = Size(width * 3, 900 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final (total, chapters, still) = LandingDepth.film;
    final clock = FilmClock(vsync: tester, total: total, chapters: chapters, still: still);
    addTearDown(clock.dispose);
    final ground = BandTokens.of(Band.pink, dark: dark);
    await tester.pumpWidget(MaterialApp(
      theme: dark ? AppTheme.dark : AppTheme.light,
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: RepaintBoundary(
            key: shot,
            child: ColoredBox(
              color: ground.bg,
              child: TokenScope.over(
                ground,
                child: LandingDepth(clock: clock, cta: ElevatedButton(key: const ValueKey('cta'), onPressed: () => pressed++, child: const Text('Start your library'))),
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.pump();
    return clock;
  }

  testWidgets('draws the whole film, light and dark, with nothing thrown and no chapter named', (tester) async {
    for (final dark in [false, true]) {
      final clock = await pump(tester, dark: dark);
      for (var t = 0.0; t < clock.total; t += .25) {
        clock.seek(t);
        await tester.pump();
        expect(tester.takeException(), isNull, reason: 'at $t');
        for (final c in depthCh) {
          expect(find.text(c.name), findsNothing, reason: '${c.name} at $t');
        }
      }
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('the way in is there to press on the last still, and not before the film brings it in', (tester) async {
    final clock = await pump(tester);
    pressed = 0;
    await tester.tap(cta);
    expect(pressed, 1);
    clock.seek(clock.chapters.last.at + 1);
    await tester.pump();
    expect(tester.widget<Visibility>(find.ancestor(of: cta, matching: find.byType(Visibility)).first).visible, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the mark comes down out of the menu, and is in nobody\'s way before it does', (tester) async {
    final clock = await pump(tester);
    final top = tester.getRect(find.byType(LandingDepth)).top;
    // the film's letter has the mark at its head, and is another thing
    final inLetter = find.descendant(of: find.byKey(const ValueKey('depth-letter')), matching: find.byType(KitLogo));
    // the feet of the marks that can be seen, from the top of the film
    List<double> feet() => [
          for (final e in find.byType(KitLogo).evaluate().toSet().difference(inLetter.evaluate().toSet()))
            if (() {
              var seen = 1.0;
              e.visitAncestorElements((a) {
                final w = a.widget;
                if (w is Opacity) seen *= w.opacity;
                return w is! LandingDepth;
              });
              return seen > .01;
            }())
              () {
                final box = e.renderObject! as RenderBox;
                return box.localToGlobal(Offset(0, box.size.height)).dy - top;
              }(),
        ];

    for (var t = 0.0; t < lgFly.$1 + dO; t += .25) {
      clock.seek(t);
      await tester.pump();
      expect(feet().where((y) => y > 0), isEmpty, reason: 'at $t');
    }
    clock.seek((lgFly.$1 + lgFly.$2) / 2 + dO);
    await tester.pump();
    expect(feet(), hasLength(1), reason: 'on its way');
    clock.seek(lgFly.$2 + dO + .1);
    await tester.pump();
    expect(feet().single, greaterThan(20), reason: 'it has landed on the answer');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the letter is under the words that say it is sent, and over no shelf\'s name', (tester) async {
    final clock = await pump(tester), letter = find.byKey(const ValueKey('depth-letter'));
    // from when it has come up to when it starts to fold
    for (var t = 26.4; t < 31.5; t += .25) {
      clock.seek(t + dO);
      await tester.pump();
      final at = tester.getRect(letter);
      expect(at.top, greaterThanOrEqualTo(tester.getRect(find.text(' them.')).bottom), reason: 'at $t');
      expect(tester.getRect(find.text('Psych 101')).top, greaterThanOrEqualTo(at.bottom - 1), reason: 'at $t');
    }
    await tester.pumpWidget(const SizedBox());
  });

  final out = Platform.environment['DEPTH_FRAMES'];
  testWidgets('writes the review frames', (tester) async {
    Directory(out!).createSync(recursive: true);
    final at = (Platform.environment['DEPTH_AT'] ?? '').split(',').where((s) => s.trim().isNotEmpty).map(double.parse).toList();
    for (final dark in Platform.environment['DEPTH_DARK'] == '1' ? [false, true] : [false]) {
      final clock = await pump(tester, dark: dark);
      for (final t in at.isNotEmpty ? at : [for (final c in clock.chapters) c.key]) {
        clock.seek(t);
        await tester.pump();
        final rb = shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final img = await rb.toImage(pixelRatio: 2);
          final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
          File('$out/depth-${t.toStringAsFixed(2).padLeft(5, '0')}${dark ? '-dark' : ''}.png').writeAsBytesSync(bytes!.buffer.asUint8List());
        });
      }
      await tester.pumpWidget(const SizedBox());
    }
  }, skip: out == null);
}
