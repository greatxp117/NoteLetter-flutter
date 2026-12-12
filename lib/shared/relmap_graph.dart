/// The shelf map's graph (component-kit §24, 5.25.0, ADR-177; a field of
/// shelves from 5.107.0, ADR-300) — pure, so the node and edge rules are
/// asserted rather than eyeballed (`test/contract/shelf_map_test.dart`, web's
/// `tests/contract/shelf-map.test.js` case for case).
///
/// Ported from the WEB reference, `pages/map/relmapGraph.js`, line for line.
/// The field it is drawn as is `shelf_field.dart` (web `shelfField.js`); the
/// layered columns of 5.25.0 are retired (ADR-300).
library;

import 'document_window.dart';
import 'shelf_pick.dart' show fold, foldQuery;

// The documents subscription's window (ADR-211, `document_window.dart`).
// Every figure the map shows is counted inside it, and a full window says so.
export 'document_window.dart' show documentWindow, windowFull;

String nodeKey(String kind, String id) => '$kind:$id';

/// A shelf as the map reads it — the tags subscription's fields it needs.
class MapShelf {
  final String id;
  final String? title;
  final String? color;
  final String? parentTagId;

  const MapShelf(this.id, {this.title, this.color, this.parentTagId});
}

/// A document as the map reads it — the documents subscription's fields.
class MapDoc {
  final String id;
  final String? title;
  final String? type;
  final bool complete;
  final List<String> tagIds;

  const MapDoc(
    this.id, {
    this.title,
    this.type,
    this.complete = true,
    this.tagIds = const [],
  });
}

class MapNode {
  final String key;

  /// `volume` · `shelf`.
  final String kind;
  final String id;
  final String label;

  /// A volume's document `type`, for its object (§33 Cover lead).
  final String? type;

  /// A shelf's colour token.
  final String? color;

  /// A shelf's figure: every volume beneath it, each once.
  int count;

  MapNode({
    required this.key,
    required this.kind,
    required this.id,
    required this.label,
    this.type,
    this.color,
    this.count = 0,
  });

  bool get isShelf => kind == 'shelf';
}

class MapEdge {
  final String child;
  final String parent;

  /// `volume-shelf` · `shelf-parent`.
  final String type;

  const MapEdge(this.child, this.parent, this.type);
}

class MapCounts {
  final int shelves;
  final int volumes;
  final int links;
  final int unshelved;

  /// Volumes on two or more shelves where neither holds the other — the map
  /// draws each once, between them (kit §24 *Bridge*, ADR-300).
  final int shared;

  const MapCounts({
    required this.shelves,
    required this.volumes,
    required this.links,
    required this.unshelved,
    this.shared = 0,
  });

  @override
  bool operator ==(Object other) =>
      other is MapCounts &&
      other.shelves == shelves &&
      other.volumes == volumes &&
      other.links == links &&
      other.unshelved == unshelved &&
      other.shared == shared;

  @override
  int get hashCode => Object.hash(shelves, volumes, links, unshelved, shared);

  @override
  String toString() =>
      'MapCounts(shelves: $shelves, volumes: $volumes, links: $links, unshelved: $unshelved, shared: $shared)';
}

class MapGraph {
  /// Insertion order is subscription order: volumes, then shelves — the
  /// field's seed order and the hover card's newest-first.
  final Map<String, MapNode> nodes;
  final List<MapEdge> edges;

  /// child key → parent keys.
  final Map<String, List<String>> up;

  /// parent key → child keys.
  final Map<String, List<String>> down;
  late final MapCounts counts;
  late final bool windowFull;

  MapGraph._(this.nodes, this.edges, this.up, this.down);
}

/// shelves   — the tags subscription, in its order (it already omits a shelf
///             whose `status` is "deleting", ADR-136).
/// documents — the documents subscription, `created_at desc`.
/// parentOf  — shelf → its parent shelf's id, or null. Nothing at 5.25.0:
///             `parent_tag_id` is still provenance (ADR-025 §3) and draws
///             nothing until shelves nest.
MapGraph buildShelfGraph(
  List<MapShelf> shelves,
  List<MapDoc> documents, {
  String? Function(MapShelf)? parentOf,
}) {
  final shelfById = <String, MapShelf>{};
  for (final s in shelves) {
    if (s.id.isNotEmpty) shelfById[s.id] = s;
  }

  final nodes = <String, MapNode>{};
  final edges = <MapEdge>[];
  final up = <String, List<String>>{};
  final down = <String, List<String>>{};
  void link(String child, String parent, String type) {
    edges.add(MapEdge(child, parent, type));
    (up[child] ??= []).add(parent);
    (down[parent] ??= []).add(child);
  }

  // Volumes first, then shelves, each in subscription order on both sides:
  // the field reads this order (kit §24 *Field*).
  var unshelved = 0;
  var volumes = 0;
  for (final d in documents) {
    if (!d.complete) continue;
    final on = d.tagIds.toSet().where(shelfById.containsKey);
    if (on.isEmpty) {
      unshelved += 1;
      continue;
    }
    final key = nodeKey('volume', d.id);
    nodes.putIfAbsent(
      key,
      () => MapNode(
        key: key,
        kind: 'volume',
        id: d.id,
        label: _orElse(d.title, 'Untitled'),
        type: d.type,
      ),
    );
    volumes += 1;
  }
  for (final s in shelfById.values) {
    final key = nodeKey('shelf', s.id);
    nodes[key] = MapNode(
      key: key,
      kind: 'shelf',
      id: s.id,
      label: _orElse(s.title, 'Untitled shelf'),
      color: s.color,
    );
  }

  for (final d in documents) {
    final key = nodeKey('volume', d.id);
    if (!nodes.containsKey(key)) continue;
    for (final id in d.tagIds.toSet()) {
      if (shelfById.containsKey(id)) {
        link(key, nodeKey('shelf', id), 'volume-shelf');
      }
    }
  }
  if (parentOf != null) {
    for (final s in shelfById.values) {
      final p = parentOf(s);
      if (p != null && p.isNotEmpty && p != s.id && shelfById.containsKey(p)) {
        link(nodeKey('shelf', s.id), nodeKey('shelf', p), 'shelf-parent');
      }
    }
  }

  final graph = MapGraph._(nodes, edges, up, down);
  // A shelf's figure is every volume beneath it, each counted once — the same
  // number at 5.25.0 as its direct volumes, and the rolled-up one when shelves
  // nest, without a second rule.
  for (final n in nodes.values) {
    if (!n.isShelf) continue;
    n.count = _walk(
      down,
      n.key,
    ).where((k) => nodes[k]!.kind == 'volume').length;
  }
  // Shared: a volume on two or more shelves where neither holds the other —
  // the map draws it once, between them (kit §24 *Bridge*, ADR-300).
  var shared = 0;
  for (final n in nodes.values) {
    if (n.kind != 'volume') continue;
    final on = up[n.key] ?? const <String>[];
    final deepest = on.where(
      (k) => !on.any((o) => o != k && _walk(up, o).contains(k)),
    );
    if (deepest.length > 1) shared += 1;
  }
  graph.counts = MapCounts(
    shelves: shelfById.length,
    volumes: volumes,
    links: edges.length,
    unshelved: unshelved,
    shared: shared,
  );
  graph.windowFull = windowFull(documents);
  return graph;
}

// `d.title || 'Untitled'` — an empty title takes the fallback too.
String _orElse(String? s, String fallback) =>
    (s == null || s.isEmpty) ? fallback : s;

Set<String> _walk(Map<String, List<String>> adj, String key) {
  final seen = <String>{};
  final stack = <String>[key];
  while (stack.isNotEmpty) {
    final k = stack.removeLast();
    for (final n in adj[k] ?? const <String>[]) {
      if (seen.add(n)) stack.add(n);
    }
  }
  seen.remove(key);
  return seen;
}

class MapPath {
  final Set<String> nodes;

  /// Edge indexes.
  final Set<int> edges;

  const MapPath(this.nodes, this.edges);
  static const empty = MapPath(<String>{}, <int>{});
}

/// Ancestors ∪ the node ∪ descendants, and the edges among them (by index).
MapPath connectedPath(MapGraph graph, String? key) {
  if (key == null || !graph.nodes.containsKey(key)) return MapPath.empty;
  final set = <String>{key, ..._walk(graph.up, key), ..._walk(graph.down, key)};
  final eset = <int>{};
  for (var i = 0; i < graph.edges.length; i++) {
    final e = graph.edges[i];
    if (set.contains(e.child) && set.contains(e.parent)) eset.add(i);
  }
  return MapPath(set, eset);
}

class MapSection {
  final String label;
  final List<MapNode> nodes;

  const MapSection(this.label, this.nodes);
}

class MapRelations {
  final MapNode node;
  final List<MapSection> sections;

  const MapRelations(this.node, this.sections);
}

/// What the inspector names (kit §24 *Inspector strip*).
MapRelations? relationsOf(MapGraph graph, String? key) {
  final node = key == null ? null : graph.nodes[key];
  if (node == null) return null;
  List<MapNode> nodesOf(List<String>? keys) => [
    for (final k in keys ?? const <String>[])
      if (graph.nodes[k] != null) graph.nodes[k]!,
  ];
  if (node.kind == 'volume') {
    return MapRelations(node, [
      MapSection('On shelves', nodesOf(graph.up[key])),
    ]);
  }
  final below = nodesOf(graph.down[key]);
  final sections = <MapSection>[];
  // Nesting's two sections appear only once nesting exists; a flat map has
  // nothing to put in either, and "Inside · 0" on every shelf would describe a
  // relation the library cannot have yet.
  if (graph.edges.any((e) => e.type == 'shelf-parent')) {
    sections.add(MapSection('Inside', nodesOf(graph.up[key])));
    sections.add(
      MapSection('Sub-shelves', below.where((n) => n.isShelf).toList()),
    );
  }
  sections.add(
    MapSection('Volumes', below.where((n) => n.kind == 'volume').toList()),
  );
  return MapRelations(node, sections);
}

/// Keys whose label contains the folded query (§20.1 rule 1), in node order.
Set<String> searchMatches(MapGraph graph, String query) {
  final q = foldQuery(query);
  final out = <String>{};
  if (q.isEmpty) return out;
  for (final n in graph.nodes.values) {
    if (fold(n.label).text.contains(q)) out.add(n.key);
  }
  return out;
}
