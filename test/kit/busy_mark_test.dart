// Component kit §6.1 State — Busy (ADR-237, addendum 1): a control whose own
// request is in flight draws one mark — the quill writing an ellipsis after its
// label — from one view, and only the control that was pressed. Grey alone read
// as a hung app (Xavier, 2026-11-05).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/pages/reader/supersession_confirm.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit.dart';
import '../support/kit_icon_finder.dart';

Future<void> _pump(WidgetTester tester, Widget child,
    {bool reducedMotion = false}) async {
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.light,
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: reducedMotion),
      child: Scaffold(body: Center(child: child)),
    ),
  ));
}

void main() {
  group('the view', () {
    Finder quill() => find.descendant(
        of: find.byType(KitBusyMark), matching: find.byType(KitQuill));
    Iterable<double> dots(WidgetTester tester) => tester
        .widgetList<Opacity>(find.descendant(
            of: find.byType(KitBusyMark), matching: find.byType(Opacity)))
        .map((o) => o.opacity);

    testWidgets('writes, and holds still with all three dots under reduced '
        'motion', (tester) async {
      await _pump(tester, const KitBusyMark(color: Color(0xFF000000)));
      final at = tester.getTopLeft(quill()).dx;
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.getTopLeft(quill()).dx, isNot(at),
          reason: 'a mark that does not move is the hang it replaces');

      await _pump(tester, const KitBusyMark(color: Color(0xFF000000)),
          reducedMotion: true);
      final still = tester.getTopLeft(quill()).dx;
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.getTopLeft(quill()).dx, still);
      expect(dots(tester), [1.0, 1.0, 1.0],
          reason: 'the ellipsis stays written: it says the label goes on');
    });

    testWidgets('is the label\'s size: 1.4em by 1em, its gap before it',
        (tester) async {
      await _pump(tester, const KitBusyMark(size: 20, color: Color(0xFF000000)));
      expect(tester.getSize(find.byType(KitBusyMark)), const Size(34, 20));
      expect(KitBusyMark.widthFor(20), 34);
      await _pump(tester,
          const KitBusyMark(size: 20, color: Color(0xFF000000), solo: true));
      expect(tester.getSize(find.byType(KitBusyMark)), const Size(28, 20),
          reason: 'solo: it stands in an icon\'s place, no gap');
      expect(KitBusyMark.widthFor(20, solo: true), 28);
    });

    // ADR-237 addendum 2 (Xavier 2026-12-11, on his iPhone: "the plume should
    // be the same size as the letters"): the quill was 1em and stood 1.05em
    // over the baseline, half as tall again as the capitals.
    testWidgets('the quill is as tall as the label\'s capitals: 0.72em, its '
        'top on the cap line', (tester) async {
      await _pump(tester, const KitBusyMark(
          size: 20, color: Color(0xFF000000), solo: true));
      final qs = tester.getSize(quill());
      expect(qs.width, closeTo(0.72 * 20, 0.001));
      expect(qs.height, closeTo(0.72 * 20, 0.001));
      final box = tester.getTopLeft(find.byType(KitBusyMark));
      final q = tester.getTopLeft(quill());
      // The box's top is 0.875em over the baseline; the cap line is 0.72em.
      expect(q.dy - box.dy, closeTo(0.155 * 20, 0.01));
      // The quill's last step still ends inside the mark: .06 + .6 + .72.
      expect((0.06 + 0.6) * 20 + 14.4,
          lessThanOrEqualTo(tester.getSize(find.byType(KitBusyMark)).width));
    });

    testWidgets('a knob draws the dots alone', (tester) async {
      await _pump(tester,
          const KitBusyMark(color: Color(0xFF000000), dots: true));
      expect(quill(), findsNothing);
      expect(tester.getSize(find.byType(KitBusyMark)), const Size(11, 11));
    });

    testWidgets('says nothing to a screen reader', (tester) async {
      await _pump(tester, const KitBusyMark(color: Color(0xFF000000)));
      expect(find.byType(ExcludeSemantics), findsWidgets);
    });
  });

  group('KitButton', () {
    testWidgets('busy holds it; a leading glyph stays and the mark follows '
        'the label', (tester) async {
      var pressed = 0;
      await _pump(tester, KitButton.primary('Saving',
          icon: Icons.check, busy: true, onPressed: () => pressed++));
      expect(find.byType(KitBusyMark), findsOneWidget);
      expect(findKitIcon(Icons.check), findsOneWidget);
      expect(tester.getTopLeft(find.byType(KitBusyMark)).dx,
          greaterThanOrEqualTo(tester.getTopRight(find.text('Saving')).dx));
      await tester.tap(find.byType(KitButton));
      expect(pressed, 0, reason: 'held whatever onPressed says');
    });

    testWidgets('a trailing glyph gives its place to the mark', (tester) async {
      await _pump(tester, const KitButton.primary('Saving',
          icon: Icons.arrow_forward, iconTrailing: true, busy: true));
      expect(find.byType(KitBusyMark), findsOneWidget);
      expect(findKitIcon(Icons.arrow_forward), findsNothing,
          reason: 'one thing after the word: an arrow and an ellipsis '
              'would say two things');
    });

    testWidgets('held for another reason draws no mark', (tester) async {
      await _pump(tester, const KitButton.primary('Save'));
      expect(find.byType(KitBusyMark), findsNothing);
      await _pump(tester, KitButton.primary('Send now', wait: 42, onPressed: () {}));
      expect(find.byType(KitBusyMark), findsNothing, reason: 'a cooldown is not a request');
    });
  });

  group('the other kit controls', () {
    final cases = <String, Widget>{
      'link': const KitSettingLink('Reconnecting', icon: null, busy: true),
      'row action': const KitLibAct('Connecting', busy: true),
      'hx link': const KitHxLink('Load more', busy: true),
      'also': const SizedBox(width: 240, child: KitAlsoButton('Asking', icon: Icons.title, busy: true)),
      'icon': const KitIconButton(Icons.refresh, busy: true),
      'pill': const KitDayPill('Import', on: false, busy: true),
      'switch': const KitSwitch(value: true, busy: true),
      'tag': KitTag('Folder', onRemove: () {}, removeBusy: true),
    };
    cases.forEach((name, control) {
      testWidgets('$name draws the mark', (tester) async {
        await _pump(tester, control);
        expect(find.byType(KitBusyMark), findsOneWidget);
      });
    });

    testWidgets('a chosen chip keeps its tick; the mark follows its word',
        (tester) async {
      await _pump(tester, const KitChoiceChip('My notes', on: true, busy: true));
      expect(find.byType(KitBusyMark), findsOneWidget);
      expect(findKitIcon(Icons.check), findsOneWidget,
          reason: 'a leading glyph stays (kit §6.1)');
      expect(tester.getTopLeft(find.byType(KitBusyMark)).dx,
          greaterThanOrEqualTo(tester.getTopRight(find.text('My notes')).dx));
    });

    testWidgets('a pressed-by-nobody control draws nothing', (tester) async {
      await _pump(tester, const Column(children: [
        KitSettingLink('Reconnect', icon: null),
        KitLibAct('Connect'),
        KitHxLink('Load more'),
        KitIconButton(Icons.refresh),
        KitDayPill('Import', on: false),
        KitSwitch(value: true),
      ]));
      expect(find.byType(KitBusyMark), findsNothing);
    });
  });

  group("§34's slide switch knows which option was pressed", () {
    Widget host(ValueNotifier<bool> held, {required bool holds}) =>
        ValueListenableBuilder<bool>(
          valueListenable: held,
          builder: (context, h, _) => KitSlideSwitch<String>(
            label: 'How often',
            value: 'daily',
            held: h,
            onChanged: (_) {
              if (holds) held.value = true;
            },
            options: const [
              KitSlideOption('daily', 'Daily'),
              KitSlideOption('weekly', 'Weekly'),
              KitSlideOption('monthly', 'Monthly'),
            ],
          ),
        );

    Finder markIn(String label) => find.descendant(
        of: find.ancestor(of: find.text(label), matching: find.byType(Row)).first,
        matching: find.byType(KitBusyMark));

    testWidgets('the one pressed, for as long as it is held', (tester) async {
      final held = ValueNotifier(false);
      await _pump(tester, host(held, holds: true));
      await tester.tap(find.text('Weekly'));
      await tester.pump();
      expect(find.byType(KitBusyMark), findsOneWidget);
      expect(markIn('Weekly'), findsOneWidget);
      expect(markIn('Monthly'), findsNothing);
      held.value = false;
      await tester.pump();
      expect(find.byType(KitBusyMark), findsNothing);
    });

    testWidgets('a local choice that holds nothing leaves nothing behind',
        (tester) async {
      final held = ValueNotifier(false);
      await _pump(tester, host(held, holds: false));
      await tester.tap(find.text('Weekly'));
      await tester.pump();
      await tester.pump();
      expect(find.byType(KitBusyMark), findsNothing);
      // A later hold from elsewhere is not this press.
      held.value = true;
      await tester.pump();
      expect(find.byType(KitBusyMark), findsNothing);
    });
  });

  testWidgets('a control that left while its confirm was open does not throw',
      (tester) async {
    final show = ValueNotifier(true);
    final asked = <bool>[];
    await _pump(tester, ValueListenableBuilder<bool>(
      valueListenable: show,
      builder: (context, on, _) => on
          ? Builder(builder: (rowContext) => KitButton('Retry', onPressed: () {
              SupersessionConfirm.run(rowContext,
                  docId: 'd',
                  title: 'Retry?',
                  lead: 'It goes again.',
                  confirmLabel: 'Retry',
                  // Owed, so the confirm opens.
                  editCheck: (_) async => true,
                  studyCheck: (_) async => false,
                  onAsking: asked.add,
                  action: () async => null);
            }))
          : const SizedBox.shrink(),
    ));
    await tester.tap(find.text('Retry'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(asked, [true]);
    // A snapshot takes the row away behind the open panel, and the reader keeps it.
    show.value = false;
    await tester.pump();
    await tester.tap(find.text('Keep it as it is'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(asked, [true], reason: 'nothing left to tell: this used to setState a disposed row');
    expect(tester.takeException(), isNull);
  });

  testWidgets("§18's confirm marks its confirming button, not its Cancel",
      (tester) async {
    await _pump(tester, Builder(builder: (context) => KitButton('Open',
        onPressed: () => KitConfirm.show(context,
            title: 'Delete?',
            body: 'Gone.',
            confirmLabel: 'Delete',
            cancelLabel: 'Keep',
            busyLabel: 'Deleting',
            onConfirm: () async {
              await Future<void>.delayed(const Duration(milliseconds: 500));
              return null;
            }))));
    await tester.tap(find.text('Open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Delete'));
    await tester.pump();
    final marks = find.byType(KitBusyMark);
    expect(marks, findsOneWidget);
    expect(find.ancestor(of: marks, matching: find.widgetWithText(KitButton, 'Keep')), findsNothing);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 400));
  });
}
