import 'dart:math' as math;

import 'package:flutter/scheduler.dart' show SchedulerBinding, Ticker;
import 'package:flutter/widgets.dart';

import '../../theme/oklab.dart';
import '../../theme/tokens.dart';
import 'kit_d_parts.dart' show KitD;
import 'kit_laid.dart';
import 'kit_shell.dart' show KitQuill;
import 'menu_line.dart';
import 'pen.dart';

// The line in the menu (component-kit §55): the page's own line (§54) begins up
// in the rail. It comes down the margin, passes under the name of the open page,
// and goes along the pane's edge into the rule under the page's title. Open
// another page and the quill draws the line to it.
//
// It is one line drawn in two halves, one in the rail ([KitMenuLine]) and one in
// the pane ([KitPaneLine], in the page itself), each cut by what holds it: the
// halves are the same path, so they meet. `menu_line.dart` says where it goes;
// this measures, and draws. Web's `shell/MenuLine.jsx`.

/// The ground kept clear round the feather, over the line.
const double _halo = 7;

/// The old line leaves with the old page.
const double _fadeMs = 120;

/// How long a menu waits for its page's line before it stops at the name: a page
/// that draws none has none to wait for.
const double _patience = 100;

/// The feather without its shaft, which is the line's own.
final Path _vane = Path()
  ..addPolygon(const [
    Offset(20, 380), Offset(132, 492), Offset(700, 492), Offset(700, -200), //
    Offset(20, -200),
  ], true);

/// The quill with its nib at ([x], [y]), and its clear space: the feather's
/// outline over the line, in the ground's color, as wide as it is upright ([up]).
/// Every line of the app's is drawn by this one, §54's too.
void paintLineQuill(
  Canvas canvas, {
  required double x,
  required double y,
  required double q,
  required double up,
  required Color ink,
  required Color ground,
  double opacity = 1,
}) {
  final k = q / 512;
  Color there(Color c) => opacity == 1 ? c : c.withValues(alpha: c.a * opacity);
  canvas
    ..save()
    ..translate(x, y)
    // From the lean it was drawn at to standing.
    ..rotate(-0.79 * up)
    ..scale(k)
    ..translate(-inkCap.dx, -inkCap.dy);
  if (up > 0.004) {
    final paint = Paint()..color = there(ground);
    canvas
      ..save()
      ..clipPath(_vane)
      ..drawPath(KitQuill.path, paint)
      ..drawPath(
        KitQuill.path,
        paint
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = _halo * 2 / k * up,
      )
      ..restore();
  }
  canvas
    ..drawPath(KitQuill.path, Paint()..color = there(ink))
    ..restore();
}

Paint _stroke(Color color) => Paint()
  ..color = color
  ..style = PaintingStyle.stroke
  ..strokeWidth = kLineWidth
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

// ── The two halves, and what holds them ─────────────────────────────────────

/// A page's side of it (`KitPageLineState`).
abstract interface class MenuLinePage {
  /// Its line in the shell's pixels; null until it is laid.
  MenuSide? get menuSide;

  /// It is in its place, not on its way in or out.
  bool get settledIn;

  /// The page's half is to be drawn again.
  void redrawInk();
}

/// Where the menu in the rail and the page in the pane beside it meet: the shell
/// makes one.
class KitLineLink {
  KitMenuLineState? _menu;
  MenuLinePage? _page;

  /// The page that is open now, once its line can be laid. Answers whether the
  /// menu's line goes on into this page and draws its beginning, so that the page
  /// draws none of its own.
  bool attach(MenuLinePage page) {
    _page = page;
    return _menu?._came() ?? false;
  }

  void detach(MenuLinePage page) {
    if (identical(_page, page)) _page = null;
  }

  /// Its line has been laid, or laid again.
  void laid(MenuLinePage page) {
    if (identical(_page, page)) _menu?._laid();
  }

  /// Its pen has moved, or the page has been scrolled.
  void drew(MenuLinePage page) {
    if (identical(_page, page)) _menu?._drew();
  }

  /// The menu's line is there to be drawn on [page].
  bool holds(MenuLinePage page) => identical(_page, page) && _menu != null;

  /// The quill is on its way: the page's own line waits for it, unseen.
  bool get out => _menu?._moving ?? false;

  /// What is left of the page's own line.
  List<InkPt>? cutOf(MenuLinePage page) =>
      holds(page) && !out ? _menu!._resting?.cut : null;
}

class KitLineScope extends InheritedWidget {
  final KitLineLink link;
  const KitLineScope({super.key, required this.link, required super.child});

  static KitLineLink? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<KitLineScope>()?.link;

  @override
  bool updateShouldNotify(KitLineScope old) => old.link != link;
}

/// Tells who draws that it is time to.
class LineInk extends ChangeNotifier {
  void redraw() => notifyListeners();
}

/// The pane's half of the line, on the page's own frame and as big as the pane:
/// behind the page's words, and once more in [front] of them, for when the line
/// holds along the top edge. Nothing where no menu stands beside the page.
class KitPaneLine extends StatelessWidget {
  final LineInk ink;
  final MenuLinePage? Function() page;
  final bool front;
  const KitPaneLine({
    super.key,
    required this.ink,
    required this.page,
    this.front = false,
  });

  @override
  Widget build(BuildContext context) {
    final link = KitLineScope.maybeOf(context);
    return ExcludeSemantics(
      child: IgnorePointer(
        child: RepaintBoundary(
          child: CustomPaint(
            painter: link == null
                ? null
                : _PanePainter(link, page, front, Tokens.of(context), ink),
          ),
        ),
      ),
    );
  }
}

class _PanePainter extends CustomPainter {
  final KitLineLink link;
  final MenuLinePage? Function() page;
  final bool front;
  final Tokens t;
  _PanePainter(this.link, this.page, this.front, this.t, LineInk ink)
      : super(repaint: ink);

  @override
  void paint(Canvas canvas, Size size) {
    final mine = page(), side = mine?.menuSide;
    if (mine == null || side == null || !link.holds(mine)) return;
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..translate(-side.edge, -side.top);
    link._menu!._paintPane(canvas, side, front, t);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PanePainter old) =>
      !identical(old.t, t) || !identical(old.link, link);
}

// ── In the menu ─────────────────────────────────────────────────────────────

/// A menu: its rows ([KitMenuEntry]) and the line that passes under the open
/// one's name. [open] says which page is open: a change of it is another page.
///
/// In a shell ([KitLineScope]) the page stands beside this menu, and the line goes
/// on into it. In the drawer it stops at the name, with the quill.
class KitMenuLine extends StatefulWidget {
  final Object? open;
  final Widget child;
  const KitMenuLine({super.key, required this.open, required this.child});

  @override
  State<KitMenuLine> createState() => KitMenuLineState();
}

@visibleForTesting
class KitMenuLineState extends State<KitMenuLine>
    with SingleTickerProviderStateMixin {
  final _ink = LineInk(), _light = LineInk();
  final _items = <_KitMenuEntryState>{};
  late final Ticker _ticker = createTicker(_tick);
  KitLineLink? _link;

  /// The open item, how high its line lies, and where its name ends.
  _KitMenuEntryState? _open;
  double? _y;
  double _r = 0;

  MenuFold _fold = MenuFold.fresh;
  MenuRest? _at;
  Object? _atFor;

  /// The menu has been drawn with another page open, and it has yet to be seen to;
  /// and this change's page has yet to come.
  bool _changed = true, _due = true, _first = true, _again = false;

  /// Waiting for the page, then for the quill.
  bool _waiting = false, _travels = false, _same = false;
  double? _from;
  MenuJourney? _run;
  MenuStep? _step;
  Duration _start = Duration.zero, _last = Duration.zero;

  /// The line that was, and how much of it is left.
  Path? _was;
  AppPart? _wasPart;
  double _left = 0;

  /// How far each name is lit while the quill is out; null: only the open one is.
  Map<_KitMenuEntryState, double>? _lit;
  List<(_KitMenuEntryState, double)> _names = const [];

  bool _still = false;
  bool get _moving => _travels;

  /// For the tests that ask.
  bool get drawing => _travels;
  double? get lineY => _y;
  MenuRest? get resting => _resting;
  MenuStep? get step => _step;

  @override
  void initState() {
    super.initState();
    _soon();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = KitD.still(context);
    final link = KitLineScope.maybeOf(context);
    if (!identical(link, _link)) {
      if (identical(_link?._menu, this)) _link!._menu = null;
      _link = link?.._menu = this;
    }
  }

  @override
  void didUpdateWidget(KitMenuLine oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.open != widget.open) {
      _changed = _due = true;
      _soon();
    }
  }

  @override
  void dispose() {
    if (identical(_link?._menu, this)) _link!._menu = null;
    _ticker.dispose();
    _ink.dispose();
    _light.dispose();
    super.dispose();
  }

  /// After this frame, when every row is as it will be: the change, or only a row
  /// that came, went or moved.
  void _soon() {
    if (_again) return;
    _again = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _again = false;
      if (!mounted) return;
      if (_changed) {
        _change();
      } else {
        _rows();
      }
    });
  }

  RenderBox? get _box => context.findRenderObject() as RenderBox?;

  /// Where a name rests: what is under the pointer is lifted, and its box would
  /// read it lifted.
  ({double y, double r})? _spot(_KitMenuEntryState item) {
    final menu = _box, row = item._row, name = item._nameBox;
    if (menu == null || !menu.hasSize || row == null || name == null) return null;
    final at = row.localToGlobal(Offset.zero, ancestor: menu) +
        name.localToGlobal(Offset.zero, ancestor: item._faceBox ?? row);
    var line = at.dy + name.size.height + kLineGap;
    final list = Scrollable.maybeOf(item.context);
    final view = list?.context.findRenderObject();
    if (list != null && view is RenderBox && view.hasSize &&
        list.position.hasContentDimensions && list.position.maxScrollExtent > 0) {
      final top = view.localToGlobal(Offset.zero, ancestor: menu).dy;
      line = inkClamp(line, top, top + view.size.height);
    }
    return (y: line.roundToDouble(), r: at.dx + name.size.width + 5);
  }

  void _place() {
    final at = _open == null ? null : _spot(_open!);
    if (at == null) return;
    _y = at.y;
    _r = at.r;
  }

  _KitMenuEntryState? get _active {
    for (final i in _items) {
      if (i.mounted && i.widget.on) return i;
    }
    return null;
  }

  // ── At rest ───────────────────────────────────────────────────────────────

  MenuSide? get _side => _link?._page?.menuSide;

  /// The line as it is now, with the page scrolled as it is now.
  MenuRest? get _resting {
    final y = _y;
    if (_open == null || y == null || _travels || _waiting) return null;
    final side = _side;
    final key = (y, _r, side?.line, side?.at, side?.page, side?.left, _fold);
    if (key != _atFor) {
      _atFor = key;
      _at = MenuRest(y, _r, side, _fold, _still ? 1 : 0);
    }
    return _at;
  }

  List<double>? _drawnMenu;

  /// Answers whether it has come to rest.
  bool _settle([double ease = 1]) {
    if (_travels || _waiting) return true;
    final y = _y;
    var settled = true;
    if (_open != null && y != null) {
      final m = MenuRest(y, _r, _side, _fold, ease);
      _fold = m.fold;
      settled = m.settled;
    }
    final words = _resting?.menu.words;
    if (!identical(words, _drawnMenu) && !_like(words, _drawnMenu)) _ink.redraw();
    _drawnMenu = words;
    _link?._page?.redrawInk();
    return settled;
  }

  static bool _like(List<double>? a, List<double>? b) {
    if (a == null || b == null || a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  void _wake() {
    if (_ticker.isActive || !mounted) return;
    _last = Duration.zero;
    _ticker.start();
  }

  void _laid() {
    if (_travels || _open == null) return;
    _waiting = false;
    if (_y == null) _place();
    if (!_settle()) _wake();
  }

  void _drew() {
    if (_travels || _waiting || _open == null) return;
    if (_still) {
      _settle();
    } else {
      _link?._page?.redrawInk();
      _wake();
    }
  }

  void _rows() {
    final now = _active;
    if (_travels) return;
    if (!identical(now, _open)) {
      _open = now;
      _y = null;
      _ink.redraw();
    }
    _place();
    _settle();
  }

  /// A page has come. With no change of the menu's it is another page of the same
  /// item's (a letter opened from Letters).
  bool _came() {
    if (_changed) _change();
    final whole = _open != null;
    if (whole && !_due && !_travels && !_still) _travel(_y, same: true);
    _due = false;
    return whole;
  }

  // ── Another page ──────────────────────────────────────────────────────────

  void _change() {
    _changed = false;
    final was = _open, now = _active, from = was == null ? null : _y;
    final old = _step == null
        ? _resting?.menu.path
        : _step!.track.between(_step!.a, _step!.b);
    final first = _first;
    _first = false;
    _stop();
    _open = now;
    _fold = MenuFold.fresh;
    if (now == null) {
      _y = null;
      if (old != null && !_still) _leave(old, was?.widget.part);
    } else if (first || _still) {
      _y = null;
      _place();
      // In a shell the page is about to say where its line is.
      _waiting = _link != null && _side == null;
      if (_waiting) {
        _wake();
      } else {
        _settle();
      }
    } else {
      if (!identical(was, now) && old != null) _leave(old, was?.widget.part);
      _travel(from, same: identical(was, now));
    }
    _ink.redraw();
    _light.redraw();
  }

  void _leave(Path old, AppPart? part) {
    _was = old;
    _wasPart = part;
    _left = 1;
    _wake();
  }

  void _travel(double? from, {required bool same}) {
    _travels = _waiting = true;
    _from = from;
    _same = same;
    _run = null;
    _step = null;
    _start = Duration.zero;
    _lit = {if (same) _open!: 1};
    _link?._page?.redrawInk();
    _light.redraw();
    if (_ticker.isActive) _ticker.stop();
    _wake();
  }

  void _stop() {
    _travels = _waiting = false;
    _run = null;
    _step = null;
    _lit = null;
    _names = const [];
  }

  void _go() {
    _waiting = false;
    _place();
    final y = _y, side = _side;
    // A page come back to is as it was left, and so is the line.
    if (y == null ||
        side != null && side.page + side.line.y.first <= side.top + 2) {
      _rest();
      return;
    }
    _names = [
      for (final i in _items)
        if (!identical(i, _open))
          if (_spot(i) case final s?) (i, s.y),
    ];
    _run = MenuJourney(
        from: _from, y: y, r: _r, side: () => _side, same: _same);
  }

  void _rest() {
    _stop();
    _fold = MenuFold.fresh;
    _place();
    _settle();
    _ink.redraw();
    _light.redraw();
  }

  void _tick(Duration now) {
    final dt = _last == Duration.zero
        ? 0.016
        : math.min(0.05, (now - _last).inMicroseconds / 1e6);
    _last = now == Duration.zero ? const Duration(microseconds: 1) : now;
    if (_was != null) {
      _left -= dt * 1000 / _fadeMs;
      if (_left <= 0) _was = null;
      _ink.redraw();
    }
    if (_waiting) {
      final page = _link?._page;
      final here = _link == null ||
          page != null && page.menuSide != null && page.settledIn ||
          page == null && now.inMicroseconds / 1000 > _patience;
      if (!here) return;
      if (_travels) {
        _go();
        _start = now;
      } else {
        _waiting = false;
        _settle();
      }
    }
    final run = _run;
    if (run != null) {
      final s = _step = run.at((now - _start).inMicroseconds / 1000);
      final down = _same || _from == null ? null : s.down;
      _lit = {
        _open!: s.lit,
        for (final (i, y) in _names) i: menuLights(down, y),
      };
      _ink.redraw();
      _light.redraw();
      _link?._page?.redrawInk();
      if (s.done) _rest();
      return;
    }
    if (_travels) return;
    final settled = _settle(_still ? 1 : 1 - math.exp(-dt * 1000 / 60));
    if (settled && _was == null) _ticker.stop();
  }

  // ── Drawn ─────────────────────────────────────────────────────────────────

  void _paintStep(Canvas canvas, Color ink, Color ground) {
    final s = _step;
    if (s == null) return;
    canvas.drawPath(s.track.between(s.a, s.b), _stroke(ink));
    paintLineQuill(canvas,
        x: s.x, y: s.y, q: s.q, up: s.up, ink: ink, ground: ground, //
        opacity: s.put);
  }

  /// From the top of the screen, and not of the menu: the status bar is on the
  /// same ground.
  void _paintAbove(Canvas canvas, Color ink) => canvas.drawLine(
      const Offset(kLineMargin, -120), const Offset(kLineMargin, 0), _stroke(ink));

  void _paintMenu(Canvas canvas, Size size, Tokens t) {
    Color inkOf(AppPart? part) => Tokens.forPart(part, dark: t.isDark).partLit;
    canvas.save();
    // Beside a page the rest of it is the pane's.
    if (_link != null) {
      canvas.clipRect(Rect.fromLTRB(-20, -200, size.width, size.height + 200));
    }
    if (_was case final was?) {
      final ink = inkOf(_wasPart), left = ink.withValues(alpha: ink.a * inkClamp(_left));
      _paintAbove(canvas, left);
      canvas.drawPath(was, _stroke(left));
    }
    final ink = inkOf(_open?.widget.part);
    if (_travels) {
      final s = _step;
      if (s != null && s.a == 0 && s.b > 0 || s == null && _same) {
        _paintAbove(canvas, ink);
      }
      if (s == null && _same && _y != null) {
        canvas.drawPath(MenuRest(_y!, _r, _side).menu.path, _stroke(ink));
      }
      _paintStep(canvas, ink, t.chrome);
    } else if (_resting case final m?) {
      _paintAbove(canvas, ink);
      canvas.drawPath(m.menu.path, _stroke(ink));
      if (m.quill case (final x, final y)?) {
        paintLineQuill(canvas,
            x: x, y: y, q: kLineQuill, up: 0, ink: ink, ground: t.chrome);
      }
    }
    canvas.restore();
  }

  void _paintPane(Canvas canvas, MenuSide side, bool front, Tokens t) {
    if (_travels) {
      if (!front) _paintStep(canvas, t.partLine, t.bg);
      return;
    }
    final m = _resting;
    if (m == null || m.front != front) return;
    if (m.pane case final p?) canvas.drawPath(p.path, _stroke(t.partLine));
    if (m.join case final j?) {
      canvas
        ..save()
        ..translate(side.left, side.page)
        ..drawPath(j.path, _stroke(t.partLine))
        ..restore();
    }
  }

  /// The color of an item's name and icon. [idle]: what it is with another page
  /// open.
  Color _inkFor(_KitMenuEntryState item, Color idle, Tokens t) {
    Color lit(AppPart? part) => Tokens.forPart(part, dark: t.isDark).partLit;
    // This frame has another page open, and the quill has not set off to it.
    if (_changed && !_first && !_still) {
      return identical(item, _open)
          ? lit(item.widget.part)
          : (item.widget.on ? t.chromeFg : idle);
    }
    final at = _lit;
    if (at == null) return item.widget.on ? lit(item.widget.part) : idle;
    final k = at[item] ?? 0;
    final base = item.widget.on ? t.chromeFg : idle;
    return k == 0 ? base : mixOklab(lit(_open?.widget.part), base, k);
  }

  @override
  Widget build(BuildContext context) => _MenuScope(
    menu: this,
    child: NotificationListener<ScrollUpdateNotification>(
      onNotification: (_) {
        if (!_travels) {
          _place();
          _settle();
        }
        return false;
      },
      child: Stack(
        fit: StackFit.passthrough,
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: ExcludeSemantics(
              child: IgnorePointer(
                child: RepaintBoundary(
                  child: CustomPaint(
                    key: const ValueKey('menu-line'),
                    painter: _MenuPainter(this, Tokens.of(context)),
                  ),
                ),
              ),
            ),
          ),
          KitLaid(onLayout: _soon, child: widget.child),
        ],
      ),
    ),
  );
}

class _MenuPainter extends CustomPainter {
  final KitMenuLineState menu;
  final Tokens t;
  _MenuPainter(this.menu, this.t) : super(repaint: menu._ink);

  @override
  void paint(Canvas canvas, Size size) => menu._paintMenu(canvas, size, t);

  @override
  bool shouldRepaint(_MenuPainter old) => !identical(old.t, t);
}

class _MenuScope extends InheritedWidget {
  final KitMenuLineState menu;
  const _MenuScope({required this.menu, required super.child});

  @override
  bool updateShouldNotify(_MenuScope old) => old.menu != menu;
}

/// A run of rows in a menu, wherever it is laid out on its own: what comes, goes or
/// grows in it moves the rest, and the line with them.
class KitMenuRows extends StatelessWidget {
  final Widget child;
  const KitMenuRows({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final menu = context.dependOnInheritedWidgetOfExactType<_MenuScope>()?.menu;
    return KitLaid(onLayout: () => menu?._soon(), child: child);
  }
}

/// One row of a menu, as it lies at rest: what lifts under a hand is inside it, in
/// a [KitMenuFace], and in that the [KitMenuName]. [builder] is given the color
/// its name and icon take: [idle], the part's own while its page is open, and
/// something of a passing quill's.
class KitMenuEntry extends StatefulWidget {
  final bool on;
  final AppPart? part;
  final Color idle;
  final Widget Function(BuildContext context, Color ink) builder;
  const KitMenuEntry({
    super.key,
    required this.on,
    required this.part,
    required this.idle,
    required this.builder,
  });

  @override
  State<KitMenuEntry> createState() => _KitMenuEntryState();
}

class _KitMenuEntryState extends State<KitMenuEntry> {
  KitMenuLineState? _menu;
  BuildContext? _face, _name;

  static RenderBox? _of(BuildContext? c) {
    final box = c != null && c.mounted ? c.findRenderObject() : null;
    return box is RenderBox && box.attached && box.hasSize ? box : null;
  }

  RenderBox? get _row => mounted ? _of(context) : null;
  RenderBox? get _faceBox => _of(_face);
  RenderBox? get _nameBox => _of(_name);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final menu = context.dependOnInheritedWidgetOfExactType<_MenuScope>()?.menu;
    if (identical(menu, _menu)) return;
    _menu?._items.remove(this);
    _menu = menu?.._items.add(this);
  }

  @override
  void didUpdateWidget(KitMenuEntry old) {
    super.didUpdateWidget(old);
    if (old.on != widget.on) _menu?._soon();
  }

  @override
  void dispose() {
    _menu?._items.remove(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context), menu = _menu;
    return _EntryScope(
      item: this,
      child: ListenableBuilder(
        listenable: menu?._light ?? const AlwaysStoppedAnimation(0),
        builder: (context, _) => widget.builder(
          context,
          menu == null
              ? (widget.on
                    ? Tokens.forPart(widget.part, dark: t.isDark).partLit
                    : widget.idle)
              : menu._inkFor(this, widget.idle, t),
        ),
      ),
    );
  }
}

class _EntryScope extends InheritedWidget {
  final _KitMenuEntryState item;
  const _EntryScope({required this.item, required super.child});

  static _KitMenuEntryState? of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_EntryScope>()?.item;

  @override
  bool updateShouldNotify(_EntryScope old) => false;
}

/// What of a [KitMenuEntry] a hand lifts, as big as the row.
class KitMenuFace extends StatelessWidget {
  final Widget child;
  const KitMenuFace({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    _EntryScope.of(context)?._face = context;
    return child;
  }
}

/// A row's name, no wider than its words: the line passes under it.
class KitMenuName extends StatelessWidget {
  final Widget child;
  const KitMenuName({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    _EntryScope.of(context)?._name = context;
    return child;
  }
}
