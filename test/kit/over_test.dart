// Component kit §1.7, §6.9, §38, §57 (UI-only at 5.127.0): what stands over a
// page has a ground and an edge of its own in both themes, a focused field is
// its outline alone, and a long sentence is cut with *Read more* only when it
// really is cut.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/pages/search/search_field.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/theme/tokens.dart';
import 'package:flutter_app/widgets/kit/kit.dart';

import '../support/kit_bar.dart';

Widget _host(Widget body, [Brightness b = Brightness.light]) => MaterialApp(
  theme: b == Brightness.dark ? AppTheme.dark : AppTheme.light,
  home: Scaffold(body: body),
);

void _size(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// The first decoration at or above [f] with a shadow or a ground.
BoxDecoration _box(WidgetTester tester, Finder f) =>
    tester
            .widgetList<DecoratedBox>(
              find.ancestor(of: f, matching: find.byType(DecoratedBox)),
            )
            .map((d) => d.decoration)
            .whereType<BoxDecoration>()
            .firstWhere((d) => d.boxShadow != null || d.color != null);

/// Every box drawn with a shadow spread 4 round it: the glow.
Iterable<BoxShadow> _glows(WidgetTester tester) => [
  for (final d in tester.widgetList<DecoratedBox>(find.byType(DecoratedBox)))
    if (d.decoration case final BoxDecoration b)
      for (final s in b.boxShadow ?? const <BoxShadow>[])
        if (s.spreadRadius == 4) s,
];

void main() {
  group('§1.7 over the page', () {
    test('the ground is white by day and two steps up at night', () {
      expect(Tokens.light.surfaceOver, Tokens.light.surface);
      expect(Tokens.dark.surfaceOver, const Color(0xFF352935));
      for (final t in [Tokens.light, Tokens.dark]) {
        final hairline = t.shadowOver.last;
        expect((hairline.spreadRadius, hairline.blurRadius), (1.0, 0.0));
      }
      expect(Tokens.dark.shadowOver, isNot(Tokens.light.shadowOver));
    });

    for (final b in Brightness.values) {
      final t = b == Brightness.dark ? Tokens.dark : Tokens.light;

      testWidgets('a docked composer is a card with no border, ringed only '
          'while its field has focus — $b', (tester) async {
        _size(tester, const Size(402, 874));
        final c = TextEditingController();
        addTearDown(c.dispose);
        await tester.pumpWidget(
          _host(
            Center(
              child: KitAskComposer(
                controller: c,
                label: 'Ask your library',
                placeholder: 'Ask',
                onSubmit: () {},
              ),
            ),
            b,
          ),
        );
        BoxDecoration card() => _box(tester, find.byType(KitGrowField));
        expect(card().color, t.surfaceOver);
        expect(card().border, isNull);
        expect(card().boxShadow, t.shadowOver);
        await tester.tap(find.byType(TextField));
        await tester.pumpAndSettle();
        expect(card().boxShadow, [
          ...t.shadowOver,
          BoxShadow(color: t.accent, spreadRadius: 1),
        ]);
      });

      testWidgets('Support\'s refusal is on the card, never over the page\'s '
          'words — $b', (tester) async {
        _size(tester, const Size(402, 874));
        final c = TextEditingController();
        addTearDown(c.dispose);
        await tester.pumpWidget(
          _host(
            Center(
              child: KitDComposer(
                controller: c,
                label: 'Send to support',
                placeholder: 'What happened?',
                error: 'Your message could not be sent.',
                onSend: () {},
              ),
            ),
            b,
          ),
        );
        final said = find.byType(KitFailureInline);
        final card = find.byType(KitDockCard);
        expect(find.descendant(of: card, matching: said), findsOneWidget);
        expect(_box(tester, find.byType(KitGrowField)).color, t.surfaceOver);
        expect(tester.getRect(said).bottom,
            lessThan(tester.getRect(find.byType(KitGrowField)).top));
      });

      testWidgets('the phone\'s bar and the sheet it drops — $b', (
        tester,
      ) async {
        _size(tester, const Size(402, 874));
        await tester.pumpWidget(
          _host(
            const KitDPage(
              folio: '§ Ask',
              title: 'Ask',
              sheet: KitDSheet(
                label: 'Conversations',
                peek: Text('Conversations'),
                body: Text('One'),
              ),
              child: SizedBox(height: 1200),
            ),
            b,
          ),
        );
        await tester.pumpAndSettle();
        BoxDecoration bar() =>
            tester
                    .widget<AnimatedContainer>(
                      find.byKey(const ValueKey('d-bar-fill')),
                    )
                    .decoration!
                as BoxDecoration;
        expect(bar().boxShadow, isNull);
        await dropSheet(tester);
        await tester.pumpAndSettle();
        expect(bar().color, t.surfaceOver);
        expect(bar().boxShadow, t.shadowOver);
      });

      testWidgets('the list beside a column takes the ground and keeps its '
          'shadow — $b', (tester) async {
        _size(tester, const Size(1280, 900));
        await tester.pumpWidget(
          _host(
            const KitDPage(
              folio: '§ Ask',
              title: 'Ask',
              sheet: KitDSheet(
                label: 'Conversations',
                peek: Text('Conversations'),
                body: Text('One'),
              ),
              child: SizedBox(height: 1200),
            ),
            b,
          ),
        );
        await tester.pumpAndSettle();
        final d = _box(tester, find.text('One'));
        expect(d.color, t.surfaceOver);
        expect(d.boxShadow, isNot(t.shadowOver));
      });
    }
  });

  group('§6.9 a focused field is its outline alone', () {
    testWidgets('Search', (tester) async {
      final c = TextEditingController();
      addTearDown(c.dispose);
      await tester.pumpWidget(
        _host(
          SearchQueryField(
            controller: c,
            onSubmitted: (_) {},
            onClear: () {},
          ),
        ),
      );
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      expect(_glows(tester), isEmpty);
    });

    testWidgets('a name field', (tester) async {
      final c = TextEditingController();
      addTearDown(c.dispose);
      await tester.pumpWidget(
        _host(KitTextField(controller: c, face: KitFieldFace.serif)),
      );
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      expect(_glows(tester), isEmpty);
    });

    test('no field draws one in the source', () {
      for (final f in [
        'lib/widgets/kit/kit_shelf_chips.dart',
        'lib/pages/reader/manuscript_panel.dart',
      ]) {
        expect(
          File(f).readAsStringSync(),
          isNot(contains('accentSoft, spreadRadius: 4')),
          reason: f,
        );
      }
    });
  });

  group('§57 read more', () {
    const style = TextStyle(fontSize: 14, height: 1.45);
    final long = List.filled(10, 'the page could not be read').join(' ');
    Future<void> pump(WidgetTester tester, String text, {double width = 300, int lines = 2}) =>
        tester.pumpWidget(
          _host(
            Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: width,
                child: KitMoreText(text, style: style, lines: lines),
              ),
            ),
          ),
        );
    Text sentence(WidgetTester tester, String text) =>
        tester.widget<Text>(find.text(text));

    testWidgets('a sentence that fits has no control', (tester) async {
      await pump(tester, 'No readable text was found.');
      expect(find.text('Read more'), findsNothing);
    });

    testWidgets('a long one is cut after its lines, opened in place and '
        'folded again, and says which', (tester) async {
      final semantics = tester.ensureSemantics();
      await pump(tester, long);
      expect(sentence(tester, long).maxLines, 2);
      expect(sentence(tester, long).overflow, TextOverflow.ellipsis);
      final top = tester.getTopLeft(find.text(long));
      final cut = tester.getSize(find.text(long)).height;
      expect(
        tester.getSemantics(find.text('Read more')),
        isSemantics(hasExpandedState: true, isExpanded: false, isButton: true),
      );
      await tester.tap(find.text('Read more'));
      await tester.pump();
      expect(sentence(tester, long).maxLines, isNull);
      expect(tester.getSize(find.text(long)).height, greaterThan(cut));
      expect(tester.getTopLeft(find.text(long)), top);
      expect(
        tester.getSemantics(find.text('Read less')),
        isSemantics(hasExpandedState: true, isExpanded: true),
      );
      await tester.tap(find.text('Read less'));
      await tester.pump();
      expect(tester.getSize(find.text(long)).height, cut);
      semantics.dispose();
    });

    testWidgets('measured again when the column changes width, and by the '
        'text the reader reads at', (tester) async {
      const words = 'No readable text was found. Retry, or remove this source.';
      await pump(tester, words, width: 600);
      expect(find.text('Read more'), findsNothing);
      await pump(tester, words, width: 90);
      expect(find.text('Read more'), findsOneWidget);
      tester.platformDispatcher.textScaleFactorTestValue = 3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pump(tester, words, width: 600);
      await tester.pump();
      expect(find.text('Read more'), findsOneWidget);
    });

    testWidgets('a row cuts at two lines, an arrival at four', (tester) async {
      _size(tester, const Size(402, 874));
      for (final (small, lines) in [(false, 2), (true, 4)]) {
        await tester.pumpWidget(
          _host(KitLibProcMessage(long, small: small)),
        );
        expect(sentence(tester, long).maxLines, lines);
      }
    });
  });
}
