// A shelf offered is its cloth label too (UI-only at 5.114.0, Xavier
// 2026-12-13; spec/features/shelf-chooser-label.md, kit §35 / §20.1 / §20.2),
// mirroring web tests/contract/shelf-chooser-label.test.js: the §20.2
// select's trigger draws the chosen shelf's label (or the label's unshelved
// state under the host's none word), 36 tall; §20.1's panel draws each shelf
// as its label, the ancestor path a muted prefix OUTSIDE it and the match
// 700; letter settings' Draw from lists labels; the split editor writes each
// part's name on its own label. No chooser draws a bare dot any more.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/models/tag.dart';
import 'package:flutter_app/pages/tags/reshelve_sheet.dart';
import 'package:flutter_app/pages/tags/split_shelf_sheet.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit.dart';

Tag _tag(String id, String title, {String? parent}) => Tag(
    id: id,
    userId: 'u',
    title: title,
    color: 'sage-500',
    documentCount: 1,
    parentTagId: parent);

final _shelves = [
  _tag('t-bread', 'Bread'),
  _tag('t-tax', 'Taxes'),
  _tag('t-rye', 'Rye', parent: 't-bread'),
];

Future<void> _reshelve(WidgetTester tester) async {
  tester.view.physicalSize = const Size(900, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.light,
    home: Scaffold(
      body: SingleChildScrollView(
        child: ShelfReshelveReview(
          title: 'Misc',
          sources: const [
            ReshelveItem('d1', 'Bread starter'),
            ReshelveItem('d2', 'Dragon story'),
          ],
          shelves: _shelves,
          onDone: () {},
          stored: StoredReshelve(
            key: 'tsk-1:1',
            result: const {
              'scanned': 2,
              'shelves': 2,
              'proposals': [
                {'documentId': 'd1', 'tagId': 't-bread', 'reason': ''},
              ],
            },
            unconsidered: 0,
            apply: (_) async => const {'filed': 0, 'skipped': {}},
          ),
          create: (name, created) {},
        ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

/// Every circle drawn under [of] — the dot the labels replaced — outside a
/// switch, whose thumb is one.
Iterable<BoxDecoration> _dots(WidgetTester tester, Finder of) => find
    .descendant(of: of, matching: find.byType(Container))
    .evaluate()
    .where((e) => e.findAncestorWidgetOfExactType<KitSwitch>() == null)
    .map((e) => (e.widget as Container).decoration)
    .whereType<BoxDecoration>()
    .where((d) => d.shape == BoxShape.circle);

void main() {
  group('§20.2 the select', () {
    testWidgets('the trigger draws the chosen shelf as its label, 36 tall',
        (tester) async {
      await _reshelve(tester);
      final d1 = find.byKey(const ValueKey('reshelve-pick-d1'));
      final tag = find.descendant(of: d1, matching: find.byType(KitShelfTag));
      expect(tag, findsOneWidget);
      expect(tester.widget<KitShelfTag>(tag).title, 'Bread');
      expect(tester.getSize(d1).height, 36);
      expect(KitShelfSelect.height, 36);
      expect(_dots(tester, d1), isEmpty, reason: 'no dot beside the label');
    });

    testWidgets('none chosen: the label’s unshelved state under the none word',
        (tester) async {
      await _reshelve(tester);
      final d2 = find.byKey(const ValueKey('reshelve-pick-d2'));
      final tag = tester.widget<KitShelfTag>(
          find.descendant(of: d2, matching: find.byType(KitShelfTag)));
      expect(tag.noneWord, 'Leave unshelved');
      expect(tag.inset, isTrue, reason: 'its hollow spine in line');
      expect(find.descendant(of: d2, matching: find.text('Leave unshelved')),
          findsOneWidget);
      expect(_dots(tester, d2), isEmpty);
    });
  });

  group('§20.1 the panel', () {
    testWidgets('each shelf is its label; the path stays outside; no dots',
        (tester) async {
      await _reshelve(tester);
      await tester.tap(find.byKey(const ValueKey('reshelve-pick-d2')));
      await tester.pumpAndSettle();
      final none = find.byKey(const ValueKey('shelf-pick-row-0'));
      expect(
          tester
              .widget<KitShelfTag>(
                  find.descendant(of: none, matching: find.byType(KitShelfTag)))
              .noneWord,
          'Leave unshelved');
      // Bread, then its child Rye under it (tree order), then Taxes.
      for (final (i, title) in [(1, 'Bread'), (2, 'Rye'), (3, 'Taxes')]) {
        final row = find.byKey(ValueKey('shelf-pick-row-$i'));
        final tag = find.descendant(of: row, matching: find.byType(KitShelfTag));
        expect(tester.widget<KitShelfTag>(tag).title, title, reason: 'row $i');
        expect(_dots(tester, row), isEmpty, reason: 'row $i draws no dot');
      }
      final rye = find.byKey(const ValueKey('shelf-pick-row-2'));
      expect(find.descendant(of: rye, matching: find.text('Bread › ')),
          findsOneWidget,
          reason: 'the ancestor path, muted');
      expect(
          find.descendant(
              of: find.descendant(of: rye, matching: find.byType(KitShelfTag)),
              matching: find.text('Bread › ')),
          findsNothing,
          reason: 'the path is not part of the label');
    });

    testWidgets('the typed run is 700 inside the label', (tester) async {
      await _reshelve(tester);
      await tester.tap(find.byKey(const ValueKey('reshelve-pick-d2')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('shelf-pick-search')), 'ax');
      await tester.pump();
      final row = find.byKey(const ValueKey('shelf-pick-row-0'));
      final tag = find.descendant(of: row, matching: find.byType(KitShelfTag));
      expect(tester.widget<KitShelfTag>(tag).title, 'Taxes');
      final rich = tester
          .widgetList<RichText>(find.descendant(of: tag, matching: find.byType(RichText)))
          .map((r) => r.text)
          .firstWhere((t) => t.toPlainText() == 'Taxes');
      final bold = <String>[];
      rich.visitChildren((span) {
        if (span is TextSpan && span.style?.fontWeight == FontWeight.w700) {
          bold.add(span.text ?? '');
        }
        return true;
      });
      expect(bold, ['ax']);
    });
  });

  testWidgets('Draw from lists each shelf as its label', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Column(children: [
          KitSourceToggle(label: 'Gardening', colorToken: 'sage-500', value: true, onChanged: (_) {}),
          KitSourceToggle(label: 'Typography', colorToken: 'plum-500', value: false, onChanged: (_) {}),
        ]),
      ),
    ));
    expect(
        tester.widgetList<KitShelfTag>(find.byType(KitShelfTag)).map((t) => t.title),
        ['Gardening', 'Typography']);
    expect(_dots(tester, find.byType(KitSourceToggle).first), isEmpty);
  });

  testWidgets('the split editor writes each part’s name on its own label',
      (tester) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(
        navigatorKey: nav, theme: AppTheme.light, home: const SizedBox()));
    unawaited(nav.currentState!.push(MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        body: SplitShelfSheet(
          title: 'Politics',
          proposal: const {
            'tagId': 't1',
            'title': 'Politics',
            'documentCount': 9,
            'rationale': 'Two subjects.',
            'unassignedDocumentIds': [],
            'parts': [
              {'title': 'US politics', 'description': '', 'color': 'sage-500', 'documentIds': ['d1']},
              {'title': 'Geopolitics', 'description': '', 'color': 'plum-500', 'documentIds': ['d2']},
            ],
          },
          apply: (_) async => const {'created': [], 'skipped': {}},
        ),
      ),
    )));
    await tester.pumpAndSettle();
    final fields = find.byType(KitShelfNameField);
    expect(fields, findsNWidgets(2));
    final tag = tester.widget<KitShelfTag>(
        find.descendant(of: fields.first, matching: find.byType(KitShelfTag)));
    expect((tag.expand, tag.height), (true, 32.0));
    expect(
        find.descendant(of: fields.first, matching: find.byType(TextField)),
        findsOneWidget,
        reason: 'the name is typed on the label');
    await tester.enterText(
        find.descendant(of: fields.first, matching: find.byType(TextField)),
        'American politics');
    await tester.pump();
    expect(find.text('American politics'), findsOneWidget);
    expect(_dots(tester, find.byType(SplitShelfSheet)), isEmpty,
        reason: 'no part draws a dot beside its name');
  });
}
