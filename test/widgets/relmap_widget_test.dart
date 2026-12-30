// The §24 Relationship map's behaviour (component-kit §24; shelves as places
// from 5.107.0, ADR-300; the spread and the zooming wheel, addendum 1),
// driven in-process through the pointer pipeline: it opens fitted and spread
// for its canvas, a tap on a disc, a dot or a label selects and lights the
// path, a drag pans and never selects, two pointers pinch, a wheel zooms
// toward the pointer and never pans, a mouse gets the hover card, search
// marks and Enter centres, full screen opens fitted too.
//
// Where a dot or a disc lands on screen is computed here from the pure field
// (`layoutField` for the canvas's room, then the fit) — so a tap at that
// point proves the drawing and the hit test agree with the geometry both
// clients share. Synthesised pointers prove the WIRING, not a device: "only a
// real gesture proves pan and pinch", so the device test named in QUEUE F-222
// is still the acceptance gate for those.
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_app/shared/relmap_graph.dart';
import 'package:flutter_app/shared/shelf_field.dart';
import 'package:flutter_app/widgets/kit/kit.dart';
import 'package:flutter_test/flutter_test.dart';

MapGraph _graph() => buildShelfGraph(
  const [
    MapShelf('a', title: 'Catholic', color: 'sage-500'),
    MapShelf('b', title: 'Poetry', color: 'brick-700'),
    MapShelf('c', title: 'Mary', color: 'teal-500', parentTagId: 'a'),
  ],
  [
    for (var i = 0; i < 6; i++)
      MapDoc(
        '$i',
        title: 'Volume $i',
        type: 'pdf',
        tagIds: [i.isEven ? 'a' : 'b'],
      ),
    const MapDoc('m', title: 'On Mary', type: 'pdf', tagIds: ['c']),
    const MapDoc('both', title: 'On both', type: 'web', tagIds: ['a', 'b']),
  ],
  parentOf: (s) => s.parentTagId,
);

Future<List<MapNode>> _pump(
  WidgetTester tester, {
  String? focus,
  Size size = const Size(1100, 800),
  MapGraph? graph,
  Map<String, (double, double)>? meaning,
  String arranging = 'none',
}) async {
  final opened = <MapNode>[];
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(20),
          child: KitRelationshipMap(
            graph: graph ?? _graph(),
            meaning: meaning,
            arranging: arranging,
            focusKey: focus,
            onOpen: opened.add,
          ),
        ),
      ),
    ),
  );
  await _settle(tester);
  return opened;
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 5; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Finder get _canvas => find.byKey(const Key('relmap-canvas'));
Finder _label(String key) => find.byKey(Key('relmap-node-$key'));
int _zoom(WidgetTester t) => int.parse(
  t
      .widgetList<Text>(find.textContaining('%'))
      .map((w) => w.data!)
      .firstWhere((s) => RegExp(r'^\d+%$').hasMatch(s))
      .replaceAll('%', ''),
);

/// The field as the canvas lays it out, and the fitted view's transform.
({ShelfField f, double z, Offset o}) _fitted(
  WidgetTester t, {
  MapGraph? graph,
  Finder? canvas,
}) {
  final box = t.getRect(canvas ?? _canvas.first);
  final f = layoutField(
    graph ?? _graph(),
    room: (w: box.width, h: math.max(0, box.height - 64)),
  );
  final z = math.max(
    0.2,
    math.min(1.0, math.min(box.width / f.width, (box.height - 64) / f.height)),
  );
  final band = box.height - 64;
  return (
    f: f,
    z: z,
    o:
        box.topLeft +
        Offset((box.width - f.width * z) / 2, 64 + (band - f.height * z) / 2),
  );
}

Offset _at(({ShelfField f, double z, Offset o}) v, String key) {
  final p = v.f.pos[key]!;
  return v.o + Offset(p.x * v.z, p.y * v.z);
}

String _help(WidgetTester t) =>
    t.widget<Text>(find.byKey(const Key('relmap-help'))).data!;

void main() {
  testWidgets('opens fitted and spread: every disc inside the canvas, never '
      'above 100%', (tester) async {
    await _pump(tester);
    expect(_zoom(tester), lessThanOrEqualTo(100));
    final box = tester.getRect(_canvas);
    final v = _fitted(tester);
    // The room spread the top level (kit §24 *Spread*).
    expect(math.min(v.f.kx, v.f.ky), greaterThanOrEqualTo(spreadMin));
    for (final e in v.f.discs.entries) {
      final c = _at(v, e.key), r = e.value.r * v.z;
      expect(
        box.inflate(1).contains(c - Offset(r, r)) &&
            box.inflate(1).contains(c + Offset(r, r)),
        isTrue,
        reason: '${e.key} at $c r $r outside $box',
      );
    }
    // Every shelf's label shows at this size.
    for (final k in ['a', 'b', 'c']) {
      expect(_label(nodeKey('shelf', k)), findsOneWidget);
    }
    expect(find.text('Inspector'), findsOneWidget);
    // No mouse in a test: the sentence names the tap.
    expect(_help(tester), 'Tap a shelf to see what’s on it.');
    // The legend: shelves, volumes, shared — Links is retired.
    expect(find.textContaining('shared'), findsOneWidget);
    expect(find.textContaining('link'), findsNothing);
    // A canvas of 600 or more draws them full size.
    expect(
      tester
          .widget<Text>(
            find.descendant(
              of: _label(nodeKey('shelf', 'a')),
              matching: find.text('Catholic'),
            ),
          )
          .style!
          .fontSize,
      14,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a tap on a dot selects the volume and names its shelves; '
      'again clears; Open in reader opens it', (tester) async {
    final opened = await _pump(tester);
    final v = _fitted(tester);
    final both = nodeKey('volume', 'both');
    expect(v.f.dots[both]!.home, isNull, reason: 'a bridge');
    await tester.tapAt(_at(v, both));
    await _settle(tester);
    expect(find.text('Volume'), findsOneWidget);
    expect(find.text('On shelves · 2'), findsOneWidget);
    await tester.tap(find.text('Open in reader'));
    expect(opened.single.id, 'both');
    await tester.tapAt(_at(v, both));
    await _settle(tester);
    expect(find.text('Inspector'), findsOneWidget);
  });

  testWidgets('a tap inside a disc, off its dots, selects the deepest shelf '
      'there; the empty canvas clears', (tester) async {
    await _pump(tester);
    final v = _fitted(tester);
    final c = v.f.discs[nodeKey('shelf', 'c')]!;
    // A point inside Mary's disc, clear of its one dot.
    final p = v.o + Offset(c.x * v.z, (c.y + c.r * 0.7) * v.z);
    await tester.tapAt(p);
    await _settle(tester);
    expect(find.text('Shelf'), findsOneWidget);
    expect(find.text('Inside · 1'), findsOneWidget);
    expect(find.text('Mary'), findsWidgets);
    // The canvas's own corner is empty.
    final box = tester.getRect(_canvas);
    await tester.tapAt(box.bottomRight - const Offset(6, 6));
    await _settle(tester);
    expect(find.text('Inspector'), findsOneWidget);
  });

  testWidgets('a label selects its shelf like its disc', (tester) async {
    await _pump(tester);
    await tester.tap(_label(nodeKey('shelf', 'b')));
    await _settle(tester);
    expect(find.text('Shelf'), findsOneWidget);
    expect(find.text('Volumes · 4'), findsOneWidget);
  });

  testWidgets('a drag that starts on a dot pans and never selects; a pinch '
      'zooms', (tester) async {
    await _pump(tester);
    final v = _fitted(tester);
    final key = nodeKey('shelf', 'a');
    final before = tester.getCenter(_label(key));
    await tester.dragFrom(
      _at(v, nodeKey('volume', '0')),
      const Offset(-120, 60),
    );
    await _settle(tester);
    final after = tester.getCenter(_label(key));
    expect((after - before).dx, closeTo(-120, 30));
    expect((after - before).dy, closeTo(60, 30));
    expect(find.text('Inspector'), findsOneWidget);

    final z0 = _zoom(tester);
    final c = tester.getRect(_canvas).center;
    final g1 = await tester.startGesture(c - const Offset(40, 0), pointer: 1);
    final g2 = await tester.startGesture(c + const Offset(40, 0), pointer: 2);
    for (var i = 1; i <= 10; i++) {
      await g1.moveTo(c - Offset(40.0 + i * 8, 0));
      await g2.moveTo(c + Offset(40.0 + i * 8, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await g1.up();
    await g2.up();
    await _settle(tester);
    expect(_zoom(tester), greaterThan(z0));
    expect(
      find.text('Inspector'),
      findsOneWidget,
      reason: 'a pinch selects nothing',
    );
  });

  testWidgets('a nudge under the slop is still a tap', (tester) async {
    await _pump(tester);
    final at = tester.getCenter(_label(nodeKey('shelf', 'b')));
    final g = await tester.startGesture(at);
    await g.moveBy(const Offset(2, 1));
    await g.up();
    await _settle(tester);
    expect(find.text('Shelf'), findsOneWidget);
  });

  testWidgets('every wheel zooms toward the pointer and never pans; a '
      'sideways scroll does nothing', (tester) async {
    await _pump(tester);
    final v = _fitted(tester);
    final key = nodeKey('volume', '0');
    final at = _at(v, key);
    final z0 = _zoom(tester);
    Future<void> wheel(Offset d) async {
      final m = TestPointer(1, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(m.hover(at));
      await tester.sendEventToBinding(m.scroll(d));
      await tester.pump();
    }

    // A notch down zooms out by ×1.2, about the point under the pointer.
    final before = tester.getCenter(_label(nodeKey('shelf', 'a')));
    await wheel(const Offset(0, 100));
    expect(_zoom(tester), (z0 / 1.2).round());
    final left = tester.getCenter(_label(nodeKey('shelf', 'a')));
    // About the point under the pointer: everything moved toward it by the
    // same ×1.2, so what was under it is under it still.
    final want = at + (before - at) / 1.2;
    expect((left - want).distance, lessThan(0.5));
    expect(
      find.text('Inspector'),
      findsOneWidget,
      reason: 'a wheel selects nothing',
    );

    // Sideways: nothing moves.
    await wheel(const Offset(80, 0));
    expect(_zoom(tester), (z0 / 1.2).round());
    expect(tester.getCenter(_label(nodeKey('shelf', 'a'))), left);

    // Back up: back in.
    await wheel(const Offset(0, -100));
    expect(_zoom(tester), z0);
  });

  testWidgets('a mouse over a shelf opens the hover card: what it holds, '
      'newest first; it never takes the pointer', (tester) async {
    await _pump(tester);
    final v = _fitted(tester);
    final d = v.f.discs[nodeKey('shelf', 'b')]!;
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(v.o + Offset(d.x * v.z, (d.y + d.r * 0.6) * v.z));
    await _settle(tester);
    final card = find.byKey(const Key('relmap-card'));
    expect(card, findsOneWidget);
    // Poetry holds 1, 3, 5 and the bridge, in subscription order.
    final rows = ['Volume 1', 'Volume 3', 'Volume 5', 'On both'];
    for (final r in rows) {
      expect(find.descendant(of: card, matching: find.text(r)), findsOneWidget);
    }
    final ys = [
      for (final r in rows)
        tester.getTopLeft(find.descendant(of: card, matching: find.text(r))).dy,
    ];
    expect(ys, [...ys]..sort());
    // A mouse is connected now: the sentence names the hover.
    expect(
      _help(tester),
      'Hover over a shelf to see what’s on it. Select it to keep it open.',
    );
    // Leaving closes it.
    await mouse.moveTo(
      tester.getRect(_canvas).bottomRight - const Offset(4, 4),
    );
    await _settle(tester);
    expect(card, findsNothing);
  });

  testWidgets('search marks matches; Enter selects the first, a shelf before '
      'a volume; Esc clears the search, then the selection', (tester) async {
    await _pump(tester);
    await tester.enterText(find.byType(TextField), 'o');
    await _settle(tester);
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await _settle(tester);
    // Poetry is the first shelf whose name holds an o.
    expect(find.text('Shelf'), findsOneWidget);
    expect(find.text('Volumes · 4'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await _settle(tester);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '',
    );
    expect(find.text('Shelf'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await _settle(tester);
    expect(find.text('Inspector'), findsOneWidget);
  });

  testWidgets('focus on arrival selects the shelf and centres its disc', (
    tester,
  ) async {
    await _pump(tester, focus: nodeKey('shelf', 'b'));
    expect(find.text('Shelf'), findsOneWidget);
    final label = tester.getCenter(_label(nodeKey('shelf', 'b')));
    final box = tester.getRect(_canvas);
    // The label rides the disc's top rim, over the canvas's centre.
    expect((label.dx - box.center.dx).abs(), lessThan(4));
    expect(label.dy, lessThan(box.center.dy));
  });

  testWidgets('the meaning arriving drifts the field into place and says '
      'so', (tester) async {
    await _pump(tester, arranging: 'out');
    expect(find.text('Placing by meaning…'), findsOneWidget);
    final key = nodeKey('shelf', 'a');
    final before = tester.getCenter(_label(key));
    final meaning = {'a': (1.0, 0.0), 'b': (-1.0, 0.0), 'c': (0.0, 1.0)};
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(20),
            child: KitRelationshipMap(
              graph: _graph(),
              meaning: meaning,
              arranging: 'ok',
              onOpen: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 300));
    final mid = tester.getCenter(_label(key));
    await tester.pump(const Duration(milliseconds: 700));
    await _settle(tester);
    final after = tester.getCenter(_label(key));
    expect(find.text('Placed by meaning'), findsOneWidget);
    expect(after, isNot(before));
    // Mid-drift it is on its way, at neither end.
    expect((mid - before).distance, greaterThan(1));
    expect((mid - after).distance, greaterThan(1));
    // Settled where the field by meaning puts it: Catholic east of Poetry.
    expect(
      after.dx,
      greaterThan(tester.getCenter(_label(nodeKey('shelf', 'b'))).dx),
    );
  });

  testWidgets('full screen opens fitted, keeps the selection, and leaves', (
    tester,
  ) async {
    await _pump(tester);
    await tester.tap(_label(nodeKey('shelf', 'a')));
    await _settle(tester);
    await tester.tap(find.byKey(const Key('relmap-fullscreen')));
    await _settle(tester);
    final box = tester.getRect(_canvas.last);
    expect(box.width, greaterThan(1000));
    expect(find.text('Shelf'), findsWidgets);
    expect(_zoom(tester), lessThanOrEqualTo(100));
    final v = _fitted(tester, canvas: _canvas.last);
    for (final e in v.f.discs.entries) {
      final c = _at(v, e.key), r = e.value.r * v.z;
      expect(
        box.inflate(1).contains(c - Offset(r, r)) &&
            box.inflate(1).contains(c + Offset(r, r)),
        isTrue,
        reason: 'full screen: ${e.key} outside $box',
      );
    }
    await tester.tap(find.byKey(const Key('relmap-fullscreen')).last);
    await _settle(tester);
    expect(_canvas, findsOneWidget);
  });

  testWidgets('a phone stacks the toolbar, draws labels at 0.85, and keeps the '
      'map usable', (tester) async {
    await _pump(tester, size: const Size(390, 760));
    expect(tester.takeException(), isNull);
    final search = tester.getRect(find.byType(TextField));
    expect(search.width, greaterThan(300));
    // A tall room stretches the field the other way.
    final v = _fitted(tester);
    expect(v.f.ky, greaterThanOrEqualTo(v.f.kx));
    expect(_help(tester), 'Tap a shelf to see what’s on it.');
    // A canvas under 600 draws its labels at 0.85: the title at 12, not 14.
    double title(String text) => tester
        .widget<Text>(
          find.descendant(
            of: _label(nodeKey('shelf', 'a')),
            matching: find.text(text),
          ),
        )
        .style!
        .fontSize!;
    expect(title('Catholic'), 12);
    await tester.tapAt(_at(v, nodeKey('volume', 'both')));
    await _settle(tester);
    expect(find.text('Open in reader'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
