/// The shelf map's field (component-kit §24, 5.107.0, ADR-300; the spread,
/// ADR-300 addendum 1) — pure and deterministic, so both clients place one
/// library alike and a test can say where a shelf landed.
///
/// Ported from the WEB reference, `pages/map/shelfField.js`, rule for rule and
/// in its order of operations, so the two clients reproduce one another's
/// positions: square roots are `math.sqrt` over products, never a hypot;
/// containers are walked in subscription order; a Dart map keeps its insertion
/// order as a JS `Map` does.
///
/// A shelf is a PLACE: a disc that holds its volumes as dots and its
/// sub-shelves as smaller discs inside it.
///   · a volume on one shelf is a dot in that shelf's disc, on a sunflower
///     spiral (the golden angle), newest at the centre;
///   · a volume on several shelves that do not hold one another is ONE dot,
///     drawn BETWEEN them — a bridge, threaded to each of its shelves;
///   · siblings are packed around their seeds by a fixed number of
///     relaxation passes: no randomness, no clock, nothing measured.
/// Seeds are a golden-angle spiral in size order, or, with `meaning`
/// (5.108.0, ADR-301: `fn_shelf_map`'s plane), where a shelf's meaning puts
/// it. After the packing the top level SPREADS to use the canvas it opens
/// into (kit §24 *Spread*).
library;

import 'dart:math' as math;

import 'relmap_graph.dart';

final double golden = math.pi * (3 - math.sqrt(5)); // 2.39996…
const double dotR = 4; //          a volume's dot
const double dotStep = 6.4; //      sunflower constant: neighbours ≈ 11px apart
const double _clusterPad = 6; //    round a disc's own dots
const double _discPad = 12; //      a disc's rim beyond what it holds
const double discMin = 22; //       an empty shelf
const double _gap = 10; //          between siblings
const double chipH = 26; //         a shelf's label, in screen pixels
const double fieldPad = 48; //      round the whole field
const int _iters = 320;
const int _pullIters = 160;
const double _pull = 0.08;
const double _gravity = 0.03; //    after the seeds have had their say: close up
const int _settleMax =
    400; //      extra separation passes, only while overlapping

// The spread (ADR-300 addendum 1): never below spreadMin (a little air even
// when the field overflows), never past spreadMax (a small library is not
// flung to the corners), the narrower side stretched at most stretchMax more.
const double spreadMin = 1.2;
const double spreadMax = 3;
const double stretchMax = 2;
const int _halvings = 24;
const String _root = '';

double _dist(double ax, double ay, double bx, double by) =>
    math.sqrt((ax - bx) * (ax - bx) + (ay - by) * (ay - by));

/// A shelf chip's width, ESTIMATED from its characters (never measured, so
/// the layout is the same before and after fonts load, and on every client).
/// Characters are code points, as JS's `[...label]` counts them.
int chipWidth(String label, int count) =>
    (44 + 7.2 * label.runes.length + 6.6 * count.toString().length).round();

/// Radius of a cluster of n dots on the sunflower, rim included.
double clusterRadius(int n) =>
    n > 0 ? dotStep * math.sqrt(n.toDouble()) + dotR + _clusterPad : 0;

/// The i-th sunflower place about (0, 0).
(double, double) sunflower(int i) {
  final r = dotStep * math.sqrt(i + 0.5);
  final a = i * golden;
  return (math.cos(a) * r, math.sin(a) * r);
}

/// One sibling being packed: its collision radius r and its seed (tx, ty); a
/// bridge's [members] are the item indexes whose mean it follows.
class PackItem {
  final String key;
  final String? shelf;
  final double r;
  double tx;
  double ty;
  double x = 0;
  double y = 0;
  final List<int>? members;

  PackItem(
    this.key,
    this.r, {
    this.shelf,
    this.tx = 0,
    this.ty = 0,
    this.members,
  });
}

/// Pack sibling items around (0, 0). Mutates and returns [items].
List<PackItem> packSiblings(List<PackItem> items) {
  final n = items.length;
  for (final it in items) {
    it.x = it.tx;
    it.y = it.ty;
  }
  if (n < 2) return items;
  double separate() {
    var worst = 0.0;
    for (var i = 0; i < n; i++) {
      final a = items[i];
      for (var j = i + 1; j < n; j++) {
        final b = items[j];
        final min = a.r + b.r + _gap;
        var dx = b.x - a.x, dy = b.y - a.y;
        var d = math.sqrt(dx * dx + dy * dy);
        if (d >= min) continue;
        if (d < 1e-9) {
          // Two on one point: part them along a direction fixed by their
          // indices, never by chance.
          final ang = (i * 7 + j * 13) * golden;
          dx = math.cos(ang);
          dy = math.sin(ang);
          d = 1;
          a.x -= dx * 1e-6; // keeps the pair's order of operations defined
        }
        final over = min - d;
        if (over > worst) worst = over;
        final ux = dx / d, uy = dy / d;
        // The larger of the two moves less.
        final wa = (b.r * b.r) / (a.r * a.r + b.r * b.r);
        final wb = 1 - wa;
        a.x -= ux * over * wa;
        a.y -= uy * over * wa;
        b.x += ux * over * wb;
        b.y += uy * over * wb;
      }
    }
    return worst;
  }

  for (var it = 0; it < _iters; it++) {
    if (it < _pullIters) {
      for (final item in items) {
        var tx = item.tx, ty = item.ty;
        final m = item.members;
        if (m != null && m.isNotEmpty) {
          tx = 0;
          ty = 0;
          for (final k in m) {
            tx += items[k].x;
            ty += items[k].y;
          }
          tx /= m.length;
          ty /= m.length;
        }
        item.x += (tx - item.x) * _pull;
        item.y += (ty - item.y) * _pull;
      }
    } else {
      // Close the field up toward its centre, every item alike, so the
      // arrangement keeps its directions.
      for (final item in items) {
        item.x -= item.x * _gravity;
        item.y -= item.y * _gravity;
      }
    }
    separate();
  }
  for (var k = 0; k < _settleMax && separate() > 0.5; k++) {}
  return items;
}

/// Spiral seeds, largest first, spaced for the items' mean size.
void _spiralSeeds(List<PackItem> items, int start) {
  if (items.isEmpty) return;
  var mean = 0.0;
  for (final it in items) {
    mean += it.r;
  }
  mean /= items.length;
  final k = mean * 1.1;
  for (var idx = 0; idx < items.length; idx++) {
    final it = items[idx];
    final i = idx + start;
    final r = k * math.sqrt(i.toDouble());
    it.tx = math.cos(i * golden) * r;
    it.ty = math.sin(i * golden) * r;
  }
}

// ----- The spread (kit §24 *Spread*, ADR-300 addendum 1) --------------------

/// A top-level item as the spread reads it.
typedef SpreadItem = ({double x, double y, double r});

/// Each top-level centre moves to `cx + (x − cx)·kx`, `cy + (y − cy)·ky`.
typedef Spread = ({double cx, double cy, double kx, double ky});

const Spread _noSpread = (cx: 0.0, cy: 0.0, kx: 1.0, ky: 1.0);

// The box an axis of `items` spans when every centre is moved k times as far
// from c (radii unchanged). Never shrinks as k grows, so it can be halved on.
double _extent(List<SpreadItem> items, bool xAxis, double c, double k) {
  var lo = double.infinity, hi = double.negativeInfinity;
  for (final it in items) {
    final u = c + ((xAxis ? it.x : it.y) - c) * k;
    lo = math.min(lo, u - it.r);
    hi = math.max(hi, u + it.r);
  }
  return hi - lo;
}

// The largest k in [a, b] with f(k) <= limit, by _halvings halvings; a when
// even a is over, b when b is not.
double _largest(double Function(double) f, double a, double b, double limit) {
  if (f(b) <= limit) return b;
  if (f(a) > limit) return a;
  var lo = a, hi = b;
  for (var i = 0; i < _halvings; i++) {
    final m = (lo + hi) / 2;
    if (f(m) <= limit) {
      lo = m;
    } else {
      hi = m;
    }
  }
  return lo;
}

/// The spread for [items] (the top level, about the packing's origin) in a
/// [room] of `(w, h)` — the canvas the field opens into. Both factors are at
/// least 1, so nothing that was apart can come to overlap.
///   1. s — the largest in [spreadMin, spreadMax] at which the field, padded,
///      still fits the room at 100% (spreadMin when even that overflows);
///   2. then the side that is short for the room's shape stretches, up to
///      stretchMax·s, until the field has the room's proportions.
Spread spreadFactors(List<SpreadItem> items, ({double w, double h})? room) {
  if (room == null || items.length < 2) return _noSpread;
  final rw = room.w - fieldPad * 2, rh = room.h - fieldPad * 2;
  if (!(rw > 0) || !(rh > 0)) return _noSpread;
  var x0 = double.infinity, y0 = double.infinity;
  var x1 = double.negativeInfinity, y1 = double.negativeInfinity;
  for (final it in items) {
    x0 = math.min(x0, it.x);
    x1 = math.max(x1, it.x);
    y0 = math.min(y0, it.y);
    y1 = math.max(y1, it.y);
  }
  final cx = (x0 + x1) / 2, cy = (y0 + y1) / 2;
  double w(double k) => _extent(items, true, cx, k);
  double h(double k) => _extent(items, false, cy, k);
  final s = _largest(
    (k) => math.max(w(k) - rw, h(k) - rh),
    spreadMin,
    spreadMax,
    0,
  );
  final bw = w(s), bh = h(s);
  var kx = s, ky = s;
  if (bw * rh < bh * rw) {
    kx = _largest(w, s, s * stretchMax, (bh * rw) / rh);
  } else {
    ky = _largest(h, s, s * stretchMax, (bw * rh) / rw);
  }
  return (cx: cx, cy: cy, kx: kx, ky: ky);
}

// ----- The field -------------------------------------------------------------

typedef FieldDisc = ({double x, double y, double r, int depth});

/// A volume's dot; [home] is its shelf's key, or null for a bridge.
typedef FieldDot = ({double x, double y, String? home});

typedef FieldBridge = ({
  String key,
  double x,
  double y,
  double r,
  List<String> shelves,
  List<String> volumes,
});

/// A dot to its nearest neighbour in its cluster.
typedef FieldStrand = ({String a, String b, String cluster});

/// From a bridge to the nearest point of one of its shelves' rims.
typedef FieldThread = ({
  String bridge,
  String shelf,
  double x1,
  double y1,
  double x2,
  double y2,
});

typedef FieldPos = ({double x, double y, double r});

class ShelfField {
  final double width;
  final double height;
  final Map<String, FieldDisc> discs;
  final Map<String, FieldDot> dots;
  final List<FieldBridge> bridges;
  final List<FieldStrand> strands;
  final List<FieldThread> threads;

  /// Every drawn node (the focus and search use it).
  final Map<String, FieldPos> pos;
  final double kx;
  final double ky;

  const ShelfField({
    required this.width,
    required this.height,
    required this.discs,
    required this.dots,
    required this.bridges,
    required this.strands,
    required this.threads,
    required this.pos,
    this.kx = 1,
    this.ky = 1,
  });
}

typedef _Rel = ({double x, double y, double r});

class _Bridge {
  final String key;
  final List<String> shelves;
  final List<String> volumes = [];
  final String container;

  _Bridge(this.key, this.shelves, this.container);
}

/// The bottom-up half: every container packed about its own centre. Kept by
/// the map while the canvas changes size; only [placeField] reruns.
class PackedField {
  final List<MapNode> _shelves;
  final Map<String, List<String>> _own;
  final Map<String, _Bridge> _bridgeBy;
  final Map<String, List<_Bridge>> _bridgesIn;
  final Map<String, List<String>> _children;
  final Map<String, List<String>> _chains;
  final Map<String, _Rel> _rel;
  final Map<String, double> _radius;

  PackedField._(
    this._shelves,
    this._own,
    this._bridgeBy,
    this._bridgesIn,
    this._children,
    this._chains,
    this._rel,
    this._radius,
  );
}

/// The field for [graph], seeded by [meaning] (`{shelfId: (x, y)}` in
/// [-1, 1], ADR-301) and spread for [room] (none without one):
/// `placeField(packField(graph, meaning: meaning), room)`.
ShelfField layoutField(
  MapGraph graph, {
  Map<String, (double, double)>? meaning,
  ({double w, double h})? room,
}) => placeField(packField(graph, meaning: meaning), room);

PackedField packField(
  MapGraph graph, {
  Map<String, (double, double)>? meaning,
}) {
  final shelves = graph.nodes.values.where((n) => n.isShelf).toList();
  final volumes = graph.nodes.values.where((n) => n.kind == 'volume').toList();
  final order = <String, int>{
    for (var i = 0; i < shelves.length; i++) shelves[i].key: i,
  };

  // The INV-33 resolution again, so the field cannot loop on data no writer
  // should produce: a shelf on a cycle through itself is drawn top-level; one
  // below a cycle keeps its parent.
  final raw = <String, String>{};
  for (final e in graph.edges) {
    if (e.type == 'shelf-parent' &&
        order.containsKey(e.parent) &&
        e.parent != e.child) {
      raw[e.child] = e.parent;
    }
  }
  final parent = <String, String>{};
  for (final s in shelves) {
    var p = raw[s.key] ?? _root;
    final seen = <String>{s.key};
    for (var cur = raw[s.key]; cur != null; cur = raw[cur]) {
      if (cur == s.key) {
        p = _root;
        break;
      }
      if (seen.contains(cur)) break;
      seen.add(cur);
    }
    parent[s.key] = p;
  }
  final children = <String, List<String>>{_root: []};
  for (final s in shelves) {
    children[s.key] = [];
  }
  for (final s in shelves) {
    children[parent[s.key]]!.add(s.key);
  }
  List<String> chain(String k) {
    final out = <String>[k];
    final seen = <String>{k};
    var cur = parent[k];
    while (cur != null && cur != _root && !seen.contains(cur)) {
      out.add(cur);
      seen.add(cur);
      cur = parent[cur];
    }
    out.add(_root);
    return out;
  }

  final chains = <String, List<String>>{
    for (final s in shelves) s.key: chain(s.key),
  };

  // Each volume's home: its shelves, less any that holds another of them.
  final own = <String, List<String>>{for (final s in shelves) s.key: []};
  final bridgeBy = <String, _Bridge>{};
  for (final v in volumes) {
    final on = <String>[
      for (final k in {...?graph.up[v.key]})
        if (order.containsKey(k)) k,
    ];
    final deepest = on
        .where((k) => !on.any((o) => o != k && chains[o]!.contains(k)))
        .toList();
    if (deepest.isEmpty) continue;
    if (deepest.length == 1) {
      own[deepest[0]]!.add(v.key);
      continue;
    }
    deepest.sort((a, b) => order[a]! - order[b]!);
    final gk = deepest.join('|');
    if (!bridgeBy.containsKey(gk)) {
      // Its container is the deepest place that holds every one of them.
      final first = chains[deepest[0]]!;
      final container = first.firstWhere(
        (c) => c != deepest[0] && deepest.every((k) => chains[k]!.contains(c)),
        orElse: () => _root,
      );
      bridgeBy[gk] = _Bridge(gk, deepest, container);
    }
    bridgeBy[gk]!.volumes.add(v.key);
  }
  final bridgesIn = <String, List<_Bridge>>{};
  for (final b in bridgeBy.values) {
    (bridgesIn[b.container] ??= []).add(b);
  }

  final rel = <String, _Rel>{};
  final radius = <String, double>{};

  // Seeds for a container's sub-shelves: their meaning, else the spiral.
  void seed(List<PackItem> kids, int start) {
    (double, double)? at(PackItem it) {
      final m = meaning?[graph.nodes[it.shelf]!.id];
      return m != null && m.$1.isFinite && m.$2.isFinite ? m : null;
    }

    final known = meaning == null
        ? <PackItem>[]
        : kids.where((it) => at(it) != null).toList();
    if (known.length < 2) {
      final bySize = [...kids]
        ..sort((a, b) {
          final c = b.r.compareTo(a.r);
          return c != 0 ? c : order[a.shelf]! - order[b.shelf]!;
        });
      _spiralSeeds(bySize, start);
      return;
    }
    var mx = 0.0, my = 0.0;
    for (final it in known) {
      final m = at(it)!;
      mx += m.$1;
      my += m.$2;
    }
    mx /= known.length;
    my /= known.length;
    var spread = 0.0, area = 0.0;
    for (final it in known) {
      final m = at(it)!;
      spread += (m.$1 - mx) * (m.$1 - mx) + (m.$2 - my) * (m.$2 - my);
      area += it.r * it.r;
    }
    spread = math.sqrt(spread / known.length);
    // The seeds' spread is the area the shelves need, so meaning sets the
    // direction and the neighbourhood, and size sets the distance.
    final scale = spread > 1e-9 ? (math.sqrt(area) * 0.8) / spread : 0.0;
    var far = 0.0;
    for (final it in known) {
      final m = at(it)!;
      it.tx = (m.$1 - mx) * scale;
      it.ty = (m.$2 - my) * scale;
      far = math.max(far, math.sqrt(it.tx * it.tx + it.ty * it.ty) + it.r);
    }
    final rest = kids.where((it) => !known.contains(it)).toList();
    for (var i = 0; i < rest.length; i++) {
      final it = rest[i];
      final a = (i + 1) * golden;
      it.tx = math.cos(a) * (far + it.r + _gap);
      it.ty = math.sin(a) * (far + it.r + _gap);
    }
  }

  // Bottom-up: a container packs its own dots, its sub-shelves and the
  // bridges among them, then takes the radius that holds them.
  void pack(String c) {
    for (final k in children[c]!) {
      pack(k);
    }
    final items = <PackItem>[];
    final ownVols = c == _root ? const <String>[] : own[c]!;
    if (ownVols.isNotEmpty) {
      items.add(PackItem('own:$c', clusterRadius(ownVols.length)));
    }
    // A disc collides as itself: its label lives in screen space and gives
    // way (placeLabels), so it costs the field no room.
    final kids = [
      for (final k in children[c]!) PackItem(k, radius[k]!, shelf: k),
    ];
    seed(kids, items.length);
    items.addAll(kids);
    final index = <String, int>{
      for (var i = 0; i < items.length; i++) items[i].key: i,
    };
    for (final b in bridgesIn[c] ?? const <_Bridge>[]) {
      // Each member stands for the child of this container that holds it.
      final members = <int>[
        for (final k in {
          for (final s in b.shelves) chains[s]![chains[s]!.indexOf(c) - 1],
        })
          if (index[k] != null) index[k]!,
      ];
      var tx = 0.0, ty = 0.0;
      for (final m in members) {
        tx += items[m].tx;
        ty += items[m].ty;
      }
      if (members.isNotEmpty) {
        tx /= members.length;
        ty /= members.length;
      }
      items.add(
        PackItem(
          'bridge:${b.key}',
          clusterRadius(b.volumes.length),
          tx: tx,
          ty: ty,
          members: members,
        ),
      );
    }
    packSiblings(items);
    if (c == _root) {
      for (final it in items) {
        rel[it.key] = (x: it.x, y: it.y, r: it.r);
      }
      return;
    }
    // Re-centre on the box that holds them, and take the radius from there.
    var x0 = double.infinity, y0 = double.infinity;
    var x1 = double.negativeInfinity, y1 = double.negativeInfinity;
    for (final it in items) {
      x0 = math.min(x0, it.x - it.r);
      y0 = math.min(y0, it.y - it.r);
      x1 = math.max(x1, it.x + it.r);
      y1 = math.max(y1, it.y + it.r);
    }
    final cx = items.isNotEmpty ? (x0 + x1) / 2 : 0.0;
    final cy = items.isNotEmpty ? (y0 + y1) / 2 : 0.0;
    var r = discMin;
    for (final it in items) {
      it.x -= cx;
      it.y -= cy;
      rel[it.key] = (x: it.x, y: it.y, r: it.r);
      r = math.max(r, math.sqrt(it.x * it.x + it.y * it.y) + it.r + _discPad);
    }
    radius[c] = r;
  }

  pack(_root);
  return PackedField._(
    shelves,
    own,
    bridgeBy,
    bridgesIn,
    children,
    chains,
    rel,
    radius,
  );
}

/// The top-down half: the top level spread for the room, then absolute
/// places.
ShelfField placeField(PackedField packed, ({double w, double h})? room) {
  final children = packed._children;
  final rootKeys = [
    ...children[_root]!,
    for (final b in packed._bridgesIn[_root] ?? const <_Bridge>[])
      'bridge:${b.key}',
  ].where(packed._rel.containsKey).toList();
  final spread = spreadFactors([
    for (final k in rootKeys)
      (x: packed._rel[k]!.x, y: packed._rel[k]!.y, r: packed._rel[k]!.r),
  ], room);
  final rel = Map<String, _Rel>.of(packed._rel);
  for (final k in rootKeys) {
    final p = packed._rel[k]!;
    rel[k] = (
      x: spread.cx + (p.x - spread.cx) * spread.kx,
      y: spread.cy + (p.y - spread.cy) * spread.ky,
      r: p.r,
    );
  }

  // The canvas: the root items' box, padded.
  var x0 = double.infinity, y0 = double.infinity;
  var x1 = double.negativeInfinity, y1 = double.negativeInfinity;
  for (final k in rootKeys) {
    final p = rel[k]!;
    x0 = math.min(x0, p.x - p.r);
    y0 = math.min(y0, p.y - p.r);
    x1 = math.max(x1, p.x + p.r);
    y1 = math.max(y1, p.y + p.r);
  }
  if (x0 == double.infinity) {
    x0 = 0;
    y0 = 0;
    x1 = 0;
    y1 = 0;
  }
  final ox = fieldPad - x0, oy = fieldPad - y0;

  // Top-down: absolute places.
  final discs = <String, FieldDisc>{};
  final abs = <String, (double, double)>{_root: (ox, oy)};
  void place(String c) {
    final at = abs[c]!;
    for (final k in children[c]!) {
      final p = rel[k]!;
      final x = at.$1 + p.x, y = at.$2 + p.y, r = packed._radius[k]!;
      abs[k] = (x, y);
      discs[k] = (x: x, y: y, r: r, depth: packed._chains[k]!.length - 2);
      place(k);
    }
  }

  place(_root);

  final dots = <String, FieldDot>{};
  final strands = <FieldStrand>[];
  void cluster(
    String name,
    (double, double) centre,
    List<String> keys,
    String? home,
  ) {
    final pts = <FieldDot>[];
    for (var i = 0; i < keys.length; i++) {
      final (dx, dy) = sunflower(i);
      final d = (x: centre.$1 + dx, y: centre.$2 + dy, home: home);
      dots[keys[i]] = d;
      pts.add(d);
    }
    // Each dot is wired to its nearest neighbour in the cluster (the lower
    // index on a tie), once per pair — the film's constellation.
    final seen = <String>{};
    for (var i = 0; i < pts.length; i++) {
      var best = -1;
      var bd = double.infinity;
      for (var j = 0; j < pts.length; j++) {
        if (j == i) continue;
        final d = _dist(pts[i].x, pts[i].y, pts[j].x, pts[j].y);
        if (d < bd - 1e-9) {
          bd = d;
          best = j;
        }
      }
      if (best < 0) continue;
      final a = math.min(i, best), b = math.max(i, best);
      if (!seen.add('$a-$b')) continue;
      strands.add((a: keys[a], b: keys[b], cluster: name));
    }
  }

  for (final s in packed._shelves) {
    final vols = packed._own[s.key]!;
    if (vols.isEmpty) continue;
    final p = rel['own:${s.key}']!;
    final c = abs[s.key]!;
    cluster(s.key, (c.$1 + p.x, c.$2 + p.y), vols, s.key);
  }
  final bridges = <FieldBridge>[];
  final threads = <FieldThread>[];
  for (final b in packed._bridgeBy.values) {
    final at = abs[b.container]!;
    final p = rel['bridge:${b.key}']!;
    final x = at.$1 + p.x, y = at.$2 + p.y;
    bridges.add((
      key: b.key,
      x: x,
      y: y,
      r: clusterRadius(b.volumes.length),
      shelves: b.shelves,
      volumes: b.volumes,
    ));
    cluster('bridge:${b.key}', (x, y), b.volumes, null);
    for (final k in b.shelves) {
      final d = discs[k]!;
      final len = _dist(x, y, d.x, d.y);
      if (len <= d.r || len < 1e-9) continue;
      // From the bridge to the nearest point of the shelf's rim.
      threads.add((
        bridge: b.key,
        shelf: k,
        x1: x,
        y1: y,
        x2: d.x + ((x - d.x) / len) * d.r,
        y2: d.y + ((y - d.y) / len) * d.r,
      ));
    }
  }

  final pos = <String, FieldPos>{
    for (final e in discs.entries)
      e.key: (x: e.value.x, y: e.value.y, r: e.value.r),
    for (final e in dots.entries) e.key: (x: e.value.x, y: e.value.y, r: dotR),
  };

  return ShelfField(
    width: (x1 - x0 + fieldPad * 2).ceilToDouble(),
    height: (y1 - y0 + fieldPad * 2).ceilToDouble(),
    discs: discs,
    dots: dots,
    bridges: bridges,
    strands: strands,
    threads: threads,
    pos: pos,
    kx: spread.kx,
    ky: spread.ky,
  );
}

/// A label placed in content coordinates scaled by z (add the view's
/// translation to draw).
typedef PlacedLabel = ({String key, double x, double y, double w});

/// Which shelf labels show at this zoom, and where (kit §24 *Labels*). A label
/// is drawn at a fixed size in SCREEN space. Each tries its disc's top rim,
/// bottom rim, then centre, and takes the first that overlaps no label already
/// placed; with none free it waits for a zoom (or a hover). Order: [force]
/// (always shown, on the top rim when nothing is free), then [lit], then the
/// shallower shelf, then the fuller, then subscription order. Widths are
/// [chipWidth]'s estimate times [scale].
List<PlacedLabel> placeLabels(
  MapGraph graph,
  Map<String, FieldDisc> discs,
  double z, {
  List<String> force = const [],
  Set<String>? lit,
  double scale = 1,
}) {
  final forced = force.toSet();
  int on(String k) => lit != null && lit.contains(k) ? 1 : 0;
  int fz(String k) => forced.contains(k) ? 1 : 0;
  final rank = <(MapNode, int, FieldDisc)>[];
  var i = 0;
  for (final n in graph.nodes.values) {
    if (n.isShelf && discs[n.key] != null) rank.add((n, i++, discs[n.key]!));
  }
  rank.sort((a, b) {
    var c = fz(b.$1.key) - fz(a.$1.key);
    if (c != 0) return c;
    c = on(b.$1.key) - on(a.$1.key);
    if (c != 0) return c;
    c = a.$3.depth - b.$3.depth;
    if (c != 0) return c;
    c = b.$1.count - a.$1.count;
    if (c != 0) return c;
    return a.$2 - b.$2;
  });
  final placed = <List<double>>[];
  final out = <PlacedLabel>[];
  final h = chipH * scale;
  for (final (n, _, d) in rank) {
    final w = chipWidth(n.label, n.count) * scale;
    final x = d.x * z;
    final spots = [(d.y - d.r) * z, (d.y + d.r) * z, d.y * z];
    List<double> boxAt(double y) => [
      x - w / 2 - 3,
      y - h / 2 - 2,
      x + w / 2 + 3,
      y + h / 2 + 2,
    ];
    bool free(List<double> box) => !placed.any(
      (b) => box[0] < b[2] && box[2] > b[0] && box[1] < b[3] && box[3] > b[1],
    );
    double? y;
    for (final sy in spots) {
      if (free(boxAt(sy))) {
        y = sy;
        break;
      }
    }
    if (y == null) {
      if (!forced.contains(n.key)) continue;
      y = spots[0];
    }
    placed.add(boxAt(y));
    out.add((key: n.key, x: x, y: y, w: w));
  }
  return out;
}

/// Enter's pick (kit §24): a shelf before a volume, each in subscription
/// order.
String? firstMatch(MapGraph graph, Set<String> matches) {
  String? first;
  for (final n in graph.nodes.values) {
    if (!matches.contains(n.key)) continue;
    if (n.isShelf) return n.key;
    first ??= n.key;
  }
  return first;
}
