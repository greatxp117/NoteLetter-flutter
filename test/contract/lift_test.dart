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
//     lifts instead;
//   - F-227: the ghost face (a control that draws nothing at rest shows its
//     hitbox while it is up — `--hover`, `--lift-edge`, the lift shadow), the
//     edge on the row face and the plate, a ruled row's rule giving way, and
//     side room given back, so nothing at rest moves.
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

/// A mouse over [of] — what lifts a target now (a finger presses it instead,
/// ADR-309). The caller removes it ([TestGesture.removePointer]) before the
/// test ends or another mouse comes: the tracker holds one per device.
Future<TestGesture> _hover(WidgetTester tester, Finder of) async {
  final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await mouse.addPointer(location: Offset.zero);
  await mouse.moveTo(tester.getCenter(of));
  return mouse;
}

/// A finger's press on a [KitLift], read off its Transform's scale and its
/// [KitPressDim] (ADR-309).
({double scale, double opacity}) _pressRead(WidgetTester tester,
    [Finder? of]) {
  final lift = of ?? find.byType(KitLift).first;
  final tf = tester.widget<Transform>(
      find.descendant(of: lift, matching: find.byType(Transform)).first);
  final m = tf.transform;
  final op = tester.widget<KitPressDim>(
      find.descendant(of: lift, matching: find.byType(KitPressDim)).first);
  return (
    scale: math.sqrt(m.entry(0, 0) * m.entry(0, 0) + m.entry(1, 0) * m.entry(1, 0)),
    opacity: op.opacity,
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

    // §49 *On touch* (ADR-309): Flutter leads the press, and web's phone
    // sizes name its values since they followed (2026-12-14).
    test('--press-settle 0.97, --press-dim-opacity 0.4, --press-settle-opacity 0.7', () {
      expect(double.parse(_values('--press-settle').first), AppMotion.pressSettle);
      expect(double.parse(_values('--press-dim-opacity').first), AppMotion.pressDim);
      expect(double.parse(_values('--press-settle-opacity').first), AppMotion.pressDimSettle);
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

    testWidgets('a finger presses, never lifts: the box settles at once',
        (tester) async {
      await tester.pumpWidget(_host(const KitLift(child: _box)));
      final g = await tester.startGesture(tester.getCenter(find.byType(KitLift)));
      await _settle(tester);
      final r = _read(tester);
      expect(r.rise, closeTo(0, 0.01), reason: 'a finger never lifts');
      expect(r.turn, closeTo(0, 0.01), reason: 'nor turns: that read as a wobble');
      expect(r.shadow, 0);
      expect(_pressRead(tester).scale, closeTo(AppMotion.pressSettle, 0.001),
          reason: 'outside a scroller the press shows at once');
      await g.up();
      await _settle(tester);
      expect(_pressRead(tester).scale, closeTo(1, 0.001), reason: 'let go');
    });

    testWidgets('in a scroller a press waits out the delay; a scroll shows '
        'nothing', (tester) async {
      await tester.pumpWidget(_host(const SingleChildScrollView(
          child: Column(children: [KitLift(child: _box)]))));
      final at = tester.getCenter(find.byType(KitLift));
      final g = await tester.startGesture(at);
      for (var i = 0; i < 4; i++) {
        await tester.pump(kPressTimeout ~/ 5);
        expect(_pressRead(tester).scale, 1, reason: 'not before the delay');
      }
      await g.moveTo(at + const Offset(0, kTouchSlop + 4));
      await _settle(tester);
      expect(_pressRead(tester).scale, closeTo(1, 0.001),
          reason: 'a finger that moved past the slop is a scroll');
      await g.up();
      await _settle(tester);
      expect(_pressRead(tester).scale, closeTo(1, 0.001));
    });

    testWidgets('a quick tap in a scroller still answers once, and the tap '
        'goes through', (tester) async {
      var taps = 0;
      await tester.pumpWidget(_host(SingleChildScrollView(
          child: Column(children: [
        GestureDetector(onTap: () => taps++, child: const KitLift(child: _box)),
      ]))));
      final g = await tester.startGesture(tester.getCenter(find.byType(KitLift)));
      await tester.pump(kPressTimeout ~/ 5);
      expect(_pressRead(tester).scale, 1, reason: 'too quick to have shown');
      await g.up();
      await tester.pump();
      expect(_pressRead(tester).scale, closeTo(AppMotion.pressSettle, 0.002),
          reason: 'the tap shows the press as it lets go');
      await _settle(tester);
      expect(_pressRead(tester).scale, closeTo(1, 0.001), reason: 'and fades');
      expect(taps, 1, reason: 'the press never takes the tap');
    });

    testWidgets('disabled — or held — never lifts and never presses',
        (tester) async {
      await tester.pumpWidget(_host(const KitLift(enabled: false, child: _box)));
      final g = await tester.startGesture(tester.getCenter(find.byType(KitLift)));
      await _settle(tester);
      expect(_read(tester).shadow, 0);
      expect(_pressRead(tester).scale, 1);
      await g.up();
      final m = await _hover(tester, find.byType(KitLift));
      await _settle(tester);
      expect(_read(tester).shadow, 0);
      await m.removePointer();
    });

    testWidgets('reduced motion: nothing moves, the shadow still comes',
        (tester) async {
      await tester.pumpWidget(_host(const KitLift(child: _box), still: true));
      final m = await _hover(tester, find.byType(KitLift));
      await _settle(tester);
      final r = _read(tester);
      expect(r.rise, 0);
      expect(r.turn, 0);
      expect(r.shadow, 1);
      await m.removePointer();
    });

    testWidgets('reduced motion: a finger\'s settle is a dim', (tester) async {
      await tester.pumpWidget(_host(const KitLift(child: _box), still: true));
      final g = await tester.startGesture(tester.getCenter(find.byType(KitLift)));
      await _settle(tester);
      final p = _pressRead(tester);
      expect(p.scale, 1);
      expect(p.opacity, closeTo(AppMotion.pressDimSettle, 0.001));
      await g.up();
    });

    testWidgets('a ghost or a word dims under a finger; a row lights',
        (tester) async {
      for (final face in [KitLiftFace.ghost, KitLiftFace.type]) {
        await tester.pumpWidget(_host(KitLift(face: face, child: _box)));
        final g =
            await tester.startGesture(tester.getCenter(find.byType(KitLift)));
        await _settle(tester);
        final p = _pressRead(tester);
        expect(p.opacity, closeTo(AppMotion.pressDim, 0.001), reason: '$face');
        expect(p.scale, 1, reason: '$face does not settle');
        await g.up();
        await _settle(tester);
        expect(_pressRead(tester).opacity, 1, reason: '$face let go');
      }
      await tester.pumpWidget(
          _host(const KitLift(face: KitLiftFace.row, child: _box)));
      final g = await tester.startGesture(tester.getCenter(find.byType(KitLift)));
      await _settle(tester);
      final lit = tester
          .widgetList<DecoratedBox>(find.descendant(
              of: find.byType(KitLift), matching: find.byType(DecoratedBox)))
          .map((d) => (d.decoration as BoxDecoration).color)
          .whereType<Color>()
          .toList();
      expect(lit, contains(Tokens.light.hoverStrong),
          reason: 'a native row lights under the finger');
      await g.up();
    });

    testWidgets('the shadow is the theme\'s, and the chrome pair on the chrome',
        (tester) async {
      Future<List<BoxShadow>> held(Widget w, Brightness b) async {
        await tester.pumpWidget(_host(w, b: b));
        final g = await _hover(tester, find.byType(KitLift));
        await _settle(tester);
        final p = tester
            .widgetList<CustomPaint>(find.descendant(
                of: find.byType(KitLift), matching: find.byType(CustomPaint)))
            .map((c) => c.painter)
            .whereType<KitLiftShadowPainter>()
            .single;
        await g.removePointer();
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
      final m = await _hover(tester, find.byType(KitLift));
      addTearDown(m.removePointer);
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
    });

    testWidgets('the row face takes the surface while it is up',
        (tester) async {
      await tester.pumpWidget(
          _host(const KitLift(face: KitLiftFace.row, child: _box)));
      final m = await _hover(tester, find.byType(KitLift));
      addTearDown(m.removePointer);
      await _settle(tester);
      final p = tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((c) => c.painter)
          .whereType<KitLiftShadowPainter>()
          .single;
      expect(p.fill, Tokens.light.surface);
      expect(p.lift, closeTo(1, 0.001));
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
      final m = await _hover(tester, find.byKey(inner));
      addTearDown(m.removePointer);
      await _settle(tester);
      expect(_read(tester, find.byType(KitLift).first).rise, closeTo(5, 0.01));
      expect(
          find.descendant(
              of: find.byKey(inner), matching: find.byType(Transform)),
          findsNothing,
          reason: 'the target inside draws no lift of its own');
    });

    testWidgets('a finger on a WHOLE: the whole holds still', (tester) async {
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
      final whole = find.byType(KitLift).first;
      expect(_read(tester, whole).rise, 0);
      expect(_pressRead(tester, whole).scale, 1,
          reason: 'the target under the finger answers inside it');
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

    testWidgets('a finger on List · Grid\'s option tints it; the switch '
        'holds still', (tester) async {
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
      expect(fillOf(tester, 'Grid'), t.hover, reason: 'pressed: it tints');
      final whole = find.byWidgetPredicate((w) => w is KitLift && w.whole);
      expect(_read(tester, whole).rise, 0,
          reason: 'a finger never lifts the switch (ADR-309)');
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

  group('F-227: the ghost face, the edge, side room', () {
    KitLiftShadowPainter painterIn(WidgetTester tester, Finder of) => tester
        .widgetList<CustomPaint>(
            find.descendant(of: of, matching: find.byType(CustomPaint)))
        .map((c) => c.painter)
        .whereType<KitLiftShadowPainter>()
        .first;

    Finder liftIn(Finder of) =>
        find.descendant(of: of, matching: find.byType(KitLift));

    test('--lift-edge is `0 0 0 1px var(--border)` in every block, and the '
        'Tokens pair reads the theme\'s border', () {
      final v = _values('--lift-edge');
      expect(v.length, greaterThanOrEqualTo(2), reason: ':root and .dark');
      for (final e in v) {
        expect(e, '0 0 0 1px var(--border)');
      }
      final border = _values('--border');
      expect(_a8(_rgba(border[0])), _a8(Tokens.light.border));
      expect(_a8(_rgba(border[1])), _a8(Tokens.dark.border));
      for (final t in [Tokens.light, Tokens.dark]) {
        expect(t.liftEdge.color, t.border);
        expect(t.liftEdge.spreadRadius, 1);
        expect(t.liftEdge.blurRadius, 0);
        expect(t.liftEdge.offset, Offset.zero);
      }
      final hover = _values('--hover');
      expect(_a8(_rgba(hover[0])), _a8(Tokens.light.hover));
      expect(_a8(_rgba(hover[1])), _a8(Tokens.dark.hover));
    });

    testWidgets('a ghost shows nothing at rest; up, the tint, the edge and '
        'the shadow — both themes', (tester) async {
      for (final b in [Brightness.light, Brightness.dark]) {
        await tester.pumpWidget(_host(
            const KitLift(face: KitLiftFace.ghost, child: _box), b: b));
        final t = b == Brightness.light ? Tokens.light : Tokens.dark;
        var p = painterIn(tester, find.byType(KitLift));
        expect(p.lift, 0, reason: 'nothing at rest');
        final g = await _hover(tester, find.byType(KitLift));
        await _settle(tester);
        p = painterIn(tester, find.byType(KitLift));
        expect(p.lift, closeTo(1, 0.001));
        expect(p.fill, t.hover, reason: '--hover');
        expect(p.edge, t.border, reason: '--lift-edge');
        expect(p.shadows, t.shadowLift, reason: '--lift-shadow');
        expect(_read(tester).rise, closeTo(5, 0.01), reason: 'it still lifts');
        await g.removePointer();
        await _settle(tester);
      }
    });

    testWidgets('a ghost under a mouse paints the same box', (tester) async {
      await tester.pumpWidget(
          _host(const KitLift(face: KitLiftFace.ghost, child: _box)));
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(find.byType(KitLift)));
      await _settle(tester);
      final p = painterIn(tester, find.byType(KitLift));
      expect(p.lift, closeTo(1, 0.001));
      expect(p.edge, Tokens.light.border);
    });

    testWidgets('never on the chrome: there a ghost casts the chrome pair '
        'alone', (tester) async {
      await tester.pumpWidget(_host(const KitLiftChrome(
          child: KitLift(face: KitLiftFace.ghost, child: _box))));
      final g = await _hover(tester, find.byType(KitLift));
      await _settle(tester);
      final p = painterIn(tester, find.byType(KitLift));
      expect(p.shadows, AppShadows.liftChrome);
      expect(p.fill, isNull);
      expect(p.edge, isNull);
      await g.removePointer();
    });

    testWidgets('the row face takes the edge; a ruled row\'s rule is drawn at '
        'rest and gives way while it is up', (tester) async {
      await tester.pumpWidget(_host(KitLift(
          face: KitLiftFace.row, rule: Tokens.light.rule, child: _box)));
      var p = painterIn(tester, find.byType(KitLift));
      expect(p.rule, Tokens.light.rule);
      expect(p.lift, 0, reason: 'at rest: the rule, nothing else');
      final g = await _hover(tester, find.byType(KitLift));
      await _settle(tester);
      p = painterIn(tester, find.byType(KitLift));
      expect(p.lift, closeTo(1, 0.001), reason: 'the rule is drawn at 1 − lift');
      expect(p.fill, Tokens.light.surface);
      expect(p.edge, Tokens.light.border);
      await g.removePointer();
    });

    testWidgets('side room: the box reaches past the words, the words and the '
        'column do not move, and the hitbox reaches it too', (tester) async {
      const words = Key('words');
      var taps = 0;
      await tester.pumpWidget(_host(SizedBox(
        width: 200,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(key: Key('above'), height: 20),
            KitDTap(
              lift: KitLiftFace.row,
              liftRoom: 10,
              liftRule: Tokens.light.rule,
              onTap: () => taps++,
              builder: (context, hover, focus) =>
                  const SizedBox(key: words, height: 30),
            ),
          ],
        ),
      )));
      final column = tester.getRect(find.byKey(const Key('above')));
      final w = tester.getRect(find.byKey(words));
      expect(w.left, column.left, reason: 'the words stay on the column');
      expect(w.width, column.width);
      final box = tester.getRect(find.descendant(
          of: find.byType(KitLift),
          matching: find.byWidgetPredicate((x) =>
              x is CustomPaint && x.painter is KitLiftShadowPainter)).first);
      expect(box.left, column.left - 10, reason: '10 of room before');
      expect(box.right, column.right + 10, reason: 'and 10 after');
      // Where the parent reaches past it (a line among lines), the room is
      // part of the hitbox, as the widened control's is on web.
      await tester.pumpWidget(_host(SizedBox(
        width: 300,
        child: Row(children: [
          const SizedBox(width: 40, height: 30),
          Expanded(
            child: KitDTap(
              lift: KitLiftFace.row,
              liftRoom: 10,
              onTap: () => taps++,
              builder: (context, hover, focus) =>
                  const SizedBox(key: words, height: 30),
            ),
          ),
        ]),
      )));
      final at = tester.getRect(find.byKey(words));
      await tester.tapAt(Offset(at.left - 5, at.center.dy));
      expect(taps, 1, reason: 'the room is part of the hitbox');
    });

    testWidgets('a ghost button, an icon button and the phone bar\'s items '
        'are on the ghost face', (tester) async {
      await tester.pumpWidget(_host(Column(mainAxisSize: MainAxisSize.min,
          children: [
            KitButton.ghost('Letter settings', onPressed: () {}),
            KitIconButton(Icons.refresh, onPressed: () {}),
            KitButton('Send now', onPressed: () {}),
          ])));
      expect(tester.widget<KitLift>(liftIn(find.byType(KitButton).first)).face,
          KitLiftFace.ghost);
      expect(tester.widget<KitLift>(liftIn(find.byType(KitIconButton))).face,
          KitLiftFace.ghost);
      expect(tester.widget<KitLift>(liftIn(find.byType(KitButton).last)).face,
          KitLiftFace.ground, reason: 'a filled button keeps its ground');

      await tester.pumpWidget(_host(SizedBox(
          width: 390,
          child: KitTabBar(route: '/', onGo: (_) {}, onAdd: () {}))));
      for (final tab in ['Home', 'Library', 'Letters']) {
        final item = find.byKey(ValueKey('d-tab-$tab'));
        expect(tester.widget<KitDTap>(item).lift, KitLiftFace.ghost,
            reason: tab);
      }
    });

    testWidgets('a ghost button draws no tint of its own: the lift paints it '
        '(once, not twice)', (tester) async {
      await tester.pumpWidget(_host(
          KitButton.ghost('Letter settings', onPressed: () {})));
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(find.byType(KitButton)));
      await _settle(tester);
      final own = tester
          .widgetList<Container>(find.descendant(
              of: find.byType(KitButton), matching: find.byType(Container)))
          .map((c) => (c.decoration as BoxDecoration?)?.color)
          .whereType<Color>()
          .where((c) => c.a > 0);
      expect(own, isEmpty);
      expect(painterIn(tester, find.byType(KitButton)).fill,
          Tokens.light.hover);
    });

    testWidgets('the reader\'s Favorite and Mark as read: ghosts with 8 of '
        'side room given back', (tester) async {
      await tester.pumpWidget(_host(Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          KitReadFootAction('Favorite',
              key: const Key('fav'),
              glyph: Icons.star_border_rounded,
              color: Tokens.light.fgSubtle,
              toggled: false,
              onTap: () {}),
          KitReadFootAction('Mark as read',
              key: const Key('mark'),
              color: Tokens.light.fgSubtle,
              onTap: () {}),
        ],
      )));
      for (final k in ['fav', 'mark']) {
        final c = find.byKey(Key(k));
        expect(tester.widget<KitLift>(liftIn(c)).face, KitLiftFace.ghost);
        final room = tester.widget<KitSideRoom>(
            find.descendant(of: c, matching: find.byType(KitSideRoom)));
        expect(room.room, 8);
        // Its footprint is its words; its box reaches 8 past them.
        final foot = tester.getRect(c);
        final box = tester.getRect(find.descendant(
            of: c,
            matching: find.byWidgetPredicate((x) =>
                x is CustomPaint && x.painter is KitLiftShadowPainter)).first);
        expect(box.width, foot.width + 16, reason: k);
        expect(box.left, foot.left - 8, reason: k);
      }
      // Hovered, it shows its box.
      final g = await _hover(tester, find.byKey(const Key('fav')));
      await _settle(tester);
      expect(painterIn(tester, find.byKey(const Key('fav'))).lift,
          closeTo(1, 0.001));
      await g.removePointer();
    });

    testWidgets('a line of the contents and of a filter list, and a shelf: '
        'the row face, 10 of side room, the rule giving way', (tester) async {
      final sec = KitSections(['a', 'b']);
      await tester.pumpWidget(_host(SizedBox(
        width: 300,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          KitContents(items: const [
            KitContentsItem('a', 'Summary'),
            KitContentsItem('b', 'Manuscript'),
          ], sections: sec),
          KitFacet(
            label: 'Kind',
            value: 'all',
            onChanged: (_) {},
            items: const [
              KitFacetItem('all', 'All'),
              KitFacetItem('pdf', 'Documents'),
            ],
          ),
          KitShelfRows(children: [
            KitShelfRow(title: 'Recipes', count: '2', onTap: () {}),
          ]),
        ]),
      )));
      for (final f in [
        find.ancestor(of: find.text('Manuscript'), matching: find.byType(KitDTap)),
        find.ancestor(of: find.text('Documents'), matching: find.byType(KitDTap)),
        find.ancestor(of: find.text('Recipes'), matching: find.byType(KitDTap)),
      ]) {
        final tap = tester.widget<KitDTap>(f.first);
        expect(tap.lift, KitLiftFace.row);
        expect(tap.liftRoom, 10);
        expect(tap.liftRule, Tokens.light.rule,
            reason: 'its divider is the lift\'s, so it can give way');
      }
      // Docked as lines, a Kind line has no rule to give way.
      await tester.pumpWidget(_host(SizedBox(
        width: 300,
        child: KitSheetScope(
          lines: true,
          dock: true,
          child: KitFacet(
            label: 'Kind',
            value: 'all',
            onChanged: (_) {},
            items: const [
              KitFacetItem('all', 'All'),
              KitFacetItem('pdf', 'Documents'),
            ],
          ),
        ),
      )));
      final line = tester.widget<KitDTap>(find
          .ancestor(of: find.text('Documents'), matching: find.byType(KitDTap))
          .first);
      expect(line.lift, KitLiftFace.row);
      expect(line.liftRoom, 10);
      expect(line.liftRule, isNull);
    });

    testWidgets('§36\'s plate takes the edge too', (tester) async {
      await tester.pumpWidget(_host(
          KitRowHover(onTap: () {}, label: 'A letter', child: _box)));
      final g = await _hover(tester, find.byType(KitRowHover));
      await _settle(tester);
      final p = painterIn(tester, find.byType(KitRowHover));
      expect(p.fill, Tokens.light.surface);
      expect(p.edge, Tokens.light.border);
      expect(p.lift, closeTo(1, 0.001));
      await g.removePointer();
    });
  });

  test('no press-shrink is left: a control lifts instead of scaling', () {
    // The scale transforms the kit keeps are none of them a press: a dot's
    // entrance, a live node's pulse, and the shelf map's chosen mark (§49's
    // exception until the map takes the lift in stage 2). Three more draw
    // rather than answer a press: the busy mark writing a dot (§6.1, F-231),
    // a skeleton line being set (§29, F-232) and progress's tick landing
    // (§50, F-233). And the opening's mark drawn at 0.86 under 340 wide, a
    // size and never a press (§52, 5.117.0).
    const kept = {
      'kit_d_frame.dart': 1,
      'kit_rows.dart': 1,
      'kit_relationship_map.dart': 1,
      'kit_busy_mark.dart': 1,
      'kit_d_parts.dart': 1,
      'kit_progress.dart': 1,
      'kit_opening.dart': 1,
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
