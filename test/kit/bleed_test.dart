// Kit §1.4 — a sideways scroller runs to the edge (UI-only at 5.117.0; web
// `.x-bleed`, held there by gate:phone's BLEED check). Xavier 2026-12-16:
// "when there is a horizontal scroll, it should not be cut off from the edge".
//
// Two halves, and only the second is easy to miss: the row is DRAWN through
// the gutter, and a drag that begins in the gutter — where a thumb at the
// screen's edge starts one — scrolls the row, not the page. A box drawn past
// its column is never hit there unless [KitBleedHost] hands the touch on, and
// only a real gesture proves that (umbrella: only a real gesture proves
// scrollability).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/widgets/kit/kit.dart';

const _gutter = 18.0;
const _rowKey = Key('row');

Widget _row() => KitBleed(
  builder: (context, inset) => KitScrollView.secondary(
    key: _rowKey,
    reason: 'a row of covers wider than the screen (kit §1.4)',
    axis: Axis.horizontal,
    child: Padding(
      padding: EdgeInsets.only(
        left: inset?.left ?? 4,
        right: inset?.right ?? 4,
      ),
      child: Row(
        children: [
          for (var i = 0; i < 8; i++)
            Container(
              key: Key('cover-$i'),
              width: 116,
              height: 160,
              margin: const EdgeInsets.only(right: 20),
              color: const Color(0xFF2F6B4F),
            ),
        ],
      ),
    ),
  ),
);

/// A page as KitDPage draws one: a vertical scroller, the gutter as padding
/// around the column, a scope saying how far into it a row may run.
Widget _page({bool host = true, bool scope = true}) {
  Widget column = Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 200),
      scope
          ? KitBleedScope(left: _gutter, right: _gutter, child: _row())
          : _row(),
      const SizedBox(height: 1200),
    ],
  );
  Widget padded = Padding(
    padding: const EdgeInsets.symmetric(horizontal: _gutter),
    child: column,
  );
  if (host) padded = KitBleedHost(child: padded);
  return MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(key: const Key('page'), child: padded),
    ),
  );
}

double _rowOffset(WidgetTester t) => t
    .state<ScrollableState>(
      find.descendant(
        of: find.byKey(_rowKey),
        matching: find.byType(Scrollable),
      ),
    )
    .position
    .pixels;

double _pageOffset(WidgetTester t) => t
    .state<ScrollableState>(
      find
          .descendant(
            of: find.byKey(const Key('page')),
            matching: find.byType(Scrollable),
          )
          .first,
    )
    .position
    .pixels;

void main() {
  setUp(() {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.physicalSize = const Size(390, 844);
    view.devicePixelRatio = 1;
  });
  tearDown(() {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.resetPhysicalSize();
    view.resetDevicePixelRatio();
  });

  testWidgets(
    'the row spans the screen; its first cover stands on the column edge',
    (t) async {
      await t.pumpWidget(_page());
      final row = t.getRect(find.byKey(_rowKey));
      expect(row.left, 0);
      expect(row.right, 390);
      expect(t.getRect(find.byKey(const Key('cover-0'))).left, _gutter);
    },
  );

  testWidgets('outside a scope it keeps its own padding, inside the column', (
    t,
  ) async {
    await t.pumpWidget(_page(scope: false));
    final row = t.getRect(find.byKey(_rowKey));
    expect(row.left, _gutter);
    expect(row.right, 390 - _gutter);
    expect(t.getRect(find.byKey(const Key('cover-0'))).left, _gutter + 4);
  });

  testWidgets('a scrolled cover leaves at the screen edge, not the gutter', (
    t,
  ) async {
    await t.pumpWidget(_page());
    await t.drag(find.byKey(const Key('cover-1')), const Offset(-200, 0));
    await t.pumpAndSettle();
    expect(_rowOffset(t), greaterThan(0));
    // The cover passing the left edge is drawn into the gutter, unclipped.
    final passing = t.getRect(find.byKey(const Key('cover-1')));
    expect(passing.left, lessThan(_gutter));
    expect(passing.right, greaterThan(0));
  });

  testWidgets('a drag begun in the gutter scrolls the row', (t) async {
    await t.pumpWidget(_page());
    final y = t.getRect(find.byKey(_rowKey)).center.dy;
    // At the screen's right edge, inside the gutter, outside the column.
    final g = await t.startGesture(Offset(390 - _gutter / 2, y));
    for (var i = 0; i < 10; i++) {
      await g.moveBy(const Offset(-20, 0));
      await t.pump();
    }
    await g.up();
    await t.pumpAndSettle();
    expect(_rowOffset(t), greaterThan(100));
    expect(_pageOffset(t), 0);
  });

  testWidgets(
    'without the host the gutter takes no touch: the gate has teeth',
    (t) async {
      await t.pumpWidget(_page(host: false));
      final y = t.getRect(find.byKey(_rowKey)).center.dy;
      final g = await t.startGesture(Offset(390 - _gutter / 2, y));
      for (var i = 0; i < 10; i++) {
        await g.moveBy(const Offset(-20, 0));
        await t.pump();
      }
      await g.up();
      await t.pumpAndSettle();
      expect(_rowOffset(t), 0);
    },
  );

  testWidgets('a vertical drag in the gutter still scrolls the page', (
    t,
  ) async {
    await t.pumpWidget(_page());
    final y = t.getRect(find.byKey(_rowKey)).center.dy;
    await t.dragFrom(Offset(_gutter / 2, y), const Offset(0, -300));
    await t.pumpAndSettle();
    expect(_pageOffset(t), greaterThan(100));
    expect(_rowOffset(t), 0);
  });
}
