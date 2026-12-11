import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../../theme/app_motion.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_shadows.dart';
import '../../theme/tokens.dart';

// ── §49 Lift (UI-only at 5.110.0) ───────────────────────────────────────────
//
// Anything you can press answers the hand: it rises 5, turns −0.5° about its
// centre and casts a deeper shadow, over --dur-base --ease-quill, and back the
// same way — under a pointer that hovers, keyboard focus, and a press held
// past the platform's press delay (a finger too, so a phone sees it; a quick
// tap never flickers). Nothing at rest changes. Under reduced motion only the
// shadow comes. Web's reference is one block at the end of
// app-redesign-d.css; here it is ONE widget every kit press target composes,
// never a per-screen copy (component-kit §49, features/object-lift.md).

/// How a lifted target shows its shadow — §49's faces. A target that draws
/// its own lifted shadow — a cover's cloth pair, §36's plate — uses
/// [KitLift.builder] instead.
enum KitLiftFace {
  /// The default: the box casts the lift shadow, outside its shape only (a
  /// CSS box-shadow), so a box with no fill shows nothing inside it.
  ground,

  /// A control that draws nothing at rest (no fill, no border) but has a
  /// hitbox around its words or icon — an icon button, a ghost button, the
  /// phone bar's items, the reader's Favorite — shows that hitbox while it is
  /// up, as a rail item does on the chrome: the theme's `--hover` tint, the
  /// `--lift-edge` hairline and the lift shadow (F-227). Never on the chrome,
  /// which paints its own: there it casts as [ground].
  ghost,

  /// A control that is only words or an icon, with no hitbox past them: its
  /// glyphs cast `--lift-type`, and no box appears.
  type,

  /// A list row with no ground of its own — a ruled one included, since a
  /// divider is not a border: it takes `--surface` and the `--lift-edge`
  /// hairline while it is up and casts the lift shadow, as a card lifted out
  /// of the list; its divider ([KitLift.rule]) gives way to the edge.
  row,
}

/// The plum chrome (the rail, the phone header): a lift inside casts the
/// chrome pair — [AppShadows.liftChrome] and [AppShadows.liftTypeChrome],
/// black and deeper, the same in both themes — where the paper's weight
/// barely reads (web sets `--lift-shadow` / `--lift-type` on `.sb` and
/// `.app-mobile-header`).
class KitLiftChrome extends InheritedWidget {
  const KitLiftChrome({super.key, required super.child});

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<KitLiftChrome>() != null;

  @override
  bool updateShouldNotify(KitLiftChrome oldWidget) => false;
}

/// Inside a [KitLift] that lifts WHOLE: the press targets it holds lift with
/// it and never on their own (the reader's card, a segmented picker).
class _KitLiftWhole extends InheritedWidget {
  const _KitLiftWhole({required super.child});

  static bool of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_KitLiftWhole>() != null;

  @override
  bool updateShouldNotify(_KitLiftWhole oldWidget) => false;
}

/// One press target's lift. Wrap the drawn box — the thing that moves — and
/// say how it casts ([face], with [radius] for its shape). [enabled] false is
/// §49's last exception: disabled, held, a page still uploading — nothing
/// lifts. With [whole], it lifts when any press target inside it is up, and
/// the targets inside never lift on their own.
///
/// It listens beside the target's own gesture detector (a [Listener], a
/// [MouseRegion], a [Focus] that takes no focus itself), so it never enters
/// the gesture arena and never changes what a tap does.
class KitLift extends StatefulWidget {
  final Widget? child;

  /// For a target that draws its own lifted shadow: [lift] runs 0 → 1 as it
  /// comes up. The lift still moves it.
  final Widget Function(BuildContext context, double lift, Widget? child)?
  builder;
  final KitLiftFace face;
  final BorderRadius radius;
  final bool enabled;
  final bool whole;

  /// False for a press target whose drawn OBJECT is inside it (web's `.lift`
  /// over `.lift-obj`: a cover item's cover, not its line): the builder moves
  /// the object itself, with [KitLift.move].
  final bool moves;

  /// Side room (§49, F-227): where the words would touch the box a lift
  /// SHOWS (a ghost, a row), the target gains [room] on each side and gives
  /// it straight back, as web's padding pulled back by an equal negative
  /// margin — so nothing at rest moves and no box that shows hugs its words.
  /// The child is laid out [room] narrower than the target, inside it.
  final double room;

  /// A ruled row's divider (`border-bottom: 1px solid var(--rule)`): drawn at
  /// rest across the row's foot, the side room included, and giving way to
  /// the row face's edge while it is up. Null: no rule.
  final Color? rule;

  const KitLift({
    super.key,
    required Widget this.child,
    this.face = KitLiftFace.ground,
    this.radius = BorderRadius.zero,
    this.enabled = true,
    this.whole = false,
    this.room = 0,
    this.rule,
  }) : builder = null,
       moves = true;

  /// A target that draws its own lifted shadow (see [builder]).
  const KitLift.builder({
    super.key,
    required this.builder,
    this.child,
    this.enabled = true,
    this.whole = false,
    this.moves = true,
  }) : face = KitLiftFace.ground,
       radius = BorderRadius.zero,
       room = 0,
       rule = null;

  /// The row face's corner (`--r-sm`), for a row that names none.
  static const BorderRadius rowRadius = AppRadius.smR;

  /// The lift shadow a box casts here — the chrome pair inside
  /// [KitLiftChrome], else the theme's `--shadow-lift`.
  static List<BoxShadow> shadowOf(BuildContext context) =>
      KitLiftChrome.of(context)
      ? AppShadows.liftChrome
      : Tokens.of(context).shadowLift;

  /// The matrix for a lift of [v] (0 → 1): rise, then turn, about the centre
  /// (`translate: 0 var(--lift-rise); rotate: var(--lift-turn)`).
  static Matrix4 matrix(double v) =>
      Matrix4.translationValues(0, -AppMotion.liftRise * v, 0)
        ..rotateZ(AppMotion.liftTurn * v * math.pi / 180);

  /// [child] moved by a lift of [v] — none under reduced motion. For the
  /// object inside a target built with `moves: false`.
  static Widget move(BuildContext context, double v, Widget child) =>
      Transform(
        alignment: Alignment.center,
        transform: KitLift.matrix(
          (MediaQuery.maybeDisableAnimationsOf(context) ?? false) ? 0 : v,
        ),
        child: child,
      );

  @override
  State<KitLift> createState() => _KitLiftState();
}

class _KitLiftState extends State<KitLift> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: AppMotion.durBase,
  );
  late final CurvedAnimation _v = CurvedAnimation(
    parent: _c,
    curve: AppMotion.easeQuill,
    reverseCurve: AppMotion.easeQuill.flipped,
  );

  bool _hover = false;
  bool _held = false;
  bool _focus = false;
  Timer? _delay;
  int? _pointer;
  Offset? _downAt;

  bool get _up => widget.enabled && (_hover || _held || _focus);

  bool get _still => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  void _set(VoidCallback f) {
    if (!mounted) return;
    setState(f);
    _go();
  }

  void _go() {
    if (_still) {
      _c.value = _up ? 1 : 0;
    } else if (_up) {
      _c.forward();
    } else {
      _c.reverse();
    }
  }

  @override
  void didUpdateWidget(KitLift old) {
    super.didUpdateWidget(old);
    if (old.enabled != widget.enabled) {
      if (!widget.enabled) _release();
      _go();
    }
  }

  @override
  void dispose() {
    _delay?.cancel();
    _v.dispose();
    _c.dispose();
    super.dispose();
  }

  // A press lifts only once it has been HELD past the platform's press delay
  // ([kPressTimeout]), so a quick tap opens or presses without a flicker; a
  // finger that moves past the slop is a scroll, and lets go.
  void _down(PointerDownEvent e) {
    if (!widget.enabled || _pointer != null) return;
    _pointer = e.pointer;
    _downAt = e.position;
    _delay?.cancel();
    _delay = Timer(kPressTimeout, () {
      if (_pointer != null) _set(() => _held = true);
    });
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    if ((e.position - (_downAt ?? e.position)).distance > kTouchSlop) {
      _release();
    }
  }

  void _pointerUp(PointerEvent e) {
    if (e.pointer == _pointer) _release();
  }

  void _release() {
    _delay?.cancel();
    _delay = null;
    _pointer = null;
    _downAt = null;
    if (_held) _set(() => _held = false);
  }

  @override
  Widget build(BuildContext context) {
    // A target inside a whole lifts with it, never on its own: it draws no
    // rise and no shadow. A builder still hears its own state (1 while it is
    // hovered, focused or held, else 0), so a picker's option can tint under
    // the finger inside the track that lifts.
    final inWhole = !widget.whole && _KitLiftWhole.of(context);
    final t = Tokens.of(context);
    final chrome = KitLiftChrome.of(context);
    final still = _still;
    final room = widget.room;
    final roomed = room > 0 && widget.child != null
        ? Padding(
            padding: EdgeInsets.symmetric(horizontal: room),
            child: widget.child,
          )
        : widget.child;
    final inner = widget.whole && roomed != null
        ? _KitLiftWhole(child: roomed)
        : roomed;
    final rule = widget.rule;

    Widget lifted = inWhole
        ? (widget.builder?.call(context, _up ? 1 : 0, widget.child) ??
            (rule == null
                ? roomed!
                : CustomPaint(
                    painter: KitLiftShadowPainter(
                      shadows: const [],
                      radius: BorderRadius.zero,
                      rule: rule,
                      lift: 0,
                    ),
                    child: roomed,
                  )))
        : AnimatedBuilder(
      animation: _v,
      child: inner,
      builder: (context, child) {
        final v = _c.value == 0 ? 0.0 : _v.value;
        final Widget body;
        final b = widget.builder;
        if (b != null) {
          body = b(context, v, child);
        } else {
          switch (widget.face) {
            case KitLiftFace.ground:
              body = CustomPaint(
                painter: KitLiftShadowPainter(
                  shadows: chrome ? AppShadows.liftChrome : t.shadowLift,
                  inset: chrome ? AppShadows.liftChromeInset : null,
                  radius: widget.radius,
                  rule: rule,
                  lift: v,
                ),
                child: child,
              );
            case KitLiftFace.ghost:
              // `--hover`, `--lift-edge`, `--lift-shadow`; on the chrome the
              // ground's pair alone.
              body = CustomPaint(
                painter: KitLiftShadowPainter(
                  shadows: chrome ? AppShadows.liftChrome : t.shadowLift,
                  inset: chrome ? AppShadows.liftChromeInset : null,
                  radius: widget.radius,
                  fill: chrome ? null : t.hover,
                  edge: chrome ? null : t.liftEdge.color,
                  rule: rule,
                  lift: v,
                ),
                child: child,
              );
            case KitLiftFace.row:
              body = CustomPaint(
                painter: KitLiftShadowPainter(
                  shadows: chrome ? AppShadows.liftChrome : t.shadowLift,
                  radius: widget.radius == BorderRadius.zero
                      ? KitLift.rowRadius
                      : widget.radius,
                  fill: t.surface,
                  edge: chrome ? null : t.liftEdge.color,
                  rule: rule,
                  lift: v,
                ),
                child: child,
              );
            case KitLiftFace.type:
              body = KitLiftGlyphShadow(
                shadow: chrome ? AppShadows.liftTypeChrome : t.liftType,
                lift: v,
                child: rule == null
                    ? child
                    : CustomPaint(
                        painter: KitLiftShadowPainter(
                          shadows: const [],
                          radius: BorderRadius.zero,
                          rule: rule,
                          lift: v,
                        ),
                        child: child,
                      ),
              );
          }
        }
        // Under reduced motion nothing moves; the shadow still comes. The
        // Transform is always in the tree (identity at rest), so lifting never
        // re-mounts what it holds.
        if (!widget.moves) return body;
        return Transform(
          alignment: Alignment.center,
          transform: KitLift.matrix(still ? 0 : v),
          child: body,
        );
      },
    );

    final target = Focus(
      canRequestFocus: false,
      skipTraversal: true,
      includeSemantics: false,
      onFocusChange: (has) => _set(
        () => _focus =
            has &&
            FocusManager.instance.highlightMode ==
                FocusHighlightMode.traditional,
      ),
      // Opaque, but TRANSLUCENT to hit testing: `opaque: false` makes the
      // region's hitTest answer false, and a GestureDetector around the
      // target then never sees the tap. Translucent keeps the hover on the
      // target's resting box, so a rise of 5 never walks it off the pointer.
      child: MouseRegion(
        hitTestBehavior: HitTestBehavior.translucent,
        onEnter: (_) => _set(() => _hover = true),
        onExit: (_) => _set(() => _hover = false),
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: _down,
          onPointerMove: _move,
          onPointerUp: _pointerUp,
          onPointerCancel: _pointerUp,
          child: lifted,
        ),
      ),
    );
    return room > 0 ? KitSideRoom(room: room, child: target) : target;
  }
}

/// Side room pulled back (§49, F-227): [child] is laid out [room] wider on
/// each side than this box and painted [room] to its left — web's `width:
/// calc(100% + 2r); margin-inline: -r` (or an inline control's padding and
/// equal negative margin). So a box the child draws past its words, its
/// divider and its hitbox reach [room] out, and nothing beside it moves.
class KitSideRoom extends SingleChildRenderObjectWidget {
  final double room;

  const KitSideRoom({super.key, required this.room, super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderSideRoom(room);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderObject renderObject,
  ) {
    (renderObject as _RenderSideRoom).room = room;
  }
}

class _RenderSideRoom extends RenderShiftedBox {
  _RenderSideRoom(this._room) : super(null);

  double _room;
  set room(double v) {
    if (v == _room) return;
    _room = v;
    markNeedsLayout();
  }

  BoxConstraints _inner(BoxConstraints c) => BoxConstraints(
    minWidth: c.minWidth + 2 * _room,
    maxWidth: c.maxWidth + 2 * _room,
    minHeight: c.minHeight,
    maxHeight: c.maxHeight,
  );

  Size _outer(BoxConstraints c, Size inner) => c.constrain(
    Size(math.max(0, inner.width - 2 * _room), inner.height),
  );

  @override
  void performLayout() {
    final c = child;
    if (c == null) {
      size = constraints.smallest;
      return;
    }
    c.layout(_inner(constraints), parentUsesSize: true);
    size = _outer(constraints, c.size);
    (c.parentData! as BoxParentData).offset = Offset(-_room, 0);
  }

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) {
    final c = child;
    if (c == null) return constraints.smallest;
    return _outer(constraints, c.getDryLayout(_inner(constraints)));
  }

  @override
  double? computeDryBaseline(
    covariant BoxConstraints constraints,
    TextBaseline baseline,
  ) => child?.getDryBaseline(_inner(constraints), baseline);

  @override
  double computeMinIntrinsicWidth(double height) => math.max(
    0,
    (child?.getMinIntrinsicWidth(height) ?? 0) - 2 * _room,
  );

  @override
  double computeMaxIntrinsicWidth(double height) => math.max(
    0,
    (child?.getMaxIntrinsicWidth(height) ?? 0) - 2 * _room,
  );

  @override
  double computeMinIntrinsicHeight(double width) =>
      child?.getMinIntrinsicHeight(width + 2 * _room) ?? 0;

  @override
  double computeMaxIntrinsicHeight(double width) =>
      child?.getMaxIntrinsicHeight(width + 2 * _room) ?? 0;

  // The hitbox reaches the room too, as the widened control's does on web.
  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    final reach = Rect.fromLTRB(-_room, 0, size.width + _room, size.height);
    if (!reach.contains(position)) return false;
    if (hitTestChildren(result, position: position) || hitTestSelf(position)) {
      result.add(BoxHitTestEntry(this, position));
      return true;
    }
    return false;
  }
}

/// Box shadows cast OUTSIDE a rounded box only, as CSS paints `box-shadow` —
/// Flutter's [BoxDecoration] would also darken a box with no fill from
/// inside. [lift] scales every shadow's alpha (0 at rest draws nothing).
/// [fill] is the row face's `--surface` (the ghost face's `--hover`), under
/// the target; [edge] the `--lift-edge` hairline, 1px outside the box and
/// over the shadows (first in CSS's list); [inset] the chrome pair's 1px
/// inner top light; [rule] a ruled row's divider, drawn at REST across the
/// box's foot and fading as it lifts — its divider giving way to the edge.
class KitLiftShadowPainter extends CustomPainter {
  final List<BoxShadow> shadows;
  final BorderRadius radius;
  final double lift;
  final Color? fill;
  final Color? inset;
  final Color? edge;
  final Color? rule;

  /// The shadows' box, when it is not the painter's own (a §36 plate reaches
  /// past its row).
  final EdgeInsets outset;

  const KitLiftShadowPainter({
    required this.shadows,
    required this.radius,
    required this.lift,
    this.fill,
    this.inset,
    this.edge,
    this.rule,
    this.outset = EdgeInsets.zero,
  });

  static Color _scaled(Color c, double k) => c.withValues(alpha: c.a * k);

  @override
  void paint(Canvas canvas, Size size) {
    final r = rule;
    if (r != null && lift < 1) {
      canvas.drawRect(
        Rect.fromLTWH(0, size.height - 1, size.width, 1),
        Paint()..color = _scaled(r, 1 - lift),
      );
    }
    if (lift <= 0) return;
    final rect = outset.inflateRect(Offset.zero & size);
    final box = radius.toRRect(rect);
    canvas.save();
    canvas.clipPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(rect.inflate(80))
        ..addRRect(box),
    );
    for (final s in shadows) {
      final shape = radius.toRRect(
        rect.shift(s.offset).inflate(s.spreadRadius),
      );
      if (shape.width <= 0 || shape.height <= 0) continue;
      final p = Paint()..color = _scaled(s.color, lift);
      if (s.blurRadius > 0) {
        p.maskFilter = MaskFilter.blur(BlurStyle.normal, s.blurSigma);
      }
      canvas.drawRRect(shape, p);
    }
    final e = edge;
    if (e != null) {
      canvas.drawDRRect(box.inflate(1), box, Paint()..color = _scaled(e, lift));
    }
    canvas.restore();
    final f = fill;
    if (f != null) canvas.drawRRect(box, Paint()..color = _scaled(f, lift));
    final i = inset;
    if (i != null) {
      canvas.save();
      canvas.clipRRect(box);
      canvas.drawPath(
        Path.combine(
          PathOperation.difference,
          Path()..addRRect(box),
          Path()..addRRect(box.shift(const Offset(0, 1))),
        ),
        Paint()..color = _scaled(i, lift),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(KitLiftShadowPainter old) =>
      old.lift != lift ||
      old.radius != radius ||
      old.fill != fill ||
      old.inset != inset ||
      old.edge != edge ||
      old.rule != rule ||
      old.outset != outset ||
      !identical(old.shadows, shadows);
}

/// The type face (`filter: drop-shadow(...)`): the child's own glyphs cast
/// [shadow] — painted once more beneath itself, blurred and tinted, so text,
/// an icon and a painted glyph alike cast from their shapes and no box shows.
class KitLiftGlyphShadow extends SingleChildRenderObjectWidget {
  final Shadow shadow;
  final double lift;

  const KitLiftGlyphShadow({
    super.key,
    required this.shadow,
    required this.lift,
    super.child,
  });

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderGlyphShadow(shadow, lift);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderObject renderObject,
  ) {
    (renderObject as _RenderGlyphShadow)
      ..shadow = shadow
      ..lift = lift;
  }
}

class _RenderGlyphShadow extends RenderProxyBox {
  _RenderGlyphShadow(this._shadow, this._lift);

  Shadow _shadow;
  set shadow(Shadow v) {
    if (v == _shadow) return;
    _shadow = v;
    markNeedsPaint();
  }

  double _lift;
  set lift(double v) {
    if (v == _lift) return;
    final was = _lift > 0;
    _lift = v;
    if (was != (v > 0)) markNeedsCompositingBitsUpdate();
    markNeedsPaint();
  }

  @override
  bool get alwaysNeedsCompositing => _lift > 0;

  @override
  void paint(PaintingContext context, Offset offset) {
    final c = child;
    if (c == null) return;
    if (_lift > 0) {
      final tint = _shadow.color.withValues(alpha: _shadow.color.a * _lift);
      final sigma = _shadow.blurSigma;
      context.pushColorFilter(
        offset,
        ColorFilter.mode(tint, BlendMode.srcIn),
        (context, o) => context.pushLayer(
          ImageFilterLayer(
            imageFilter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
          ),
          (context, o) => context.paintChild(c, o + _shadow.offset),
          o,
        ),
      );
    }
    context.paintChild(c, offset);
  }
}
