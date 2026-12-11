// Component kit §50 Progress (UI-only at 5.110.0; web `kit/d/Progress.jsx`):
// the chapter rule and the quill writing on it. The DATA picks the form, and a
// figure is only ever a measured one.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/theme/tokens.dart';
import 'package:flutter_app/widgets/kit/kit.dart';

Future<void> _pump(WidgetTester tester, Widget part,
    {bool still = false, double width = 200}) async {
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.light,
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: still),
      child: Scaffold(
        body: Center(child: SizedBox(width: width, child: part)),
      ),
    ),
  ));
}

Finder _quill() => find.descendant(
    of: find.byType(KitProgress), matching: find.byType(KitQuill));

/// The brick line: the 2-tall box in --accent (or its gradient), not the rule.
Rect _line(WidgetTester tester) {
  final t = Tokens.light;
  final f = find.descendant(
    of: find.byType(KitProgress),
    matching: find.byWidgetPredicate((w) =>
        w is Container &&
        w.decoration is BoxDecoration &&
        ((w.decoration as BoxDecoration).color == t.accent ||
            (w.decoration as BoxDecoration).gradient != null)),
  );
  return tester.getRect(f);
}

Finder _tick() => find.byKey(const ValueKey('kit-progress-tick'));

/// How far the tick has set: its Transform's scaleY (layout keeps 10).
double _tickSet(WidgetTester tester) => tester
    .widget<Transform>(
        find.ancestor(of: _tick(), matching: find.byType(Transform)).first)
    .transform
    .getRow(1)
    .y;

void main() {
  test('the data picks the form: done, then waiting, then a figure', () {
    expect(const KitProgress(done: true, value: 0.4, waiting: true).form,
        KitProgressForm.done);
    expect(const KitProgress(waiting: true, value: 0.4).form,
        KitProgressForm.waiting);
    expect(const KitProgress(value: 0).form, KitProgressForm.figure);
    expect(const KitProgress().form, KitProgressForm.live);
  });

  testWidgets('1em + 2 tall, the rule on its floor; decorative',
      (tester) async {
    await _pump(tester, const KitProgress(waiting: true));
    expect(tester.getSize(find.byType(KitProgress)), const Size(200, 13));
    await _pump(tester, const KitProgress(waiting: true, size: 10), width: 32);
    expect(tester.getSize(find.byType(KitProgress)), const Size(32, 12),
        reason: "a register row's stage: 32 wide, its em 10");
    expect(
        find.descendant(
            of: find.byType(KitProgress),
            matching: find.byType(ExcludeSemantics)),
        findsOneWidget);
  });

  testWidgets('waiting: the rule alone — no line, no quill', (tester) async {
    await _pump(tester, const KitProgress(waiting: true));
    expect(_quill(), findsNothing);
    expect(_tick(), findsNothing);
  });

  testWidgets('a figure: the line as long as the work, the quill on its end',
      (tester) async {
    await _pump(tester, const KitProgress(value: 0.5));
    final part = tester.getRect(find.byType(KitProgress));
    // (width − 1em) × value: room is kept for the quill at 100%.
    expect(_line(tester).width, closeTo((200 - 11) * 0.5, 0.01));
    expect(tester.getBottomLeft(_quill()).dx,
        closeTo(_line(tester).right, 0.01));
    expect(tester.getBottomLeft(_quill()).dy, closeTo(part.bottom, 0.01),
        reason: 'its foot on the line');

    // It moves only when the figure does, easing over --dur-slow.
    await _pump(tester, const KitProgress(value: 0.8));
    await tester.pump(const Duration(milliseconds: 60));
    expect(_line(tester).width,
        allOf(greaterThan(94.5), lessThan((200 - 11) * 0.8)));
    await tester.pump(const Duration(milliseconds: 400));
    expect(_line(tester).width, closeTo((200 - 11) * 0.8, 0.01));
    await tester.pump(const Duration(seconds: 3));
    expect(_line(tester).width, closeTo((200 - 11) * 0.8, 0.01),
        reason: 'a figure that stops moving is not redrawn as motion');
  });

  testWidgets('no figure: the quill crosses the rule, clipped to it',
      (tester) async {
    await _pump(tester, const KitProgress());
    final a = tester.getTopLeft(_quill()).dx;
    await tester.pump(const Duration(milliseconds: 900));
    final b = tester.getTopLeft(_quill()).dx;
    expect(b, isNot(a));
    expect(
        find.descendant(
            of: find.byType(KitProgress), matching: find.byType(ClipRect)),
        findsOneWidget);
    // Its stroke fades in behind it: transparent into --accent.
    final stroke = tester
        .widgetList<Container>(find.descendant(
            of: find.byType(KitProgress), matching: find.byType(Container)))
        .map((c) => c.decoration)
        .whereType<BoxDecoration>()
        .firstWhere((d) => d.gradient != null);
    final colors = (stroke.gradient! as LinearGradient).colors;
    expect(colors.first.a, 0);
    expect(colors.last, Tokens.light.accent);
  });

  testWidgets('done: the line fills, the quill lifts away, the tick lands',
      (tester) async {
    await _pump(tester, const KitProgress(value: 0.6));
    await _pump(tester, const KitProgress(done: true));
    await tester.pump(const Duration(milliseconds: 100));
    expect(_quill(), findsOneWidget, reason: 'still lifting');
    await tester.pump(const Duration(milliseconds: 300));
    expect(_quill(), findsNothing, reason: 'lifted away by --dur-slow');
    await tester.pump(const Duration(milliseconds: 400));
    expect(_line(tester).width, closeTo(200, 0.01));
    final tick = tester.getRect(_tick());
    expect(tick.size, const Size(2, 10));
    expect(tester.getRect(find.byType(KitProgress)).right - tick.right,
        closeTo(6, 0.01), reason: '6 from the end');
    expect(_tickSet(tester), closeTo(1, 0.001));
  });

  testWidgets('the tick sets after the quill has lifted', (tester) async {
    await _pump(tester, const KitProgress(done: true));
    await tester.pump(const Duration(milliseconds: 200));
    expect(_tickSet(tester), closeTo(0, 0.001));
    await tester.pump(const Duration(milliseconds: 520));
    expect(_tickSet(tester), closeTo(1, 0.001));
  });

  group('reduced motion: nothing moves', () {
    testWidgets('the live stroke stands at the start with its quill',
        (tester) async {
      await _pump(tester, const KitProgress(), still: true);
      final a = tester.getTopLeft(_quill()).dx;
      await tester.pump(const Duration(milliseconds: 900));
      expect(tester.getTopLeft(_quill()).dx, a);
      expect(_line(tester).left, closeTo(tester.getTopLeft(find.byType(KitProgress)).dx, 0.01));
    });

    testWidgets('a figure jumps', (tester) async {
      await _pump(tester, const KitProgress(value: 0.2), still: true);
      await _pump(tester, const KitProgress(value: 0.9), still: true);
      await tester.pump();
      expect(_line(tester).width, closeTo((200 - 11) * 0.9, 0.01));
    });

    testWidgets('done shows the line and the tick, no quill', (tester) async {
      await _pump(tester, const KitProgress(done: true), still: true);
      await tester.pump();
      expect(_quill(), findsNothing);
      expect(_tickSet(tester), closeTo(1, 0.001));
      expect(_line(tester).width, closeTo(200, 0.01));
    });
  });
}
