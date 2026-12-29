import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_app/shared/local_flags.dart';
import 'package:flutter_app/theme/app_part.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/theme/tokens.dart';
import 'package:flutter_app/widgets/kit/kit.dart';
import 'package:flutter_app/widgets/kit/kit_menu_line.dart';
import 'package:flutter_app/widgets/kit/kit_page_line.dart';
import 'package:flutter_app/widgets/kit/kit_tab_line.dart';
import 'package:flutter_app/widgets/kit/menu_line.dart';

/// The line in the menu (component-kit §55, F-276). Where it goes is
/// `test/contract/pen_reference_test.dart`'s, held to web's own numbers. Here: it
/// is measured off the menu that is drawn, it goes on into the page beside it, the
/// quill draws it to another page, and the names take the color.
void main() {
  setUp(() {
    KitPageTools.instance.reset();
    SharedPreferences.setMockInitialValues({});
    LocalFlags.resetForTest();
    KitD.covered.value = false;
  });

  const parts = {
    'Home': null, 'Library': AppPart.library, 'Ask': AppPart.ask, //
    'Letters': AppPart.letters, 'Study': AppPart.study,
  };

  late ValueNotifier<String?> open;
  setUp(() => open = ValueNotifier('Home'));

  /// What is under the Guide: it grows when the activity answers.
  final card = ValueNotifier<double>(80);
  setUp(() => card.value = 80);

  Widget rail(String? on, {int extra = 0}) => KitChromeRail(
    open: on,
    brand: const KitBrand(),
    footer: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KitNavItem(
          icon: Icons.book, label: 'Guide', active: on == 'Guide', //
          onTap: () => open.value = 'Guide',
        ),
        ValueListenableBuilder(
          valueListenable: card,
          builder: (_, h, _) => SizedBox(height: h),
        ),
      ],
    ),
    items: [
      for (final MapEntry(key: name, value: part) in parts.entries)
        if (name == 'Library')
          KitRailCard(
            icon: Icons.menu_book_outlined, label: name, part: part, //
            active: on == name, onTap: () => open.value = name,
            figures: const [KitRailFigure('8', 'Volumes'), KitRailFigure('3', 'Unread')],
          )
        else
          KitNavItem(
            icon: Icons.home_outlined, label: name, part: part, //
            active: on == name, onTap: () => open.value = name,
          ),
      for (var i = 0; i < extra; i++)
        KitNavItem(icon: Icons.home_outlined, label: 'Row $i', onTap: () {}),
    ],
  );

  Widget page(String name) => KitDPage(
    key: ValueKey(name),
    folio: 'A page',
    title: 'Page of $name',
    stand: 'With something under its title.',
    child: const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(height: 400),
        PagePart(part: AppPart.letters, child: KitSectionHead('Letters here')),
        SizedBox(height: 2400),
      ],
    ),
  );

  Future<void> show(
    WidgetTester tester, {
    Size size = const Size(1366, 1024),
    bool still = false,
    bool shell = true,
    int extra = 0,
    Widget Function(String?)? pane,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        builder: (context, app) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: still),
          child: app!,
        ),
        home: Scaffold(
          body: ValueListenableBuilder(
            valueListenable: open,
            builder: (context, on, _) => shell
                ? KitShell(
                    rail: rail(on, extra: extra),
                    child: PartScope(
                      part: parts[on],
                      child: pane?.call(on) ?? page(on ?? 'nothing'),
                    ),
                  )
                : Align(
                    alignment: Alignment.topLeft,
                    child: SizedBox(width: 280, child: rail(on, extra: extra)),
                  ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Future<void> run(WidgetTester tester, int ms) async {
    for (var i = 0; i < ms ~/ 16; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  KitMenuLineState menu(WidgetTester tester) =>
      tester.state<KitMenuLineState>(find.byType(KitMenuLine));
  KitPageLineState line(WidgetTester tester) =>
      tester.state<KitPageLineState>(find.byType(KitPageLine));
  Rect name(WidgetTester tester, String of) => tester.getRect(find.descendant(
      of: find.byType(KitMenuName), matching: find.text(of)));
  Color? inkOf(WidgetTester tester, String of) => tester
      .widget<Text>(find.descendant(
          of: find.byType(KitMenuName), matching: find.text(of)))
      .style
      ?.color;
  Color lit(AppPart part) => Tokens.forPart(part, dark: false).partLit;

  /// How far the end of the menu's line is from the page's own.
  double apart(WidgetTester tester) {
    final m = menu(tester).resting!, side = line(tester).menuSide!, l = side.line;
    // The part that scrolls with the page is in the page's own pixels.
    final [..., x0, y0] = (m.join ?? m.pane)!.words;
    final (x, y) =
        m.join == null ? (x0, y0) : (side.left + x0, side.page + y0);
    var best = double.infinity;
    for (var i = 1; i < l.x.length; i++) {
      final a = Offset(side.left + l.x[i - 1], side.page + l.y[i - 1]);
      final b = Offset(side.left + l.x[i], side.page + l.y[i]);
      final d = b - a, n = d.distanceSquared;
      final p = Offset(x, y) - a;
      final k = n == 0 ? 0.0 : ((p.dx * d.dx + p.dy * d.dy) / n).clamp(0.0, 1.0);
      final far = (p - d * k).distance;
      if (far < best) best = far;
    }
    return best;
  }

  testWidgets('lies under the open page’s name, ten below it, and is there as the '
      'app opens', (tester) async {
    await show(tester);
    await tester.pumpAndSettle();
    final m = menu(tester);
    expect(m.lineY, (name(tester, 'Home').bottom + kLineGap).roundToDouble());
    expect(m.drawing, isFalse);
    expect(m.resting!.quill, isNull, reason: 'the page has the quill');
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('goes on into the page’s own line, at every step of the way down '
      'and back up', (tester) async {
    await show(tester);
    await run(tester, 2000);
    final at = line(tester).widget.controller.position;
    expect(apart(tester), lessThan(1.5));
    var fronts = 0;
    for (final way in [1, -1]) {
      for (var i = 0; i < 60; i++) {
        at.jumpTo((at.pixels + way * 23).clamp(0, at.maxScrollExtent));
        await tester.pump(const Duration(milliseconds: 16));
        expect(apart(tester), lessThan(1.5), reason: 'at ${at.pixels}');
        if (menu(tester).resting!.front) fronts++;
      }
    }
    expect(fronts, greaterThan(0), reason: 'it holds along the top edge');
    at.jumpTo(at.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(apart(tester), lessThan(1.5));
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('another page, and the quill draws the line to it; the name takes '
      'the color as it clears it', (tester) async {
    await show(tester);
    await run(tester, 2000);
    final from = menu(tester).lineY!;
    open.value = 'Letters';
    await tester.pump();
    // The old name has let go only when the quill sets off, and the new one waits.
    expect(inkOf(tester, 'Letters'), isNot(lit(AppPart.letters)));
    await tester.pump();
    final m = menu(tester);
    expect(m.drawing, isTrue);
    var last = -1.0, passed = false;
    final ys = <double>[];
    for (var i = 0; i < 240 && m.drawing; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      final s = m.step;
      if (s == null) continue;
      expect(s.b, greaterThanOrEqualTo(last), reason: 'it never takes line back');
      last = s.b;
      ys.add(s.y);
      if (inkOf(tester, 'Ask') != inkOf(tester, 'Study')) passed = true;
    }
    expect(m.drawing, isFalse);
    expect(ys.first, closeTo(from, 40), reason: 'put down beside the old name');
    expect(passed, isTrue, reason: 'Ask is lit as the quill goes by');
    expect(m.lineY, (name(tester, 'Letters').bottom + kLineGap).roundToDouble());
    expect(inkOf(tester, 'Letters'), lit(AppPart.letters));
    expect(inkOf(tester, 'Ask'), inkOf(tester, 'Study'));
    expect(apart(tester), lessThan(1.5));
    await tester.pumpAndSettle();
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('another page while the quill is out, and it starts for that one',
      (tester) async {
    await show(tester);
    await run(tester, 2000);
    open.value = 'Study';
    await run(tester, 200);
    expect(menu(tester).drawing, isTrue);
    open.value = 'Library';
    await run(tester, 3000);
    final m = menu(tester);
    expect(m.drawing, isFalse);
    expect(m.lineY, (name(tester, 'Library').bottom + kLineGap).roundToDouble());
    expect(inkOf(tester, 'Library'), lit(AppPart.library));
    expect(inkOf(tester, 'Study'), Tokens.of(tester.element(find.byType(KitShell))).chromeMuted);
    expect(apart(tester), lessThan(1.5));
  });

  testWidgets('with less motion it is where it should be, at once', (tester) async {
    await show(tester, still: true);
    await tester.pump();
    open.value = 'Letters';
    await tester.pump();
    await tester.pump();
    final m = menu(tester);
    expect(m.drawing, isFalse);
    expect(m.lineY, (name(tester, 'Letters').bottom + kLineGap).roundToDouble());
    expect(inkOf(tester, 'Letters'), lit(AppPart.letters));
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('a page in no item leaves the menu with no line', (tester) async {
    await show(tester);
    await run(tester, 2000);
    open.value = null;
    await tester.pumpAndSettle();
    expect(menu(tester).resting, isNull);
    // The page draws its own then, from its title on.
    expect(line(tester).along, line(tester).line!.start);
    open.value = 'Ask';
    await run(tester, 3000);
    expect(menu(tester).resting, isNotNull);
    expect(apart(tester), lessThan(1.5));
  });

  testWidgets('a page that draws no line: it stops at the name, with the quill',
      (tester) async {
    await show(tester, pane: (_) => const SizedBox.expand());
    await run(tester, 400);
    expect(menu(tester).resting!.quill, isNotNull);
    open.value = 'Study';
    await run(tester, 2500);
    final m = menu(tester);
    expect(m.drawing, isFalse);
    expect(m.lineY, (name(tester, 'Study').bottom + kLineGap).roundToDouble());
    expect(m.resting!.quill, isNotNull);
    expect(inkOf(tester, 'Study'), lit(AppPart.study));
  });

  testWidgets('the reader’s card grows under the Guide, and the line goes up with '
      'its name, in the rail and in the drawer', (tester) async {
    for (final shell in [true, false]) {
      open.value = 'Guide';
      card.value = 80;
      await show(tester, shell: shell);
      await tester.pumpAndSettle();
      final before = menu(tester).lineY!;
      expect(before, (name(tester, 'Guide').bottom + kLineGap).roundToDouble());
      card.value = 94;
      await tester.pumpAndSettle();
      expect(menu(tester).lineY, before - 14);
      // And while the quill is on its way there.
      if (!shell) continue;
      open.value = 'Home';
      await run(tester, 3000);
      open.value = 'Guide';
      await run(tester, 400);
      expect(menu(tester).drawing, isTrue);
      card.value = 80;
      await run(tester, 3000);
      expect(menu(tester).lineY, before);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('in the drawer it stops at the name, with the quill lying there',
      (tester) async {
    await show(tester, shell: false, size: const Size(390, 844));
    await tester.pumpAndSettle();
    final (x, y) = menu(tester).resting!.quill!;
    expect(y, closeTo(menu(tester).lineY!, 0.5));
    expect(x, greaterThan(name(tester, 'Home').right));
  });

  testWidgets('in a short window it goes with the list, and never out of it',
      (tester) async {
    await show(tester, size: const Size(1366, 560), extra: 20);
    await run(tester, 2000);
    final list = find.descendant(
        of: find.byType(KitChromeRail), matching: find.byType(Scrollable)).first;
    final before = menu(tester).lineY!;
    await tester.drag(list, const Offset(0, -30), kind: PointerDeviceKind.touch);
    await tester.pumpAndSettle();
    expect(menu(tester).lineY, lessThan(before));
    expect(menu(tester).lineY,
        (name(tester, 'Home').bottom + kLineGap).roundToDouble());
    await tester.drag(list, const Offset(0, -400), kind: PointerDeviceKind.touch);
    await tester.pumpAndSettle();
    expect(menu(tester).lineY, closeTo(tester.getRect(list).top, 1));
  });

  testWidgets('a hand on a row lifts it and leaves the line alone; the row says '
      'which page is open', (tester) async {
    await show(tester);
    await run(tester, 2000);
    final before = menu(tester).lineY;
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: name(tester, 'Home').center);
    addTearDown(mouse.removePointer);
    await run(tester, 600);
    // Measured again with the row up.
    tester.renderObject(find.byType(KitMenuName).first).markNeedsLayout();
    await tester.pumpAndSettle();
    expect(menu(tester).lineY, before);
    final semantics = tester.ensureSemantics();
    await tester.pump();
    expect(tester.getSemantics(find.widgetWithText(KitNavItem, 'Home')),
        isSemantics(isSelected: true, isButton: true));
    semantics.dispose();
  });

  // ── The tab bar ───────────────────────────────────────────────────────────

  testWidgets('the tab bar’s line slides from one name to the next, and draws no '
      'quill', (tester) async {
    var route = '/';
    late StateSetter set;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: StatefulBuilder(builder: (context, s) {
        set = s;
        return Scaffold(
          body: const SizedBox.expand(),
          bottomNavigationBar: KitTabBar(
            route: route, aiOn: true, onGo: (_) {}, onAdd: () {}, //
          ),
        );
      }),
    ));
    await tester.pumpAndSettle();
    final names = find.byType(KitTabName);
    final on = [for (final w in tester.widgetList<KitTabName>(names)) w.on];
    expect(on.where((v) => v), hasLength(1));
    set(() => route = '/ask');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pumpAndSettle();
    expect(tester.hasRunningAnimations, isFalse);
    final now = tester.widgetList<KitTabName>(names).toList();
    expect(now.last.on, isTrue);
  });
}
