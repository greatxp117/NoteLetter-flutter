import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../theme/tokens.dart';
import 'kit_back_swipe.dart';
import 'kit_ground.dart';
import 'kit_leave.dart';

// ── §40 Phone: the app navigates as a native app (ADR-309) ─────────────────
//
// A page you DRILL INTO — a shelf, a source, a study program, a settings page,
// the Add page, Support — is PUSHED: it comes in with the platform's own slide
// (iOS's; Android's predictive back), and Back takes it off the same way — or
// the finger does: a swipe to the right that does not begin at the menu's edge
// (`kit_back_swipe.dart`). A DESTINATION — a tab, a drawer row — changes plainly,
// as a native tab bar does: the theme's transitions are zero
// (`app_page_transitions.dart`), and a destination is never pushed.
//
// Until ADR-309 every page change was plain (F-175): the platform's slide had
// carried a page with no ground of its own across the page under it, so one
// page's words slid over the other's. A pushed page now brings its own paper
// ([KitPushPage]), so what slides in covers what it leaves.

/// The one way to move between pages (§40: every route change goes through one
/// function).
class KitNav {
  KitNav._();

  /// Drill into [location]: pushed, so Back (or the swipe back) returns here.
  static void open(BuildContext context, String location, {Object? extra}) {
    GoRouter.of(context).push(location, extra: extra);
  }

  /// The way back to [named], the screen the back control NAMES: off the
  /// stack when that screen is the page beneath (the platform's slide back),
  /// otherwise straight there. A back control's label is a sentence, so it
  /// never pops to a page it did not name — a study session opened from Home
  /// says *Study programs*, and goes there, the page it left sliding off over
  /// it ([KitLeftPage]). The swipe back and Android's back still take the page
  /// off whatever is beneath.
  static void back(BuildContext context, String named) {
    final router = GoRouter.of(context);
    final below = beneath(router);
    if (router.canPop() && below != null && below == Uri.parse(named).path) {
      router.pop();
    } else {
      final left = ModalRoute.of(context) is KitSwipeRoute
          ? KitLeftPage.of(context)
          : null;
      router.go(named);
      left?.slideOff();
    }
  }

  /// The path of the page under the top one, or null when nothing is
  /// pushed: the stack bottom to top is the base location, then each pushed
  /// page, shell by shell (a reader pushed over the app's shell comes last).
  static String? beneath(GoRouter router) {
    final stack = <String>[];
    void walk(List<RouteMatchBase> ms) {
      for (final m in ms) {
        if (m is ImperativeRouteMatch) {
          stack.add(m.matches.uri.path);
        } else if (m is ShellRouteMatch) {
          walk(m.matches);
        } else if (m is RouteMatch && stack.isEmpty) {
          stack.add(m.matchedLocation);
        }
      }
    }

    walk(router.routerDelegate.currentConfiguration.matches);
    return stack.length < 2 ? null : stack[stack.length - 2];
  }
}

/// A page you drill into: the platform's slide and the swipe back, on its own
/// paper (`--surface` under the ground's grain and lattice), so it covers the
/// page it slides over. Used by the router for every drill-down route.
class KitPushPage<T> extends Page<T> {
  final Widget child;

  const KitPushPage({
    required this.child,
    super.key,
    super.name,
    super.arguments,
    super.restorationId,
  });

  @override
  Route<T> createRoute(BuildContext context) => _KitPushRoute<T>(this);
}

class _KitPushRoute<T> extends PageRoute<T>
    with MaterialRouteTransitionMixin<T>
    implements KitSwipeRoute {
  _KitPushRoute(KitPushPage<T> page) : super(settings: page);

  @override
  AnimationController? get swipeController => controller;

  static const _cupertino = CupertinoPageTransitionsBuilder();
  static const _android = PredictiveBackPageTransitionsBuilder();

  KitPushPage<T> get _page => settings as KitPushPage<T>;

  // The platform's, read here and not from the theme: the theme's builders
  // are zero for a destination.
  PageTransitionsBuilder get _builder {
    switch (defaultTargetPlatform) {
      case TargetPlatform.iOS:
      case TargetPlatform.macOS:
        return _cupertino;
      case TargetPlatform.android:
      case TargetPlatform.fuchsia:
      case TargetPlatform.linux:
      case TargetPlatform.windows:
        return _android;
    }
  }

  @override
  Duration get transitionDuration => _builder.transitionDuration;

  @override
  Duration get reverseTransitionDuration =>
      _builder.reverseTransitionDuration;

  @override
  bool get maintainState => true;

  @override
  Widget buildContent(BuildContext context) => ColoredBox(
        color: Tokens.of(context).surface,
        child: KitBackSwipe.route(child: KitGround(child: _page.child)),
      );

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    // Reduced motion: nothing slides; the page cross-fades in, as iOS's own
    // *Prefer Cross-Fade Transitions* does (§40: none of the motion).
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      return FadeTransition(opacity: animation, child: child);
    }
    // iOS's slide, with the swipe back in place of the platform's own, which
    // begins in the menu's edge and so never answered (§40).
    if (identical(_builder, _cupertino)) {
      return kitSwipeSlide(
        route: this,
        animation: animation,
        secondaryAnimation: secondaryAnimation,
        child: child,
      );
    }
    return _builder.buildTransitions<T>(
      this,
      context,
      animation,
      secondaryAnimation,
      child,
    );
  }
}
