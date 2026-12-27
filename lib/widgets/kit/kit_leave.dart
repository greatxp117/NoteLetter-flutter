import 'dart:ui' as ui show Image, ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/scheduler.dart';

import '../../theme/app_motion.dart';
import '../../theme/app_shadows.dart';
import 'kit_d_parts.dart' show KitD;

// ── §40 Leaving ─────────────────────────────────────────────────────────────
//
// What comes in with a motion goes out with one, the way it came (Xavier,
// 2026-12-23: "the dismiss animations are too sudden/nonexistent"). A sheet, a
// dialog, a panel and a page take `--dur-slow`; a popover, a notice and the
// bar's second row `--dur-base`. On the way out the curve is `--ease-in-out`:
// `--ease-quill`, which brings things in, does four fifths of its moving in its
// first 90ms, and played backwards holds still and then drops — both read as a
// cut. The app's own state changes at once, so nothing waits for a picture; what
// is leaving answers nothing. None of it under reduced motion.

/// The curve a thing leaves on.
const Curve kitLeaveCurve = AppMotion.easeInOut;

/// What a dialog or a popover does as it comes and goes: it fades, and drops in
/// from 10 above and lifts back off (`d-lift-off`), or rises from 10 below and
/// settles back (`d-lower`), or only fades.
enum KitComing { drop, rise, fade }

/// A thing that comes and goes by [a]: a fade, and [from]'s 10 points.
class KitComes extends StatelessWidget {
  final Animation<double> a;
  final KitComing from;
  final double by;
  final Widget child;

  const KitComes({
    super.key,
    required this.a,
    this.from = KitComing.drop,
    this.by = 10,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final faded = FadeTransition(opacity: a, child: child);
    if (from == KitComing.fade) return faded;
    final y = from == KitComing.drop ? -by : by;
    return AnimatedBuilder(
      animation: a,
      builder: (context, child) =>
          Transform.translate(offset: Offset(0, y * (1 - a.value)), child: child),
      child: faded,
    );
  }
}

typedef KitStayBuilder = Widget Function(
    BuildContext context, Animation<double> a);

/// Something a page shows while [builder] is given, and is seen to go once it is
/// not: the last thing it built stays, answering nothing, until it has left.
/// What it was built with is what it is drawn with while it goes, so its host
/// may drop the state behind it at once.
class KitStay extends StatefulWidget {
  final KitStayBuilder? builder;
  final Duration duration;
  final Duration? reverseDuration;

  /// Once it has gone (an overlay entry to hide, a row to drop).
  final VoidCallback? onGone;

  const KitStay({
    super.key,
    required this.builder,
    this.duration = AppMotion.durBase,
    this.reverseDuration,
    this.onGone,
  });

  @override
  State<KitStay> createState() => _KitStayState();
}

class _KitStayState extends State<KitStay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this)
    ..addStatusListener(_onStatus);
  late final CurvedAnimation _a = CurvedAnimation(
      parent: _c, curve: AppMotion.easeQuill, reverseCurve: kitLeaveCurve);
  KitStayBuilder? _last;
  bool _here = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _follow();
  }

  @override
  void didUpdateWidget(KitStay old) {
    super.didUpdateWidget(old);
    _follow();
  }

  void _follow() {
    _c.duration = KitD.dur(context, widget.duration);
    _c.reverseDuration =
        KitD.dur(context, widget.reverseDuration ?? widget.duration);
    final b = widget.builder;
    if (b != null) _last = b;
    if ((b != null) == _here) return;
    _here = b != null;
    _here ? _c.forward() : _c.reverse();
  }

  void _onStatus(AnimationStatus s) {
    if (s != AnimationStatus.dismissed || _here || _last == null) return;
    void gone() {
      if (!mounted || _here) return;
      setState(() => _last = null);
      widget.onGone?.call();
    }

    // Under reduced motion it has gone in the frame that closed it.
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) => gone());
    } else {
      gone();
    }
  }

  @override
  void dispose() {
    _a.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final b = _last;
    if (b == null) return const SizedBox.shrink();
    return IgnorePointer(
      ignoring: !_here,
      child: ExcludeFocus(
        excluding: !_here,
        child: ExcludeSemantics(excluding: !_here, child: b(context, _a)),
      ),
    );
  }
}

/// Every dialog's one way in and out (§15, §18): the scrim and, where [blur] is
/// asked for, its 3px come and go with it; the panel by [from]. `showDialog`
/// faded for 150ms with the blur drawn inside the fade, so the page behind
/// snapped sharp in the frame a sheet began to close.
Future<T?> showKitDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  required Color barrierColor,
  bool useRootNavigator = true,
  bool blur = true,
  KitComing from = KitComing.drop,
}) {
  final navigator = Navigator.of(context, rootNavigator: useRootNavigator);
  return navigator.push<T>(_KitDialogRoute<T>(
    context: context,
    builder: builder,
    themes: InheritedTheme.capture(from: context, to: navigator.context),
    barrierColor: barrierColor,
    from: from,
    blur: blur,
    animationStyle:
        AnimationStyle(duration: KitD.dur(context, AppMotion.durSlow)),
    traversalEdgeBehavior: TraversalEdgeBehavior.closedLoop,
  ));
}

class _KitDialogRoute<T> extends DialogRoute<T> {
  final KitComing from;
  final bool blur;

  _KitDialogRoute({
    required super.context,
    required super.builder,
    required super.themes,
    required super.barrierColor,
    required super.animationStyle,
    required super.traversalEdgeBehavior,
    required this.from,
    required this.blur,
  });

  CurvedAnimation? _a;

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (_a?.parent != animation) {
      _a?.dispose();
      _a = CurvedAnimation(
          parent: animation,
          curve: AppMotion.easeQuill,
          reverseCurve: kitLeaveCurve);
    }
    final a = _a!;
    final panel = KitComes(a: a, from: from, child: child);
    if (!blur) return panel;
    return AnimatedBuilder(
      animation: a,
      builder: (context, child) => BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 3 * a.value, sigmaY: 3 * a.value),
        child: child,
      ),
      child: panel,
    );
  }

  @override
  void dispose() {
    _a?.dispose();
    super.dispose();
  }
}

/// §15's sheet docked at a phone's foot: up from the foot, and back down to it,
/// the page behind blurred 3 as far as the sheet has come (web's scrim blurs at
/// every size). Over the whole screen, on the root navigator: on the shell's
/// own the sheet sat between the app header and a live tab bar (kit §30: an open
/// overlay's scrim covers the bar), and the shorter space clipped its body.
Future<T?> showKitSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  required Color barrierColor,
  bool enableDrag = true,
}) {
  final navigator = Navigator.of(context, rootNavigator: true);
  final words = MaterialLocalizations.of(context);
  final still = KitD.dur(context, AppMotion.durSlow);
  return navigator.push<T>(_KitSheetRoute<T>(
    builder: builder,
    capturedThemes:
        InheritedTheme.capture(from: context, to: navigator.context),
    isScrollControlled: true,
    useSafeArea: true,
    enableDrag: enableDrag,
    backgroundColor: const Color(0x00000000),
    elevation: 0,
    modalBarrierColor: barrierColor,
    barrierLabel: words.scrimLabel,
    barrierOnTapHint: words.scrimOnTapHint(words.bottomSheetLabel),
    sheetAnimationStyle: AnimationStyle(
      duration: still,
      reverseDuration: still,
      curve: AppMotion.easeQuill,
      reverseCurve: kitLeaveCurve,
    ),
  ));
}

class _KitSheetRoute<T> extends ModalBottomSheetRoute<T> {
  _KitSheetRoute({
    required super.builder,
    required super.capturedThemes,
    required super.isScrollControlled,
    required super.useSafeArea,
    required super.enableDrag,
    required super.backgroundColor,
    required super.elevation,
    required super.modalBarrierColor,
    required super.barrierLabel,
    required super.barrierOnTapHint,
    required super.sheetAnimationStyle,
  });

  @override
  Widget buildModalBarrier() {
    final a = animation!;
    return AnimatedBuilder(
      animation: a,
      builder: (context, child) => BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 3 * a.value, sigmaY: 3 * a.value),
        child: child,
      ),
      child: super.buildModalBarrier(),
    );
  }
}

/// The page a back control leaves when the page it names is not the one beneath
/// (`KitNav.back`): the router puts the named page in its place in one frame, so
/// a picture of the one left slides off over it, as a popped page does.
class KitLeftPage {
  final ui.Image _image;
  final OverlayState _overlay;
  KitLeftPage._(this._image, this._overlay);

  /// The page [context] is on, as it stands; null where there is none to draw
  /// (reduced motion, a page that is not a pushed one).
  static KitLeftPage? of(BuildContext context) {
    if (KitD.still(context)) return null;
    final box =
        ModalRoute.of(context)?.subtreeContext?.findRenderObject();
    final overlay = Navigator.maybeOf(context)?.overlay;
    if (box is! RenderRepaintBoundary || overlay == null || !box.hasSize) {
      return null;
    }
    var painted = true;
    assert(() {
      painted = !box.debugNeedsPaint;
      return true;
    }());
    if (!painted || box.size.isEmpty) return null;
    return KitLeftPage._(
        box.toImageSync(pixelRatio: MediaQuery.devicePixelRatioOf(context)),
        overlay);
  }

  void slideOff() {
    if (!_overlay.mounted) {
      _image.dispose();
      return;
    }
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => Positioned.fill(
        child: IgnorePointer(
          child: ExcludeSemantics(
            child: _SlidesOff(image: _image, onGone: () => entry.remove()),
          ),
        ),
      ),
    );
    _overlay.insert(entry);
  }
}

class _SlidesOff extends StatefulWidget {
  final ui.Image image;
  final VoidCallback onGone;
  const _SlidesOff({required this.image, required this.onGone});

  @override
  State<_SlidesOff> createState() => _SlidesOffState();
}

class _SlidesOffState extends State<_SlidesOff>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: AppMotion.durSlow)
        ..addStatusListener((s) {
          if (s == AnimationStatus.completed) widget.onGone();
        })
        ..forward();
  late final Animation<Offset> _at =
      Tween(begin: Offset.zero, end: const Offset(1, 0))
          .animate(CurvedAnimation(parent: _c, curve: kitLeaveCurve));

  @override
  void dispose() {
    _c.dispose();
    widget.image.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SlideTransition(
        key: const ValueKey('kit-left-page'),
        position: _at,
        child: DecoratedBox(
          decoration: const BoxDecoration(boxShadow: AppShadows.s3),
          child: RawImage(image: widget.image, fit: BoxFit.fill),
        ),
      );
}
