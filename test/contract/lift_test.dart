// component-kit §49 — Lift (UI-only at 5.110.0; QUEUE F-225).
//
// Anything you can press rises 5, turns −0.5° and casts a deeper shadow under
// a hover, keyboard focus or a held press; nothing at rest changes; under
// reduced motion only the shadow comes; on the chrome it casts the chrome
// pair; a picker and the reader's card lift WHOLE. This suite holds:
//   - the tokens to theme.css, light and dark, read from its source;
//   - KitLift's behaviour: hover, a held press after the press delay, a quick
//     tap that never flickers, a scroll that lets go, disabled, reduced
//     motion, the chrome pair, a whole and the targets inside it;
//   - that every kit press target composes it (one KitLift, never a copy);
//   - that no press-shrink is left: a control that scaled under a press
//     lifts instead.
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_app/theme/app_motion.dart';
import 'package:flutter_app/theme/app_shadows.dart';
import 'package:flutter_app/theme/tokens.dart';
import 'package:flutter_app/widgets/kit/kit.dart';
import 'package:flutter_test/flutter_test.dart';

final String _theme = File(
  '../NoteLetter-web/src/styles/theme.css',
).readAsStringSync();

/// Every value [name] is given in theme.css, in source order — `:root` (light)
/// first, then the `.dark` block.
List<String> _values(String name) => [
      for (final m in RegExp('$name:\\s*([^;]+);').allMatches(_theme))
        m.group(1)!.trim(),
    ];

/// One CSS shadow: `[inset] x y [blur [spread]] rgba(...)`.
typedef _Css = ({bool inset, List<double> len, Color color});

Color _rgba(String s) {
  final m = RegExp(r'rgba\(([^)]+)\)').firstMatch(s)!;
  final p = m.group(1)!.split(',').map((x) => double.parse(x.trim())).toList();
  return Color.fromRGBO(p[0].round(), p[1].round(), p[2].round(), p[3]);
}

List<_Css> _shadows(String value) {
  final parts = <String>[];
  var depth = 0, start = 0;
  for (var i = 0; i < value.length; i++) {
    if (value[i] == '(') depth++;
    if (value[i] == ')') depth--;
    if (value[i] == ',' && depth == 0) {
      parts.add(value.substring(start, i));
      start = i + 1;
    }
  }
  parts.add(value.substring(start));
  return [
    for (final p in parts)
      (
        inset: p.contains('inset'),
        len: [
          for (final m in RegExp(r'(-?[\d.]+)(px)?(?=\s|$)')
              .allMatches(p.replaceAll(RegExp(r'rgba\([^)]*\)'), '')))
            double.parse(m.group(1)!),
        ],
        color: _rgba(p),
      ),
  ];
}

/// The 8-bit alpha a CSS alpha resolves to, as the tokens spell it.
int _a8(Color c) => (c.a * 255).round();

void _sameBox(List<BoxShadow> got, List<_Css> want, String what) {
  expect(got.length, want.length, reason: '$what: how many shadows');
  for (var i = 0; i < want.length; i++) {
    final w = want[i], g = got[i];
    final l = <double>[...w.len, 0, 0, 0, 0];
    expect(g.offset, Offset(l[0], l[1]), reason: '$what[$i] offset');
    expect(g.blurRadius, l[2], reason: '$what[$i] blur');
    expect(g.spreadRadius, l[3], reason: '$what[$i] spread');
    expect(g.color.r, closeTo(w.color.r, 0.002), reason: '$what[$i] colour');
    expect(g.color.g, closeTo(w.color.g, 0.002), reason: '$what[$i] colour');
    expect(g.color.b, closeTo(w.color.b, 0.002), reason: '$what[$i] colour');
    expect(_a8(g.color), _a8(w.color), reason: '$what[$i] alpha');
  }
}

void _sameType(Shadow got, String value, String what) {
  final m = RegExp(r'drop-shadow\(([^)]*\))\)').firstMatch(value)!;
  final w = _shadows(m.group(1)!).single;
  expect(got.offset, Offset(w.len[0], w.len[1]), reason: '$what offset');
  expect(got.blurRadius, w.len[2], reason: '$what blur');
  expect(_a8(got.color), _a8(w.color), reason: '$what alpha');
  expect(got.color.r, closeTo(w.color.r, 0.002), reason: '$what colour');
}

Widget _host(Widget child,
        {bool still = false, Brightness b = Brightness.light}) =>
    MaterialApp(
      theme: ThemeData(brightness: b),
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: still),
        child: Scaffold(body: Center(child: child)),
      ),
    );

const _box = SizedBox(width: 120, height: 40);

/// The lift a [KitLift] is drawing now, read off its Transform and painter.
({double rise, double turn, double shadow}) _read(WidgetTester tester,
    [Finder? of]) {
  final lift = of ?? find.byType(KitLift).first;
  final tf = tester.widget<Transform>(
      find.descendant(of: lift, matching: find.byType(Transform)).first);
  final m = tf.transform;
  final paint = find.descendant(of: lift, matching: find.byType(CustomPaint));
  var shadow = 0.0;
  for (final e in paint.evaluate()) {
    final p = (e.widget as CustomPaint).painter;
    if (p is KitLiftShadowPainter) shadow = p.lift;
  }
  return (
    rise: -m.getTranslation().y,
    turn: math.atan2(m.entry(1, 0), m.entry(0, 0)) * 180 / math.pi,
    shadow: shadow,
  );
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  group('§49 tokens are theme.css\'s', () {
    test('--lift-rise -5px and --lift-turn -0.5deg', () {
      expect(_values('--lift-rise').first, '-5px');
      expect(_values('--lift-turn').first, '-0.5deg');
      expect(AppMotion.liftRise, 5);
      expect(AppMotion.liftTurn, -0.5);
    });

    test('--shadow-lift, light and dark', () {
      final v = _values('--shadow-lift');
      expect(v.length, greaterThanOrEqualTo(2));
      _sameBox(AppShadows.liftLight, _shadows(v[0]), '--shadow-lift light');
      _sameBox(AppShadows.liftDark, _shadows(v[1]), '--shadow-lift dark');
      expect(Tokens.light.shadowLift, AppShadows.liftLight);
      expect(Tokens.dark.shadowLift, AppShadows.liftDark);
    });

    test('--lift-type, light and dark', () {
      final v = _values('--lift-type');
      _sameType(AppShadows.liftTypeLight, v[0], '--lift-type light');
      _sameType(AppShadows.liftTypeDark, v[1], '--lift-type dark');
      expect(Tokens.light.liftType, AppShadows.liftTypeLight);
      expect(Tokens.dark.liftType, AppShadows.liftTypeDark);
    });

    test('the chrome pair: --shadow-lift-chrome and --lift-type-chrome', () {
      final css = _shadows(_values('--shadow-lift-chrome').first);
      final inset = css.where((s) => s.inset).toList();
      expect(inset.length, 1, reason: 'one inner top light');
      expect(inset.single.len.take(3), [0, 1, 0]);
      expect(_a8(AppShadows.liftChromeInset), _a8(inset.single.color));
      _sameBox(AppShadows.liftChrome, css.where((s) => !s.inset).toList(),
          '--shadow-lift-chrome');
      _sameType(AppShadows.liftTypeChrome,
          _values('--lift-type-chrome').first, '--lift-type-chrome');
    });
  });

  group('KitLift', () {
    testWidgets('nothing at rest: no rise, no turn, no shadow',
        (tester) async {
      await tester.pumpWidget(_host(const KitLift(child: _box)));
      final r = _read(tester);
      expect(r.rise, 0);
      expect(r.turn, 0);
      expect(r.shadow, 0);
    });

    testWidgets('a pointer that hovers lifts it: 5 up, −0.5°, the shadow',
        (tester) async {
      await tester.pumpWidget(_host(const KitLift(child: _box)));
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(find.byType(KitLift)));
      await _settle(tester);
      final r = _read(tester);
      expect(r.rise, closeTo(5, 0.01));
      expect(r.turn, closeTo(-0.5, 0.01));
      expect(r.shadow, closeTo(1, 0.001));
      await mouse.moveTo(const Offset(1, 1));
      await _settle(tester);
      expect(_read(tester).rise, closeTo(0, 0.01),
          reason: 'it settles back when the pointer leaves');
    });

    testWidgets('a press HELD past the press delay lifts it — a finger too',
        (tester) async {
      await tester.pumpWidget(_host(const KitLift(child: _box)));
      final g = await tester.startGesture(tester.getCenter(find.byType(KitLift)));
      // In steps: a lift that started at once would be drawing by the second.
      for (var i = 0; i < 4; i++) {
        await tester.pump(kPressTimeout ~/ 5);
        expect(_read(tester).shadow, 0, reason: 'not before the press delay');
      }
      await _settle(tester);
      expect(_read(tester).rise, closeTo(5, 0.01));
      await g.up();
      await _settle(tester);
      expect(_read(tester).rise, closeTo(0, 0.01));
    });

    testWidgets('a quick tap opens without a flicker', (tester) async {
      var taps = 0;
      await tester.pumpWidget(_host(GestureDetector(
          onTap: () => taps++, child: const KitLift(child: _box))));
      final g = await tester.startGesture(tester.getCenter(find.byType(KitLift)));
      for (var i = 0; i < 4; i++) {
        await tester.pump(kPressTimeout ~/ 5);
        expect(_read(tester).shadow, 0, reason: 'a quick press shows nothing');
      }
      await g.up();
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 30));
        expect(_read(tester).shadow, 0, reason: 'never came up');
      }
      expect(taps, 1, reason: 'the lift never takes the tap');
    });

    testWidgets('a finger that moves past the slop is a scroll, and lets go',
        (tester) async {
      await tester.pumpWidget(_host(const KitLift(child: _box)));
      final at = tester.getCenter(find.byType(KitLift));
      final g = await tester.startGesture(at);
      await _settle(tester);
      expect(_read(tester).rise, closeTo(5, 0.01));
      await g.moveTo(at + const Offset(0, kTouchSlop + 4));
      await _settle(tester);
      expect(_read(tester).rise, closeTo(0, 0.01));
      await g.up();
    });

    testWidgets('disabled — or held — never lifts', (tester) async {
      await tester.pumpWidget(_host(const KitLift(enabled: false, child: _box)));
      final g = await tester.startGesture(tester.getCenter(find.byType(KitLift)));
      await _settle(tester);
      expect(_read(tester).shadow, 0);
      await g.up();
    });

    testWidgets('reduced motion: nothing moves, the shadow still comes',
        (tester) async {
      await tester.pumpWidget(_host(const KitLift(child: _box), still: true));
      final g = await tester.startGesture(tester.getCenter(find.byType(KitLift)));
      await _settle(tester);
      final r = _read(tester);
      expect(r.rise, 0);
      expect(r.turn, 0);
      expect(r.shadow, 1);
      await g.up();
    });

    testWidgets('the shadow is the theme\'s, and the chrome pair on the chrome',
        (tester) async {
      Future<List<BoxShadow>> held(Widget w, Brightness b) async {
        await tester.pumpWidget(_host(w, b: b));
        final g =
            await tester.startGesture(tester.getCenter(find.byType(KitLift)));
        await _settle(tester);
        final p = tester
            .widgetList<CustomPaint>(find.descendant(
                of: find.byType(KitLift), matching: find.byType(CustomPaint)))
            .map((c) => c.painter)
            .whereType<KitLiftShadowPainter>()
            .single;
        await g.up();
        await _settle(tester);
        return p.shadows;
      }

      expect(await held(const KitLift(child: _box), Brightness.light),
          AppShadows.liftLight);
      expect(await held(const KitLift(child: _box), Brightness.dark),
          AppShadows.liftDark);
      expect(
          await held(const KitLiftChrome(child: KitLift(child: _box)),
              Brightness.light),
          AppShadows.liftChrome,
          reason: 'black and deeper on the plum, in both themes');
    });

    testWidgets('the type face casts from the glyphs: no box',
        (tester) async {
      await tester.pumpWidget(_host(
          const KitLift(face: KitLiftFace.type, child: Text('Read the letter'))));
      final g = await tester.startGesture(tester.getCenter(find.byType(KitLift)));
      await _settle(tester);
      final glyph = tester.widget<KitLiftGlyphShadow>(
          find.byType(KitLiftGlyphShadow));
      expect(glyph.lift, closeTo(1, 0.001));
      expect(glyph.shadow, AppShadows.liftTypeLight);
      expect(
          find.descendant(
              of: find.byType(KitLift),
              matching: find.byWidgetPredicate((w) =>
                  w is CustomPaint && w.painter is KitLiftShadowPainter)),
          findsNothing);
      await g.up();
    });

    testWidgets('the row face takes the surface while it is up',
        (tester) async {
      await tester.pumpWidget(
          _host(const KitLift(face: KitLiftFace.row, child: _box)));
      final g = await tester.startGesture(tester.getCenter(find.byType(KitLift)));
      await _settle(tester);
      final p = tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((c) => c.painter)
          .whereType<KitLiftShadowPainter>()
          .single;
      expect(p.fill, Tokens.light.surface);
      expect(p.lift, closeTo(1, 0.001));
      await g.up();
    });

    testWidgets('a WHOLE lifts when a target inside is up; they never alone',
        (tester) async {
      const inner = Key('inner');
      await tester.pumpWidget(_host(const KitLift(
        whole: true,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          KitLift(key: inner, child: SizedBox(width: 60, height: 40)),
          SizedBox(width: 60, height: 40),
        ]),
      )));
      final g = await tester.startGesture(tester.getCenter(find.byKey(inner)));
      await _settle(tester);
      expect(_read(tester, find.byType(KitLift).first).rise, closeTo(5, 0.01));
      expect(
          find.descendant(
              of: find.byKey(inner), matching: find.byType(Transform)),
          findsNothing,
          reason: 'the target inside draws no lift of its own');
      await g.up();
    });
  });

  group('every kit press target composes KitLift', () {
    Finder liftIn(Type t) =>
        find.descendant(of: find.byType(t), matching: find.byType(KitLift));

    testWidgets('a button, an icon button, a chip', (tester) async {
      await tester.pumpWidget(_host(Column(children: [
        KitButton('Add a source', onPressed: () {}),
        KitIconButton(Icons.refresh, onPressed: () {}),
        KitFilterChip('Web clips', onPressed: () {}),
      ])));
      for (final t in [KitButton, KitIconButton, KitFilterChip]) {
        expect(liftIn(t), findsOneWidget, reason: '$t');
      }
    });

    testWidgets('a quiet text button lifts by its words (type face)',
        (tester) async {
      await tester.pumpWidget(_host(KitButton('Cancel',
          variant: KitButtonVariant.dangerText, onPressed: () {})));
      expect(tester.widget<KitLift>(liftIn(KitButton)).face, KitLiftFace.type);
    });

    testWidgets('a disabled button does not lift', (tester) async {
      await tester.pumpWidget(_host(const KitButton('Send')));
      expect(tester.widget<KitLift>(liftIn(KitButton)).enabled, isFalse);
    });

    testWidgets('a picker lifts WHOLE: segmented, List · Grid, theme',
        (tester) async {
      await tester.pumpWidget(_host(Column(children: [
        KitSegmented(
          groupLabel: 'Order by',
          segments: const [KitSegment('Recent'), KitSegment('A–Z')],
          selected: 0,
          onChanged: (_) {},
        ),
        KitSlideSwitch<String>(
          label: 'View',
          options: const [
            KitSlideOption('list', 'List'),
            KitSlideOption('grid', 'Grid'),
          ],
          value: 'list',
          onChanged: (_) {},
        ),
        KitThemeToggle(selected: 0, onChanged: (_) {}),
      ])));
      for (final t in [KitSegmented, KitSlideSwitch<String>, KitThemeToggle]) {
        final lifts = tester.widgetList<KitLift>(liftIn(t)).toList();
        expect(lifts.where((l) => l.whole), hasLength(1), reason: '$t');
      }
    });

    // `:is(.seg,.hx-sw,.theme-toggle)>button:not(.on):is(:hover,:active)`
    // takes --hover: the option under the hand TINTS while its track lifts.
    Color? fillOf(WidgetTester tester, String label) {
      final box = tester.widget<AnimatedContainer>(find
          .ancestor(of: find.text(label), matching: find.byType(AnimatedContainer))
          .first);
      return (box.decoration as BoxDecoration?)?.color;
    }

    testWidgets('a finger held on List · Grid\'s option tints it, inside the '
        'whole that lifts', (tester) async {
      await tester.pumpWidget(_host(KitSlideSwitch<String>(
        label: 'View',
        options: const [
          KitSlideOption('list', 'List'),
          KitSlideOption('grid', 'Grid'),
        ],
        value: 'list',
        onChanged: (_) {},
      )));
      await _settle(tester);
      final t = Tokens.of(tester.element(find.text('Grid')));
      expect(fillOf(tester, 'Grid'), isNot(t.hover), reason: 'at rest');
      final g = await tester.startGesture(tester.getCenter(find.text('Grid')));
      await _settle(tester);
      expect(fillOf(tester, 'Grid'), t.hover, reason: 'held: it tints');
      final whole = find.byWidgetPredicate((w) => w is KitLift && w.whole);
      expect(_read(tester, whole).rise, closeTo(5, 0.01),
          reason: 'the switch rises whole');
      final opt = find.ancestor(of: find.text('Grid'), matching: find.byType(KitDTap));
      for (final e in find
          .descendant(of: opt.first, matching: find.byType(Transform))
          .evaluate()) {
        expect((e.widget as Transform).transform.getTranslation().y, 0,
            reason: 'the option never rises out of its track');
      }
      await g.up();
      await _settle(tester);
      expect(fillOf(tester, 'Grid'), isNot(t.hover), reason: 'let go');
    });

    testWidgets('a segmented option tints under a mouse; the chosen never does',
        (tester) async {
      await tester.pumpWidget(_host(KitSegmented(
        groupLabel: 'Order by',
        segments: const [KitSegment('Recent'), KitSegment('A–Z')],
        selected: 0,
        onChanged: (_) {},
      )));
      final t = Tokens.of(tester.element(find.text('A–Z')));
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(tester.getCenter(find.text('A–Z')));
      await _settle(tester);
      expect(fillOf(tester, 'A–Z'), t.hover);
      await mouse.moveTo(tester.getCenter(find.text('Recent')));
      await _settle(tester);
      expect(fillOf(tester, 'Recent'), t.surface, reason: 'the chosen');
      expect(fillOf(tester, 'A–Z'), isNot(t.hover));
      await mouse.removePointer();
    });

    testWidgets('the rail: a nav item and the library card, on the chrome',
        (tester) async {
      await tester.pumpWidget(_host(SizedBox(
        width: 260,
        height: 400,
        child: KitChromeRail(
          brand: const SizedBox.shrink(),
          items: [
            KitRailCard(
              icon: Icons.local_library_outlined,
              label: 'Library',
              figures: const [KitRailFigure('8', 'Volumes')],
              onTap: () {},
            ),
            KitNavItem(icon: Icons.home_outlined, label: 'Home', onTap: () {}),
          ],
        ),
      )));
      expect(liftIn(KitRailCard), findsOneWidget);
      expect(liftIn(KitNavItem), findsOneWidget);
      expect(
          find.ancestor(
              of: find.byType(KitNavItem), matching: find.byType(KitLiftChrome)),
          findsOneWidget,
          reason: 'the rail sets the chrome pair');
    });

    testWidgets('the activity row lifts as a row', (tester) async {
      await tester.pumpWidget(_host(KitTimelineRow(
        icon: Icons.check,
        chip: 'Indexed',
        subject: 'Kitchen notebook',
        time: '2h',
        onTap: () {},
      )));
      expect(tester.widget<KitLift>(liftIn(KitTimelineRow)).face,
          KitLiftFace.row);
    });

    testWidgets('§36\'s plate rows lift their plate', (tester) async {
      await tester.pumpWidget(_host(
          KitRowHover(onTap: () {}, label: 'A letter', child: _box)));
      expect(liftIn(KitRowHover), findsOneWidget);
    });
  });

  test('no press-shrink is left: a control lifts instead of scaling', () {
    // The scale transforms the kit keeps are none of them a press: a dot's
    // entrance, a live node's pulse, and the shelf map's chosen mark (§49's
    // exception until the map takes the lift in stage 2). Three more draw
    // rather than answer a press: the busy mark writing a dot (§6.1, F-231),
    // a skeleton line being set (§29, F-232) and progress's tick landing
    // (§50, F-233).
    const kept = {
      'kit_d_frame.dart': 1,
      'kit_rows.dart': 1,
      'kit_relationship_map.dart': 1,
      'kit_busy_mark.dart': 1,
      'kit_d_parts.dart': 1,
      'kit_progress.dart': 1,
    };
    final found = <String, int>{};
    for (final f in Directory('lib/widgets/kit').listSync().whereType<File>()) {
      final n = RegExp(r'Transform\.scale\(|AnimatedScale\(|ScaleTransition\(')
          .allMatches(f.readAsStringSync())
          .length;
      if (n > 0) found[f.uri.pathSegments.last] = n;
    }
    expect(found, kept);
  });
}
