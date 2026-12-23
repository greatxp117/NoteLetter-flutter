import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoPageTransition;
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../theme/app_motion.dart';
import 'kit_d_frame.dart' show KitPageTools;
import 'kit_d_parts.dart' show KitD;
import 'kit_shell.dart' show KitShellCompact;

// ── §40 Phone: the swipe back ───────────────────────────────────────────────
//
// Two swipes to the right, told apart by where the finger lands (Xavier,
// 2026-12-22: *"a swipe from the edge should open the menu as currently, but a
// swipe back, not from the edge, should go back in the navigation tree, which
// does not happen"*):
//
// - **From the edge** (the drawer's own 20 points) the menu opens. It is the
//   Scaffold's gesture and nothing here competes for it.
// - **From anywhere else** the page goes back. The platform's own back gesture
//   began in the same 20 points, so inside the shell the drawer always won and
//   no swipe went back at all.
//
// A PUSHED page follows the finger, as the platform's does, and lets go past
// halfway or on a flick. A page with nothing under it (a shelf opened by a
// link, a conversation in Ask) has nothing to show beneath the finger, so the
// swipe takes its back control's way on release: up the tree, to the screen
// the control names.

/// A route whose page can be dragged off by the finger: it hands the swipe its
/// own transition controller, which a [TransitionRoute] keeps to itself.
abstract interface class KitSwipeRoute {
  AnimationController? get swipeController;
}

/// True where the platform's page follows the finger. Android's own back
/// gesture is the system's, drawn by the system, so there the swipe goes back
/// on release and the platform's transition plays.
bool get _follows =>
    defaultTargetPlatform == TargetPlatform.iOS ||
    defaultTargetPlatform == TargetPlatform.macOS;

/// The swipe back over [child]. The router's pushed page wraps itself in one
/// ([follow]); every D page wraps itself in another for the pages that have
/// nothing beneath them, with its back control's way as [onBack]. Only one of
/// the two ever answers a touch.
class KitBackSwipe extends StatefulWidget {
  final Widget child;

  /// The back control's way, for a page with nothing under it.
  final VoidCallback? onBack;

  /// This is the pushed page's own swipe: it moves the route.
  final bool follow;

  const KitBackSwipe({super.key, required this.child, this.onBack})
      : follow = false;

  const KitBackSwipe.route({super.key, required this.child})
      : follow = true,
        onBack = null;

  /// The drawer's edge (Material's `_kEdgeDragWidth`), past the side the
  /// sensor housing takes on a phone on its side.
  static const double edge = 20;

  @override
  State<KitBackSwipe> createState() => _KitBackSwipeState();
}

class _KitBackSwipeState extends State<KitBackSwipe> {
  late final _RightwardDrag _drag = _RightwardDrag(debugOwner: this)
    ..onStart = _start
    ..onUpdate = _update
    ..onEnd = _end
    ..onCancel = _cancel;

  /// The pointer a [KitSwipeShield] under the finger has claimed.
  static int? _shielded;

  _Follow? _following;

  /// How far a swipe that does not move the page has come.
  double _dx = 0;

  @override
  void dispose() {
    _drag.dispose();
    final f = _following;
    if (f != null) {
      // Disposed mid-drag: the navigator must not go on believing in it.
      WidgetsBinding.instance.addPostFrameCallback((_) => f.abandon());
    }
    super.dispose();
  }

  /// The route is one whose own swipe answers for it.
  static bool _routeAnswers(ModalRoute<Object?>? r) =>
      r != null && r is KitSwipeRoute && r.popGestureEnabled;

  bool _enabled(PointerDownEvent e) {
    if (e.kind != PointerDeviceKind.touch || e.pointer == _shielded) {
      return false;
    }
    // Something is dropped over the page (its sheet, its settings): that is
    // what a gesture there is about.
    if (KitPageTools.instance.scrim.value != null) return false;
    // The menu's edge. Wider than 1024 there is no drawer, and none to leave
    // it to.
    if (KitD.chrome(context)) {
      final side = MediaQuery.paddingOf(context).left +
          KitShellCompact.sidesOf(context).left;
      if (e.position.dx <= KitBackSwipe.edge + side) return false;
    }
    final r = ModalRoute.of(context);
    if (widget.follow) return _routeAnswers(r);
    if (_routeAnswers(r) || !(r?.isCurrent ?? true)) return false;
    if (!(r?.animation?.isCompleted ?? true)) return false;
    return widget.onBack != null ||
        (GoRouter.maybeOf(context)?.canPop() ?? false);
  }

  void _start(DragStartDetails d) {
    _dx = 0;
    if (!widget.follow || !_follows) return;
    final r = ModalRoute.of(context);
    if (r is! KitSwipeRoute || !_routeAnswers(r)) return;
    final c = (r as KitSwipeRoute).swipeController;
    final navigator = r?.navigator;
    if (c == null || navigator == null) return;
    _following = _Follow(route: r!, navigator: navigator, controller: c);
  }

  void _update(DragUpdateDetails d) {
    final dx = d.primaryDelta ?? 0;
    _dx += dx;
    _following?.move(dx / _width);
  }

  void _end(DragEndDetails d) {
    final v = d.velocity.pixelsPerSecond.dx / _width;
    final f = _following;
    _following = null;
    if (f != null) {
      f.end(v);
      return;
    }
    // A flick, or a drag past a third of the page — and never one that was
    // let go on its way back.
    if (v < 0 || (v < _Follow.fling && _dx < _width / 3)) return;
    final router = GoRouter.maybeOf(context);
    final r = ModalRoute.of(context);
    if (r?.popDisposition == RoutePopDisposition.doNotPop) {
      // The page asks before it is left: put the question, never go past it.
      r!.navigator?.maybePop();
    } else if (r?.settings is! Page && widget.onBack != null) {
      // Over the router's pages, not one of them (the letter's sheet): its own
      // way back is the only one that is certainly its own.
      widget.onBack!();
    } else if (router != null && router.canPop()) {
      router.pop();
    } else if (widget.follow) {
      Navigator.of(context).maybePop();
    } else {
      widget.onBack?.call();
    }
  }

  void _cancel() {
    _following?.end(0);
    _following = null;
  }

  double get _width {
    final w = context.size?.width ?? 0;
    return w > 0 ? w : 390;
  }

  @override
  Widget build(BuildContext context) => Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (e) {
          if (_enabled(e)) _drag.addPointer(e);
        },
        child: widget.child,
      );
}

/// A surface whose own sideways drag is not the page's: the shelf map's
/// canvas (a drag pans it) and the speed reader's stage (a held finger that
/// drifts must not turn the page). A sideways scroller needs none — it is
/// under the finger first, and wins.
class KitSwipeShield extends StatelessWidget {
  final Widget child;
  const KitSwipeShield({super.key, required this.child});

  @override
  Widget build(BuildContext context) => Listener(
        behavior: HitTestBehavior.translucent,
        // Deeper than the page's, so it hears the touch first.
        onPointerDown: (e) => _KitBackSwipeState._shielded = e.pointer,
        child: child,
      );
}

/// A sideways drag that only ever begins to the RIGHT: a leftward one is
/// nobody's here, and must not take a touch from what it began on.
class _RightwardDrag extends HorizontalDragGestureRecognizer {
  _RightwardDrag({super.debugOwner});

  @override
  bool hasSufficientGlobalDistanceToAccept(
          PointerDeviceKind pointerDeviceKind, double? deviceTouchSlop) =>
      globalDistanceMoved > computeHitSlop(pointerDeviceKind, gestureSettings);

  @override
  String get debugDescription => 'swipe back';
}

/// The page under the finger. What the platform's own back gesture does with
/// its route (`CupertinoRouteTransitionMixin`), for a drag that may begin
/// anywhere: it lets go where the platform's does, and settles over what is left
/// of the way, slowing as it goes.
class _Follow {
  final ModalRoute<Object?> route;
  final NavigatorState navigator;
  final AnimationController controller;

  /// Page widths a second.
  static const double fling = 1;

  _Follow({
    required this.route,
    required this.navigator,
    required this.controller,
  }) {
    navigator.didStartUserGesture();
  }

  void move(double by) => controller.value -= by;

  /// [AppMotion.durSlow] for most of a page's width, less for less.
  static Duration _over(double way) => AppMotion.durSlow *
      math.max(0.45, math.min(1, way * 1.4));

  void end(double velocity) {
    final current = route.isCurrent;
    final bool stay;
    if (!current) {
      // Navigated away under the finger: on or off with the stack.
      stay = route.isActive;
    } else if (velocity.abs() >= fling) {
      stay = velocity <= 0;
    } else {
      stay = controller.value > 0.5;
    }
    if (!stay) {
      if (current) navigator.pop();
      if (controller.isAnimating) {
        controller.animateBack(0,
            duration: _over(controller.value), curve: AppMotion.easeOut);
      }
    }
    // Staying, or a page that would not go yet: the Reader asks about unsaved
    // edits before it leaves (`onExit`), and a page left halfway across the
    // screen behind the question reads as broken. If the answer is yes the
    // route leaves from wherever it stands.
    if (stay || (route.isCurrent && !controller.isAnimating)) {
      controller.animateTo(1,
          duration: _over(1 - controller.value), curve: AppMotion.easeOut);
    }
    if (!controller.isAnimating) {
      navigator.didStopUserGesture();
      return;
    }
    // The gesture is over when the page has settled, so the transition does
    // not change its curve in mid-flight — the Reader's leaving, granted a
    // moment later, turns it round while it is still moving.
    late final AnimationStatusListener done;
    done = (status) {
      if (status.isAnimating) return;
      controller.removeStatusListener(done);
      navigator.didStopUserGesture();
    };
    controller.addStatusListener(done);
  }

  void abandon() {
    if (navigator.mounted) navigator.didStopUserGesture();
  }
}

/// The platform's slide with this file's swipe in place of its own, which
/// began in the menu's edge.
Widget kitSwipeSlide({
  required ModalRoute<Object?> route,
  required Animation<double> animation,
  required Animation<double> secondaryAnimation,
  required Widget child,
}) =>
    CupertinoPageTransition(
      primaryRouteAnimation: animation,
      secondaryRouteAnimation: secondaryAnimation,
      linearTransition: route.popGestureInProgress,
      child: child,
    );
