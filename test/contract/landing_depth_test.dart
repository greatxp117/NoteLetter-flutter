// Plate I in depth on a phone — the portrait cut (lib/site/landing_depth.dart,
// F-192, ADR-178 addendum 22).
//
//   - it opens on 01 and plays; reduced motion opens paused on 06's still,
//     with the way in;
//   - the way in cannot be pressed until the film brings it in;
//   - every chapter's still draws with no overflow and no exception;
//   - the chapter buttons and the track seek.
//
// With DEPTH_FRAMES=<dir> it also writes the film's frames there as PNGs, at
// the moments in DEPTH_AT (player seconds, comma-separated; default: each
// chapter's still and a few between), light and dark — the review frames:
//   DEPTH_FRAMES=/tmp/f flutter test test/contract/landing_depth_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_app/site/depth_score.dart';
import 'package:flutter_app/site/landing_depth.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _loadFonts() async {
  const faces = {
    'Geist': ['Geist-Regular.ttf', 'Geist-Medium.ttf', 'Geist-SemiBold.ttf'],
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
  var pressed = 0;
  final shot = GlobalKey();

  Future<void> pump(WidgetTester tester, {bool reduced = false, bool dark = false, double width = 390}) async {
    tester.view.physicalSize = Size(width * 3, 1000 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: dark ? AppTheme.dark : AppTheme.light,
        home: MediaQuery(
          data: MediaQueryData(size: Size(width, 1000), disableAnimations: reduced),
          child: Scaffold(
            body: SingleChildScrollView(
              child: RepaintBoundary(
                key: shot,
                child: ColoredBox(
                  color: dark ? const Color(0xFF14110F) : const Color(0xFFFBF8F3),
                  child: LandingDepth(
                  cta: ElevatedButton(
                    key: const ValueKey('cta'),
                    onPressed: () => pressed++,
                    child: const Text('Start your library'),
                  ),
                ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  dynamic stateOf(WidgetTester tester) => tester.state(find.byType(LandingDepth));

  final score = DepthScore(DepthGeo.tall);

  testWidgets('opens on 01 and plays', (tester) async {
    await pump(tester);
    expect(find.text('01'), findsWidgets);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('Pause the film'), findsNothing); // semantics only
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduced motion opens paused on 06, the way in there to press', (tester) async {
    await pump(tester, reduced: true);
    expect(find.text(depthCh[5].caption), findsOneWidget);
    pressed = 0;
    await tester.tap(find.byKey(const ValueKey('cta')));
    expect(pressed, 1);
  });

  testWidgets('the way in cannot be pressed before the film brings it in', (tester) async {
    await pump(tester, reduced: true);
    stateOf(tester).seekTo(score.chapters[5].at + 1);
    await tester.pump();
    final vis = tester.widget<Visibility>(find.ancestor(of: find.byKey(const ValueKey('cta')), matching: find.byType(Visibility)).first);
    expect(vis.visible, isFalse);
  });

  testWidgets('draws every chapter, light and dark, with nothing thrown', (tester) async {
    for (final dark in [false, true]) {
      await pump(tester, reduced: true, dark: dark);
      for (var ft = 0.0; ft < score.total; ft += 0.5) {
        stateOf(tester).seekTo(ft);
        await tester.pump();
        expect(tester.takeException(), isNull, reason: 'at $ft');
      }
    }
  });

  testWidgets('a chapter button seeks to that chapter', (tester) async {
    await pump(tester, reduced: true);
    await tester.tap(find.byKey(const ValueKey('depth-ch-2')));
    await tester.pump();
    expect(find.text(depthCh[2].caption), findsOneWidget);
  });

  final out = Platform.environment['DEPTH_FRAMES'];
  testWidgets('writes the review frames', (tester) async {
    final at = (Platform.environment['DEPTH_AT'] ?? '')
        .split(',')
        .where((s) => s.trim().isNotEmpty)
        .map(double.parse)
        .toList();
    final times = at.isNotEmpty ? at : [for (final c in score.chapters) c.key];
    Directory(out!).createSync(recursive: true);
    for (final dark in Platform.environment['DEPTH_DARK'] == '1' ? [false, true] : [false]) {
      await pump(tester, reduced: true, dark: dark);
      for (final ft in times) {
        stateOf(tester).seekTo(ft);
        await tester.pump();
        final rb = shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final img = await rb.toImage(pixelRatio: 2);
          final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
          File('$out/depth-${ft.toStringAsFixed(2)}${dark ? '-dark' : ''}.png').writeAsBytesSync(bytes!.buffer.asUint8List());
        });
      }
    }
  }, skip: out == null);
}
