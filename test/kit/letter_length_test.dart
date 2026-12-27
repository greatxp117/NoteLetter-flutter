/// Kit §48 Letter length (5.106.0, ADR-299; minutes only since 5.109.0,
/// ADR-302), and the one rule every letter figure reads. Web reference:
/// `tests/contract/letter-length.test.js`.
library;


import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_app/models/newsletter.dart';
import 'package:flutter_app/pages/onboarding/steps.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit.dart';

Future<void> _pump(WidgetTester tester, Widget Function() build,
    {double width = 402}) async {
  for (final b in Brightness.values) {
    tester.view.physicalSize = Size(width, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(MaterialApp(
      theme: b == Brightness.dark ? AppTheme.dark : AppTheme.light,
      home: Scaffold(
        body: SingleChildScrollView(
          child: Padding(padding: const EdgeInsets.all(18), child: build()),
        ),
      ),
    ));
    await tester.pump();
    expect(tester.takeException(), isNull, reason: 'threw in $b');
  }
}

/// A draft host: holds the value, as Letter settings and onboarding do.
class _Draft extends StatefulWidget {
  final int initial;
  final List<int> slid;
  const _Draft(this.initial, this.slid);
  @override
  State<_Draft> createState() => _DraftState();
}

class _DraftState extends State<_Draft> {
  late int v = widget.initial;
  @override
  Widget build(BuildContext context) => KitLetterLength(
        value: v,
        onSlide: (n) {
          widget.slid.add(n);
          setState(() => v = n);
        },
      );
}

Newsletter _letter(Map<String, dynamic> extra) => Newsletter.fromJson('n1', {
      'user_id': 'u',
      'status': 'sent',
      'subject': 'Your NoteLetter — On braising',
      'chunk_ids': ['a', 'b', 'c'],
      ...extra,
    });

Slider _slider(WidgetTester tester) => tester.widget<Slider>(find.byType(Slider));

void main() {
  group('§48 parts and its rule', () {
    testWidgets('the readout, a 1–10 range, its ends and the note, verbatim',
        (tester) async {
      await _pump(tester, () => _Draft(5, []));
      expect(find.text('About 5 min'), findsOneWidget);
      expect(find.textContaining('passage'), findsNothing,
          reason: 'no passage count since 5.109.0 (ADR-302)');
      final s = _slider(tester);
      expect((s.min, s.max, s.divisions), (1.0, 10.0, 9));
      expect(find.text('1 min'), findsOneWidget);
      expect(find.text('10 min'), findsOneWidget);
      expect(
        find.text('A guide, not a rule: letters fill to about this length, '
            'and a strong match goes in even when it runs long.'),
        findsOneWidget,
      );
      expect(s.semanticFormatterCallback!(5), 'About 5 minutes');
      expect(
        find.ancestor(
          of: find.byType(Slider),
          matching: find.byWidgetPredicate(
              (w) => w is Semantics && w.properties.label == 'Letter length'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('a range at most 440 wide, from the start of a wider column',
        (tester) async {
      await _pump(
        tester,
        () => SizedBox(
          width: 580,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [_Draft(5, [])],
          ),
        ),
        width: 640,
      );
      final range = tester.getRect(find.byType(Slider));
      expect(range.width, 440);
      expect(range.left, tester.getRect(find.byType(_Draft)).left);
      expect(tester.getRect(find.text('10 min')).right, range.right);
    });

    test('one minute is singular', () {
      expect(kitLengthValueText(1), 'About 1 minute');
      expect(kitLengthValueText(2), 'About 2 minutes');
    });

    testWidgets('a stored value above 10 moves the end to it, and is kept',
        (tester) async {
      await _pump(tester, () => _Draft(12, []));
      expect(find.text('About 12 min'), findsOneWidget);
      expect(find.text('12 min'), findsOneWidget);
      expect(_slider(tester).max, 12);
      expect(_slider(tester).value, 12);
    });

    testWidgets('a drag reports each step to a draft host, which commits '
        'nothing', (tester) async {
      final slid = <int>[];
      await _pump(tester, () => _Draft(3, slid));
      await tester.drag(find.byType(Slider), const Offset(400, 0));
      await tester.pump();
      expect(slid, isNotEmpty);
      expect(slid.last, 10);
      expect(find.text('About 10 min'), findsOneWidget);
    });
  });

  group('every letter figure reads the letter\'s own reading time', () {
    test('reading_minutes when the build counted it, else a minute a passage',
        () {
      expect(letterMinutes(_letter({'reading_minutes': 7}), 3), 7);
      expect(letterFigures(_letter({'reading_minutes': 7})),
          '3 passages · ~7 min read');
      expect(letterMinutes(_letter({}), 3), 3,
          reason: 'built before 5.109.0: a minute a passage (ADR-299)');
      expect(letterFigures(_letter({})), '3 passages · ~3 min read');
      expect(letterMinutes(null, 4), 4);
    });

    test('only a whole number above 0 is a reading time', () {
      expect(_letter({'reading_minutes': 0}).readingMinutes, isNull);
      expect(_letter({'reading_minutes': -2}).readingMinutes, isNull);
      expect(_letter({'reading_minutes': 2.5}).readingMinutes, isNull);
      expect(_letter({'reading_minutes': '4'}).readingMinutes, isNull);
      expect(_letter({'reading_minutes': 4.0}).readingMinutes, 4,
          reason: 'web: Number.isInteger(4.0)');
    });

    test('a letter\'s parts carry its minutes, and none without a count', () {
      expect(kitLetterParts(_letter({'reading_minutes': 9}))!.minutes, 9);
      expect(kitLetterParts(_letter({}))!.minutes, 3);
      final none = Newsletter.fromJson('n2', {
        'user_id': 'u',
        'status': 'sent',
        'subject': 'Your NoteLetter — x',
      });
      expect(kitLetterParts(none)!.minutes, isNull);
    });
  });

  group('onboarding: Letter length on the letter step, minutes in the summary',
      () {
    testWidgets('the letter step draws §48 over the wizard\'s value',
        (tester) async {
      final time = TextEditingController(text: '07:00');
      addTearDown(time.dispose);
      var count = 3;
      await _pump(
        tester,
        () => LetterStep(
          frequency: 'weekdays',
          onFrequency: (_) {},
          time: time,
          count: count,
          onCount: (n) => count = n,
          readings: false,
          onReadings: (_) {},
        ),
      );
      expect(find.text('Letter length'), findsOneWidget);
      expect(find.text('About 3 min'), findsOneWidget);
      expect(find.text('Passages per letter'), findsNothing);
      // `.ob-clabel .l`: sans 13/600.
      final label = tester.widget<Text>(find.text('Letter length')).style!;
      expect((label.fontFamily, label.fontSize, label.fontWeight),
          (AppTheme.fontSans, 13.0, FontWeight.w600));
      expect(find.text('How often'), findsOneWidget);
      // `.ob-timefield` keeps its 200, beginning at the start.
      final field = tester.getRect(find.byType(KitTextField));
      expect(field.width, lessThanOrEqualTo(200));
      expect(field.left, tester.getRect(find.text('Arrives at')).left);
    });

    testWidgets('the summary row says the minutes, not a count of passages',
        (tester) async {
      await _pump(
        tester,
        () => DoneStep(
          documents: const [],
          purpose: '',
          frequency: 'weekdays',
          time: '07:00',
          count: 3,
          readings: false,
          shelves: const [],
          saving: false,
          error: null,
          goTo: (_) {},
        ),
      );
      expect(find.textContaining('about 3 min'), findsOneWidget);
      expect(find.textContaining('3 passages'), findsNothing);
    });
  });
}
