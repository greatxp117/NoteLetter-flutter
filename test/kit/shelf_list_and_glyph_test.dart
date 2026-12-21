// UI-only at 5.118.1 (Xavier 2026-12-21: "There should be a link to the general
// shelves page from the library page. Remove the description from the row view
// of the shelf UI. Also, I want a new shelf icon"). Web's
// tests/contract/shelf-list-and-glyph.test.js holds the reference.
//
// 1. Kit §42's catalogue (List) names a shelf by its title and figures, with no
//    description; the covers (Grid) keep it.
// 2. The Library's Shelf facet carries *All shelves →*, which opens the Shelves
//    page; without the callback the label stands alone.
// 3. Books standing are ONE shelf (Xavier 2026-12-21: "the icon that's
//    currently used for library can be used for that, and then a different
//    icon found for library, and then the overall shelves page"): a shelf's
//    mark, in its color, where an 8×11 rounded swatch stood. Library is books
//    lying in a stack, the Shelves page a bookcase (the mirror's currency is
//    web_icons_test's).
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/models/document.dart';
import 'package:flutter_app/models/tag.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/theme/tokens.dart';
import 'package:flutter_app/widgets/kit/kit.dart';

const _desc = 'Cooking, recipes and kitchen technique';

final _shelves = [
  Tag.fromJson('cook', {
    'user_id': 'u1',
    'title': 'Recipes',
    'color': 'brick-500',
    'description': _desc,
  }),
];

Document _doc(String id, List<String> tags) => Document(
  id: id,
  userId: 'u1',
  title: id,
  type: 'pdf',
  status: DocumentStatus.complete,
  createdAt: DateTime(2026, 7, 1).millisecondsSinceEpoch,
  chunkCount: 2,
  tagIds: tags,
);

Future<void> _pump(WidgetTester tester, Widget child, Brightness b) async {
  tester.view.physicalSize = const Size(1280, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpWidget(
    MaterialApp(
      theme: b == Brightness.dark ? AppTheme.dark : AppTheme.light,
      home: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  );
  await tester.pump(const Duration(milliseconds: 50));
  await tester.pump(const Duration(milliseconds: 400));
  expect(tester.takeException(), isNull, reason: 'threw in $b');
}

void main() {
  final model = kitShelfModel(_shelves, [_doc('Bread', ['cook']), _doc('Loose', [])]);
  final nodes = [...model.roots, if (model.unshelvedNode != null) model.unshelvedNode!];
  final actions = KitShelfActions(onOpenShelf: (_) {});

  testWidgets('List draws no description, a named shelf’s or Unshelved’s', (tester) async {
    for (final b in Brightness.values) {
      await _pump(tester, KitShelfCatalogue(nodes: nodes, letterOn: false, actions: actions), b);
      expect(find.text('Recipes'), findsOneWidget);
      // Recipes and Unshelved each hold one unread volume of two passages.
      expect(find.text('1 volume · 2 passages · 1 unread'), findsNWidgets(2));
      expect(find.text(_desc), findsNothing);
      expect(find.text('Volumes no shelf has claimed yet.'), findsNothing);
    }
  });

  testWidgets('Grid keeps the description', (tester) async {
    await _pump(tester, KitShelfCovers(nodes: nodes, letterOn: false, actions: actions), Brightness.light);
    expect(find.text(_desc), findsOneWidget);
    // Each head leads with the shelf's mark at 22 (a 14×20 swatch until then):
    // Recipes and Unshelved. A cover's line here is its passage figure.
    final marks = tester.widgetList<KitShelfMark>(find.byType(KitShelfMark));
    expect(marks.where((m) => m.size == 22), hasLength(2));
  });

  testWidgets('the Shelf facet carries All shelves →, which opens the Shelves page', (tester) async {
    var opened = 0;
    for (final b in Brightness.values) {
      await _pump(
        tester,
        SizedBox(
          width: 300,
          child: KitShelfFacet(
            total: 2,
            value: null,
            onChanged: (_) {},
            onAllShelves: () => opened++,
            items: const [KitShelfFacetItem('cook', 'Recipes', count: 1)],
          ),
        ),
        b,
      );
      expect(find.text('SHELF'), findsOneWidget);
      // On the label's line, at its trailing edge.
      final label = tester.getRect(find.text('SHELF'));
      final link = tester.getRect(find.text('All shelves →'));
      expect((link.bottom - label.bottom).abs(), lessThan(4), reason: 'one line');
      expect(link.left, greaterThan(label.right));
      await tester.tap(find.text('All shelves →'));
    }
    expect(opened, 2);
    // Without the callback the label stands alone.
    await _pump(
      tester,
      KitShelfFacet(
        total: 2,
        value: null,
        onChanged: (_) {},
        items: const [KitShelfFacetItem('cook', 'Recipes', count: 1)],
      ),
      Brightness.light,
    );
    expect(find.text('SHELF'), findsOneWidget);
    expect(find.text('All shelves →'), findsNothing);
  });

  test('the three glyphs: books standing, books lying, a bookcase', () {
    String d(String name, int i) => kitWebIcons[name]![i].d ?? 'rect';
    expect([for (var i = 0; i < 4; i++) d('IcoBooks', i)], ['M4 4v16', 'M8 8v12', 'M12 6v14', 'm16 6 4 14']);
    // Library: three books lying, then their spines' lines.
    expect(kitWebIcons['IcoLibrary']!.where((x) => x.d == null), hasLength(3));
    // The Shelves page: the case, its shelf, two rows of books.
    final shelf = kitWebIcons['IcoShelf']!;
    expect(shelf, hasLength(4));
    expect(shelf[0].d, isNull, reason: 'the case');
    expect(shelf[1].d, 'M3.5 12h17');
  });

  KitWebIconPainter painterOf(WidgetTester tester, Finder mark) => tester
      .widget<CustomPaint>(find.descendant(of: mark, matching: find.byType(CustomPaint)))
      .painter! as KitWebIconPainter;

  testWidgets('a shelf row leads with the shelf’s mark: books standing, in its color', (tester) async {
    for (final b in Brightness.values) {
      await _pump(
        tester,
        SizedBox(
          width: 300,
          child: KitShelfFacet(
            total: 2,
            value: null,
            onChanged: (_) {},
            items: const [KitShelfFacetItem('cook', 'Recipes', color: Colors.teal, count: 1)],
          ),
        ),
        b,
      );
      final marks = find.byType(KitShelfMark);
      expect(marks, findsNWidgets(2), reason: 'Every shelf and Recipes');
      final every = painterOf(tester, marks.at(0));
      final cook = painterOf(tester, marks.at(1));
      expect(cook.shapes, kitWebIcons['IcoBooks']);
      expect(cook.color, Colors.teal);
      expect(cook.strokeWidth, 2.25, reason: 'heavier than the family, so the color reads');
      final ctx = tester.element(marks.at(0));
      expect(every.color, Tokens.of(ctx).fgSubtle, reason: 'Every shelf is the neutral mark');
      expect(tester.getSize(marks.at(1)), const Size(15, 15));
      // No rounded swatch is left in the row.
      expect(
        find.descendant(
          of: find.byType(KitShelfFacet),
          matching: find.byWidgetPredicate((w) => w is Container && w.constraints == const BoxConstraints.tightFor(width: 8, height: 11)),
        ),
        findsNothing,
      );
    }
  });

  testWidgets('the swatch’s old name draws the mark', (tester) async {
    await _pump(tester, const KitShelfSwatch(Colors.red), Brightness.light);
    expect(painterOf(tester, find.byType(KitShelfMark)).shapes, kitWebIcons['IcoBooks']);
  });
}
