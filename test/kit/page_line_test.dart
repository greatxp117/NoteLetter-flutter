import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_app/shared/local_flags.dart';
import 'package:flutter_app/theme/app_part.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/theme/tokens.dart';
import 'package:flutter_app/widgets/kit/kit.dart';
import 'package:flutter_app/widgets/kit/kit_page_line.dart';

/// A page's line on a drawn page (component-kit §54, ADR-319, F-269). Where it
/// goes is `test/contract/pen_reference_test.dart`'s, held to web's own numbers.
/// Here: it is drawn as the page opens and then by the scroll, it is ink and
/// nothing to use, it moves nothing, and with less motion it plays nothing.
void main() {
  setUp(() {
    KitPageTools.instance.reset();
    SharedPreferences.setMockInitialValues({});
    LocalFlags.resetForTest();
    KitD.covered.value = false;
  });

  Widget page({double tall = 600, VoidCallback? onPress}) => KitDPage(
    folio: 'A page',
    title: 'A page',
    stand: 'With something under its title.',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 200,
          child: TextButton(onPressed: onPress, child: const Text('Press')),
        ),
        const PagePart(
          part: AppPart.letters,
          child: KitSectionHead('Letters here'),
        ),
        SizedBox(height: tall),
        const PagePart(
          part: AppPart.shelves,
          child: KitSectionHead('Shelves here'),
        ),
        SizedBox(height: tall),
      ],
    ),
  );

  Future<void> open(
    WidgetTester tester, {
    Widget? child,
    Size size = const Size(390, 844),
    bool still = false,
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
          child: PartScope(part: AppPart.library, child: app!),
        ),
        home: Scaffold(body: child ?? page()),
      ),
    );
    await tester.pump();
  }

  KitPageLineState line(WidgetTester tester) =>
      tester.state<KitPageLineState>(find.byType(KitPageLine));
  Future<void> run(WidgetTester tester, int ms) async {
    for (var i = 0; i < ms ~/ 16; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  testWidgets('is drawn as the page opens, and then waits under its title', (
    tester,
  ) async {
    await open(tester);
    expect(line(tester).along, lessThan(40), reason: 'from the first mark');
    await run(tester, 200);
    final early = line(tester).along;
    expect(early, inExclusiveRange(0, line(tester).line!.start));
    await run(tester, 1400);
    expect(line(tester).along, line(tester).line!.start);
    // At rest nothing ticks.
    await tester.pumpAndSettle();
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('the scroll draws it, whole before the page ends, and takes it up '
      'again', (tester) async {
    await open(tester);
    await run(tester, 1600);
    final s = line(tester), at = s.widget.controller.position;
    at.jumpTo(at.maxScrollExtent / 2);
    await tester.pumpAndSettle();
    final half = s.along;
    expect(half, s.line!.reach(at.pixels));
    expect(half, inExclusiveRange(s.line!.start, s.line!.total));
    at.jumpTo(at.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(s.along, s.line!.total);
    at.jumpTo(0);
    await tester.pumpAndSettle();
    expect(s.along, s.line!.start);
  });

  testWidgets('wears the color of the part it goes by', (tester) async {
    await open(tester);
    await run(tester, 1600);
    expect(
      [for (final (_, p) in line(tester).line!.marks) p],
      [AppPart.library, AppPart.letters, AppPart.shelves],
    );
  });

  testWidgets('with less motion it is where the scroll has it, and nothing '
      'plays', (tester) async {
    await open(tester, still: true);
    final s = line(tester), at = s.widget.controller.position;
    expect(s.along, s.line!.start);
    expect(tester.hasRunningAnimations, isFalse);
    at.jumpTo(at.maxScrollExtent);
    await tester.pump();
    expect(s.along, s.line!.total);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('waits for the opening to lift', (tester) async {
    KitD.covered.value = true;
    await open(tester);
    await run(tester, 800);
    expect(line(tester).line, isNull);
    KitD.covered.value = false;
    await tester.pump();
    await run(tester, 100);
    final s = line(tester);
    expect(s.along, inExclusiveRange(0, s.line!.start));
    await run(tester, 1500);
    expect(s.along, s.line!.start);
  });

  testWidgets('is ink and nothing to use: no word to a screen reader, no press '
      'taken', (tester) async {
    final semantics = tester.ensureSemantics();
    var pressed = 0;
    await open(tester, child: page(onPress: () => pressed++));
    await run(tester, 1600);
    final ink = find.byKey(const ValueKey('page-line'));
    expect(ink, findsOneWidget);
    expect(
      find.ancestor(of: ink, matching: find.byType(ExcludeSemantics)),
      findsWidgets,
    );
    await tester.tap(find.text('Press'));
    expect(pressed, 1);
    // Where the quill waits, in the margin, a press goes through to the page.
    final s = line(tester), pose = s.line!.pose(s.along);
    final hit = HitTestResult();
    tester.binding.hitTestInView(
      hit,
      Offset(pose.x, pose.y - 8),
      tester.view.viewId,
    );
    final inks = tester.renderObject(ink);
    expect(hit.path.any((e) => e.target == inks), isFalse);
    semantics.dispose();
  });

  testWidgets('moves nothing and never makes the page wider than its window', (
    tester,
  ) async {
    for (final size in const [Size(390, 844), Size(820, 1180), Size(1180, 820)]) {
      await open(tester, size: size);
      await run(tester, 1600);
      final box = tester.renderObject<RenderBox>(find.byType(KitPageLine));
      final left = box.localToGlobal(Offset.zero).dx;
      expect(left, greaterThanOrEqualTo(0));
      expect(left + box.size.width, lessThanOrEqualTo(size.width));
      // It is cut at the window's two sides, and at neither end.
      final clip = tester.widget<ClipRect>(
        find
            .ancestor(
              of: find.byKey(const ValueKey('page-line')),
              matching: find.byType(ClipRect),
            )
            .first,
      );
      final cut = clip.clipper!.getClip(box.size);
      expect(left + cut.left, closeTo(0, 0.5), reason: '$size');
      expect(left + cut.right, closeTo(size.width, 0.5), reason: '$size');
      expect(cut.top, lessThan(0));
      expect(cut.bottom, greaterThan(box.size.height));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('is laid again when the page changes shape', (tester) async {
    await open(tester, child: page(tall: 500));
    await run(tester, 1600);
    final before = line(tester).line!.total;
    await open(tester, child: page(tall: 900));
    await tester.pumpAndSettle();
    expect(line(tester).line!.total, greaterThan(before + 600));
    // The pen has not started over.
    expect(line(tester).along, line(tester).line!.start);
  });
}
