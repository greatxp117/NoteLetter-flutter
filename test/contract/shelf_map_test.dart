// The shelf map (component-kit §24, 5.25.0, ADR-177; a field of shelves from
// 5.107.0, ADR-300; the spread, addendum 1; by meaning, 5.108.0, ADR-301):
// the graph's node and edge rules and the normative field, asserted over the
// pure modules. Web's `tests/contract/shelf-map.test.js`, case for case and in
// its order — the field is what makes two clients place one library alike, so
// a case web has and this file lacks is a claim only one client is held to.

import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_app/shared/relmap_graph.dart';
import 'package:flutter_app/shared/shelf_field.dart';
import 'package:flutter_app/state/shelf_meaning.dart';

import 'fixtures.dart';

MapShelf shelf(String id, String title, {String? parentTagId}) =>
    MapShelf(id, title: title, color: 'sage-500', parentTagId: parentTagId);
MapDoc doc(
  String id,
  List<String> tags, {
  String? title,
  bool complete = true,
}) => MapDoc(
  id,
  title: title ?? 'Doc $id',
  type: 'pdf',
  complete: complete,
  tagIds: tags,
);
String S(String id) => nodeKey('shelf', id);
String V(String id) => nodeKey('volume', id);
String? parentOf(MapShelf s) => s.parentTagId;

List<String> sorted(Iterable<String> xs) => xs.toList()..sort();

void main() {
  group('graph — nodes and edges (ADR-177 §2)', () {
    final shelves = [
      shelf('a', 'Catholic'),
      shelf('b', 'Poetry'),
      shelf('e', 'Empty'),
    ];
    final docs = [
      doc('1', ['a']),
      doc('2', ['a', 'b']),
      doc('3', []), // unshelved: counted, not drawn
      doc('4', ['gone']), // a deleted shelf's id: unshelved too
      doc('5', ['b'], complete: false), // not a volume yet: neither
      doc('6', ['a', 'a']), // a duplicated id is one wire
    ];
    final g = buildShelfGraph(shelves, docs);

    test('draws a complete document on a live shelf, and every live shelf', () {
      expect(
        sorted(g.nodes.keys),
        sorted([S('a'), S('b'), S('e'), V('1'), V('2'), V('6')]),
      );
    });
    test('one volume → shelf wire per (volume, live shelf)', () {
      expect(
        sorted(g.edges.map((e) => '${e.child}>${e.parent}')),
        sorted([
          '${V('1')}>${S('a')}',
          '${V('2')}>${S('a')}',
          '${V('2')}>${S('b')}',
          '${V('6')}>${S('a')}',
        ]),
      );
      expect(g.edges.every((e) => e.type == 'volume-shelf'), isTrue);
    });
    test(
      'counts the legend: shelves, drawn volumes, links, unshelved, shared',
      () {
        expect(
          g.counts,
          const MapCounts(
            shelves: 3,
            volumes: 3,
            links: 4,
            unshelved: 2,
            shared: 1,
          ),
        );
      },
    );
    test('a shelf counts the volumes beneath it, an empty shelf 0', () {
      expect(g.nodes[S('a')]!.count, 3);
      expect(g.nodes[S('b')]!.count, 1);
      expect(g.nodes[S('e')]!.count, 0);
    });
    test('parent_tag_id draws nothing at 5.25.0', () {
      final split = buildShelfGraph(
        [shelf('p', 'Parent'), shelf('c', 'Child', parentTagId: 'p')],
        [
          doc('1', ['c']),
        ],
      );
      expect(split.edges.any((e) => e.type == 'shelf-parent'), isFalse);
      expect(split.nodes[S('p')]!.count, 0);
    });
    test('the window is full at the subscription limit, not before', () {
      List<MapDoc> many(int n) => [
        for (var i = 0; i < n; i++) doc('$i', ['a']),
      ];
      expect(
        buildShelfGraph(shelves, many(documentWindow - 1)).windowFull,
        isFalse,
      );
      expect(buildShelfGraph(shelves, many(documentWindow)).windowFull, isTrue);
    });
  });

  group('graph — nesting is one more edge kind (ready for nesting)', () {
    final shelves = [
      shelf('cath', 'Catholic'),
      shelf('mary', 'Mary', parentTagId: 'cath'),
      shelf('app', 'Apparitions', parentTagId: 'mary'),
    ];
    final docs = [
      doc('1', ['app']),
      doc('2', ['mary']),
      doc('3', ['cath', 'app']),
    ];
    final g = buildShelfGraph(shelves, docs, parentOf: parentOf);

    test('a parent counts every volume beneath it once (the roll-up)', () {
      // 3 sits on Catholic AND on Apparitions: one volume, counted once under each.
      expect(g.nodes[S('cath')]!.count, 3);
      expect(g.nodes[S('mary')]!.count, 3);
      expect(g.nodes[S('app')]!.count, 2);
    });
    test(
      'the connected path is ancestors ∪ self ∪ descendants, with the wires among them',
      () {
        final p = connectedPath(g, S('mary'));
        expect(
          sorted(p.nodes),
          sorted([S('cath'), S('mary'), S('app'), V('1'), V('2'), V('3')]),
        );
        // 3 → cath is a wire between two lit nodes, so it lights too.
        expect(p.edges.length, g.edges.length);
        final leaf = connectedPath(g, V('1'));
        expect(
          sorted(leaf.nodes),
          sorted([V('1'), S('app'), S('mary'), S('cath')]),
        );
      },
    );
    test('the inspector reads the way the arrows do', () {
      expect(
        relationsOf(g, S('mary'))!.sections
            .map((s) => [s.label, s.nodes.map((n) => n.id).toList()])
            .toList(),
        [
          [
            'Inside',
            ['cath'],
          ],
          [
            'Sub-shelves',
            ['app'],
          ],
          [
            'Volumes',
            ['2'],
          ],
        ],
      );
      final v3 = relationsOf(g, V('3'))!.sections;
      expect(v3.map((s) => s.label).toList(), ['On shelves']);
      expect(v3.single.nodes, [g.nodes[S('cath')], g.nodes[S('app')]]);
    });
    test('a flat map names no nesting sections', () {
      final flat = buildShelfGraph(
        [shelf('a', 'A')],
        [
          doc('1', ['a']),
        ],
      );
      expect(relationsOf(flat, S('a'))!.sections.map((s) => s.label).toList(), [
        'Volumes',
      ]);
    });
    test('a cycle in the data neither hangs nor double-counts', () {
      final loop = buildShelfGraph(
        [shelf('x', 'X', parentTagId: 'y'), shelf('y', 'Y', parentTagId: 'x')],
        [
          doc('1', ['x']),
        ],
        parentOf: parentOf,
      );
      expect(loop.nodes[S('y')]!.count, 1);
      final lay = layoutField(loop);
      expect(lay.pos.length, 3);
    });
  });

  group('search folds like the shelf picker (§20.1 rule 1)', () {
    final g = buildShelfGraph(
      [shelf('a', 'Mária'), shelf('b', 'Humility')],
      [
        doc('1', ['a'], title: 'On the Rosary'),
      ],
    );
    test('lower-cases, strips accents, trims, matches a substring', () {
      expect(searchMatches(g, '  MARIA ').toList(), [S('a')]);
      expect(searchMatches(g, 'ros').toList(), [V('1')]);
      expect(searchMatches(g, '   ').length, 0);
    });
  });

  // ── The field (5.107.0, ADR-300) ──────────────────────────────────────────
  group('field (ADR-300)', () {
    test('a shelf is a disc holding its own volumes as dots', () {
      final g = buildShelfGraph(
        [shelf('a', 'A'), shelf('b', 'B')],
        [
          doc('1', ['a']),
          doc('2', ['a']),
          doc('3', ['b']),
        ],
      );
      final f = layoutField(g);
      for (final (v, s) in [('1', 'a'), ('2', 'a'), ('3', 'b')]) {
        final d = f.dots[V(v)]!, c = f.discs[S(s)]!;
        expect(dist(d.x, d.y, c.x, c.y), lessThan(c.r));
        expect(d.home, S(s));
      }
    });
    test(
      'the newest volume sits at the centre of its shelf (subscription order on the sunflower)',
      () {
        final g = buildShelfGraph(
          [shelf('a', 'A')],
          [
            for (var i = 0; i < 20; i++) doc('$i', ['a']),
          ],
        );
        final f = layoutField(g);
        final c = f.discs[S('a')]!;
        double d(String k) => dist(f.dots[V(k)]!.x, f.dots[V(k)]!.y, c.x, c.y);
        expect(d('0'), lessThan(d('19')));
      },
    );
    test('an empty shelf still draws, at the minimum radius', () {
      final f = layoutField(buildShelfGraph([shelf('e', 'Empty')], []));
      expect(f.discs[S('e')]!.r, discMin);
    });
    test(
      'a sub-shelf is a disc inside its parent, its volumes inside both',
      () {
        final g = buildShelfGraph(
          [
            shelf('cath', 'Catholic'),
            shelf('mary', 'Mary', parentTagId: 'cath'),
            shelf('solo', 'Solo'),
          ],
          [
            doc('1', ['mary']),
            doc('2', ['cath']),
            doc('3', ['solo']),
          ],
          parentOf: parentOf,
        );
        final f = layoutField(g);
        final p = f.discs[S('cath')]!, c = f.discs[S('mary')]!;
        expect(dist(p.x, p.y, c.x, c.y) + c.r, lessThanOrEqualTo(p.r));
        expect(c.depth, 1);
        expect(p.depth, 0);
        final d1 = f.dots[V('1')]!, d2 = f.dots[V('2')]!;
        expect(dist(d1.x, d1.y, c.x, c.y), lessThan(c.r));
        expect(dist(d2.x, d2.y, p.x, p.y), lessThan(p.r));
        // A parent's own dot is not in its child.
        expect(dist(d2.x, d2.y, c.x, c.y), greaterThan(c.r));
      },
    );
    test(
      'a volume on a shelf and its sub-shelf is a dot of the sub-shelf, not a bridge',
      () {
        final g = buildShelfGraph(
          [
            shelf('cath', 'Catholic'),
            shelf('mary', 'Mary', parentTagId: 'cath'),
          ],
          [
            doc('1', ['cath', 'mary']),
          ],
          parentOf: parentOf,
        );
        final f = layoutField(g);
        expect(f.dots[V('1')]!.home, S('mary'));
        expect(f.bridges, isEmpty);
        expect(g.counts.shared, 0);
      },
    );
    test(
      'a volume on two shelves is ONE dot, between them, threaded to each',
      () {
        final g = buildShelfGraph(
          [shelf('a', 'A'), shelf('b', 'B'), shelf('c', 'C')],
          [
            doc('1', ['a', 'b']),
            for (var i = 0; i < 12; i++) doc('a$i', ['a']),
            for (var i = 0; i < 12; i++) doc('b$i', ['b']),
            doc('c1', ['c']),
          ],
        );
        final f = layoutField(g);
        expect(f.dots[V('1')]!.home, isNull);
        expect(f.bridges, hasLength(1));
        expect(f.bridges[0].shelves, [S('a'), S('b')]);
        final a = f.discs[S('a')]!, b = f.discs[S('b')]!, v = f.dots[V('1')]!;
        final va = dist(v.x, v.y, a.x, a.y), vb = dist(v.x, v.y, b.x, b.y);
        expect(va, greaterThan(a.r)); // outside both discs …
        expect(vb, greaterThan(b.r));
        // … and between them.
        expect(va + vb, lessThan(dist(a.x, a.y, b.x, b.y) + a.r + b.r));
        expect(sorted(f.threads.map((t) => t.shelf)), [S('a'), S('b')]);
        for (final t in f.threads) {
          final d = f.discs[t.shelf]!;
          // It ends on the rim.
          expect((dist(t.x2, t.y2, d.x, d.y) - d.r).abs(), lessThan(1e-6));
        }
      },
    );
    test('siblings never overlap', () {
      final f = layoutField(
        buildShelfGraph(
          [for (var i = 0; i < 30; i++) shelf('s$i', 'Shelf $i')],
          [
            for (var i = 0; i < 200; i++) doc('$i', ['s${(i * 7) % 30}']),
          ],
        ),
      );
      final ds = f.discs.values.toList();
      for (var i = 0; i < ds.length; i++) {
        for (var j = i + 1; j < ds.length; j++) {
          expect(
            dist(ds[i].x, ds[i].y, ds[j].x, ds[j].y),
            greaterThanOrEqualTo(ds[i].r + ds[j].r),
          );
        }
      }
    });
    test(
      'packSiblings separates two items seeded on one point, the same way every time',
      () {
        List<(double, double)> run() => [
          for (final it in packSiblings([PackItem('a', 10), PackItem('b', 10)]))
            (it.x, it.y),
        ];
        final [a, b] = run();
        expect(dist(a.$1, a.$2, b.$1, b.$2), greaterThanOrEqualTo(20));
        expect(run(), [a, b]);
      },
    );
    test('the field is padded and holds every disc', () {
      final g = buildShelfGraph(
        [shelf('a', 'A'), shelf('b', 'B')],
        [
          doc('1', ['a']),
          doc('2', ['b']),
        ],
      );
      final f = layoutField(g);
      for (final d in f.discs.values) {
        expect(d.x - d.r, greaterThanOrEqualTo(fieldPad - 1e-9));
        expect(d.y - d.r, greaterThanOrEqualTo(fieldPad - 1e-9));
        expect(d.x + d.r, lessThanOrEqualTo(f.width - fieldPad + 1));
        expect(d.y + d.r, lessThanOrEqualTo(f.height - fieldPad + 1));
      }
    });
    test('a cluster of n dots has the sunflower radius', () {
      expect(clusterRadius(0), 0);
      expect(clusterRadius(4), closeTo(6.4 * 2 + 4 + 6, 1e-9));
    });
    test('is deterministic', () {
      final g = buildShelfGraph(
        [shelf('a', 'A'), shelf('b', 'B')],
        [
          doc('1', ['a', 'b']),
          doc('2', ['b']),
          doc('3', ['a']),
        ],
      );
      expect(snap(layoutField(g)), snap(layoutField(g)));
    });
  });

  group('field — the spread (ADR-300 addendum 1)', () {
    // Xavier 2026-12-10: "a little more spaced out, or better spaced out, to
    // take advantage of the blank space". The top level moves apart for the
    // room.
    List<FieldDisc> top(ShelfField f) =>
        f.discs.values.where((d) => d.depth == 0).toList();
    double nearest(List<FieldDisc> ds) {
      var best = double.infinity;
      for (var i = 0; i < ds.length; i++) {
        for (var j = i + 1; j < ds.length; j++) {
          best = math.min(
            best,
            dist(ds[i].x, ds[i].y, ds[j].x, ds[j].y) - ds[i].r - ds[j].r,
          );
        }
      }
      return best;
    }

    final small = buildShelfGraph(
      [
        shelf('a', 'Stories'),
        shelf('b', 'Finance'),
        shelf('c', 'Recipes'),
        shelf('d', 'Baking', parentTagId: 'c'),
      ],
      [
        doc('1', ['a']),
        doc('2', ['b']),
        doc('3', ['c']),
        doc('4', ['d']),
      ],
      parentOf: parentOf,
    );
    final big = buildShelfGraph(
      [for (var i = 0; i < 30; i++) shelf('s$i', 'Shelf $i')],
      [
        for (var i = 0; i < 200; i++) doc('$i', ['s${(i * 7) % 30}']),
      ],
    );

    test(
      'without a room nothing moves, and layoutField is placeField over packField',
      () {
        final f = layoutField(small);
        expect((f.kx, f.ky), (1.0, 1.0));
        expect(snap(placeField(packField(small), null)), snap(f));
      },
    );
    test(
      'a small library spreads, at most SPREAD_MAX, and still fits the room at 100%',
      () {
        const room = (w: 1200.0, h: 700.0);
        final f = layoutField(small, room: room);
        final f0 = layoutField(small);
        expect(math.min(f.kx, f.ky), greaterThan(spreadMin));
        expect(math.max(f.kx, f.ky), lessThanOrEqualTo(spreadMax * stretchMax));
        expect(f.width, lessThanOrEqualTo(room.w + 1));
        expect(f.height, lessThanOrEqualTo(room.h + 1));
        expect(nearest(top(f)), greaterThan(nearest(top(f0)) * 2));
      },
    );
    test(
      "a library that overflows the room still moves apart by SPREAD_MIN, and takes the room's proportions",
      () {
        const room = (w: 900.0, h: 450.0);
        final f = layoutField(big, room: room);
        expect(math.min(f.kx, f.ky), closeTo(spreadMin, 1e-9));
        final want = (room.w - 2 * fieldPad) / (room.h - 2 * fieldPad);
        final got = (f.width - 2 * fieldPad) / (f.height - 2 * fieldPad);
        final capped = math.max(f.kx, f.ky) >= spreadMin * stretchMax - 1e-9;
        if (!capped) expect((got - want).abs() / want, lessThan(0.02));
        expect(
          f.width - 2 * fieldPad,
          greaterThan(layoutField(big).width - 2 * fieldPad),
        );
      },
    );
    test('a tall room stretches the field the other way', () {
      final f = layoutField(big, room: (w: 390, h: 760));
      expect(f.ky, greaterThan(f.kx));
    });
    test(
      'spread siblings never overlap, and a sub-shelf keeps its place in its parent',
      () {
        for (final room in const [
          (w: 1200.0, h: 700.0),
          (w: 390.0, h: 760.0),
          (w: 900.0, h: 450.0),
        ]) {
          for (final g in [small, big]) {
            expect(
              nearest(top(layoutField(g, room: room))),
              greaterThanOrEqualTo(-1e-9),
            );
          }
        }
        final f0 = layoutField(small);
        final f = layoutField(small, room: (w: 1200, h: 700));
        final c = S('c'), d = S('d');
        expect(
          f.discs[d]!.x - f.discs[c]!.x,
          closeTo(f0.discs[d]!.x - f0.discs[c]!.x, 1e-9),
        );
        expect(
          f.discs[d]!.y - f.discs[c]!.y,
          closeTo(f0.discs[d]!.y - f0.discs[c]!.y, 1e-9),
        );
        expect(f.discs[d]!.r, f0.discs[d]!.r);
      },
    );
    test(
      'both factors are at least 1; one item, or no room to speak of, spreads nothing',
      () {
        const none = (cx: 0.0, cy: 0.0, kx: 1.0, ky: 1.0);
        expect(spreadFactors([(x: 0, y: 0, r: 30)], (w: 1000, h: 800)), none);
        expect(
          spreadFactors(
            [(x: 0, y: 0, r: 30), (x: 80, y: 0, r: 30)],
            (w: 60, h: 60),
          ),
          none,
        );
        final k = spreadFactors(
          [(x: 0, y: 0, r: 30), (x: 80, y: 10, r: 30)],
          (w: 400, h: 300),
        );
        expect(k.kx, greaterThanOrEqualTo(1));
        expect(k.ky, greaterThanOrEqualTo(1));
      },
    );
    test('is deterministic for a room', () {
      const room = (w: 1100.0, h: 640.0);
      expect(
        snap(layoutField(big, room: room)),
        snap(layoutField(big, room: room)),
      );
    });
  });

  group('field — meaning seeds (ADR-301)', () {
    final shelves = [
      for (final id in ['n', 'e', 's', 'w']) shelf(id, id.toUpperCase()),
    ];
    final docs = [
      for (final s in shelves)
        for (var i = 0; i < 6; i++) doc('${s.id}$i', [s.id]),
    ];
    final g = buildShelfGraph(shelves, docs);
    test(
      'a shelf settles where its meaning puts it, relative to the others',
      () {
        // Two pairs, far apart in meaning: each shelf ends nearer its partner.
        final f = layoutField(
          g,
          meaning: const {
            'n': (-1, -0.9),
            'e': (-0.9, -1),
            's': (1, 0.9),
            'w': (0.9, 1),
          },
        );
        double d(String a, String b) => dist(
          f.discs[S(a)]!.x,
          f.discs[S(a)]!.y,
          f.discs[S(b)]!.x,
          f.discs[S(b)]!.y,
        );
        expect(d('n', 'e'), lessThan(d('n', 's')));
        expect(d('s', 'w'), lessThan(d('e', 'w')));
      },
    );
    test(
      'a shelf the meaning does not name is still placed, outside the named ones',
      () {
        final f = layoutField(
          g,
          meaning: const {'n': (-1, 0), 'e': (1, 0), 's': (0, 1)},
        );
        expect(f.discs[S('w')], isNotNull);
      },
    );
    test('one named shelf is not a meaning: the spiral seeds them', () {
      expect(
        snap(layoutField(g, meaning: const {'n': (0.3, 0.2)})),
        snap(layoutField(g)),
      );
    });
  });

  group('labels and search order', () {
    final g = buildShelfGraph(
      [shelf('a', 'Alpha'), shelf('b', 'Beta')],
      [
        doc('1', ['a']),
        doc('2', ['a']),
        doc('3', ['b']),
      ],
    );
    final f = layoutField(g);
    test("every label shows when there is room, on its disc's top rim", () {
      final ls = placeLabels(g, f.discs, 1);
      expect(sorted(ls.map((l) => l.key)), [S('a'), S('b')]);
      final a = ls.firstWhere((l) => l.key == S('a'));
      expect(a.x, f.discs[S('a')]!.x);
      expect(a.y, f.discs[S('a')]!.y - f.discs[S('a')]!.r);
      expect(a.w, chipWidth('Alpha', 2));
    });
    test(
      'zoomed far out, the fuller shelf keeps its label and the other gives way',
      () {
        expect(placeLabels(g, f.discs, 0.01).map((l) => l.key).toList(), [
          S('a'),
        ]);
      },
    );
    test(
      'a forced label (selected, hovered, matched) always shows, and is placed first',
      () {
        expect(
          placeLabels(
            g,
            f.discs,
            0.01,
            force: [S('b')],
          ).map((l) => l.key).toList(),
          [S('b')],
        );
        expect(
          sorted(
            placeLabels(
              g,
              f.discs,
              0.01,
              force: [S('b'), S('a')],
            ).map((l) => l.key),
          ),
          [S('a'), S('b')],
        );
      },
    );
    test(
      'a label whose top rim is taken tries the bottom rim, then the centre',
      () {
        // Two discs stacked so the lower one's top rim meets the upper one's
        // label.
        final discs = <String, FieldDisc>{
          S('a'): (x: 100, y: 100, r: 30, depth: 0),
          S('b'): (x: 100, y: 100, r: 20, depth: 0),
        };
        final ls = placeLabels(g, discs, 1);
        expect(ls.firstWhere((l) => l.key == S('a')).y, 70);
        // a's top (70) and b's top (80) collide; b's bottom is free.
        expect(ls.firstWhere((l) => l.key == S('b')).y, 120);
      },
    );
    test("the selection's path is placed before the rest", () {
      expect(
        placeLabels(g, f.discs, 0.01, lit: {S('b')}).map((l) => l.key).toList(),
        [S('b')],
      );
    });
    test('a phone places labels at its smaller size', () {
      final ls = placeLabels(g, f.discs, 1, scale: 0.85);
      final n = g.nodes[ls[0].key]!;
      expect(ls[0].w, closeTo(chipWidth(n.label, n.count) * 0.85, 1e-9));
    });
    test('chip width is estimated from characters, never measured', () {
      expect(chipWidth('Mary', 12), (44 + 7.2 * 4 + 6.6 * 2).round());
    });
    test('Enter takes a shelf before a volume, each in subscription order', () {
      expect(firstMatch(g, {V('1'), S('b'), S('a')}), S('a'));
      expect(firstMatch(g, {V('3'), V('1')}), V('1'));
      expect(firstMatch(g, <String>{}), isNull);
    });
  });

  // ── Arranged by meaning (5.108.0, ADR-301) ────────────────────────────────
  group('the shelf map by meaning', () {
    final suite = loadSuite('api/shelf-map')!;
    final placed =
        (suite['cases'] as List).firstWhere(
              (c) => c['id'] == 'shelf-map:placed',
            )['response']['body']
            as Map<String, dynamic>;
    test(
      "fn_shelf_map's captured answer becomes layoutField's meaning, keyed by shelf id",
      () {
        final m = meaningOf(placed);
        final positions = (placed['positions'] as List).cast<Map>();
        expect(
          sorted(m.keys),
          sorted(positions.map((p) => p['tagId'] as String)),
        );
        for (final p in positions) {
          expect(m[p['tagId']], (
            (p['x'] as num).toDouble(),
            (p['y'] as num).toDouble(),
          ));
        }
      },
    );
    test('a malformed point is left out rather than drawn at NaN', () {
      expect(
        meaningOf({
          'positions': [
            {'tagId': 'a', 'x': 1, 'y': 0},
            {'tagId': 'b', 'x': null, 'y': 0},
            {'x': 0, 'y': 0},
          ],
        }),
        {'a': (1.0, 0.0)},
      );
      expect(meaningOf(null), isEmpty);
    });
    test(
      'the session key names the reader and every shelf with its parent, in any order',
      () {
        final a = shelfSetKey('u1', [
          (id: 'x', parent: null),
          (id: 'y', parent: 'x'),
        ]);
        expect(
          shelfSetKey('u1', [(id: 'y', parent: 'x'), (id: 'x', parent: null)]),
          a,
        );
        // Moved out: asks again.
        expect(
          shelfSetKey('u1', [(id: 'x', parent: null), (id: 'y', parent: null)]),
          isNot(a),
        );
        expect(
          shelfSetKey('u2', [(id: 'x', parent: null), (id: 'y', parent: 'x')]),
          isNot(a),
        );
      },
    );
    test(
      'the meaning seeds the field: two shelves far apart in meaning land on opposite sides',
      () {
        final g = buildShelfGraph([
          shelf('a', 'A'),
          shelf('b', 'B'),
          shelf('c', 'C'),
        ], []);
        final f = layoutField(
          g,
          meaning: const {'a': (-1, 0), 'b': (1, 0), 'c': (0.9, 0.1)},
        );
        final a = f.discs[S('a')]!, b = f.discs[S('b')]!, c = f.discs[S('c')]!;
        expect(a.x, lessThan(b.x));
        expect(dist(b.x, b.y, c.x, c.y), lessThan(dist(a.x, a.y, c.x, c.y)));
      },
    );
  });
}

double dist(double ax, double ay, double bx, double by) =>
    math.sqrt((ax - bx) * (ax - bx) + (ay - by) * (ay - by));

/// A field as values, so two layouts compare deeply (a record's list fields
/// compare by identity).
Map<String, Object> snap(ShelfField f) => {
  'width': f.width,
  'height': f.height,
  'discs': f.discs,
  'dots': f.dots,
  'bridges': [
    for (final b in f.bridges) [b.key, b.x, b.y, b.r, b.shelves, b.volumes],
  ],
  'strands': f.strands,
  'threads': f.threads,
  'pos': f.pos,
  'spread': [f.kx, f.ky],
};
