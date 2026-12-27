// Web's `.lx-cloud` (`app-library.css`), the scope around what a connected
// service brings in. F-160's first frame drew an import row as `.proc-row`'s
// card, with a filled pill, while every test was green: the
// scope was never ported, because a scope is a fact about the HOST.
//
// Both directions are held: inside it the row is flat, and outside it the same
// widgets keep the card, as every other host of `.proc-row` does on web.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/theme/tokens.dart';
import 'package:flutter_app/widgets/kit/kit.dart';

void main() {
  Future<void> pump(WidgetTester tester, Widget w) => tester.pumpWidget(
      MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(body: SingleChildScrollView(child: w))));

  Widget card({bool failed = false}) => KitProcCard(
        mark: const KitCoverLead(id: 'j1', type: 'pdf'),
        title: 'old-notes.pdf',
        subtitle: 'Google Drive · /Docs/old-notes.pdf',
        failed: failed,
        pill: const KitProcPill('Waiting', tone: KitProcTone.wait),
        foot: const SizedBox.shrink(),
      );

  BoxDecoration rowDecoration(WidgetTester tester) => tester
      .widget<Container>(find
          .descendant(
              of: find.byType(KitProcCard), matching: find.byType(Container))
          .first)
      .decoration! as BoxDecoration;

  Container pillBox(WidgetTester tester) => tester.widget<Container>(find
      .descendant(
          of: find.byType(KitProcPill), matching: find.byType(Container))
      .first);

  Text pillWords(WidgetTester tester) => tester.widget<Text>(find.descendant(
      of: find.byType(KitProcPill), matching: find.text('Waiting')));

  Text head(WidgetTester tester) =>
      tester.widget<Text>(find.text('Cloud imports · 1'));

  group('outside the scope, the card stands', () {
    testWidgets('a row is `.proc-row`: surface, a whole border, a shadow',
        (tester) async {
      await pump(tester, card());
      final d = rowDecoration(tester);
      expect(d.color, isNotNull);
      expect(d.boxShadow, isNotEmpty);
      expect(d.borderRadius, isNotNull);
      expect((d.border! as Border).top.style, BorderStyle.solid);
    });

    testWidgets('a pill has its fill and padding', (tester) async {
      await pump(tester, card());
      expect(pillBox(tester).decoration, isNotNull);
      expect(pillBox(tester).padding, isNot(EdgeInsets.zero));
    });
  });

  group('inside `.lx-cloud`', () {
    testWidgets('a row is flat on a --rule edge, the title serif 16/21',
        (tester) async {
      await pump(tester, KitCloudScope(child: card()));
      final d = rowDecoration(tester);
      expect(d.color, isNull);
      expect(d.boxShadow, isNull);
      expect(d.borderRadius, isNull);
      final b = d.border! as Border;
      expect(b.top, BorderSide.none);
      final t = Tokens.of(tester.element(find.byType(KitProcCard)));
      expect(b.bottom.color, t.rule);
      final title = tester.widget<Text>(find.text('old-notes.pdf'));
      expect(title.style!.fontSize, 16);
      expect(title.style!.height, 21 / 16);
    });

    testWidgets('a failed row keeps the plain rule (the cascade\'s order)',
        (tester) async {
      await pump(tester, KitCloudScope(child: card(failed: true)));
      final t = Tokens.of(tester.element(find.byType(KitProcCard)));
      expect((rowDecoration(tester).border! as Border).bottom.color, t.rule);
    });

    testWidgets('a pill is its words: no fill, no padding, the small label',
        (tester) async {
      await pump(tester, KitCloudScope(child: card()));
      expect(pillBox(tester).decoration, isNull);
      expect(pillBox(tester).padding, EdgeInsets.zero);
      final want = KitText.labelSmall(tester.element(find.byType(KitProcPill)),
          color: Tokens.of(tester.element(find.byType(KitProcPill))).fgMuted);
      expect(pillWords(tester).style, want);
      expect(want.fontFamily, AppTheme.fontSans);
      expect(want.fontSize, 12);
    });

    testWidgets('a sentence is the app\'s own voice, upright', (tester) async {
      await pump(tester,
          const KitCloudScope(child: KitCloudNote('0 of 1 imported')));
      final s = tester.widget<Text>(find.text('0 of 1 imported')).style!;
      expect(s.fontFamily, AppTheme.fontSans);
      expect(s.fontSize, 14);
      expect(s.fontStyle, isNot(FontStyle.italic));
      expect(s.color,
          Tokens.of(tester.element(find.byType(KitCloudNote))).fgLede);
    });
  });

  // Web `:is(.lx-cloud, .dp-svc) .lib-section-h`.
  group('the head over a list', () {
    Border? edge(WidgetTester tester) {
      final box = tester.widget<Container>(find
          .descendant(
              of: find.byType(KitCloudHead), matching: find.byType(Container))
          .first);
      return (box.decoration as BoxDecoration?)?.border as Border?;
    }

    double over(WidgetTester tester) =>
        tester.getTopLeft(find.text('Cloud imports · 1')).dy -
        tester.getTopLeft(find.byType(KitCloudHead)).dy;

    testWidgets('is a label in the ink, its note in the app\'s words',
        (tester) async {
      await pump(
          tester,
          const KitCloudScope(
              child: KitCloudHead('Cloud imports · 1', note: '0 of 1 imported')));
      final context = tester.element(find.byType(KitCloudHead));
      final t = Tokens.of(context);
      expect(head(tester).style, KitText.label(context, color: t.fg));
      expect(tester.widget<Text>(find.text('0 of 1 imported')).style,
          KitCloudNote.styleOf(context));
      expect(tester.getTopRight(find.text('0 of 1 imported')).dx,
          tester.getTopRight(find.byType(KitCloudHead)).dx,
          reason: 'the note stands at the far end');
    });

    testWidgets('the Library rules it off, in the quiet line', (tester) async {
      await pump(
          tester, const KitCloudScope(child: KitCloudHead('Cloud imports · 1')));
      final t = Tokens.of(tester.element(find.byType(KitCloudHead)));
      expect(edge(tester)!.top.color, t.border);
      expect(over(tester), closeTo(18 + 1 + 12, .6));
    });

    testWidgets('a service\'s page does not', (tester) async {
      await pump(
          tester,
          const KitCloudScope(
              ruled: false, child: KitCloudHead('Cloud imports · 1')));
      expect(edge(tester), isNull);
      expect(over(tester), closeTo(18 + 14, .6));
    });

    testWidgets('a day of Import history is a sentence, not a label',
        (tester) async {
      await pump(
          tester,
          const KitCloudScope(
              ruled: false,
              child: KitCloudHead('Dec 26, 2026', day: true, top: 10)));
      expect(
          tester.widget<Text>(find.text('Dec 26, 2026')).style,
          KitCloudNote.styleOf(tester.element(find.byType(KitCloudHead))));
    });

    testWidgets('outside the scope it is the plain section head',
        (tester) async {
      await pump(tester, const KitCloudHead('Cloud imports · 1'));
      expect(find.byType(SectionHeader), findsOneWidget);
    });
  });
}
