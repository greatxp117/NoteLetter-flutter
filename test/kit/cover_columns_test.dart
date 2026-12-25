// Kit §33: covers stand three to a row on a phone. Xavier, 2026-12-22: "On the
// grid view in mobile, it should be three sources to a row, not two." At a
// floor of 150 a 390 phone fitted two.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/models/document.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit.dart';

Future<int> _across(WidgetTester tester, double window, {bool covers = true}) async {
  tester.view.physicalSize = Size(window, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.light,
    home: Scaffold(
      body: Padding(
        padding: EdgeInsets.symmetric(horizontal: window <= 680 ? 18 : 24),
        child: SingleChildScrollView(
          child: KitLibGrid(covers: covers, children: [
            for (var i = 0; i < 24; i++)
              SizedBox(key: ValueKey('c$i'), height: 40),
          ]),
        ),
      ),
    ),
  ));
  final top = tester.getTopLeft(find.byKey(const ValueKey('c0'))).dy;
  return [
    for (var i = 0; i < 24; i++)
      if (tester.getTopLeft(find.byKey(ValueKey('c$i'))).dy == top) i,
  ].length;
}

void main() {
  for (final (window, n) in [
    (320.0, 3), // the narrowest iPhone
    (375.0, 3),
    (390.0, 3),
    (440.0, 3), // the widest
    (640.0, 4), // a folded-out phone has the room
  ]) {
    testWidgets('$window wide: $n to a row', (tester) async {
      expect(await _across(tester, window), n);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a tablet keeps the grid it had', (tester) async {
    expect(await _across(tester, 1024), greaterThanOrEqualTo(5));
  });

  // The serif's letters widen as its optical size falls. A title that followed
  // its own size down wrapped a line early three to a row, into the prints; the
  // `title` role holds it at 18 however small the cover is drawn.
  for (final window in [390.0, 1280.0]) {
    testWidgets('a cover\'s title at $window keeps its optical size',
        (tester) async {
      tester.view.physicalSize = Size(window, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 109,
              child: KitCover(
                doc: Document.fromJson('d1', {
                  'user_id': 'u1',
                  'title': 'Kitchen notebook, three pages',
                  'type': 'image_set',
                }),
              ),
            ),
          ),
        ),
      ));
      final title = tester
          .widgetList<Text>(find.byType(Text))
          .firstWhere((t) => (t.data ?? '').startsWith('Kitchen'));
      final opsz = title.style!.fontVariations!
          .firstWhere((v) => v.axis == 'opsz')
          .value;
      final size = title.style!.fontSize!;
      expect(size, lessThan(12));
      expect(opsz, SerifRole.title.opsz);
    });
  }

  testWidgets('an arrival\'s action keeps every word at a third of a phone',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            // The test font is a square an em wide: 187 on one line.
            width: 130,
            child: KitLibActs(tight: true, children: [
              KitLibAct('Index it anyway', icon: Icons.notes, onTap: () {}),
            ]),
          ),
        ),
      ),
    ));
    final p = tester.renderObject<RenderParagraph>(find.descendant(
        of: find.text('Index it anyway'), matching: find.byType(RichText)));
    expect(p.didExceedMaxLines, isFalse);
    expect(tester.takeException(), isNull);
  });
}
