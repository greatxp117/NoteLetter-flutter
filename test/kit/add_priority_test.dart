import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/shared/priority.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit.dart';

/// Kit §20.4 Priority and pin at add (5.101.0, ADR-294; web
/// `shared/AddPriority.jsx`): what an add carries, and the block.
void main() {
  group('ChosenWeight → what an add carries', () {
    late ChosenWeight c;
    setUp(() => c = ChosenWeight());
    tearDown(() => c.dispose());

    test('Default and off: no key at all, on the endpoints or the capture', () {
      expect(c.priority, 'default');
      expect(c.pin, isFalse);
      expect(c.any, isFalse);
      expect(c.weight.keys, isEmpty);
      expect(c.weight.captureFields, isEmpty);
    });

    test('Low · Normal · High are the reader\'s own numbers', () {
      for (final (id, v) in [('low', 0.2), ('normal', 0.5), ('high', 0.8)]) {
        c.setPriority(id);
        expect(c.weight.keys, {'sourcePriority': v}, reason: id);
        expect(c.weight.captureFields, {
          'source_priority': {'doubleValue': v},
        }, reason: id);
      }
      c.setPriority('default');
      expect(c.weight.keys, isEmpty, reason: 'back to Default sends nothing');
    });

    test('the pin is includeInNextLetter: true, and nothing when unticked', () {
      c.setPin(true);
      expect(c.any, isTrue);
      expect(c.weight.keys, {'includeInNextLetter': true});
      expect(c.weight.captureFields, {
        'include_in_next_letter': {'booleanValue': true},
      });
      c.setPin(false);
      expect(c.weight.keys, isEmpty);
    });

    test('an add holds the choice as it stood when pressed', () {
      c.setPriority('high');
      c.setPin(true);
      final pressed = c.weight;
      c.clear();
      expect(c.any, isFalse);
      expect(pressed.keys, {'sourcePriority': 0.8, 'includeInNextLetter': true});
    });

    test('a null priority chosen as such goes as itself; a capture carries none',
        () {
      const w = AddWeight.weighed(null);
      expect(w.keys, {'sourcePriority': null});
      expect(w.captureFields, isEmpty);
    });
  });

  group('KitAddPriority — the block', () {
    late ChosenWeight c;
    setUp(() => c = ChosenWeight());
    tearDown(() => c.dispose());

    Future<void> pump(WidgetTester tester, {bool disabled = false}) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: KitAddPriority(chosen: c, disabled: disabled),
          ),
        ),
      ));
      await tester.pump();
    }

    double top(WidgetTester tester, String text) =>
        tester.getTopLeft(find.text(text)).dy;

    testWidgets('every required part, in order', (tester) async {
      await pump(tester);
      final label = top(tester, 'PRIORITY');
      final track = tester.getTopLeft(find.byType(KitSlideSwitch<String>)).dy;
      final sentence = top(tester, KitAddPriority.sentence);
      final pin = top(tester, KitAddPriority.pinTitle);
      expect(label, lessThan(track));
      expect(track, lessThan(sentence));
      expect(sentence, lessThan(pin));
      expect(find.text(KitAddPriority.pinSub), findsOneWidget);
      for (final l in ['Default', 'Low', 'Normal', 'High']) {
        expect(find.text(l), findsOneWidget, reason: l);
      }
      final sw = tester.widget<KitSlideSwitch<String>>(
          find.byType(KitSlideSwitch<String>));
      expect(sw.variant, KitSlideVariant.priority);
      expect(sw.label, 'Priority');
      expect(sw.value, 'default', reason: 'Default lit on open');
      expect(tester.widget<KitCheckRow>(find.byType(KitCheckRow)).value, isFalse);
    });

    testWidgets('a draft: the switch moves with the press, the box ticks at once',
        (tester) async {
      await pump(tester);
      await tester.tap(find.text('High'));
      await tester.pump();
      expect(c.priority, 'high');
      expect(
          tester
              .widget<KitSlideSwitch<String>>(find.byType(KitSlideSwitch<String>))
              .value,
          'high');
      await tester.tap(find.text(KitAddPriority.pinTitle));
      await tester.pump();
      expect(c.pin, isTrue);
      expect(tester.widget<KitCheckRow>(find.byType(KitCheckRow)).value, isTrue);
    });

    testWidgets('held while a single add is in flight: nothing moves',
        (tester) async {
      await pump(tester, disabled: true);
      await tester.tap(find.text('Low'), warnIfMissed: false);
      await tester.tap(find.text(KitAddPriority.pinTitle), warnIfMissed: false);
      await tester.pump();
      expect(c.priority, 'default');
      expect(c.pin, isFalse);
      expect(tester.widget<KitCheckRow>(find.byType(KitCheckRow)).onChanged,
          isNull);
    });
  });
}
