import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable, setEquals;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart'
    show
        Icons,
        Material,
        MaterialType,
        TextField,
        InputDecoration,
        UnderlineInputBorder,
        InputBorder,
        Tooltip;
import 'package:flutter/rendering.dart' show RendererBinding;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../shared/relmap_graph.dart';
import '../../shared/shelf_field.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_motion.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_shadows.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'kit_back_swipe.dart' show KitSwipeShield;
import 'kit_bleed.dart';
import 'kit_controls.dart';
import 'kit_d_covers.dart' show KitCoverLead, KitCoverLeadSize;
import 'kit_d_format.dart' show kitThousands;
import 'kit_d_parts.dart' show KitD;
import 'kit_frame.dart' show KitScrollView;
import 'kit_icon.dart';
import 'kit_leave.dart';

/// §24 — the Relationship map (5.25.0, ADR-177; a field of shelves from
/// 5.107.0, ADR-300; the spread and the zooming wheel, addendum 1): a shelf is
/// a PLACE — a disc in its colour holding its volumes as dots and its
/// sub-shelves as smaller discs; a volume on several shelves is one dot
/// between them, threaded to each.
///
/// Composed from the WEB reference, `pages/map/RelMap.jsx` and
/// `styles/app-map.css`, over the pure `shared/relmap_graph.dart` and
/// `shared/shelf_field.dart` (web `relmapGraph.js`, `shelfField.js`).
///
/// Required parts, top to bottom: the toolbar (legend, search), the inspector
/// strip, the canvas (the field painted in content coordinates, the shelves'
/// labels in screen space over it, the hover card) with the view controls
/// pinned over its top-left corner. Full screen covers the app with all of it
/// on `--bg`.
///
/// Departures, each because Flutter has no counterpart: no inner shadow on the
/// canvas (`--shadow-inset`; a hairline would be a different mark, so none);
/// hover — its card, its lit path, a label's `--shadow-2` — reaches a mouse
/// only, and a touch selects (the inspector says so); a trackpad's two-finger
/// scroll arrives as a pan-zoom gesture rather than a wheel, and zooms at the
/// wheel's rate.
class KitRelationshipMap extends StatefulWidget {
  final MapGraph graph;

  /// `{shelfId: (x, y)}` from `fn_shelf_map` (5.108.0, ADR-301), or null: the
  /// field's seeds. A new value drifts the field into place.
  final Map<String, (double, double)>? meaning;

  /// That call's status — `none` · `out` · `ok` · `failed` — for the legend.
  final String arranging;

  /// A node to select and centre on arrival — a shelf's *See on map*.
  final String? focusKey;

  /// Bumped by each pick of a shelf from the page's sheet (*Go to a shelf*),
  /// so a map already drawn selects and centres [focusKey] again — the same
  /// shelf picked twice centres it twice (web `focusN`).
  final int focusN;

  /// The documents subscription's limit, for the window label.
  final int windowSize;

  /// Leave the map for a node: the reader for a volume, the shelf's page for a
  /// shelf.
  final ValueChanged<MapNode> onOpen;

  const KitRelationshipMap({
    super.key,
    required this.graph,
    this.meaning,
    this.arranging = 'none',
    this.focusKey,
    this.focusN = 0,
    this.windowSize = documentWindow,
    required this.onOpen,
  });

  @override
  State<KitRelationshipMap> createState() => _KitRelationshipMapState();
}

// Zoom clamps to 0.2–4×; the buttons step ×1.2 about the centre.
const double _zMin = 0.2;
const double _zMax = 4;
double _clampZ(double z) => z.clamp(_zMin, _zMax).toDouble();

// A gesture that moved this far is a pan, never a tap on what it started on.
const double _dragSlop = 4;

// The view controls sit over the canvas's top-left corner, so a fitted field
// is fitted into the band BELOW them (web `CTRL_CLEAR`) — and spread for it.
const double _ctrlClear = 64;

// A wheel's zoom per pixel of delta (kit §24 *View*): a mouse notch (~100px)
// is one ×1.2 step; ⌘/Ctrl's deltas are finer.
const double _wheelRate = 0.002;
const double _pinchRate = 0.01;

// A shelf chosen fills about this share of the canvas's shorter side, never
// past _focusMax.
const double _focusShare = 0.4;
const double _focusMax = 1.6;

// The hover card names at most this many of a shelf's volumes.
const int _cardRows = 8;
const double _cardW = 280;

// A canvas narrower than this is a phone's: its labels are drawn and placed
// at _phoneLabel of their size.
const double _phoneW = 600;
const double _phoneLabel = 0.85;

// How long the field drifts when its meaning arrives (kit §24 *Drift*).
const Duration _driftDur = Duration(milliseconds: 800);

// Fill, stroke and opacity changes (kit §24 reference metrics).
const Duration _stateDur = Duration(milliseconds: 350);

/// What the inline map and its full-screen page share: one selection, one
/// search, one hover, one packing — so leaving full screen keeps what was lit.
class _MapSession extends ChangeNotifier {
  MapGraph graph;
  Map<String, (double, double)>? meaning;
  String arranging;
  String? selected;
  String? hover;

  /// The hover a label claimed: the field's own hit test under it gives way.
  String? labelHover;

  /// A pan or pinch is under way: no hover while it lasts.
  bool panning = false;

  /// Focus on arrival, consumed by the first canvas that lays the field out.
  String? pendingFocus;
  final TextEditingController query = TextEditingController();
  final List<_CanvasState> _canvases = [];

  PackedField? _packed;

  _MapSession(this.graph, this.meaning, this.arranging, String? focus) {
    if (focus != null && graph.nodes.containsKey(focus)) {
      selected = focus;
      pendingFocus = focus;
    }
    query.addListener(notifyListeners);
  }

  /// The packing follows the library and its meaning; the spread follows each
  /// canvas (kit §24 *Spread*), so only [placeField] reruns per canvas.
  PackedField get packed => _packed ??= packField(graph, meaning: meaning);

  bool get anyQuery => query.text.trim().isNotEmpty;

  void update(MapGraph g, Map<String, (double, double)>? m, String status) {
    if (identical(g, graph) && identical(m, meaning) && status == arranging) {
      return;
    }
    if (!identical(g, graph) || !identical(m, meaning)) _packed = null;
    graph = g;
    meaning = m;
    arranging = status;
    // A selection or hover that no longer exists (its shelf deleted under
    // us) is dropped.
    if (selected != null && !g.nodes.containsKey(selected)) selected = null;
    if (hover != null && !g.nodes.containsKey(hover)) hover = null;
    notifyListeners();
  }

  void toggle(String key) {
    selected = selected == key ? null : key;
    notifyListeners();
  }

  void clearSelection() {
    if (selected == null) return;
    selected = null;
    notifyListeners();
  }

  void setHover(String? key) {
    if (panning && key != null) return;
    if (hover == key) return;
    hover = key;
    notifyListeners();
  }

  /// The inspector's relation chips, Enter and *Go to a shelf*: select, and
  /// centre it.
  void selectAndCentre(String key) {
    selected = key;
    notifyListeners();
    if (_canvases.isNotEmpty) _canvases.last.focusOn(key);
  }

  void enter() {
    final first = firstMatch(graph, searchMatches(graph, query.text));
    if (first != null) selectAndCentre(first);
  }

  @override
  void dispose() {
    query.dispose();
    super.dispose();
  }
}

class _KitRelationshipMapState extends State<KitRelationshipMap> {
  late final _MapSession _s = _MapSession(
    widget.graph,
    widget.meaning,
    widget.arranging,
    widget.focusKey,
  );

  @override
  void didUpdateWidget(KitRelationshipMap old) {
    super.didUpdateWidget(old);
    _s.update(widget.graph, widget.meaning, widget.arranging);
    final f = widget.focusKey;
    if (widget.focusN != old.focusN &&
        f != null &&
        _s.graph.nodes.containsKey(f)) {
      _s.selectAndCentre(f);
    }
  }

  @override
  void dispose() {
    _s.dispose();
    super.dispose();
  }

  void _enterFullScreen() {
    Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder<void>(
        // It comes in over the page and goes back into it (§40 *Leaving*).
        transitionDuration: KitD.dur(context, AppMotion.durBase),
        reverseTransitionDuration: KitD.dur(context, AppMotion.durSlow),
        transitionsBuilder: (_, a, _, child) => FadeTransition(
          opacity: CurvedAnimation(
              parent: a,
              curve: AppMotion.easeOut,
              reverseCurve: kitLeaveCurve),
          child: child,
        ),
        pageBuilder: (ctx, _, _) => _FullScreenMap(
          session: _s,
          windowSize: widget.windowSize,
          onOpen: (n) {
            Navigator.of(ctx).pop();
            widget.onOpen(n);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => _MapBody(
    session: _s,
    fullscreen: false,
    windowSize: widget.windowSize,
    onOpen: widget.onOpen,
    onToggleFullScreen: _enterFullScreen,
  );
}

/// Full screen covers the app — the canvas, its controls, the toolbar and the
/// inspector — on `--bg` (`.rm.rm-fs`, padding 12/14). Back, the toggle and
/// Esc leave it.
class _FullScreenMap extends StatelessWidget {
  final _MapSession session;
  final int windowSize;
  final ValueChanged<MapNode> onOpen;

  const _FullScreenMap({
    required this.session,
    required this.windowSize,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return ColoredBox(
      color: t.bg,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
          // A route of its own has no Material above it; the search field
          // needs one.
          child: Material(
            type: MaterialType.transparency,
            child: _MapBody(
              session: session,
              fullscreen: true,
              windowSize: windowSize,
              onOpen: onOpen,
              onToggleFullScreen: () => Navigator.of(context).pop(),
            ),
          ),
        ),
      ),
    );
  }
}

bool _compact(BuildContext context) =>
    MediaQuery.sizeOf(context).width < AppSpacing.compactWidth;

Duration _motion(BuildContext context, Duration d) =>
    MediaQuery.disableAnimationsOf(context) ? Duration.zero : d;

class _MapBody extends StatefulWidget {
  final _MapSession session;
  final bool fullscreen;
  final int windowSize;
  final ValueChanged<MapNode> onOpen;
  final VoidCallback onToggleFullScreen;

  const _MapBody({
    required this.session,
    required this.fullscreen,
    required this.windowSize,
    required this.onOpen,
    required this.onToggleFullScreen,
  });

  @override
  State<_MapBody> createState() => _MapBodyState();
}

class _MapBodyState extends State<_MapBody> {
  // Esc is the WINDOW's on web (a keydown listener), so it works whatever has
  // focus — after Enter the search field has let go of it. The same here: a
  // keyboard handler, answering only on the route that is on top.
  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  bool _onKey(KeyEvent e) {
    if (e is! KeyDownEvent || e.logicalKey != LogicalKeyboardKey.escape) {
      return false;
    }
    if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) return false;
    return _escape();
  }

  // Esc: full screen first, then the search, then the selection.
  bool _escape() {
    final s = widget.session;
    if (widget.fullscreen) {
      widget.onToggleFullScreen();
    } else if (s.query.text.isNotEmpty) {
      s.query.clear();
    } else if (s.selected != null) {
      s.clearSelection();
    } else {
      return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Toolbar(session: session, windowSize: widget.windowSize),
          _Inspector(session: session, onOpen: widget.onOpen),
          Expanded(
            child: _Canvas(
              session: session,
              fullscreen: widget.fullscreen,
              onToggleFullScreen: widget.onToggleFullScreen,
            ),
          ),
        ],
      ),
    );
  }
}

// ----- Marks ---------------------------------------------------------------

Color _nodeColor(Tokens t, MapNode n) => n.isShelf
    ? (AppColors.shelfColor(n.color, dark: t.isDark) ??
          t.fgSubtle) // pair-ok: a shelf's stored colour is a fixed data token
    : t.fgMuted;

/// A shelf's §6.2 dot (with its hairline), or a volume as its object — §33's
/// Cover lead (ADR-306): 22 in a list and the hover card, 16 inside a
/// relation's pill, a row's 30 as the inspector's identity.
class _NodeMark extends StatelessWidget {
  final MapNode node;
  final KitCoverLeadSize size;
  final double dot;

  const _NodeMark(this.node,
      {this.size = KitCoverLeadSize.small, this.dot = 9});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    if (node.isShelf) {
      return Container(
        width: dot,
        height: dot,
        decoration: BoxDecoration(
          color: _nodeColor(t, node),
          shape: BoxShape.circle,
          boxShadow: [BoxShadow(color: t.border, spreadRadius: 1)],
        ),
      );
    }
    return KitCoverLead(id: node.id, type: node.type ?? '', size: size);
  }
}

TextStyle _caps(Tokens t, {double spacing = 0.08}) => TextStyle(
  fontFamily: AppTheme.fontSans,
  fontSize: 10,
  fontWeight: FontWeight.w700,
  letterSpacing: 10 * spacing,
  color: t.fgSubtle,
);

// ----- Toolbar -------------------------------------------------------------

class _Toolbar extends StatelessWidget {
  final _MapSession session;
  final int windowSize;

  const _Toolbar({required this.session, required this.windowSize});

  @override
  Widget build(BuildContext context) {
    final legend = _Legend(
      counts: session.graph.counts,
      windowFull: session.graph.windowFull,
      windowSize: windowSize,
      arranging: session.arranging,
    );
    final search = _SearchField(session: session);
    // Phone: the search first at full width, the legend under it, wrapping.
    if (_compact(context)) {
      return Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [search, const SizedBox(height: 10), legend],
        ),
      );
    }
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Row(
        children: [
          Expanded(child: legend),
          const SizedBox(width: 16),
          SizedBox(width: 240, child: search),
        ],
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  final MapCounts counts;
  final bool windowFull;
  final int windowSize;
  final String arranging;

  const _Legend({
    required this.counts,
    required this.windowFull,
    required this.windowSize,
    required this.arranging,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final label = TextStyle(
      fontFamily: AppTheme.fontSans,
      fontSize: 12.5,
      fontWeight: FontWeight.w700,
      color: t.fgMuted,
    );
    final count = AppTheme.mono(
      fontSize: 12.5,
      fontWeight: FontWeight.w600,
      color: t.fg,
    ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
    final note = AppTheme.serif(
      SerifRole.aside,
      t,
      fontSize: 12.5,
      fontStyle: FontStyle.italic,
      color: t.fgMuted,
    );
    Widget entry(int n, String one, String many, {Widget? lead}) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (lead != null) ...[lead, const SizedBox(width: 6)],
        Text.rich(
          TextSpan(
            children: [
              TextSpan(text: '$n', style: count),
              TextSpan(text: ' ${n == 1 ? one : many}', style: label),
            ],
          ),
        ),
      ],
    );
    return Wrap(
      spacing: 16,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        entry(counts.shelves, 'shelf', 'shelves'),
        entry(counts.volumes, 'volume', 'volumes'),
        if (counts.shared > 0)
          Tooltip(
            message: 'Volumes on more than one shelf, drawn between them',
            child: entry(
              counts.shared,
              'shared',
              'shared',
              lead: CustomPaint(
                size: const Size(22, 10),
                painter: _LegendBridge(ring: t.fgSubtle, mid: t.fgMuted),
              ),
            ),
          ),
        if (counts.unshelved > 0)
          entry(counts.unshelved, 'unshelved', 'unshelved'),
        if (windowFull)
          Text('of your most recent ${kitThousands(windowSize)}', style: note),
        if (arranging == 'out')
          Semantics(
            liveRegion: true,
            child: Text('Placing by meaning…', style: note),
          ),
        if (arranging == 'ok')
          Tooltip(
            message: 'Shelves about nearer things sit nearer each other',
            child: Text('Placed by meaning', style: note),
          ),
      ],
    );
  }
}

/// The shared entry's glyph (`.rm-leg-bridge`): two rings and a dot between
/// them — a bridge between two shelves.
class _LegendBridge extends CustomPainter {
  final Color ring;
  final Color mid;

  const _LegendBridge({required this.ring, required this.mid});

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = ring
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25;
    canvas.drawCircle(const Offset(4, 5), 3.2, stroke);
    canvas.drawCircle(const Offset(18, 5), 3.2, stroke);
    canvas.drawCircle(const Offset(11, 5), 2.4, Paint()..color = mid);
  }

  @override
  bool shouldRepaint(_LegendBridge old) => old.ring != ring || old.mid != mid;
}

/// An underline field: a leading search glyph at `--fg-subtle`, the
/// placeholder in italic serif, a clear control while it holds text.
class _SearchField extends StatelessWidget {
  final _MapSession session;

  const _SearchField({required this.session});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final text = AppTheme.serif(SerifRole.reading, t, fontSize: 14, color: t.fg);
    return SizedBox(
      height: 34,
      child: Stack(
        children: [
          TextField(
            controller: session.query,
            style: text,
            cursorColor: t.accent,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => session.enter(),
            decoration: InputDecoration(
              isDense: true,
              // An underline field: the app theme's filled input is not this.
              filled: false,
              hintText: 'Find a shelf or volume…',
              hintStyle: text.copyWith(
                fontStyle: FontStyle.italic,
                color: t.fgSubtle,
              ),
              contentPadding: const EdgeInsets.fromLTRB(22, 8, 22, 8),
              enabledBorder: UnderlineInputBorder(
                borderSide: BorderSide(color: t.border, width: 1.5),
              ),
              focusedBorder: UnderlineInputBorder(
                borderSide: BorderSide(color: t.accent, width: 1.5),
              ),
              border: InputBorder.none,
            ),
          ),
          Positioned(
            left: 0,
            top: 10,
            child: IgnorePointer(
              child: KitIcon(Icons.search, size: 14, color: t.fgSubtle),
            ),
          ),
          if (session.query.text.isNotEmpty)
            Positioned(
              right: 0,
              top: 6,
              child: Semantics(
                button: true,
                label: 'Clear the search',
                child: GestureDetector(
                  onTap: session.query.clear,
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: KitIcon(Icons.close, size: 14, color: t.fgSubtle),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ----- Inspector -----------------------------------------------------------

class _Inspector extends StatelessWidget {
  final _MapSession session;
  final ValueChanged<MapNode> onOpen;

  const _Inspector({required this.session, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final compact = _compact(context);
    final rel = relationsOf(session.graph, session.selected);
    final box = BoxDecoration(
      color: t.surface,
      border: Border.all(color: t.border),
      borderRadius: AppRadius.mdR,
    );
    if (rel == null) {
      return Container(
        margin: const EdgeInsets.only(top: 2, bottom: 12),
        padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 16),
        constraints: BoxConstraints(minHeight: compact ? 54 : 72),
        decoration: box,
        child: Row(
          children: [
            Text('INSPECTOR', style: _caps(t)),
            const SizedBox(width: 13),
            // One sentence naming the gesture this pointer has
            // (`.rm-help-hover` / `.rm-help-touch`, [KitMapGesture]'s rule).
            // A phone wraps it at 13.
            Flexible(
              child: KitMapGesture(
                builder: (hover) => Text(
                  hover
                      ? 'Hover a shelf to see what is on it; select it to '
                            'keep it.'
                      : 'Tap a shelf to see what is on it.',
                  key: const Key('relmap-help'),
                  maxLines: compact ? 2 : 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.serif(
                    SerifRole.aside,
                    t,
                    fontSize: compact ? 13 : 14,
                    fontStyle: FontStyle.italic,
                    color: t.fgMuted,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    final node = rel.node;
    final ident = Row(
      mainAxisSize: compact ? MainAxisSize.max : MainAxisSize.min,
      children: [
        _NodeMark(node, size: KitCoverLeadSize.row, dot: 14),
        const SizedBox(width: 11),
        Flexible(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(node.isShelf ? 'SHELF' : 'VOLUME', style: _caps(t)),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: compact ? double.infinity : 320,
                ),
                child: Text(
                  node.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.serif(
                    SerifRole.title,
                    t,
                    fontSize: 17,
                    height: 1.25,
                    color: t.fg,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
    // On a phone the chips run through the card's padding to its border and
    // start inset by the same (§1.4, [KitBleed]; web `.rm-insp-scroll`'s
    // `--x-in: 12px`); beside the identity they stop at its column.
    Widget chips(EdgeInsets? inset) => KitScrollView.secondary(
      reason:
          'the relation chips: a shelf can hold two hundred volumes '
          '(kit §1.4) — they scroll sideways rather than wrap',
      axis: Axis.horizontal,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          inset?.left ?? 0,
          10,
          inset?.right ?? 0,
          10,
        ),
        child: IntrinsicHeight(
          child: Row(
            children: [
              for (var i = 0; i < rel.sections.length; i++) ...[
                if (i > 0) ...[
                  const SizedBox(width: 13),
                  Container(width: 1, color: t.rule),
                  const SizedBox(width: 13),
                ],
                _section(t, rel.sections[i]),
              ],
            ],
          ),
        ),
      ),
    );
    final acts = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        KitButton.secondary(
          node.isShelf ? 'Open shelf' : 'Open in reader',
          onPressed: () => onOpen(node),
        ),
        const SizedBox(width: 8),
        _SmallIconButton(
          Icons.close,
          tooltip: 'Clear selection',
          onTap: session.clearSelection,
        ),
      ],
    );

    if (compact) {
      // Identity and action on the first line, the relations on a second
      // line of their own that scrolls sideways.
      // The host stands outside the card's padding, which the chips run
      // through: a touch there reaches them.
      return Container(
        margin: const EdgeInsets.only(top: 2, bottom: 12),
        decoration: box,
        child: KitBleedHost(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: ident),
                    const SizedBox(width: 10),
                    acts,
                  ],
                ),
                const SizedBox(height: 8),
                Container(height: 1, color: t.rule),
                KitBleedScope(
                  left: 12,
                  right: 12,
                  child: KitBleed(builder: (_, inset) => chips(inset)),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return Container(
      margin: const EdgeInsets.only(top: 2, bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      constraints: const BoxConstraints(minHeight: 72),
      decoration: box,
      child: IntrinsicHeight(
        child: Row(
          children: [
            ident,
            const SizedBox(width: 13),
            Container(width: 1, color: t.rule),
            const SizedBox(width: 13),
            Expanded(
              child: Align(alignment: Alignment.centerLeft, child: chips(null)),
            ),
            const SizedBox(width: 13),
            acts,
          ],
        ),
      ),
    );
  }

  Widget _section(Tokens t, MapSection s) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text('${s.label.toUpperCase()} · ${s.nodes.length}', style: _caps(t)),
      const SizedBox(width: 8),
      if (s.nodes.isEmpty)
        Text(
          'none',
          style: AppTheme.serif(
            SerifRole.aside,
            t,
            fontSize: 13,
            fontStyle: FontStyle.italic,
            color: t.fgMuted,
          ),
        )
      else
        for (var i = 0; i < s.nodes.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          _RelationChip(
            s.nodes[i],
            onTap: () => session.selectAndCentre(s.nodes[i].key),
          ),
        ],
    ],
  );
}

/// The gesture the shelf map names (kit §24): rebuilds [builder] with
/// whether this pointer HOVERS the map — a mouse is connected and the window
/// is wider than a phone (web's `(hover: hover) and (min-width: 700px)`, at
/// this client's one breakpoint). Everywhere else it taps. The inspector's
/// hint and the shelf map's standfirst both read it, so the two never name
/// different gestures.
class KitMapGesture extends StatefulWidget {
  final Widget Function(bool hover) builder;

  const KitMapGesture({super.key, required this.builder});

  @override
  State<KitMapGesture> createState() => _KitMapGestureState();
}

class _KitMapGestureState extends State<KitMapGesture> {
  final _tracker = RendererBinding.instance.mouseTracker;

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _tracker.addListener(_changed);
  }

  @override
  void dispose() {
    _tracker.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(_tracker.mouseIsConnected && !_compact(context));
}

class _RelationChip extends StatefulWidget {
  final MapNode node;
  final VoidCallback onTap;

  const _RelationChip(this.node, {required this.onTap});

  @override
  State<_RelationChip> createState() => _RelationChipState();
}

class _RelationChipState extends State<_RelationChip> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(7, 5, 11, 5),
          decoration: BoxDecoration(
            color: t.surfaceSunken,
            border: Border.all(color: _hover ? t.borderStrong : t.border),
            borderRadius: AppRadius.pillR(64),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _NodeMark(widget.node, size: KitCoverLeadSize.line),
              const SizedBox(width: 7),
              Text(
                widget.node.label,
                style: TextStyle(
                  fontFamily: AppTheme.fontSans,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: t.fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// `.rm-iconbtn` — 32×32, `--r-sm`, `--hover` behind it on hover.
class _SmallIconButton extends StatefulWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final double size;

  const _SmallIconButton(
    this.icon, {
    required this.tooltip,
    required this.onTap,
  }) : size = 15;

  const _SmallIconButton.zoom(
    this.icon, {
    required this.tooltip,
    required this.onTap,
  }) : size = 16;

  @override
  State<_SmallIconButton> createState() => _SmallIconButtonState();
}

class _SmallIconButtonState extends State<_SmallIconButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Tooltip(
      message: widget.tooltip,
      child: Semantics(
        button: true,
        label: widget.tooltip,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            child: Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: _hover ? t.hover : const Color(0x00000000),
                borderRadius: AppRadius.smR,
              ),
              child: KitIcon(
                widget.icon,
                size: widget.size,
                color: _hover ? t.fg : t.fgMuted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ----- Canvas --------------------------------------------------------------

/// The view: content coordinates × [z], then translated by ([x], [y]).
@immutable
class _View {
  final double z;
  final double x;
  final double y;

  const _View(this.z, this.x, this.y);

  _View lerp(_View b, double t) =>
      _View(z + (b.z - z) * t, x + (b.x - x) * t, y + (b.y - y) * t);

  Offset toScreen(double cx, double cy) => Offset(x + cx * z, y + cy * z);
}

/// What is lit (web `litState`): the selection's connected path; else, with
/// a search, its matches; else the hovered node's path (a preview); else
/// nothing. [matches] is the search's, empty without one.
@immutable
class _Lit {
  final Set<String> lit;
  final bool focus;
  final String? selected;
  final Set<String> matches;

  const _Lit(this.lit, this.focus, this.selected, this.matches);

  static const none = _Lit(<String>{}, false, null, <String>{});

  factory _Lit.of(_MapSession s) {
    final g = s.graph;
    final any = s.anyQuery;
    final matches = any ? searchMatches(g, s.query.text) : const <String>{};
    final sel = s.selected;
    if (sel != null) {
      return _Lit(connectedPath(g, sel).nodes, true, sel, matches);
    }
    if (any) return _Lit(matches, true, null, matches);
    final h = s.hover;
    if (h != null) return _Lit(connectedPath(g, h).nodes, true, null, matches);
    return _Lit(const <String>{}, false, null, matches);
  }

  /// A disc's or dot's state (kit §24 *States*).
  _Mark of(String key) {
    if (selected == key) return _Mark.selected;
    if (focus && lit.contains(key)) {
      return matches.contains(key) && selected == null
          ? _Mark.match
          : _Mark.lit;
    }
    if (focus) return _Mark.off;
    return _Mark.idle;
  }

  @override
  bool operator ==(Object other) =>
      other is _Lit &&
      other.focus == focus &&
      other.selected == selected &&
      setEquals(other.lit, lit) &&
      setEquals(other.matches, matches);

  @override
  int get hashCode => Object.hash(focus, selected, lit.length, matches.length);
}

enum _Mark { idle, lit, selected, match, off }

class _Canvas extends StatefulWidget {
  final _MapSession session;
  final bool fullscreen;
  final VoidCallback onToggleFullScreen;

  const _Canvas({
    required this.session,
    required this.fullscreen,
    required this.onToggleFullScreen,
  });

  @override
  State<_Canvas> createState() => _CanvasState();
}

class _CanvasState extends State<_Canvas> with TickerProviderStateMixin {
  final ValueNotifier<_View> _view = ValueNotifier(const _View(1, 0, 0));
  Size _box = Size.zero;

  // The field drawn, for the packing and the room it was placed in.
  ShelfField? _field;
  PackedField? _fieldPacked;
  ({double w, double h})? _fieldRoom;
  String _fitKey = '';

  // A new arrangement (the meaning arriving) re-fits, or keeps the selected
  // shelf centred, over the drift.
  Map<String, (double, double)>? _drawnMeaning;
  bool _meaningSeen = false;
  int _arrangement = 0;
  int _fittedN = 0;

  // Drift (kit §24, 5.108.0): from the field as it was drawn to the new one,
  // and the view with it.
  late final AnimationController _drift = AnimationController(
    vsync: this,
    duration: _driftDur,
  )..addListener(_onDrift);
  ShelfField? _from;
  _View? _viewFrom;
  _View? _viewTo;

  // Fill, stroke and opacity move over 350ms from the last lit state.
  late final AnimationController _fade = AnimationController(
    vsync: this,
    duration: _stateDur,
    value: 1,
  );
  _Lit _lit = _Lit.none;
  _Lit _litFrom = _Lit.none;

  // The gesture under way moved past the slop: its tap is a pan, never a
  // selection (web `moved`).
  Offset? _down;
  bool _moved = false;
  final Set<int> _pointers = {};
  _View? _v0;
  Offset? _f0;

  _MapSession get _s => widget.session;

  @override
  void initState() {
    super.initState();
    _s._canvases.add(this);
    _lit = _litFrom = _Lit.of(_s);
  }

  @override
  void didUpdateWidget(_Canvas old) {
    super.didUpdateWidget(old);
    final next = _Lit.of(_s);
    if (next != _lit) {
      _litFrom = _lit;
      _lit = next;
      if (_reduced) {
        _fade.value = 1;
      } else {
        _fade.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _s._canvases.remove(this);
    _drift.dispose();
    _fade.dispose();
    _view.dispose();
    super.dispose();
  }

  bool get _reduced => MediaQuery.disableAnimationsOf(context);

  double get _driftT => AppMotion.easeOut.transform(_drift.value);

  bool get _settling => _from != null && _drift.isAnimating;

  void _onDrift() {
    final a = _viewFrom, b = _viewTo;
    if (a != null && b != null) _view.value = a.lerp(b, _driftT);
    if (_drift.isCompleted) {
      _from = null;
      _viewFrom = _viewTo = null;
      if (mounted) setState(() {});
    }
  }

  /// The field as it stands this frame: the drift's blend, or the field.
  ShelfField get _shown {
    final f = _field!;
    final from = _from;
    if (from == null || !_drift.isAnimating) return f;
    return _lerpField(from, f, _driftT);
  }

  void _setView(_View v) {
    _viewFrom = _viewTo = null; // a reader's gesture ends the drift's view
    _view.value = v;
  }

  double _fitZoom() {
    final f = _field!;
    return _clampZ(
      math.min(
        1,
        math.min(_box.width / f.width, (_box.height - _ctrlClear) / f.height),
      ),
    );
  }

  _View _fitView() {
    final f = _field!;
    final z = _fitZoom();
    final band = _box.height - _ctrlClear;
    return _View(
      z,
      (_box.width - f.width * z) / 2,
      _ctrlClear + (band - f.height * z) / 2,
    );
  }

  void fit() {
    if (_field == null) return;
    _setView(_fitView());
  }

  FieldPos? _posOf(String key) => _field?.pos[key];

  /// A shelf fills [_focusShare] of the shorter side, at most [_focusMax]; a
  /// volume is shown at no less than 100%.
  double _focusZoom(String key) {
    final p = _posOf(key);
    if (p == null) return 1;
    if (_s.graph.nodes[key]?.kind == 'volume') {
      return math.max(_view.value.z, 1);
    }
    return _clampZ(
      math.min(
        _focusMax,
        (math.min(_box.width, _box.height) * _focusShare) / p.r,
      ),
    );
  }

  _View? _centreView(String key, double z) {
    final p = _posOf(key);
    if (p == null) return null;
    return _View(z, _box.width / 2 - p.x * z, _box.height / 2 - p.y * z);
  }

  /// Enter, an inspector chip (keeping a closer zoom), or *Go to a shelf*.
  void focusOn(String key, {bool keepZoom = true}) {
    if (_field == null || _box.isEmpty) return;
    final z = keepZoom
        ? math.max(_view.value.z, _focusZoom(key))
        : _focusZoom(key);
    final v = _centreView(key, z);
    if (v != null) _setView(v);
  }

  void _zoomAt(double nz, Offset at) {
    final v = _view.value;
    final z = _clampZ(nz);
    _setView(
      _View(
        z,
        at.dx - ((at.dx - v.x) / v.z) * z,
        at.dy - ((at.dy - v.y) / v.z) * z,
      ),
    );
  }

  void _zoomBy(double factor) =>
      _zoomAt(_view.value.z * factor, Offset(_box.width / 2, _box.height / 2));

  // Opens fitted, and re-fits when the field's natural size (or the box)
  // changes — never when only the zoom did, so it never fights the reader.
  void _applyFit() {
    if (!mounted || _field == null) return;
    final rearranged = _arrangement != _fittedN;
    _fittedN = _arrangement;
    final sel = _s.selected;
    final kept =
        rearranged && sel != null && _s.graph.nodes[sel]?.isShelf == true
        ? sel
        : null;
    final f = _s.pendingFocus ?? kept;
    _View target;
    if (f != null && _posOf(f) != null) {
      _s.pendingFocus = null;
      target = _centreView(f, math.max(_fitZoom(), _focusZoom(f)))!;
    } else {
      target = _fitView();
    }
    if (rearranged && _settling) {
      _viewFrom = _view.value;
      _viewTo = target;
    } else {
      _setView(target);
    }
  }

  // Lays the field out for this box: the packing is the session's, the
  // spread this canvas's (kit §24 *Spread*).
  void _place(Size box) {
    final room = box.width > 0
        ? (w: box.width, h: math.max(0.0, box.height - _ctrlClear))
        : null;
    final packed = _s.packed;
    if (_field != null &&
        identical(packed, _fieldPacked) &&
        room == _fieldRoom) {
      return;
    }
    final next = placeField(packed, room);
    final meaningMoved = _meaningSeen && !identical(_s.meaning, _drawnMeaning);
    if (meaningMoved) _arrangement++;
    if (meaningMoved && _field != null && !_reduced) {
      _from = _shown;
      _field = next;
      _drift.forward(from: 0);
    } else {
      _field = next;
    }
    _drawnMeaning = _s.meaning;
    _meaningSeen = true;
    _fieldPacked = packed;
    _fieldRoom = room;
  }

  // Every wheel zooms toward the pointer, and only a drag pans (kit §24
  // *View*; Xavier 2026-12-10: "the scroll should be zoomed while you just
  // pan by dragging"). ⌘/Ctrl + wheel reads its delta at five times the
  // rate; a sideways scroll does nothing. The signal is claimed here, so the
  // page behind never scrolls under the map.
  void _onSignal(PointerSignalEvent e) {
    if (e is PointerScrollEvent) {
      GestureBinding.instance.pointerSignalResolver.register(e, (ev) {
        final s = ev as PointerScrollEvent;
        final kb = HardwareKeyboard.instance;
        final rate = kb.isControlPressed || kb.isMetaPressed
            ? _pinchRate
            : _wheelRate;
        final factor = math.max(
          1 / 1.2,
          math.min(1.2, math.exp(-s.scrollDelta.dy * rate)),
        );
        if (factor != 1) _zoomAt(_view.value.z * factor, s.localPosition);
      });
    } else if (e is PointerScaleEvent) {
      GestureBinding.instance.pointerSignalResolver.register(e, (ev) {
        final s = ev as PointerScaleEvent;
        _zoomAt(_view.value.z * s.scale, s.localPosition);
      });
    }
  }

  // One pointer pans, two pinch, and a trackpad's two-finger scroll zooms
  // toward the pointer (the recognizer turns it into a scale at the wheel's
  // rate). The content point under the gesture's start stays under it.
  void _onScaleStart(ScaleStartDetails d) {
    _v0 = _view.value;
    _f0 = d.localFocalPoint;
    _s.panning = true;
    _s.setHover(null);
  }

  void _onScaleUpdate(ScaleUpdateDetails d) {
    final v0 = _v0, f0 = _f0;
    if (v0 == null || f0 == null) return;
    final z = _clampZ(v0.z * d.scale);
    final cx = (f0.dx - v0.x) / v0.z, cy = (f0.dy - v0.y) / v0.z;
    final m = d.localFocalPoint;
    _setView(_View(z, m.dx - cx * z, m.dy - cy * z));
  }

  void _onScaleEnd(ScaleEndDetails d) {
    _v0 = _f0 = null;
    _s.panning = false;
  }

  /// The node under a point of the canvas: a dot (its 4px and a ring 4px
  /// round it), else the deepest disc.
  String? _hitField(Offset p) {
    final f = _field;
    if (f == null) return null;
    final v = _view.value;
    final qx = (p.dx - v.x) / v.z, qy = (p.dy - v.y) / v.z;
    const hit = dotR + 4;
    final dots = f.dots.entries.toList();
    for (var i = dots.length - 1; i >= 0; i--) {
      final d = dots[i].value;
      if ((qx - d.x) * (qx - d.x) + (qy - d.y) * (qy - d.y) <= hit * hit) {
        return dots[i].key;
      }
    }
    final discs = _byDepth(f.discs);
    for (var i = discs.length - 1; i >= 0; i--) {
      final d = discs[i].value;
      if ((qx - d.x) * (qx - d.x) + (qy - d.y) * (qy - d.y) <= d.r * d.r) {
        return discs[i].key;
      }
    }
    return null;
  }

  void _hoverAt(Offset p) {
    if (_s.labelHover != null || _s.panning) return;
    _s.setHover(_hitField(p));
  }

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final compact = _compact(context);
    return Stack(
      children: [
        Positioned.fill(
          child: Container(
            decoration: BoxDecoration(
              color: t.surfaceSunken,
              border: Border.all(color: t.border),
              borderRadius: AppRadius.lgR,
            ),
            child: ClipRRect(
              borderRadius: AppRadius.lgR,
              child: LayoutBuilder(
                builder: (context, c) {
                  _box = Size(c.maxWidth, c.maxHeight);
                  _place(_box);
                  final f = _field!;
                  final key =
                      '${f.width}x${f.height}@${c.maxWidth}x${c.maxHeight}'
                      '#$_arrangement';
                  if (key != _fitKey) {
                    _fitKey = key;
                    WidgetsBinding.instance.addPostFrameCallback(
                      (_) => _applyFit(),
                    );
                  }
                  // Inside the page's scroll view a vertical drag would go
                  // to the page, whose drag wins at the touch slop before
                  // the map's pan does at twice it (web: `touch-action:
                  // none`). Here the slop is web's 4px drag rule: the map
                  // pans past 8 and wins, and a tap that moved past 4 is no
                  // tap.
                  return MediaQuery(
                    data: MediaQuery.of(context).copyWith(
                      gestureSettings: const DeviceGestureSettings(
                        touchSlop: _dragSlop,
                      ),
                    ),
                    // A drag here pans the map; it never turns the page (§40).
                    child: KitSwipeShield(
                    child: Listener(
                      onPointerDown: (e) {
                        _pointers.add(e.pointer);
                        if (_pointers.length == 1) {
                          _down = e.position;
                          _moved = false;
                        } else {
                          _moved = true; // a pinch is never a tap
                        }
                      },
                      onPointerMove: (e) {
                        final d = _down;
                        if (d != null &&
                            (e.position - d).distance > _dragSlop) {
                          _moved = true;
                        }
                      },
                      onPointerUp: (e) => _pointers.remove(e.pointer),
                      onPointerCancel: (e) => _pointers.remove(e.pointer),
                      onPointerSignal: _onSignal,
                      child: MouseRegion(
                        cursor: SystemMouseCursors.grab,
                        onHover: (e) => _hoverAt(e.localPosition),
                        onExit: (_) {
                          if (_s.labelHover == null) _s.setHover(null);
                        },
                        child: GestureDetector(
                          key: const Key('relmap-canvas'),
                          behavior: HitTestBehavior.opaque,
                          trackpadScrollCausesScale: true,
                          trackpadScrollToScaleFactor: const Offset(
                            0,
                            _wheelRate,
                          ),
                          // Activating a disc or dot selects it (again:
                          // clears); the empty canvas clears.
                          onTapUp: (d) {
                            if (_moved) return;
                            final k = _hitField(d.localPosition);
                            if (k != null) {
                              _s.toggle(k);
                            } else {
                              _s.clearSelection();
                            }
                          },
                          onScaleStart: _onScaleStart,
                          onScaleUpdate: _onScaleUpdate,
                          onScaleEnd: _onScaleEnd,
                          child: AnimatedBuilder(
                            animation: Listenable.merge([_view, _drift, _fade]),
                            builder: (context, _) => _scene(t),
                          ),
                        ),
                      ),
                    ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
        // The view controls: pinned to the canvas frame, never panned with
        // it.
        Positioned(
          top: 14,
          left: 14,
          child: Row(
            children: [
              _FullScreenToggle(
                on: widget.fullscreen,
                size: compact ? 44 : 40,
                onTap: widget.onToggleFullScreen,
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: t.surface,
                  border: Border.all(color: t.border),
                  borderRadius: AppRadius.mdR,
                  boxShadow: AppShadows.s1,
                ),
                child: Row(
                  children: [
                    _SmallIconButton.zoom(
                      Icons.remove,
                      tooltip: 'Zoom out',
                      onTap: () => _zoomBy(1 / 1.2),
                    ),
                    const SizedBox(width: 2),
                    _ZoomPercent(view: _view, onTap: fit),
                    const SizedBox(width: 2),
                    _SmallIconButton.zoom(
                      Icons.add,
                      tooltip: 'Zoom in',
                      onTap: () => _zoomBy(1.2),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // The field, its labels and the hover card, for this frame's view.
  Widget _scene(Tokens t) {
    final s = _s;
    final g = s.graph;
    final f = _shown;
    final v = _view.value;
    final lit = _lit;
    final fade = _reduced ? 1.0 : AppMotion.easeOut.transform(_fade.value);

    // Labels: which show at this zoom, the selected, hovered and matched
    // shelves always among them (kit §24 *Labels*).
    final force = <String>[
      if (s.selected != null && g.nodes[s.selected]?.isShelf == true)
        s.selected!,
      if (s.hover != null && g.nodes[s.hover]?.isShelf == true) s.hover!,
      if (s.anyQuery)
        for (final k in lit.matches)
          if (g.nodes[k]?.isShelf == true) k,
    ];
    final scale = _box.width > 0 && _box.width < _phoneW ? _phoneLabel : 1.0;
    final labels = placeLabels(
      g,
      f.discs,
      v.z,
      force: force,
      lit: s.selected != null ? lit.lit : null,
      scale: scale,
    );
    _Label label(PlacedLabel l) {
      final key = l.key;
      final _LabelState state;
      if (s.selected == key) {
        state = _LabelState.selected;
      } else if (s.hover == key && s.selected == null) {
        state = _LabelState.hover;
      } else if (lit.focus && lit.lit.contains(key)) {
        state = s.anyQuery && s.selected == null && lit.matches.contains(key)
            ? _LabelState.match
            : _LabelState.idle;
      } else if (lit.focus) {
        state = _LabelState.off;
      } else {
        state = _LabelState.idle;
      }
      return _Label(
        node: g.nodes[key]!,
        state: state,
        small: scale != 1,
        onTap: () {
          if (!_moved) s.toggle(key);
        },
        onHover: (on) {
          s.labelHover = on ? key : null;
          s.setHover(on ? key : null);
        },
      );
    }

    final hover = s.hover;
    final hp = hover == null ? null : f.pos[hover];
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: CustomPaint(
            key: const Key('relmap-field'),
            painter: _FieldPainter(
              graph: g,
              field: f,
              view: v,
              lit: lit,
              litFrom: _litFrom,
              fade: fade,
              settling: _settling,
              tokens: t,
            ),
          ),
        ),
        for (final l in labels)
          Positioned(
            key: ValueKey('relmap-label-${l.key}'),
            left: v.x + l.x,
            top: v.y + l.y,
            child: FractionalTranslation(
              translation: const Offset(-0.5, -0.5),
              child: label(l),
            ),
          ),
        if (hover != null && hp != null && g.nodes[hover] != null)
          Positioned.fill(
            child: IgnorePointer(
              child: CustomSingleChildLayout(
                delegate: _CardPlace(
                  anchor: v.toScreen(hp.x, hp.y),
                  r: hp.r * v.z,
                ),
                child: _HoverCard(graph: g, nodeKey: hover),
              ),
            ),
          ),
      ],
    );
  }
}

/// Discs in drawing order: shallower first, so a sub-shelf sits on its
/// parent (web sorts `Object.entries(discs)` by depth, stably).
List<MapEntry<String, FieldDisc>> _byDepth(Map<String, FieldDisc> discs) {
  final list = discs.entries.toList();
  final index = {for (var i = 0; i < list.length; i++) list[i].key: i};
  list.sort((a, b) {
    final c = a.value.depth - b.value.depth;
    return c != 0 ? c : index[a.key]! - index[b.key]!;
  });
  return list;
}

/// The drift's blend of two fields: every disc and dot moved [t] of the way;
/// one only in [b] is at its new place.
ShelfField _lerpField(ShelfField a, ShelfField b, double t) {
  double l(double p, double q) => p + (q - p) * t;
  final discs = <String, FieldDisc>{
    for (final e in b.discs.entries)
      e.key: switch (a.discs[e.key]) {
        final o? => (
          x: l(o.x, e.value.x),
          y: l(o.y, e.value.y),
          r: l(o.r, e.value.r),
          depth: e.value.depth,
        ),
        null => e.value,
      },
  };
  final dots = <String, FieldDot>{
    for (final e in b.dots.entries)
      e.key: switch (a.dots[e.key]) {
        final o? => (
          x: l(o.x, e.value.x),
          y: l(o.y, e.value.y),
          home: e.value.home,
        ),
        null => e.value,
      },
  };
  return ShelfField(
    width: l(a.width, b.width),
    height: l(a.height, b.height),
    discs: discs,
    dots: dots,
    bridges: b.bridges,
    strands: b.strands,
    threads: b.threads,
    pos: {
      for (final e in discs.entries)
        e.key: (x: e.value.x, y: e.value.y, r: e.value.r),
      for (final e in dots.entries)
        e.key: (x: e.value.x, y: e.value.y, r: dotR),
    },
    kx: b.kx,
    ky: b.ky,
  );
}

/// The hover card's place: to the right of its node, or its left where the
/// right has no room; its top level with the node's, kept inside the canvas.
class _CardPlace extends SingleChildLayoutDelegate {
  final Offset anchor;
  final double r;

  const _CardPlace({required this.anchor, required this.r});

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints c) =>
      BoxConstraints.tightFor(width: _cardW);

  @override
  Offset getPositionForChild(Size size, Size child) {
    final right = anchor.dx + r + 14;
    final left = right + _cardW > size.width - 8
        ? math.max(8.0, anchor.dx - r - 14 - _cardW)
        : right;
    final top = math.max(
      8.0,
      math.min(anchor.dy - r, size.height - child.height - 8),
    );
    return Offset(left, top);
  }

  @override
  bool shouldRelayout(_CardPlace old) => old.anchor != anchor || old.r != r;
}

class _FullScreenToggle extends StatelessWidget {
  final bool on;
  final double size;
  final VoidCallback onTap;

  const _FullScreenToggle({
    required this.on,
    required this.size,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final label = on ? 'Leave full screen' : 'Full screen';
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        label: label,
        child: GestureDetector(
          key: const Key('relmap-fullscreen'),
          onTap: onTap,
          child: Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: t.surface,
              border: Border.all(color: t.border),
              borderRadius: AppRadius.mdR,
              boxShadow: AppShadows.s1,
            ),
            child: KitIcon(
              on ? Icons.close_fullscreen : Icons.open_in_full,
              size: 17,
              color: t.fgMuted,
            ),
          ),
        ),
      ),
    );
  }
}

/// The zoom as `{n}%`; activating it re-fits.
class _ZoomPercent extends StatelessWidget {
  final ValueListenable<_View> view;
  final VoidCallback onTap;

  const _ZoomPercent({required this.view, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Tooltip(
      message: 'Fit the map',
      child: Semantics(
        button: true,
        label: 'Fit the map',
        child: GestureDetector(
          key: const Key('relmap-zoom'),
          onTap: onTap,
          child: Container(
            height: 32,
            constraints: const BoxConstraints(minWidth: 50),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            alignment: Alignment.center,
            child: ValueListenableBuilder<_View>(
              valueListenable: view,
              builder: (context, v, _) => Text(
                '${(v.z * 100).round()}%',
                style: AppTheme.mono(
                  fontSize: 11.5,
                  color: t.fgMuted,
                ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ----- The field -----------------------------------------------------------

/// One mark's paint for a state: its fill, its ring and its opacity.
class _Paint {
  final Color fill;
  final Color stroke;
  final double width;
  final double opacity;

  /// A dot's ring is drawn under its fill (`paint-order: stroke`).
  final bool under;

  const _Paint(
    this.fill,
    this.stroke,
    this.width,
    this.opacity, {
    this.under = false,
  });

  _Paint lerp(_Paint b, double t) => t >= 1
      ? b
      : _Paint(
          Color.lerp(fill, b.fill, t)!,
          Color.lerp(stroke, b.stroke, t)!,
          width + (b.width - width) * t,
          opacity + (b.opacity - opacity) * t,
          under: t < 0.5 ? under : b.under,
        );
}

/// The field (kit §24 *Field*): discs, then threads, strands and dots, in
/// content coordinates under [view]. Hairlines keep their width at any zoom;
/// discs and dots scale with the field. Each mark's state is kit §24's table,
/// blended from [litFrom] to [lit] by [fade] (350ms).
class _FieldPainter extends CustomPainter {
  final MapGraph graph;
  final ShelfField field;
  final _View view;
  final _Lit lit;
  final _Lit litFrom;
  final double fade;
  final bool settling;
  final Tokens tokens;

  const _FieldPainter({
    required this.graph,
    required this.field,
    required this.view,
    required this.lit,
    required this.litFrom,
    required this.fade,
    required this.settling,
    required this.tokens,
  });

  Color _colour(String? key) {
    final n = key == null ? null : graph.nodes[key];
    return n != null && n.isShelf ? _nodeColor(tokens, n) : tokens.fgMuted;
  }

  _Paint _disc(Color c, _Mark m) => switch (m) {
    _Mark.idle => _Paint(
      c.withValues(alpha: 0.07),
      c.withValues(alpha: 0.45),
      1.25,
      1,
    ),
    _Mark.lit => _Paint(
      c.withValues(alpha: 0.11),
      c.withValues(alpha: 0.8),
      1.5,
      1,
    ),
    _Mark.selected => _Paint(c.withValues(alpha: 0.14), c, 2.5, 1),
    _Mark.match => _Paint(
      tokens.highlight.withValues(alpha: 0.7),
      tokens.borderStrong,
      2,
      1,
    ),
    _Mark.off => _Paint(
      c.withValues(alpha: 0.07),
      c.withValues(alpha: 0.45),
      1.25,
      0.28,
    ),
  };

  _Paint _dot(Color c, bool bridge, _Mark m) {
    const clear = Color(
      0x00000000,
    ); // literal-ok: no ring — transparent, as the reference's `stroke: transparent`
    final ground = bridge ? tokens.surface : c;
    final ring = bridge ? tokens.fgMuted : clear;
    final ringW = bridge ? 1.5 : 0.0;
    return switch (m) {
      _Mark.idle => _Paint(ground.withValues(alpha: 0.85), ring, ringW, 1),
      _Mark.lit => _Paint(ground, ring, ringW, 1),
      _Mark.selected => _Paint(
        ground,
        c.withValues(alpha: 0.35),
        7,
        1,
        under: true,
      ),
      _Mark.match => _Paint(ground, tokens.borderStrong, 2.5, 1),
      _Mark.off => _Paint(ground.withValues(alpha: 0.85), ring, ringW, 0.2),
    };
  }

  // A strand's or thread's alpha for its lit state.
  double _line(bool on, bool focus, double idle, double litA, double offA) =>
      on ? litA : (focus ? offA : idle);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(view.x, view.y);
    canvas.scale(view.z);
    final z = view.z;
    final fill = Paint()..style = PaintingStyle.fill;
    final ring = Paint()..style = PaintingStyle.stroke;

    for (final e in _byDepth(field.discs)) {
      final d = e.value;
      final c = _colour(e.key);
      final p = _disc(c, litFrom.of(e.key)).lerp(_disc(c, lit.of(e.key)), fade);
      fill.color = p.fill.withValues(alpha: p.fill.a * p.opacity);
      canvas.drawCircle(Offset(d.x, d.y), d.r, fill);
      ring
        ..color = p.stroke.withValues(alpha: p.stroke.a * p.opacity)
        ..strokeWidth = p.width / z;
      canvas.drawCircle(Offset(d.x, d.y), d.r, ring);
    }

    // Strands and threads stand aside while the field drifts, and come back
    // once it has settled.
    if (!settling) {
      final bridges = {for (final b in field.bridges) b.key: b};
      for (final th in field.threads) {
        bool on(_Lit l) =>
            l.focus &&
            l.lit.contains(th.shelf) &&
            bridges[th.bridge]!.volumes.any(l.lit.contains);
        double a(_Lit l) => _line(on(l), l.focus, 0.45, 0.95, 0.08);
        double w(_Lit l) => on(l) ? 2 : 1.25;
        final alpha = a(litFrom) + (a(lit) - a(litFrom)) * fade;
        final width = w(litFrom) + (w(lit) - w(litFrom)) * fade;
        ring
          ..color = _colour(th.shelf).withValues(alpha: alpha)
          ..strokeWidth = width / z;
        _dashed(canvas, Offset(th.x1, th.y1), Offset(th.x2, th.y2), ring, z);
      }
      for (final st in field.strands) {
        final a = field.dots[st.a]!, b = field.dots[st.b]!;
        bool on(_Lit l) =>
            l.focus && l.lit.contains(st.a) && l.lit.contains(st.b);
        double al(_Lit l) => _line(on(l), l.focus, 0.22, 0.6, 0.06);
        ring
          ..color = _colour(
            a.home,
          ).withValues(alpha: al(litFrom) + (al(lit) - al(litFrom)) * fade)
          ..strokeWidth = 1 / z;
        canvas.drawLine(Offset(a.x, a.y), Offset(b.x, b.y), ring);
      }
    }

    for (final e in field.dots.entries) {
      final d = e.value;
      final c = _colour(d.home);
      final bridge = d.home == null;
      final p = _dot(
        c,
        bridge,
        litFrom.of(e.key),
      ).lerp(_dot(c, bridge, lit.of(e.key)), fade);
      final at = Offset(d.x, d.y);
      ring
        ..color = p.stroke.withValues(alpha: p.stroke.a * p.opacity)
        ..strokeWidth = p.width;
      if (p.under && p.width > 0) canvas.drawCircle(at, dotR, ring);
      fill.color = p.fill.withValues(alpha: p.fill.a * p.opacity);
      canvas.drawCircle(at, dotR, fill);
      if (!p.under && p.width > 0) canvas.drawCircle(at, dotR, ring);
    }
    canvas.restore();
  }

  // A `2 3` dash in screen pixels, along a line in content coordinates.
  static void _dashed(Canvas canvas, Offset a, Offset b, Paint p, double z) {
    final dx = b.dx - a.dx, dy = b.dy - a.dy;
    final len = math.sqrt(dx * dx + dy * dy);
    if (len <= 0) return;
    final ux = dx / len, uy = dy / len;
    final on = 2 / z, period = 5 / z;
    for (var s = 0.0; s < len; s += period) {
      final e = math.min(len, s + on);
      canvas.drawLine(
        Offset(a.dx + ux * s, a.dy + uy * s),
        Offset(a.dx + ux * e, a.dy + uy * e),
        p,
      );
    }
  }

  @override
  bool shouldRepaint(_FieldPainter old) =>
      !identical(old.field, field) ||
      old.view != view ||
      old.lit != lit ||
      old.litFrom != litFrom ||
      old.fade != fade ||
      old.settling != settling ||
      old.tokens != tokens ||
      !identical(old.graph, graph);
}

// ----- Labels --------------------------------------------------------------

enum _LabelState { idle, hover, selected, match, off }

/// A shelf's label (kit §24 *Labels*, `.rm-chip.rm-shelf`): its dot, its
/// title — one line, never truncated — and its count, in screen space at a
/// fixed size; [small] is a phone's 0.85.
class _Label extends StatelessWidget {
  final MapNode node;
  final _LabelState state;
  final bool small;
  final VoidCallback onTap;
  final ValueChanged<bool> onHover;

  const _Label({
    required this.node,
    required this.state,
    required this.small,
    required this.onTap,
    required this.onHover,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final colour = _nodeColor(t, node);
    final selected = state == _LabelState.selected;
    final off = state == _LabelState.off;
    final Color fill;
    final Color edge;
    switch (state) {
      case _LabelState.selected:
        fill = Color.alphaBlend(colour.withValues(alpha: 0.14), t.surface);
        edge = colour;
      case _LabelState.match:
        fill = t.highlight;
        edge = t.borderStrong;
      case _LabelState.hover:
        fill = t.surface;
        edge = colour;
      case _LabelState.idle || _LabelState.off:
        fill = t.surface;
        edge = t.border;
    }
    final slow = _motion(context, _stateDur);
    final base = _motion(context, AppMotion.durBase);
    final pill = AnimatedContainer(
      duration: base,
      curve: AppMotion.easeOut,
      padding: small
          ? const EdgeInsets.fromLTRB(7, 2, 9, 2)
          : const EdgeInsets.fromLTRB(8, 3, 11, 3),
      decoration: BoxDecoration(
        color: fill,
        border: Border.all(color: edge, width: 1.5),
        borderRadius: AppRadius.pillR(64),
        boxShadow: selected
            ? [
                ...AppShadows.s2,
                BoxShadow(
                  color: colour.withValues(alpha: 0.12),
                  spreadRadius: 4,
                ),
              ]
            : state == _LabelState.hover
            ? AppShadows.s2
            : AppShadows.s1,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _NodeMark(node, dot: small ? 8 : 9),
          SizedBox(width: small ? 6 : 7),
          Text(
            node.label,
            maxLines: 1,
            softWrap: false,
            style: AppTheme.serif(
              SerifRole.title,
              t,
              fontSize: small ? 12 : 14,
              height: 1.25,
              color: t.fg,
            ),
          ),
          SizedBox(width: small ? 6 : 7),
          Text(
            '${node.count}',
            style: AppTheme.mono(
              fontSize: small ? 10 : 11,
              color: t.fgSubtle,
            ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
          ),
        ],
      ),
    );
    return Semantics(
      button: true,
      selected: selected,
      label: node.label,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => onHover(true),
        onExit: (_) => onHover(false),
        child: GestureDetector(
          key: Key('relmap-node-${node.key}'),
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: AnimatedScale(
            scale: selected ? 1.06 : 1,
            duration: base,
            curve: AppMotion.easeOut,
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: off ? 1 : 0),
              duration: slow,
              curve: AppMotion.easeOut,
              builder: (context, v, child) => Opacity(
                opacity: 1 - 0.74 * v,
                child: ColorFiltered(
                  colorFilter: ColorFilter.matrix(_saturate(1 - 0.5 * v)),
                  child: child,
                ),
              ),
              child: pill,
            ),
          ),
        ),
      ),
    );
  }
}

/// CSS `saturate(s)` as a colour matrix (filter effects §saturate).
List<double> _saturate(double s) => [
  0.213 + 0.787 * s, 0.715 - 0.715 * s, 0.072 - 0.072 * s, 0, 0, //
  0.213 - 0.213 * s, 0.715 + 0.285 * s, 0.072 - 0.072 * s, 0, 0, //
  0.213 - 0.213 * s, 0.715 - 0.715 * s, 0.072 + 0.928 * s, 0, 0, //
  0, 0, 0, 1, 0,
];

// ----- Hover card ----------------------------------------------------------

/// The hover card (kit §24 *Hover card*): what a shelf holds, or where a
/// volume sits. It names and never acts — it takes no pointer — and
/// selecting the shelf is how its whole list is reached (the inspector).
class _HoverCard extends StatelessWidget {
  final MapGraph graph;
  final String nodeKey;

  const _HoverCard({required this.graph, required this.nodeKey});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final node = graph.nodes[nodeKey]!;
    final title = AppTheme.serif(
      SerifRole.title,
      t,
      fontSize: 16,
      color: t.fg,
    );
    final aside = AppTheme.serif(
      SerifRole.aside,
      t,
      fontSize: 13,
      fontStyle: FontStyle.italic,
      color: t.fgMuted,
    );
    Widget row(MapNode n, TextStyle style, {bool small = false}) => Row(
      children: [
        _NodeMark(n, dot: 9),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            n.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        ),
      ],
    );
    Widget list(List<Widget> rows) => Container(
      margin: const EdgeInsets.only(top: 9),
      padding: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: t.rule)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const SizedBox(height: 6),
            rows[i],
          ],
        ],
      ),
    );

    final List<Widget> body;
    if (node.isShelf) {
      final rel = relationsOf(graph, nodeKey)!;
      final inside = rel.sections.where((s) => s.label == 'Inside').firstOrNull;
      final parent = inside == null || inside.nodes.isEmpty
          ? null
          : inside.nodes.first;
      // The subtree's volumes, in subscription order: newest first.
      final path = connectedPath(graph, nodeKey).nodes;
      final vols = [
        for (final n in graph.nodes.values)
          if (n.kind == 'volume' && path.contains(n.key)) n,
      ];
      final rowStyle = TextStyle(
        fontFamily: AppTheme.fontSans,
        fontSize: 12.5,
        fontWeight: FontWeight.w500,
        color: t.fg,
      );
      body = [
        Row(
          children: [
            _NodeMark(node, dot: 10),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                node.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: title,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${node.count}',
              style: AppTheme.mono(
                fontSize: 11,
                color: t.fgSubtle,
              ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
            ),
          ],
        ),
        if (parent != null)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text('Inside ${parent.label}', style: aside),
          ),
        if (vols.isNotEmpty)
          list([for (final v in vols.take(_cardRows)) row(v, rowStyle)])
        else
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('No volumes yet.', style: aside),
          ),
        if (vols.length > _cardRows)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'and ${vols.length - _cardRows} more — select the shelf to see '
              'them all',
              style: aside,
            ),
          ),
      ];
    } else {
      final on = [
        for (final k in graph.up[nodeKey] ?? const <String>[])
          if (graph.nodes[k] != null) graph.nodes[k]!,
      ];
      body = [
        Row(
          children: [
            _NodeMark(node),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                node.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: title,
              ),
            ),
          ],
        ),
        if (on.isNotEmpty)
          list([
            for (final s in on)
              row(
                s,
                AppTheme.serif(
                  SerifRole.title,
                  t,
                  fontSize: 13.5,
                  color: t.fg,
                ),
              ),
          ]),
      ];
    }
    return Container(
      key: const Key('relmap-card'),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: t.surface,
        border: Border.all(color: t.border),
        borderRadius: AppRadius.mdR,
        boxShadow: AppShadows.s2,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: body,
      ),
    );
  }
}
