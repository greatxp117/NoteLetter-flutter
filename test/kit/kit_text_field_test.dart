// KitTextField's value tracking (F-38, F-49). A TextField merges its style
// over Material 3's `bodyLarge`, whose 0.5 letter-spacing leaks into any face
// that does not pin its own — web's `.timefield input`, `.ss-input` and
// `.sf-desc` all track at 0, so an unpinned face draws ~8% wider than web's.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit.dart';

void main() {
  for (final face in KitFieldFace.values) {
    testWidgets('the ${face.name} face tracks at 0, value and placeholder',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: KitTextField(
            controller: TextEditingController(text: 'seed@noteletter.test'),
            placeholder: 'you@example.com',
            face: face,
          ),
        ),
      ));
      expect(Theme.of(tester.element(find.byType(KitTextField)))
              .textTheme
              .bodyLarge
              ?.letterSpacing,
          isNot(0),
          reason: 'the leak this pins against must exist, or the test proves '
              'nothing');
      final editable = tester.widget<EditableText>(find.byType(EditableText));
      expect(editable.style.letterSpacing, 0);
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.decoration!.hintStyle!.letterSpacing, 0);
    });
  }

  // §38.1 (Xavier, 2026-12-26): a name wraps instead of running off its side.
  testWidgets('a name that wraps: one line while it fits, more after; Return '
      'is Done and a pasted break is a space', (tester) async {
    final c = TextEditingController();
    addTearDown(c.dispose);
    Widget host({required bool wraps}) => MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 240,
                child: KitTextField(
                    controller: c, face: KitFieldFace.serif, wraps: wraps),
              ),
            ),
          ),
        );
    await tester.pumpWidget(host(wraps: true));
    double tall() => tester.getSize(find.byType(KitTextField)).height;
    final one = tall();
    await tester.enterText(find.byType(TextField), 'Bread');
    await tester.pump();
    expect(tall(), one);
    await tester.enterText(find.byType(TextField),
        'Bread, and everything else I have read about ovens');
    await tester.pump();
    expect(tall(), greaterThan(one + 15));
    await tester.enterText(find.byType(TextField), 'Rye\n and Spelt');
    expect(c.text, 'Rye and Spelt');
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.textInputAction, TextInputAction.done);
    expect(field.keyboardType, TextInputType.text);
    // The control: a field that does not wrap stays one line.
    c.text = 'Bread, and everything else I have read about ovens';
    await tester.pumpWidget(host(wraps: false));
    await tester.pump();
    expect(tall(), one);
  });
}
