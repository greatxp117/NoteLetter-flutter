// The landing (ADR-313, F-250) — the page under the film is a day. Its words
// are web's; its parts stand in web's order at a phone's width and a tablet's;
// its ground is flat; one clock runs from the afternoon to the letter; and a
// reader who asked for less motion is shown stills. The score's numbers are
// day_score_test's.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_app/site/day_score.dart';
import 'package:flutter_app/site/landing_bits.dart';
import 'package:flutter_app/site/landing_close.dart';
import 'package:flutter_app/site/landing_copy.dart';
import 'package:flutter_app/site/landing_day.dart';
import 'package:flutter_app/site/landing_depth.dart';
import 'package:flutter_app/site/landing_morning.dart';
import 'package:flutter_app/site/landing_page.dart';
import 'package:flutter_app/site/landing_reel.dart';
import 'package:flutter_app/site/landing_year.dart';
import 'package:flutter_app/state/theme_notifier.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/theme/tokens.dart';
import 'package:flutter_app/widgets/kit/kit_ground.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _loadFonts() async {
  const faces = {
    'Geist': ['Geist-Regular.ttf', 'Geist-Medium.ttf', 'Geist-SemiBold.ttf'],
    'Geist Mono': ['GeistMono-Regular.ttf', 'GeistMono-Medium.ttf'],
    'Source Serif 4': [
      'SourceSerif4-Variable.ttf',
      'SourceSerif4-Italic-Variable.ttf',
    ],
  };
  for (final e in faces.entries) {
    final loader = FontLoader(e.key);
    for (final f in e.value) {
      loader.addFont(rootBundle.load('assets/fonts/$f'));
    }
    await loader.load();
  }
}

final _shot = GlobalKey();

/// The web commit this port is of. Web's landing is another page since
/// (ADR-317, F-261), so its words are read from this commit, not from the tree.
const _webRef = '971280a';

/// A web file as [_webRef] has it.
String _source(String path) {
  final r = Process.runSync('git', [
    '-C',
    '../NoteLetter-web',
    'show',
    '$_webRef:$path',
  ]);
  if (r.exitCode != 0) fail('git show $_webRef:$path — ${r.stderr}');
  return r.stdout as String;
}

void main() {
  setUpAll(_loadFonts);

  test('every sentence is web\'s, word for word', () {
    // The copy is to be reworked (Xavier 2026-12-22): a line changed on one
    // client and not the other fails here.
    String flat(String s) => s
        .replaceAll('&amp;', '&')
        .replaceAll(r"\'", "'")
        .replaceAll(RegExp(r'\s+'), ' ');
    final web = flat([
      'src/pages/LandingActual.jsx',
      for (final f in ['Day', 'Morning', 'Year']) 'src/pages/landing/$f.jsx',
      'src/pages/landing/spacing.js',
    ].map(_source).join('\n'));
    final mine = File('lib/site/landing_copy.dart').readAsStringSync();
    // the sentence built from the count is held below
    final body = mine.replaceFirst(RegExp(r'static String asked\([\s\S]*?\n  }\n'), '');
    final said = [
      for (final line in body.split('\n'))
        if (!line.trimLeft().startsWith('//'))
          for (final m in RegExp(r"'((?:[^'\\]|\\.)*)'").allMatches(line)) m.group(1)!,
    ].where((s) => s.isNotEmpty && !s.endsWith('.dart')).toList();
    expect(said.length, greaterThan(110));
    expect([for (final s in said) if (!web.contains(s)) s], isEmpty);
  });

  test('what the ruler says of a card, as web says it', () {
    var c = const YearCard();
    c = c.grade(StudyGrade.good);
    expect(LandingCopy.asked(c.seen, c.grade(StudyGrade.good).interval), 'Asked 1 time, on day 1. Know it now and it comes back in 6 days.');
    for (var i = 0; i < 5; i++) {
      c = c.grade(StudyGrade.good);
    }
    expect(LandingCopy.asked(c.seen, 1), 'Asked 6 times, on days 7, 22, 60, 155, 393. Know it now and it comes back tomorrow.');
  });

  group('the reference\'s strokes', () {
    test('read as they are written', () {
      final b = svgPath('M62 6 C 44 1, 26 22, 3 14').getBounds();
      expect(b.left, closeTo(3, .01));
      expect(b.right, closeTo(62, .01));
      // a quadratic's middle stands halfway to its control point
      final q = svgPath('M0 0 Q 10 20 20 0').computeMetrics().single;
      expect(q.getTangentForOffset(q.length / 2)!.position.dy, closeTo(10, .05));
    });
    test('a command it cannot read is an error, not a dropped segment', () {
      expect(() => svgPath('M0 0 A 1 1, 2 2'), throwsFormatException);
    });
  });

  Future<void> pump(WidgetTester tester, Size size, {bool still = false, bool dark = false, EdgeInsets inset = EdgeInsets.zero}) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider(
      create: (_) => ThemeNotifier(),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: (dark ? AppTheme.dark : AppTheme.light).copyWith(platform: defaultTargetPlatform),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: still, padding: inset),
          child: RepaintBoundary(key: _shot, child: child),
        ),
        home: const LandingPage(),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
  }

  // The film and the scene run by themselves, so nothing here settles.
  Future<void> run(WidgetTester tester, double seconds) async {
    for (var i = 0; i < seconds * 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> done(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
  }

  final day = find.byType(LandingDay);
  LandingDayState dayOf(WidgetTester tester) => tester.state<LandingDayState>(day);
  ScrollPosition pageOf(WidgetTester tester) => Scrollable.of(tester.element(day)).position;
  Future<void> at(WidgetTester tester, double x, {double run_ = 2}) async {
    pageOf(tester).jumpTo(dayOf(tester).offsetOf(x)!);
    await run(tester, run_);
  }

  const phone = Size(402, 874), tablet = Size(1366, 1024);

  for (final size in [const Size(320, 568), phone, const Size(744, 1133), const Size(1024, 1366), tablet]) {
    testWidgets('the parts, in order, at ${size.width.round()}', (tester) async {
      await pump(tester, size);
      final parts = <Finder>[
        find.byType(size.width <= 640 ? LandingDepth : LandingReel),
        find.textContaining(LandingCopy.thesisEnd, findRichText: true),
        day,
        find.byType(LandingMorning),
        find.text(LandingCopy.letterEnd),
        find.byType(LandingYear),
        find.text(LandingCopy.facts.first.$1),
        find.text(LandingCopy.facts.last.$1),
        find.text(LandingCopy.closeText),
        find.byType(LandingShelf),
        find.byType(LandingFooter),
      ];
      for (final p in parts) {
        expect(p, findsOneWidget, reason: '$p');
      }
      double y(Finder f) => tester.getTopLeft(f).dy;
      for (var i = 1; i < parts.length; i++) {
        expect(y(parts[i]), greaterThan(y(parts[i - 1])), reason: '${parts[i]} after ${parts[i - 1]}');
      }
      // The bar's links exist only above 940; the menu only at or below it.
      expect(find.byIcon(Icons.menu), size.width <= 940 ? findsOneWidget : findsNothing);
      // The addressable sign-in page has its link in the footer.
      expect(find.descendant(of: find.byType(LandingFooter), matching: find.text('Sign in')), findsOneWidget);
      await done(tester);
    });
  }

  testWidgets('larger text still fits a phone', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.8;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pump(tester, phone);
    final p = pageOf(tester);
    for (var y = 0.0; y < p.maxScrollExtent; y += 700) {
      p.jumpTo(y);
      await run(tester, .1);
    }
    expect(tester.takeException(), isNull);
    await done(tester);
  });

  testWidgets('the headline is still the page\'s, for a screen reader', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester, phone);
    expect(find.bySemanticsLabel(LandingCopy.headline), findsOneWidget);
    handle.dispose();
    await done(tester);
  });

  // Xavier 2026-12-22: "change the background so when I scroll up to refresh it
  // doesn't look different". What a pull uncovers is the Scaffold's color.
  for (final dark in [false, true]) {
    testWidgets('the ground is one flat color, ${dark ? 'dark' : 'light'}', (tester) async {
      await pump(tester, phone, dark: dark);
      expect(find.byType(KitGround), findsNothing);
      final bg = (dark ? Tokens.dark : Tokens.light).bg;
      expect(tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor, bg);
      Future<Set<int>> strip(int from, int to) async {
        final rb = _shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final seen = <int>{};
        await tester.runAsync(() async {
          final img = await rb.toImage();
          final px = (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!;
          for (var y = from; y < to; y++) {
            for (var x = 0; x < img.width; x++) {
              seen.add(px.getUint32((y * img.width + x) * 4));
            }
          }
        });
        return seen;
      }

      final one = bg.toARGB32(), rgba = ((one << 8) | (one >> 24)) & 0xFFFFFFFF;
      expect(await strip(0, 6), {rgba}, reason: 'at rest');
      // pulled down past the top and held there, as a phone's own page is
      final hero = find.byType(LandingDepth), rest = tester.getTopLeft(hero).dy;
      final pull = await tester.startGesture(const Offset(200, 300));
      for (var i = 0; i < 12; i++) {
        await pull.moveBy(const Offset(0, 30));
        await tester.pump(const Duration(milliseconds: 16));
      }
      final gap = tester.getTopLeft(hero).dy - rest;
      expect(gap, greaterThan(60), reason: 'the pull uncovers the ground');
      expect(await strip(0, 6), {rgba}, reason: 'over the bar');
      expect(await strip(66, 64 + gap.floor()), {rgba}, reason: 'under it, where the page was');
      await pull.up();
      await run(tester, 1);
      await done(tester);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
  }

  testWidgets('one clock, from the afternoon to the letter', (tester) async {
    await pump(tester, phone);
    String? hour(Finder within) {
      final t = find.descendant(of: within, matching: find.textContaining(RegExp(r'^\d+:\d\d [AP]M$')));
      return tester.widgetList<Text>(t).first.data;
    }

    await at(tester, dayStills.first);
    expect(dayOf(tester).now, closeTo(dayStills.first, 1e-3));
    expect(hour(day), '2:15 PM');
    await at(tester, dayStills[5]);
    expect(hour(day), '6:30 PM');
    await at(tester, dayStills.last);
    expect(hour(day), '11:40 PM');
    await at(tester, DayAt.dawn);
    expect(hour(day), '1:30 AM');
    // the letter's hour goes on from the night's
    final morning = find.byType(LandingMorning), p = pageOf(tester);
    var last = 0;
    for (var k = 0; k <= 6; k++) {
      p.jumpTo(dayOf(tester).offsetOf(DayAt.end)! + k * 130);
      await run(tester, 1.5);
      final h = hour(morning)!, m = RegExp(r'(\d+):(\d+)').firstMatch(h)!;
      final min = int.parse(m[1]!) * 60 + int.parse(m[2]!);
      expect(h, endsWith('AM'));
      expect(min, greaterThanOrEqualTo(last), reason: 'it never goes back');
      last = min;
    }
    expect(last, 6 * 60 + 30);
    await done(tester);
  });

  testWidgets('the night can be asked, and only the night', (tester) async {
    await pump(tester, phone);
    await at(tester, dayStills.first);
    expect(find.text(dayAsks[1].q).hitTestable(), findsNothing);
    await at(tester, dayStills.last, run_: 4);
    expect(dayOf(tester).asked, 0);
    expect(find.text(dayAsks[0].hits.first.q), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('day-ask-1')));
    await run(tester, 4);
    expect(dayOf(tester).asked, 1);
    expect(find.text(dayAsks[1].hits.first.q), findsOneWidget);
    expect(find.text(dayAsks[0].hits.first.q), findsNothing);
    // a source on the shelf takes you back to its reading
    await at(tester, dayStills.first);
    await tester.tap(find.byKey(const ValueKey('day-dot-3')));
    await run(tester, 3);
    expect(dayOf(tester).now, closeTo(dayStills[3], 2e-3));
    await done(tester);
  });

  testWidgets('the scene is held in the window while its track goes by', (tester) async {
    await pump(tester, phone);
    final stage = find.descendant(of: day, matching: find.byType(ClipRect)).first;
    for (final x in [0.0, 1.0, 3.3, DayAt.end]) {
      await at(tester, x, run_: .2);
      expect(tester.getTopLeft(stage).dy, closeTo(0, .01), reason: 'at $x');
    }
    await done(tester);
  });

  testWidgets('a link lands on its part', (tester) async {
    await pump(tester, tablet);
    Future<void> link(String s) async {
      await tester.tap(find.text(s).last); // the bar's, over the page
      await run(tester, 4);
    }

    await link('How it finds');
    expect(dayOf(tester).now, closeTo(dayStills.last, 2e-3));
    await link('The letter');
    expect(tester.getTopLeft(find.byType(LandingMorning)).dy, closeTo(0, 1));
    await link('Study');
    expect(tester.getTopLeft(find.byType(LandingYear)).dy, closeTo(0, 1));
    await done(tester);
  });

  testWidgets('the year plays itself once, and a press takes it over', (tester) async {
    await pump(tester, phone);
    final year = find.byType(LandingYear);
    LandingYearState st() => tester.state<LandingYearState>(year);
    final p = pageOf(tester);
    p.jumpTo(p.pixels + tester.getTopLeft(year).dy + 120);
    await run(tester, 1);
    expect(find.text(LandingCopy.cardAnswer), findsOneWidget);
    await run(tester, 18);
    expect(st().card.seen, [0, 1, 7, 22, 60, 155]);
    p.jumpTo(p.pixels + 160); // the ruler's own controls, up from the foot
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('year-again')));
    await run(tester, 5);
    expect(st().card.day, 0, reason: 'it stops for good at a press');
    await tester.tap(find.text(LandingCopy.showAnswer));
    await run(tester, .2);
    await tester.tap(find.text('Again'));
    await run(tester, .5);
    // pressed while it is away: brought home first, so none is lost
    await tester.tap(find.text('Good'), warnIfMissed: false);
    await run(tester, 3);
    expect(st().card.interval, 1);
    await done(tester);
  });

  testWidgets('less motion: stills, and the year already played', (tester) async {
    await pump(tester, phone, still: true);
    await at(tester, DayAt.stop(1) + .1);
    expect(find.text('2:32 PM'), findsWidgets, reason: 'the second thing, at its still');
    await at(tester, DayAt.dusk + .3);
    expect(find.text('11:40 PM'), findsWidgets, reason: 'the night whole, with no evening between');
    expect(tester.binding.transientCallbackCount, 0, reason: 'nothing moves by itself');
    expect(tester.state<LandingYearState>(find.byType(LandingYear)).card.day, 155);
    expect(find.descendant(of: find.byType(LandingMorning), matching: find.text('6:30 AM')), findsOneWidget);
    await done(tester);
  });

  // LANDING_FRAMES=<dir> flutter test test/contract/landing_test.dart --plain-name 'review frames'
  final out = Platform.environment['LANDING_FRAMES'];
  testWidgets('writes the review frames', (tester) async {
    Directory(out!).createSync(recursive: true);
    final sizes = {'phone': (phone, const EdgeInsets.only(top: 62, bottom: 34)), 'tablet': (tablet, const EdgeInsets.only(top: 24, bottom: 20)), 'upright': (const Size(820, 1180), const EdgeInsets.only(top: 24, bottom: 20))};
    final want = (Platform.environment['LANDING_SIZES'] ?? 'phone').split(',');
    for (final name in want) {
      for (final dark in Platform.environment['LANDING_DARK'] == '1' ? [false, true] : [false]) {
        await pump(tester, sizes[name]!.$1, inset: sizes[name]!.$2, dark: dark);
        await tester.runAsync(() => KitGround.prepare());
        Future<void> save(String what) async {
          final rb = _shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          await tester.runAsync(() async {
            final img = await rb.toImage(pixelRatio: 2);
            final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
            File('$out/$name-$what${dark ? '-dark' : ''}.png').writeAsBytesSync(bytes!.buffer.asUint8List());
          });
        }

        await save('00-top');
        await tester.runAsync(() async => precacheImage(const AssetImage(KitGround.grainAsset), _shot.currentContext!));
        final p = pageOf(tester);
        for (final (k, x) in [(1, -.35), ...dayStills.take(5).indexed.map((e) => (e.$1 + 2, e.$2)), (7, DayAt.stop(1) + .02), (8, DayAt.file + .4), (9, dayStills[5]), (10, DayAt.dusk + .22), (11, DayAt.dusk + .36), (12, dayStills[6]), (13, DayAt.dawn + .2)]) {
          await at(tester, x, run_: k == 12 ? 4.5 : 1.5);
          await save('${'$k'.padLeft(2, '0')}-day');
        }
        final from = dayOf(tester).offsetOf(DayAt.end)!, h = sizes[name]!.$1.height * .85;
        var i = 14;
        for (var y = from; y < p.maxScrollExtent + h; y += h) {
          p.jumpTo(y.clamp(0, p.maxScrollExtent));
          await run(tester, 3);
          await save('${i++}-rest');
        }
        await done(tester);
      }
    }
  }, skip: out == null, timeout: const Timeout(Duration(minutes: 5)));
}
