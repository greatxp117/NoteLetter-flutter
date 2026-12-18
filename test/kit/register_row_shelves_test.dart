import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/models/document.dart';
import 'package:flutter_app/models/tag.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit.dart';

/// Kit §32's shelves cell (UI-only at 5.118.0; F-245). Web's
/// `tests/contract/register-row-shelves.test.js`, in this client: a source on
/// more than one shelf shows every shelf that holds it directly — its home
/// shelf first, then the rest in its `tag_ids` order, each once — and one on
/// none still says *Unshelved*. Xavier, 2026-12-17: "if a source belongs to
/// multiple shelves, it should have other shelves there."

Tag _shelf(String id, String title, {String? parent, String? color}) =>
    Tag(id: id, userId: 'u1', title: title, parentTagId: parent, color: color);

Document _doc(String id, List<String> tags, {String title = 'Pasta'}) => Document(
      id: id,
      userId: 'u1',
      title: title,
      type: 'pdf',
      status: DocumentStatus.complete,
      createdAt: DateTime(2026, 12, 1).millisecondsSinceEpoch,
      viewCount: 1,
      chunkCount: 3,
      tagIds: tags,
    );

final _shelves = [
  _shelf('recipes', 'Recipes', color: 'red'),
  _shelf('baking', 'Baking', parent: 'recipes', color: 'amber'),
  _shelf('stories', 'Stories', color: 'green'),
  _shelf('finance', 'Finance'),
];

List<String> _titles(KitShelfModel m, String id) =>
    [for (final n in m.shelvesOf[id] ?? const <KitShelfNode>[]) n.title];

void main() {
  group('shelvesOf: every shelf holding the source directly', () {
    test('the home shelf first, then the rest in tag_ids order', () {
      // Baking sits under Recipes, so the deepest holder — Baking — is home.
      final m = kitShelfModel(_shelves, [
        _doc('pasta', ['stories', 'recipes', 'baking']),
      ]);
      expect(m.homeOf['pasta']!.title, 'Baking');
      expect(_titles(m, 'pasta'), ['Baking', 'Stories', 'Recipes']);
    });

    test('each shelf once, and an id no shelf answers to is dropped', () {
      final m = kitShelfModel(_shelves, [
        _doc('tax', ['finance', 'finance', 'gone-shelf', 'recipes']),
      ]);
      // Home is the tree's, not tag_ids' first: both are roots, and Recipes
      // is the first root to hold it.
      expect(m.homeOf['tax']!.title, 'Recipes');
      expect(_titles(m, 'tax'), ['Recipes', 'Finance']);
    });

    test('one shelf is one tag; none is no entry, and the row says Unshelved', () {
      final m = kitShelfModel(_shelves, [
        _doc('one', ['stories']),
        _doc('none', const []),
      ]);
      expect(_titles(m, 'one'), ['Stories']);
      expect(m.shelvesOf.containsKey('none'), isFalse);
    });

    test('a source still being read is no row of the catalogue', () {
      final reading = Document(
        id: 'p',
        userId: 'u1',
        title: 'Reading',
        type: 'pdf',
        status: DocumentStatus.processing,
        tagIds: const ['stories'],
      );
      expect(kitShelfModel(_shelves, [reading]).shelvesOf, isEmpty);
    });
  });

  group('the row draws them', () {
    Future<void> pump(WidgetTester tester, Widget row, double width) async {
      for (final b in Brightness.values) {
        tester.view.physicalSize = Size(width + 36, 600);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(MaterialApp(
          theme: b == Brightness.dark ? AppTheme.dark : AppTheme.light,
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(18),
              child: Align(alignment: Alignment.topLeft, child: SizedBox(width: width, child: row)),
            ),
          ),
        ));
        await tester.pump();
        expect(tester.takeException(), isNull, reason: 'threw in $b');
      }
    }

    final m = kitShelfModel(_shelves, [
      _doc('pasta', ['stories', 'recipes', 'baking']),
      _doc('bare', const [], title: 'Bare'),
    ]);

    testWidgets('a wide row: every shelf a tag in the shelf cell, home first', (tester) async {
      await pump(tester, KitRegisterRow(doc: m.complete.first, shelves: m.shelvesOf['pasta']), 1000);
      final tags = tester.widgetList<KitShelfTag>(find.byType(KitShelfTag)).toList();
      expect([for (final t in tags) t.title], ['Baking', 'Stories', 'Recipes']);
      // They sit in one cell, wrapping when it is narrow, never cut.
      expect(find.ancestor(of: find.byType(KitShelfTag).first, matching: find.byType(Wrap)), findsOneWidget);
    });

    testWidgets('no shelf: the cell says Unshelved', (tester) async {
      await pump(tester, KitRegisterRow(doc: m.complete.last, shelves: m.shelvesOf['bare']), 1000);
      expect(find.text('Unshelved'), findsOneWidget);
    });

    testWidgets('a narrow row drops the shelf cell, as it drops the author', (tester) async {
      await pump(tester, KitRegisterRow(doc: m.complete.first, shelves: m.shelvesOf['pasta']), 600);
      expect(find.byType(KitShelfTag), findsNothing);
    });

    testWidgets('the catalogue hands each row its shelves', (tester) async {
      await pump(
        tester,
        KitLibRegister(items: m.complete, sort: 'recent', shelvesOf: m.shelvesOf),
        1000,
      );
      final row = find.byKey(const ValueKey('reg-pasta'));
      expect(find.descendant(of: row, matching: find.byType(KitShelfTag)), findsNWidgets(3));
    });
  });
}
