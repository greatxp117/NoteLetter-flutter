import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../models/document.dart';
import '../../models/tag.dart';
import '../../services/api_service.dart' show ApiException;
import '../../shared/relmap_graph.dart';
import '../../shared/shelf_tree.dart';
import '../../state/auth_notifier.dart';
import '../../state/documents_notifier.dart';
import '../../state/shelf_meaning.dart';
import '../../state/tags_notifier.dart';
import '../../widgets/kit/kit.dart';
import 'shelf_parts.dart';
import '../../shared/shelf_pick.dart' show libraryReadSentence;

/// **The shelf map** (`screens/library.md` §The shelf map, 5.25.0, ADR-177;
/// shelves as places from 5.107.0, ADR-300; arranged by meaning from 5.108.0,
/// ADR-301), in direction D — web `pages/map/MapView.jsx`. Drawn over the two
/// subscriptions the shell already holds (INV-02); its one call of its own is
/// `fn_shelf_map`'s points, once per session per set of shelves
/// ([ShelfMeaning]), and it writes nothing.
///
/// Composition, every part from the kit:
///
/// * **Frame** the D frame ([KitDPage]): the crumb *All shelves*, folio
///   `Shelf map · {N} shelves`, *The Shelf Map*, the standfirst. No action,
///   no settings.
/// * **Sheet** *The shelf map*: *Go to a shelf* (every shelf in tree order;
///   choosing one selects and centres it on the map already drawn, and never
///   leaves the page), then Figures *On the map* (the graph's own counts:
///   *Shared* where *Links* stood until 5.107.0), then *Also*: *All shelves*
///   (5.60.0, ADR-214: what picks leads). On a phone it is the running head
///   (the map glyph, the chosen shelf's title, `{N} shelves`), and choosing a
///   shelf folds it.
/// * **Column** a §31 head *On the shelves* with the shelves' toggle, *Map*
///   on (§32), then one §24 [KitRelationshipMap] filling it: the window less
///   120, at least 560 tall; under the running head the window less 196; on a
///   phone 70% of it; there at least 440.
///   A refused `fn_shelf_map` keeps the map by size under a §14.1 block.
///
/// [focusShelfId] is the shelf a shelf page's *See on map* hands over. It
/// rides go_router's `extra`, never the address: a shelf id in the URL would
/// reach analytics' page_location (INV-25b, ADR-081).
class ShelfMapPage extends StatefulWidget {
  final String? focusShelfId;

  const ShelfMapPage({super.key, this.focusShelfId});

  @override
  State<ShelfMapPage> createState() => _ShelfMapPageState();
}

class _ShelfMapPageState extends State<ShelfMapPage> {
  /// The shelf chosen (arrival's focus, then *Go to a shelf*), and a count
  /// bumped by every pick so the same shelf picked twice centres twice (web
  /// `pick: {id, n}`).
  late String? _pick = widget.focusShelfId;
  int _n = 0;

  // Arranged by meaning (5.108.0, ADR-301): the map draws by size until the
  // points arrive, and stays by size if the call is refused.
  final ShelfMeaning _meaning = ShelfMeaning();

  @override
  void dispose() {
    _meaning.removeListener(_changed);
    _meaning.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _meaning.addListener(_changed);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<TagsNotifier>().start();
      context.read<DocumentsNotifier>().start();
    });
  }

  void _open(MapNode node) {
    if (node.isShelf) {
      KitNav.open(context, '/shelves/${node.id}');
    } else {
      // The map is the Reader's origin: its back control reads *Shelf map*
      // (`screens/reader.md` §The way back).
      context.push(
        '/reader/${node.id}?from=${Uri.encodeComponent('/shelves/map')}',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final docs = context.watch<DocumentsNotifier>();
    final tags = context.watch<TagsNotifier>();
    final shelves = tags.tags;
    final loaded = !docs.loading && !tags.loading;
    // INV-24: a map, its figures and its shelf list are statements about the
    // library — none is drawn from a read that is out or was refused.
    final error = docs.error ?? tags.error;
    final known = loaded && error == null;
    final tree = ShelfTree(shelves);
    // Parent edges from 5.28.0 (ADR-185): the INV-33 resolution, so a
    // dangling or cyclic stored parent draws no wire.
    final graph = buildShelfGraph(
      [for (final s in shelves) _shelf(s)],
      [for (final d in docs.documents) _doc(d)],
      parentOf: (s) => tree.parent[s.id],
    );
    _meaning.want(
      shelfSetKey(context.watch<AuthNotifier?>()?.user?.uid, [
        for (final s in shelves) (id: s.id, parent: tree.parent[s.id]),
      ]),
      enabled: known,
      shelves: shelves.length,
    );
    final meaningError = _meaning.status == 'failed' ? _meaning.error : null;
    final size = MediaQuery.sizeOf(context);
    // Under the bar and over the tab bar, the map leaves both their room.
    final mapHeight = KitD.phone(context)
        ? math.max(440.0, size.height * 0.7)
        : KitD.chrome(context) && !KitD.short(context)
        ? math.max(
            440.0,
            size.height - 196 - MediaQuery.viewPaddingOf(context).bottom,
          )
        : math.max(560.0, size.height - 120);

    final Widget body;
    if (error != null) {
      // A map of a library we could not read is a false statement, not an
      // empty one — the failure is drawn where the graph would be, naming the
      // read that was refused (kit §14.3, F-206): it said *Your shelves could
      // not be read.* for either, so a refused documents read blamed the
      // shelves.
      body = KitFailureBlock(
        sentence: libraryReadSentence(
          docs.error,
          tags.error,
          'Couldn’t load your sources.',
        )!,
        detail: error,
        // Retry re-subscribes the documents; the tags subscription has
        // nothing to re-issue, so a Retry offered for it would do nothing.
        onRetry: tags.error == null ? docs.refresh : null,
      );
    } else if (!loaded) {
      body = const KitSkeletonLines(
        lines: [
          KitSkelLine(0.6), KitSkelLine(), KitSkelLine(), //
          KitSkelLine(0.7), KitSkelLine(),
        ],
        top: 0,
      );
    } else if (shelves.isEmpty) {
      body = KitEmptyState(
        icon: Icons.shelves,
        title: 'No shelves yet',
        standfirst:
            'Shelves group your volumes by subject. Make one and it '
            'appears here.',
        suggestions: [
          KitSuggestion(
            icon: Icons.shelves,
            label: 'Go to your shelves',
            onTap: () => KitNav.back(context, '/shelves'),
          ),
        ],
      );
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (meaningError != null) ...[
            KitFailureBlock(
              sentence:
                  'The shelves are arranged by size, because NoteLetter '
                  'couldn’t load what they’re about.',
              detail: meaningError is ApiException
                  ? meaningError.message
                  : 'That request couldn’t be completed.',
              requestId: meaningError is ApiException
                  ? meaningError.requestId
                  : null,
              onRetry: _meaning.retry,
            ),
            const SizedBox(height: 12),
          ],
          SizedBox(
            height: mapHeight,
            child: KitRelationshipMap(
              graph: graph,
              meaning: _meaning.meaning,
              arranging: _meaning.status,
              focusKey: _pick == null ? null : nodeKey('shelf', _pick!),
              focusN: _n,
              onOpen: _open,
            ),
          ),
        ],
      );
    }

    // Every shelf in tree order, a sub-shelf under its parent.
    final flat = <(Tag, int)>[];
    void walk(Tag s, int depth) {
      flat.add((s, depth));
      for (final k in tree.childrenOf(s.id)) {
        walk(k, depth + 1);
      }
    }

    for (final r in tree.roots) {
      walk(r, 0);
    }
    final c = graph.counts;
    final sheet = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (known && flat.isNotEmpty) ...[
          // Kit §29 (5.60.0, ADR-214): what picks what the page shows
          // comes before the figures about it.
          const KitDLabel('Go to a shelf', first: true),
          KitShelfRows(
            children: [
              for (final (s, depth) in flat)
                KitShelfRow(
                  key: ValueKey('map-go-${s.id}'),
                  title: s.title.isEmpty ? 'Untitled' : s.title,
                  color: kitShelfColorOf(context, s.color),
                  count: kitThousands(
                    shelfVolumes(s, docs.complete, tree).length,
                  ),
                  sub: depth > 0,
                  on: _pick == s.id,
                  onTap: () => setState(() {
                    _pick = s.id;
                    _n++;
                  }),
                ),
            ],
          ),
        ],
        KitFigures(
          label: 'On the map',
          rows: known
              ? [
                  ('Shelves', kitThousands(c.shelves)),
                  ('Volumes', kitThousands(c.volumes)),
                  ('Shared', kitThousands(c.shared)),
                  if (c.unshelved > 0) ('Unshelved', kitThousands(c.unshelved)),
                ]
              : const [('Shelves', '—'), ('Volumes', '—'), ('Shared', '—')],
        ),
        KitSheetAlso(
          children: [
            Builder(
              builder: (context) => KitAlsoButton(
                'All shelves',
                icon: Icons.shelves,
                onTap: () {
                  KitSheetScope.pick(context);
                  context.go('/shelves');
                },
              ),
            ),
          ],
        ),
      ],
    );
    final picked = _pick == null
        ? null
        : shelves.where((s) => s.id == _pick).firstOrNull;

    // The standfirst names the gesture this pointer has, by the inspector's
    // rule (kit §24, screens/library.md): Hover with a mouse on a window wider
    // than a phone, Tap everywhere else.
    return KitMapGesture(
      builder: (hover) => KitDPage(
        back: KitDBackControl(
          'All shelves',
          onTap: () => KitNav.back(context, '/shelves'),
        ),
        folio:
            'Shelf map · '
            '${known ? kitCounted(shelves.length, 'shelf', 'shelves') : '— shelves'}',
        title: 'The Shelf Map',
        stand:
            'Every shelf on a map, with its volumes as dots. A volume on two '
            'shelves sits between them. ${hover ? 'Hover' : 'Tap'} a shelf to '
            'see what’s on it.',
        search: true,
        sheet: KitDSheet(
          label: 'The shelf map',
          foldOnPick: true,
          peek: KitLibPeek(
            icon: KitMapGlyph.icon,
            title: picked == null
                ? 'The shelf map'
                : (picked.title.isEmpty ? 'Untitled' : picked.title),
            count: known ? kitThousands(shelves.length) : null,
            tail: known ? (shelves.length == 1 ? ' shelf' : ' shelves') : null,
          ),
          body: sheet,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            KitSectionHead(
              'On the shelves',
              flushTop: true,
              crossed: false,
              meta: known ? kitCounted(c.volumes, 'volume') : null,
              actions: [
                if (known && shelves.isNotEmpty)
                  KitShelvesViewToggle(
                    map: true,
                    onMap: () {},
                    onLeave: () => context.go('/shelves'),
                  ),
              ],
            ),
            body,
          ],
        ),
      ),
    );
  }

  static MapShelf _shelf(Tag t) => MapShelf(
    t.id,
    title: t.title,
    color: t.color,
    parentTagId: t.parentTagId,
  );

  static MapDoc _doc(Document d) => MapDoc(
    d.id,
    title: d.title,
    type: d.type,
    complete: d.status == DocumentStatus.complete,
    tagIds: d.tagIds,
  );
}
