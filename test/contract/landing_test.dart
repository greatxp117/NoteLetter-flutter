// The landing (ADR-317, F-261): one quill. Its words are web's; its parts stand
// in web's order, each on its own color, at every size; the menu is pinned over
// all of them and says where you are; the line is drawn by the scroll and turns
// things on as it goes by; and a reader who asked for less motion finds it done.
//
// The line's own numbers are ink_line_test's, the colors bands_test's, and the
// film's landing_film_test's, landing_depth_test's and landing_reel_test's.
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_app/site/bands.dart';
import 'package:flutter_app/site/ink_line.dart' show InkPass, inkCap;
import 'package:flutter_app/site/landing_bands.dart';
import 'package:flutter_app/site/landing_bits.dart' show svgPath;
import 'package:flutter_app/site/landing_copy.dart';
import 'package:flutter_app/site/landing_film.dart';
import 'package:flutter_app/site/landing_library.dart';
import 'package:flutter_app/site/landing_menu.dart';
import 'package:flutter_app/site/landing_page.dart';
import 'package:flutter_app/site/landing_parts.dart';
import 'package:flutter_app/state/theme_notifier.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit_shell.dart' show KitLogo, KitLogoPart, KitQuill;
import 'package:flutter_test/flutter_test.dart';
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

final _shot = GlobalKey();

const _phone = Size(402, 874), _tablet = Size(1366, 1024);
const _phoneInset = EdgeInsets.only(top: 62, bottom: 34);

void main() {
  setUpAll(_loadFonts);

  group('the words', () {
    // The copy is to be reworked (Xavier 2026-12-22): a line changed on one
    // client and not the other fails here, whichever it was.
    String flat(String s) => s.replaceAll('&amp;', '&').replaceAll('&copy;', '©').replaceAll(r"\'", "'").replaceAll(RegExp(r'\s+'), ' ');
    String bare(String s) => s.replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '').replaceAll(RegExp(r'^\s*(//|import |export ).*$', multiLine: true), '');
    final quotes = RegExp(r"'((?:[^'\\\n]|\\.)*)'");
    final web = [
      for (final f in ['LandingActual.jsx', 'landing/Parts.jsx', 'landing/Film.jsx', 'landing/library.js'])
        // library.js exports what it says
        bare(File('../NoteLetter-web/src/pages/$f').readAsStringSync().replaceAll(RegExp(r'^export (?=const)', multiLine: true), '')),
    ].join('\n');
    final mine = [
      for (final f in ['landing_copy', 'landing_library', 'landing_bands', 'landing_menu', 'landing_parts']) bare(File('lib/site/$f.dart').readAsStringSync()),
    ].join('\n');

    test('of this page are web\'s', () {
      final said = [
        for (final f in ['landing_copy', 'landing_library'])
          for (final m in quotes.allMatches(bare(File('lib/site/$f.dart').readAsStringSync()))) flat(m[1]!),
      ].where((s) => s.isNotEmpty).toList();
      expect(said.length, greaterThan(180));
      expect([for (final s in said) if (!flat(web).contains(s)) s], isEmpty);
    });

    test('and web\'s are all on this page', () {
      final said = {
        for (final m in quotes.allMatches(web)) flat(m[1]!),
        for (final m in RegExp(r'aria-label="([^"]+)"').allMatches(web)) flat(m[1]!),
        // the words between tags, and between a tag and a value
        for (final m in RegExp(r'[>}]([^<>{}]+)[<{]').allMatches(web)) flat(m[1]!),
      }.map((s) => s.trim()).where((s) => RegExp(r'^[“A-Z0-9]').hasMatch(s) && RegExp('[A-Za-z]{2}|:').hasMatch(s) && !RegExp(r'''['"`=;()\[\]|]''').hasMatch(s)).toSet();
      expect(said.length, greaterThan(120));
      // names of web's own landmarks, and its key
      said.removeAll({'Menu', 'The film', 'Escape', 'IntersectionObserver'});
      expect([for (final s in said) if (!flat(mine).contains(s)) s], isEmpty);
    });

    test('nothing an answer is found by is in the question', () {
      // "You said “awake.” None of these do."
      for (final a in LandingLibrary.asks) {
        expect(a.q.toLowerCase(), contains(a.word));
        for (final f in a.found) {
          expect('${f.key} ${f.more}'.toLowerCase(), isNot(contains(a.word)), reason: a.q);
        }
      }
    });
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

  Future<LandingPageState> pump(WidgetTester tester, Size size, {bool still = false, bool dark = false, EdgeInsets inset = EdgeInsets.zero, double text = 1}) async {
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
          data: MediaQuery.of(context).copyWith(disableAnimations: still, padding: inset, viewPadding: inset, textScaler: TextScaler.linear(text)),
          child: RepaintBoundary(key: _shot, child: child),
        ),
        home: const LandingPage(),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 100));
    return tester.state<LandingPageState>(find.byType(LandingPage));
  }

  // The film runs by itself and the quill sways, so nothing here settles.
  Future<void> run(WidgetTester tester, double seconds) async {
    for (var i = 0; i < seconds * 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> done(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  /// The color at a place in the window, as it is drawn.
  Future<Color Function(double x, double y)> pixels(WidgetTester tester) async {
    late ByteData px;
    late int w;
    final rb = _shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final img = await rb.toImage();
      w = img.width;
      px = (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    });
    return (x, y) {
      final v = px.getUint32((y.floor() * w + x.floor()) * 4);
      return Color((v >> 8) | ((v & 0xFF) << 24));
    };
  }

  final menu = find.byKey(const ValueKey('menu')), next = find.byKey(const ValueKey('menu-next'));
  Finder inMenu(String s) => find.descendant(of: menu, matching: find.text(s));
  LandingMenuState menuOf(WidgetTester tester) => tester.state<LandingMenuState>(find.byType(LandingMenu));
  Color line(int i, {bool dark = false}) => BandTokens.of(landingBands[i], dark: dark).accent;
  Color ground(int i, {bool dark = false}) => BandTokens.of(landingBands[i], dark: dark).bg;
  Finder heading(String s) => find.byWidgetPredicate((w) => w is LandingHeading && w.text == s);

  for (final size in [const Size(320, 568), _phone, const Size(744, 1133), const Size(820, 1180), const Size(874, 402), const Size(1024, 1366), _tablet]) {
    testWidgets('the parts, in order, each on its band, at ${size.width.round()}', (tester) async {
      final page = await pump(tester, size);
      final parts = <Finder>[
        find.byType(LandingFilm),
        find.byType(LandingSay),
        heading(LandingCopy.reads),
        heading(LandingCopy.ask),
        find.byKey(const ValueKey('ask-0')),
        find.byKey(page.marks.sheet),
        heading(LandingCopy.study),
        heading(LandingCopy.questions),
        find.text(LandingCopy.answers.last.$1),
        find.byType(LandingClose),
        find.byType(LandingFooter),
      ];
      double y(Finder f) => tester.getTopLeft(f).dy;
      for (final (i, p) in parts.indexed) {
        expect(p, findsOneWidget, reason: '$p');
        if (i > 0) expect(y(p), greaterThan(y(parts[i - 1])), reason: '$p after ${parts[i - 1]}');
      }
      // the bands meet: nothing of the page is under none of them
      final bands = page.ink.bands;
      expect(bands, hasLength(landingBands.length));
      expect(bands.first.top, 0);
      for (var i = 1; i < bands.length; i++) {
        expect(bands[i].top, closeTo(bands[i - 1].foot, .01));
      }
      expect(bands.last.foot, closeTo(page.scroll.position.maxScrollExtent + size.height, .01));
      // five names where there is room for them; the one you are in where there is not
      expect(inMenu(LandingCopy.parts.first.name), size.width >= 1080 ? findsOneWidget : findsNothing);
      // the addressable sign-in page has its link in the foot
      expect(find.descendant(of: find.byType(LandingFooter), matching: find.text(LandingCopy.signIn)), findsOneWidget);
      expect(tester.takeException(), isNull);
      await done(tester);
    });
  }

  for (final dark in [false, true]) {
    testWidgets('every band is its own color, and so is the menu over it, ${dark ? 'dark' : 'light'}', (tester) async {
      final page = await pump(tester, _phone, dark: dark, inset: _phoneInset);
      final head = Lp.of(tester.element(menu)).head, p = page.scroll.position;
      for (final (i, b) in page.ink.bands.indexed) {
        p.jumpTo(math.min(b.top, p.maxScrollExtent));
        await run(tester, .3);
        final at = await pixels(tester), why = landingBands[i].name;
        expect(at(1, 20), ground(i, dark: dark), reason: '$why, behind the phone\'s clock');
        expect(at(1, head - 4), ground(i, dark: dark), reason: '$why, the menu');
        for (final x in [40.0, 380.0]) {
          expect(at(x, head + 1.5), line(i, dark: dark), reason: '$why, the page\'s line under it, at $x');
        }
        // the line is at one side of the page or the other
        expect([at(1, head + 40), at(400, head + 40)], contains(ground(i, dark: dark)), reason: '$why, under it');
        // and it has the band's name
        final name = i > 1 && i <= 6 ? LandingCopy.parts[i - 2].name : null;
        if (name == null) {
          expect(find.descendant(of: menu, matching: find.byWidgetPredicate((w) => w is KitLogo && w.part == KitLogoPart.name)), findsOneWidget, reason: why);
        } else {
          expect(inMenu(name), findsOneWidget, reason: why);
          final b = tester.getRect(inMenu(name));
          for (final x in [b.left - 1, b.center.dx, b.right + 1]) {
            expect(at(x, head + 4.8), line(i, dark: dark), reason: '$why, thicker under its name, at $x');
          }
          expect(at(b.left - 5, head + 4.8), isNot(line(i, dark: dark)), reason: '$why, and only there');
        }
      }
      await done(tester);
    });

    testWidgets('five names on an iPad, the line thick under the one you are in and the quill at its end, ${dark ? 'dark' : 'light'}', (tester) async {
      final page = await pump(tester, _tablet, dark: dark);
      final head = Lp.of(tester.element(menu)).head;
      for (final here in [1, 2, 4, 6, 7]) {
        page.scroll.jumpTo(math.min(page.ink.bands[here].top, page.scroll.position.maxScrollExtent));
        await run(tester, .3);
        final at = await pixels(tester);
        for (final (i, part) in LandingCopy.parts.indexed) {
          final up = i + landingNamed == here, b = tester.getRect(inMenu(part.name)), why = '${part.name}, from band $here';
          expect(at(b.center.dx, head + 1.5), line(here, dark: dark), reason: '$why, the line under it');
          expect(at(b.center.dx, head + 4.8) == line(here, dark: dark), up, reason: '$why, thick');
          expect(at(b.right + 16, head - 12) == line(here, dark: dark), up, reason: '$why, the quill');
        }
      }
      await done(tester);
    });
  }

  // Xavier 2026-12-30: "We might need to shrink each page so that you can view the whole thing on one screen."
  for (final (size, inset) in [
    (_phone, _phoneInset), (const Size(375, 667), const EdgeInsets.only(top: 20)), (const Size(375, 812), const EdgeInsets.only(top: 50, bottom: 34)), (const Size(360, 800), const EdgeInsets.only(top: 24, bottom: 24)), (const Size(390, 844), const EdgeInsets.only(top: 47, bottom: 34)), (const Size(440, 956), _phoneInset), //
    (const Size(744, 1133), const EdgeInsets.only(top: 24, bottom: 20)), (const Size(820, 1180), const EdgeInsets.only(top: 24, bottom: 20)), (const Size(1180, 820), const EdgeInsets.only(top: 24, bottom: 20)),
    (const Size(1024, 1366), const EdgeInsets.only(top: 24, bottom: 20)), (_tablet, const EdgeInsets.only(top: 24, bottom: 20)),
  ]) {
    testWidgets('a part is one window, and written by the time it stands there, at ${size.width.round()} x ${size.height.round()}', (tester) async {
      final page = await pump(tester, size, inset: inset), bands = page.ink.bands, end = page.scroll.position.maxScrollExtent;
      for (var i = 1; i < 7; i++) {
        expect(bands[i].foot - bands[i].top, closeTo(size.height, .01), reason: landingBands[i].name);
      }
      expect(bands.last.foot - bands.last.top, closeTo(size.height + 8, .01), reason: 'the last, with its edge just out of the window');
      for (final (what, band) in [(InkPass.stand, 1), (InkPass.read, 2), (InkPass.key0, 3), (InkPass.key2, 3), (InkPass.word, 4), (InkPass.hop, 5)]) {
        page.scroll.jumpTo(bands[band].top);
        await run(tester, 5);
        final lights = page.ink.lights[what]!.take(what == InkPass.stand ? LandingMarks.stood(Lp.of(tester.element(menu))) : 999);
        expect([for (final (n, l) in lights.indexed) if (!l.on) n], isEmpty, reason: '$what, with its part in the window');
      }
      // nothing of a part is under the phone's home bar
      for (final (i, part) in [LandingSay, LandingReads, LandingAsk, LandingLetter, LandingStudy, LandingQuestions].indexed) {
        page.scroll.jumpTo(math.min(bands[i + 1].top, end));
        await tester.pump();
        for (final e in find.descendant(of: find.byType(part), matching: find.byType(RichText)).evaluate()) {
          final p = e.renderObject! as RenderBox, b = p.localToGlobal(Offset.zero) & p.size;
          expect(b.bottom, lessThanOrEqualTo(size.height - inset.bottom), reason: '$part');
          expect(b.top, greaterThanOrEqualTo(Lp.of(tester.element(menu)).head), reason: '$part');
        }
      }
      expect(tester.takeException(), isNull);
      await done(tester);
    });
  }

  testWidgets('the line crosses from the film to the headline in one piece, between pixels too', (tester) async {
    for (final dark in [false, true]) {
      final page = await pump(tester, _phone, dark: dark, inset: _phoneInset);
      final edge = page.ink.bands[1].top, ink = line(0, dark: dark);
      expect(line(1, dark: dark), ink, reason: 'one color, so a seam would show');
      for (final part in [.25, .5, .75]) {
        page.scroll.jumpTo((edge - 400).floorToDouble() + part);
        await run(tester, 1.5);
        final y = (edge - page.scroll.offset).floor(), at = await pixels(tester);
        final x = [for (var x = 401; x > 300; x--) if (at(x + .5, y - 3.0) == ink && at(x - .5, y - 3.0) == ink) x].first;
        for (var d = -3; d <= 3; d++) {
          expect(at(x - .5, y + d + .0), ink, reason: 'at $part, $d from the edge');
        }
      }
      await done(tester);
    }
  });

  testWidgets('at the page\'s top the rule under the menu is the line itself', (tester) async {
    final page = await pump(tester, _phone, inset: _phoneInset), head = Lp.of(tester.element(menu)).head;
    await run(tester, 1);
    final rule = find.descendant(of: menu, matching: find.byWidgetPredicate((w) => w is Positioned && w.height == landingRule));
    expect(rule, findsNothing);
    expect((await pixels(tester))(200, head + 1.5), line(0));
    page.scroll.jumpTo(120);
    await run(tester, .3);
    expect(rule, findsOneWidget);
    expect((await pixels(tester))(200, head + 1.5), line(0));
    await done(tester);
  });

  testWidgets('the menu changes where the page does, at the very edge', (tester) async {
    final page = await pump(tester, _phone, inset: _phoneInset);
    final head = Lp.of(tester.element(menu)).head;
    for (var i = 1; i < landingBands.length - 1; i++) {
      page.scroll.jumpTo(page.ink.bands[i].top - head + 30);
      await run(tester, .2);
      expect(next, findsOneWidget);
      final at = await pixels(tester);
      expect(at(1, head - 34), ground(i - 1), reason: 'over the edge, the band going');
      expect(at(1, head - 26), ground(i), reason: 'under it, the band coming');
      expect(at(200, head + 1.5), line(i), reason: 'and its line');
      if (i >= landingNamed) expect(find.descendant(of: next, matching: find.text(LandingCopy.parts[i - landingNamed].name)), findsOneWidget);
    }
    // off the edge there is one again
    page.scroll.jumpTo(page.ink.bands[2].top + 200);
    await run(tester, .2);
    expect(next, findsNothing);
    await done(tester);
  });

  testWidgets('the phone\'s own clock reads on the band behind it', (tester) async {
    for (final dark in [false, true]) {
      final page = await pump(tester, _phone, dark: dark, inset: _phoneInset);
      for (final (i, b) in page.ink.bands.indexed.take(7)) {
        page.scroll.jumpTo(b.top);
        await run(tester, .1);
        final deep = dark || {Band.cobalt, Band.plum}.contains(landingBands[i]);
        expect(SystemChrome.latestStyle!.statusBarBrightness, deep ? Brightness.dark : Brightness.light, reason: landingBands[i].name);
      }
      await done(tester);
    }
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  group('the names, let down', () {
    /// The name of the part you are in, beside the mark.
    Future<void> press(WidgetTester tester) async {
      final b = tester.getRect(menu);
      await tester.tapAt(Offset(b.left + 90, Lp.of(tester.element(menu)).safe.top + 28));
      await run(tester, .6);
    }

    Finder strip(String s) => find.descendant(of: find.byType(LandingMenu), matching: find.text(s));

    testWidgets('are strips of their parts\' colors, over the page, and one takes you to it', (tester) async {
      final page = await pump(tester, _phone, inset: _phoneInset);
      expect(strip('Questions'), findsNothing);
      await press(tester);
      expect(menuOf(tester).down, isTrue);
      final at = await pixels(tester);
      for (final (i, part) in LandingCopy.parts.indexed) {
        final b = tester.getRect(strip(part.name));
        expect(at(1, b.center.dy), ground(i + 2), reason: part.name);
        if (i > 0) expect(b.top, greaterThan(tester.getRect(strip(LandingCopy.parts[i - 1].name)).bottom));
      }
      await tester.tap(strip('Study'));
      await run(tester, 3);
      expect(page.scroll.offset, closeTo(page.ink.bands[5].top, 1));
      expect(menuOf(tester).down, isFalse);
      expect(strip('Questions'), findsNothing, reason: 'and they are gone');
      await done(tester);
    });

    testWidgets('go at a second press, a press anywhere else, a scroll, and Back', (tester) async {
      final page = await pump(tester, _phone, inset: _phoneInset);
      page.go(4);
      await run(tester, 3);
      Future<void> gone(String how) async {
        await run(tester, .6);
        expect(menuOf(tester).down, isFalse, reason: how);
        expect(strip('Questions'), findsNothing, reason: how);
      }

      await press(tester);
      expect(menuOf(tester).down, isTrue);
      await press(tester);
      await gone('a second press');

      await press(tester);
      await tester.tapAt(const Offset(200, 800));
      await gone('a press on the page');

      await press(tester);
      final y = page.scroll.offset;
      await tester.dragFrom(const Offset(200, 800), const Offset(0, -120));
      await gone('a scroll');
      expect(page.scroll.offset, greaterThan(y), reason: 'and the page moved');

      await press(tester);
      expect(await tester.binding.handlePopRoute(), isTrue);
      await gone('Back');
      expect(find.byType(LandingPage), findsOneWidget, reason: 'and the page is still there');
      await done(tester);
    });

    testWidgets('stand under the menu of an iPad held upright, no wider than they need', (tester) async {
      await pump(tester, const Size(820, 1180), inset: const EdgeInsets.only(top: 24));
      await press(tester);
      expect(menuOf(tester).down, isTrue);
      final at = await pixels(tester), y = tester.getRect(strip('Asking')).center.dy;
      expect(at(200, y), ground(3));
      expect(at(500, y), isNot(ground(3)), reason: 'the page beside them');
      await done(tester);
    });
  });

  testWidgets('one button at a time on a phone: Sign in, then the way in once the headline\'s has gone by', (tester) async {
    final page = await pump(tester, _phone, inset: _phoneInset);
    expect(inMenu(LandingCopy.signIn).hitTestable(), findsOneWidget);
    expect(inMenu(LandingCopy.start).hitTestable(), findsNothing);
    page.scroll.jumpTo(page.ink.bands[2].top);
    await run(tester, .3);
    expect(inMenu(LandingCopy.signIn).hitTestable(), findsNothing);
    expect(inMenu(LandingCopy.start).hitTestable(), findsOneWidget);
    await done(tester);
  });

  testWidgets('a name lands on its part', (tester) async {
    final page = await pump(tester, _tablet);
    for (final (i, part) in LandingCopy.parts.indexed) {
      await tester.tap(inMenu(part.name));
      await run(tester, 3);
      expect(page.scroll.offset, closeTo(page.ink.bands[i + 2].top, 1), reason: part.name);
    }
    await tester.tapAt(const Offset(110, 37)); // the mark
    await run(tester, 3);
    expect(page.scroll.offset, 0);
    await done(tester);
  });

  testWidgets('a tap on the phone\'s clock goes back to the top', (tester) async {
    final page = await pump(tester, _phone, inset: _phoneInset);
    page.scroll.jumpTo(page.ink.bands[3].top);
    await run(tester, .3);
    // iOS says so by a message of its own, not by a touch
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      SystemChannels.statusBar.name,
      SystemChannels.statusBar.codec.encodeMethodCall(const MethodCall('handleScrollToTop')),
      (_) {},
    );
    await run(tester, 2);
    expect(page.scroll.offset, 0);
    await done(tester);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  // Xavier 2026-12-22: "change the background so when I scroll up to refresh it
  // doesn't look different".
  for (final dark in [false, true]) {
    testWidgets('past its ends the page is still its own color, ${dark ? 'dark' : 'light'}', (tester) async {
      final page = await pump(tester, _phone, dark: dark, inset: _phoneInset);
      Future<double> pull(double by) async {
        final film = find.byType(LandingFilm), rest = tester.getTopLeft(film).dy;
        final hand = await tester.startGesture(const Offset(200, 500));
        for (var i = 0; i < 12; i++) {
          await hand.moveBy(Offset(0, by));
          await tester.pump(const Duration(milliseconds: 16));
        }
        final gone = tester.getTopLeft(film).dy - rest;
        addTearDown(() async => hand.up());
        return gone;
      }

      final down = await pull(30);
      expect(down, greaterThan(60), reason: 'the pull uncovers something');
      final at = await pixels(tester);
      for (var y = 0; y < down; y += 4) {
        for (var x = 0; x < 402; x += 9) {
          expect(at(x + .5, y + .5), ground(0, dark: dark), reason: 'over the menu, at $x, $y');
        }
      }
      expect(tester.getTopLeft(inMenu(LandingCopy.signIn)).dy, greaterThan(62 + down), reason: 'the menu goes with the page');
      await done(tester);

      await pump(tester, _phone, dark: dark, inset: _phoneInset).then((p) => p.scroll.jumpTo(p.scroll.position.maxScrollExtent));
      await run(tester, .3);
      final up = -await pull(-30);
      expect(up, greaterThan(60));
      final under = await pixels(tester);
      for (var y = 874 - up.floor() + 2; y < 874; y += 4) {
        for (var x = 0; x < 402; x += 9) {
          expect(under(x + .5, y + .5), ground(7, dark: dark), reason: 'under the foot, at $x, $y');
        }
      }
      expect(page.mounted, isFalse);
      await done(tester);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
  }

  // The page always comes to rest at its foot. Web's gate asks the same (`onLast`, and the edge behind the menu).
  testWidgets('the end: one color behind the menu, and the last quill on none of the last words', (tester) async {
    for (final (size, inset) in [
      (_phone, _phoneInset), (const Size(320, 568), EdgeInsets.zero), (const Size(430, 932), EdgeInsets.zero), (const Size(440, 956), _phoneInset), //
      (const Size(600, 960), EdgeInsets.zero), (const Size(639, 1024), const EdgeInsets.only(top: 24, bottom: 20)), (const Size(744, 1133), const EdgeInsets.only(top: 24, bottom: 20)),
      (const Size(756, 860), EdgeInsets.zero), (const Size(820, 1180), const EdgeInsets.only(top: 24, bottom: 20)), (const Size(874, 402), const EdgeInsets.only(left: 62, right: 62, bottom: 20)),
      (const Size(1000, 850), EdgeInsets.zero), (const Size(1180, 820), const EdgeInsets.only(top: 24, bottom: 20)), (const Size(1024, 1366), const EdgeInsets.only(top: 24, bottom: 20)), (_tablet, EdgeInsets.zero),
    ]) {
      final page = await pump(tester, size, inset: inset), why = '${size.width.round()} x ${size.height.round()}';
      page.scroll.jumpTo(page.scroll.position.maxScrollExtent);
      await run(tester, .3);
      expect(next, findsNothing, reason: why);
      expect(tester.getSize(find.byType(LandingFooter)).height, closeTo(Lp.of(tester.element(menu)).foot, size.width < 360 ? 60 : .01), reason: why);

      final ink = page.ink, end = page.scroll.offset, quill = KitQuill.path, words = <Rect>[];
      for (final part in [LandingClose, LandingFooter]) {
        for (final e in find.descendant(of: find.byType(part), matching: find.byType(RichText)).evaluate()) {
          final p = e.renderObject! as RenderParagraph;
          for (final b in p.getBoxesForSelection(TextSelection(baseOffset: 0, extentOffset: p.text.toPlainText().length))) {
            words.add(b.toRect().shift(p.localToGlobal(Offset(0, end))));
          }
        }
      }
      expect(words.length, greaterThan(7), reason: why);
      final on = <double>[for (var y = math.max(0.0, end - size.height); y <= end; y += 3) if (() {
        final q = ink.rests(ink.line!.reach(y)), k = q.q / 512, c = math.cos(-q.turn), s = math.sin(-q.turn);
        return words.where((w) => w.bottom > y && w.top < y + size.height).any((w) {
          for (var x = w.left + 1; x <= w.right; x += 3) {
            for (final f in const [.35, .55, .75]) {
              final dx = x - q.x, dy = w.top + w.height * f - q.y;
              if (quill.contains(Offset((dx * c - dy * s) / k + inkCap.dx, (dx * s + dy * c) / k + inkCap.dy))) return true;
            }
          }
          return false;
        });
      }()) y];
      expect(on.length * 3, lessThanOrEqualTo(size.height * .05 + 6), reason: '$why, stopped at $on of $end');
      expect(on.where((y) => y > end - 24), isEmpty, reason: '$why, at rest');
      await done(tester);
    }
  });

  testWidgets('a window turned on its side keeps the reader\'s place', (tester) async {
    final page = await pump(tester, const Size(1024, 768));
    for (final i in [3, 6]) {
      tester.view.physicalSize = const Size(1024, 768) * 2;
      await run(tester, .2);
      final was = page.ink.bands[i];
      page.scroll.jumpTo(was.top + (was.foot - was.top) * .4);
      await run(tester, .2);
      tester.view.physicalSize = const Size(768, 1024) * 2;
      await run(tester, .2);
      final now = page.ink.bands[i];
      expect(now.top, isNot(closeTo(was.top, 50)), reason: 'it is laid out again');
      expect((page.scroll.offset - now.top) / (now.foot - now.top), closeTo(.4, .02), reason: LandingCopy.parts[i - 2].name);
    }
    expect(tester.takeException(), isNull);
    await done(tester);
  });

  group('the pen turns on', () {
    testWidgets('nothing until it has gone by, and the letter word by word, its title first', (tester) async {
      final page = await pump(tester, _phone, inset: _phoneInset);
      final words = page.ink.lights[InkPass.word]!;
      await run(tester, 2);
      for (final what in InkPass.values) {
        expect(page.ink.lights[what]!.where((l) => l.on), isEmpty, reason: '$what, at the top of the page');
      }
      final sheet = page.scroll.offset + tester.getRect(find.byKey(page.marks.sheet)).top;
      var seen = 0, partly = 0;
      for (var y = sheet - 760; y < sheet + 300; y += 60) {
        page.scroll.jumpTo(y);
        await run(tester, 1.2);
        final on = [for (final l in words) l.on], n = on.where((o) => o).length;
        expect(on.take(n), everyElement(isTrue), reason: 'in the order they are read, at $y');
        expect(n, greaterThanOrEqualTo(seen));
        if (n > 0 && n < on.length) partly++;
        seen = n;
      }
      expect(partly, greaterThan(3), reason: 'it is written as the page goes by');
      expect(seen, words.length);
      await done(tester);
    });

    testWidgets('each kind it reads, its answers and its days as it comes to them', (tester) async {
      final page = await pump(tester, _phone, inset: _phoneInset);
      for (final (what, band) in [(InkPass.stand, 1), (InkPass.read, 2), (InkPass.key0, 3), (InkPass.key2, 3), (InkPass.hop, 5)]) {
        // a phone's shelf holds three
        final lights = page.ink.lights[what]!.take(what == InkPass.stand ? 3 : 99), b = page.ink.bands[band];
        for (var y = math.max(page.scroll.offset, b.top - 500); y < b.foot; y += 200) {
          page.scroll.jumpTo(y);
          await run(tester, .8);
        }
        expect(lights.where((l) => !l.on), isEmpty, reason: '$what, after');
      }
      await done(tester);
    });

    testWidgets('a new question\'s answers, from the first', (tester) async {
      final page = await pump(tester, _phone, inset: _phoneInset);
      page.scroll.jumpTo(page.ink.bands[3].top + 40);
      await run(tester, 4);
      expect(page.ink.lights[InkPass.key0]!.every((l) => l.on), isTrue);
      final (was, now) = (LandingLibrary.asks[0], LandingLibrary.asks[1]);
      expect(find.text(was.found[0].key, findRichText: true), findsOneWidget);
      // the questions are one row, that a finger moves
      expect(tester.getRect(find.byKey(const ValueKey('ask-1'))).right, greaterThan(402));
      await tester.drag(find.byKey(const ValueKey('ask-0')), const Offset(-260, 0));
      await run(tester, 1);
      expect(page.scroll.offset, page.ink.bands[3].top + 40, reason: 'and the page stays where it is');
      await tester.tap(find.byKey(const ValueKey('ask-1')));
      await tester.pump(const Duration(milliseconds: 20));
      expect(find.text(was.found[0].key, findRichText: true), findsNothing);
      expect(find.text(now.found[0].key, findRichText: true), findsOneWidget);
      expect(find.textContaining('You said “${now.word}.”'), findsOneWidget);
      expect(page.ink.lights[InkPass.key0]!.where((l) => l.on), isEmpty, reason: 'gone over again');
      await run(tester, 4);
      expect(page.ink.lights[InkPass.key0]!.every((l) => l.on), isTrue);
      await done(tester);
    });
  });

  group('with a keyboard', () {
    Future<void> press(WidgetTester tester, LogicalKeyboardKey key, {bool shift = false}) async {
      if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(key);
      if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await run(tester, .2);
    }

    Rect at() => FocusManager.instance.primaryFocus!.rect;
    bool on(WidgetTester tester, Finder f) => tester.getRect(f).overlaps(at());

    testWidgets('all there is to press is come to, the menu first, and none of it under the menu', (tester) async {
      final page = await pump(tester, _tablet);
      final head = Lp.of(tester.element(menu)).head;
      void clear(String why) => expect(at().bottom < head || (at().top >= head + landingRule && at().bottom <= 1024), isTrue, reason: '$why: ${at()}');
      // the mark, five names and two ways in · the film's button and its track · the headline's button ·
      // three questions · the close's · the foot's mark, two links and two themes
      const stops = 20;
      final seen = <double>[];
      for (var i = 0; i < stops; i++) {
        await press(tester, LogicalKeyboardKey.tab);
        clear('$i');
        if (i == 7) expect(page.scroll.offset, 0, reason: 'the menu does not move the page');
        seen.add(i < 8 ? at().left : page.scroll.offset + at().top);
      }
      for (var i = 1; i < stops; i++) {
        if (i != 8) expect(seen[i], greaterThan(seen[i - 1] - 50), reason: '$i, in the order it is read');
      }
      expect(at().top + page.scroll.offset, greaterThan(page.ink.bands.last.top), reason: 'the foot is the last of it');
      await press(tester, LogicalKeyboardKey.tab);
      expect(at().bottom, lessThan(head), reason: 'and round again');
      for (var i = 0; i < stops; i++) {
        await press(tester, LogicalKeyboardKey.tab, shift: true);
        clear('$i back');
      }
      await done(tester);
    });

    testWidgets('the names are let down on the part you are in, and go when it leaves them or at Escape', (tester) async {
      final page = await pump(tester, const Size(820, 1180));
      Finder strip(String s) => find.descendant(of: find.byType(LandingMenu), matching: find.text(s));
      page.go(4);
      await run(tester, 3);
      await press(tester, LogicalKeyboardKey.tab);
      await press(tester, LogicalKeyboardKey.tab);
      final button = at();
      Future<void> down() async {
        await press(tester, LogicalKeyboardKey.enter);
        await run(tester, .6);
        expect(menuOf(tester).down, isTrue);
      }

      await down();
      expect(on(tester, strip('The letter').last), isTrue);
      await press(tester, LogicalKeyboardKey.escape);
      expect(menuOf(tester).down, isFalse);
      expect(at(), button, reason: 'it is back on the button');

      await run(tester, .6);
      await down();
      for (final name in ['Study', 'Questions']) {
        await press(tester, LogicalKeyboardKey.tab);
        expect(on(tester, strip(name)), isTrue, reason: name);
      }
      await press(tester, LogicalKeyboardKey.tab);
      expect(menuOf(tester).down, isFalse, reason: 'it went on to the page');
      await done(tester);
    });

    testWidgets('and one is chosen', (tester) async {
      final page = await pump(tester, const Size(820, 1180));
      await press(tester, LogicalKeyboardKey.tab);
      await press(tester, LogicalKeyboardKey.tab);
      await press(tester, LogicalKeyboardKey.space);
      await run(tester, .6);
      await press(tester, LogicalKeyboardKey.tab); // from the first name to the second
      await press(tester, LogicalKeyboardKey.enter);
      await run(tester, 3);
      expect(menuOf(tester).down, isFalse);
      expect(page.scroll.offset, closeTo(page.ink.bands[3].top, 1));
      await done(tester);
    });
  });

  testWidgets('less motion: all of it is there at once, and nothing moves by itself', (tester) async {
    for (final size in [_phone, _tablet]) {
      final page = await pump(tester, size, still: true);
      for (final what in InkPass.values) {
        expect(page.ink.lights[what]!.every((l) => l.on && l.value == 1), isTrue, reason: '$what at $size');
      }
      expect(tester.binding.transientCallbackCount, 0);
      page.go(4);
      await tester.pump();
      expect(page.scroll.offset, page.ink.bands[4].top, reason: 'a link is a jump');
      expect(tester.binding.transientCallbackCount, 0);
      if (size == _phone) {
        await tester.tapAt(const Offset(90, 28));
        await tester.pump();
        await tester.pump();
        expect(find.descendant(of: find.byType(LandingMenu), matching: find.text('Questions')), findsOneWidget, reason: 'the names, with no slide');
      }
      await done(tester);
    }
  });

  testWidgets('larger text still fits, on a phone and on the smallest', (tester) async {
    for (final size in [_phone, const Size(320, 568)]) {
      final page = await pump(tester, size, text: 1.8, inset: const EdgeInsets.only(top: 20));
      final p = page.scroll.position;
      for (var y = 0.0; y < p.maxScrollExtent; y += size.height * .8) {
        p.jumpTo(y);
        await run(tester, .1);
      }
      expect(tester.takeException(), isNull, reason: '$size');
      await done(tester);
    }
  });

  testWidgets('to a screen reader: the menu, then the film, then a page of headings', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester, _phone, still: true, inset: _phoneInset);
    // all of it, the part below the window too, in the order it is read
    List<String> say(SemanticsNode n) => [if (n.label.isNotEmpty) n.label, for (final c in n.debugListChildrenInOrder(DebugSemanticsDumpOrder.traversalOrder)) ...say(c)];
    final read = say(tester.getSemantics(find.byType(LandingPage)));
    int at(String s) => read.indexWhere((l) => l.contains(s));
    expect(read.first, LandingCopy.toTop);
    final order = [
      'NoteLetter${LandingCopy.partsMore}', LandingCopy.signIn, LandingCopy.play, LandingCopy.position, LandingCopy.headline, LandingCopy.headlineLede, LandingCopy.from, LandingCopy.reads, 'Books',
      LandingCopy.ask, LandingLibrary.asks[0].q, LandingLibrary.asks[0].found[0].key, LandingCopy.letter, LandingLibrary.letterTitle, LandingCopy.study,
      LandingCopy.questions, 'Give it something to read.', LandingCopy.backToTop, LandingCopy.privacy, 'Dark', //
    ];
    for (final (i, s) in order.indexed) {
      expect(at(s), greaterThanOrEqualTo(0), reason: s);
      if (i > 0) expect(at(s), greaterThan(at(order[i - 1])), reason: '$s after ${order[i - 1]}');
    }
    for (final s in [LandingCopy.headline, LandingCopy.reads, 'Books', LandingCopy.ask, LandingCopy.letter, LandingCopy.study, LandingCopy.questions, 'What does it cost?', 'Give it something to read.']) {
      expect(tester.getSemantics(find.bySemanticsLabel(s).first).flagsCollection.isHeader, isTrue, reason: s);
    }
    handle.dispose();
    await done(tester);
  });

  // LANDING_FRAMES=<dir> flutter test test/contract/landing_test.dart --plain-name 'review frames'
  // LANDING_SIZES=phone,small,android,se,side,upright,tablet   LANDING_DARK=1 for the dark too
  final out = Platform.environment['LANDING_FRAMES'];
  testWidgets('writes the review frames', (tester) async {
    Directory(out!).createSync(recursive: true);
    // as it is drawn: a test's shadows are solid, and it has no icons
    debugDisableShadows = false;
    addTearDown(() => debugDisableShadows = true);
    final icons = File('${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf').readAsBytesSync();
    await tester.runAsync((FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(icons)))).load);
    const sizes = {
      'phone': (_phone, _phoneInset),
      'small': (Size(320, 568), EdgeInsets.only(top: 20)),
      'android': (Size(360, 800), EdgeInsets.only(top: 24, bottom: 24)),
      'se': (Size(375, 667), EdgeInsets.only(top: 20)),
      'side': (Size(874, 402), EdgeInsets.only(left: 62, right: 62, bottom: 20)),
      'upright': (Size(820, 1180), EdgeInsets.only(top: 24, bottom: 20)),
      'tablet': (_tablet, EdgeInsets.only(top: 24, bottom: 20)),
    };
    for (final name in (Platform.environment['LANDING_SIZES'] ?? 'phone').split(',')) {
      for (final dark in Platform.environment['LANDING_DARK'] == '1' ? [false, true] : [false]) {
        final (size, inset) = sizes[name]!;
        final page = await pump(tester, size, inset: inset, dark: dark);
        Future<void> save(String what) async {
          final rb = _shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          await tester.runAsync(() async {
            final img = await rb.toImage(pixelRatio: 2);
            final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
            File('$out/$name-$what${dark ? '-dark' : ''}.png').writeAsBytesSync(bytes!.buffer.asUint8List());
          });
        }

        await run(tester, 2.5);
        await save('00');
        final p = page.scroll.position, step = (size.height - inset.top - 60) * .86;
        var i = 1;
        for (var y = step; y < p.maxScrollExtent + step; y += step) {
          p.jumpTo(y.clamp(0, p.maxScrollExtent));
          await run(tester, 2);
          await save('$i'.padLeft(2, '0'));
          i++;
        }
        // each part from its top, for beside web's
        for (final (k, b) in page.ink.bands.indexed) {
          p.jumpTo(math.min(b.top, p.maxScrollExtent));
          await run(tester, 2);
          await save('band$k');
        }
        if (size.width < 1080) {
          // the names, let down over asking
          p.jumpTo(page.ink.bands[3].top + 120);
          await run(tester, 2);
          await tester.tapAt(tester.getCenter(inMenu(LandingCopy.parts[1].name)));
          await run(tester, .6);
          await save('names');
        }
        await done(tester);
      }
    }
    debugDisableShadows = true;
  }, skip: out == null, timeout: const Timeout(Duration(minutes: 5)));
}
