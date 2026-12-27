// Kit §29 (5.60.0, ADR-214; web library-d.test.js "a ready library: folio,
// Filters (Order, Kind, Shelf)"): the Library's sheet leads with its switch,
// and the shelves, the list that grows with the library, come last.
// Mutant: KitLibOrder moved back under the Shelf facet — red.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/models/document.dart';
import 'package:flutter_app/models/tag.dart';
import 'package:flutter_app/widgets/kit/kit.dart';

import '../support/kit_bar.dart';
import 'sources_harness.dart';

Document _doc(String id, String type, {List<String> tagIds = const []}) =>
    Document(
        id: id,
        userId: 'u1',
        title: 'A $type',
        type: type,
        status: DocumentStatus.complete,
        tagIds: tagIds,
        createdAt: DateTime(2026, 11, 4).millisecondsSinceEpoch);

Future<void> _pump(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await pumpSources(
      tester,
      SourcesStubService(
          documents: Stream.value([
        _doc('a', 'epub', tagIds: ['s1']),
        _doc('b', 'docx'),
      ])),
      shelves: const [
        Tag(id: 's1', userId: 'u1', title: 'Philosophy'),
        Tag(id: 's2', userId: 'u1', title: 'Ethics', parentTagId: 's1'),
      ]);
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  testWidgets('a ready library: Filters lead with Order, then Kind, then Shelf',
      (tester) async {
    await _pump(tester, const Size(390, 1600));
    await dropSheet(tester);
    double y(String t) => tester.getTopLeft(find.text(t).first).dy;
    expect(find.text('Order'), findsOneWidget);
    expect(y('Order'), lessThan(y('Kind')));
    expect(y('Kind'), lessThan(y('Shelf')));
    // The sheet's list is the whole tree, a shelf's own after it.
    final sheet = find.byType(KitShelfFacet);
    double at(String t) =>
        tester.getTopLeft(find.descendant(of: sheet, matching: find.text(t))).dy;
    expect(at('Philosophy'), greaterThanOrEqualTo(at('Every shelf')));
    expect(at('Ethics'), greaterThanOrEqualTo(at('Philosophy')));
  });

  testWidgets('a wide page draws them itself: Kind, then Shelf, over the '
      'catalog, with Order in its head and no sheet', (tester) async {
    await _pump(tester, const Size(1280, 1600));
    expect(find.byType(KitLibOrder), findsNothing);
    expect(find.byType(KitShelfFacet), findsNothing);
    final rows = tester.widgetList<KitPickRow>(find.byType(KitPickRow));
    expect([for (final r in rows) r.label], ['Kind', 'Shelf']);
    final kind = tester.getTopLeft(find.byType(KitPickRow).first).dy;
    expect(kind, lessThan(tester.getTopLeft(find.byType(KitPickRow).last).dy));
    expect(find.text('Recent'), findsOneWidget, reason: 'Order, in the head');
    expect(tester.getTopLeft(find.text('Recent')).dy, lessThan(kind + 40));
    expect(find.text('Ethics'), findsNothing,
        reason: 'a row cannot show that one shelf is inside another');
  });
}
