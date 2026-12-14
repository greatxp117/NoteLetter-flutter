import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/activity_item.dart';
import '../models/notification_channel.dart';
import '../services/firestore_service.dart';
import '../state/activity_notifier.dart';
import '../state/auth_notifier.dart';
import '../theme/app_radius.dart';
import '../theme/app_shadows.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'kit/kit_icon.dart';

enum ToastType { success, error, info }

/// The transient on-screen answer to an action the reader just took — the
/// reference's `ToastHost` (`src/shell/notify.jsx`).
///
/// **Every colour is a token, and the level colours are the reference's
/// `LEVEL_COLOR`**: success `--positive`, error `--critical-text`, info
/// `--fg-muted`, on a `--surface` card with a `--border` hairline and a 3px
/// level rule down the leading edge. Until 2026-10-05 this drew
/// `Colors.green.shade400` / `Colors.red.shade400` — Material palette steps in
/// no token file, identical in both themes — and `--accent` for info, which is
/// the colour the reference spent 4.30.0 (ADR-067) taking OFF its own toast:
/// a completed action and a failed one must not arrive in two shades of the
/// same hue. No gate could see it: LITERAL reads hex constructors and a
/// `Colors.green` is a name.
class AppToast {
  static void show(
    BuildContext context,
    String message, {
    ToastType type = ToastType.info,
  }) {
    final t = Tokens.of(context);

    final (Color level, IconData iconData) = switch (type) {
      ToastType.success => (t.positive, Icons.check_circle_outline),
      ToastType.error => (t.criticalText, Icons.error_outline),
      ToastType.info => (t.fgMuted, Icons.notifications_none),
    };

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 4),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.all(16),
          padding: EdgeInsets.zero,
          backgroundColor: Colors.transparent,
          elevation: 0,
          content: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: t.surface,
              border: Border.all(color: t.border),
              borderRadius: AppRadius.mdR,
              boxShadow: AppShadows.s3,
            ),
            // The level rule is a child, not a `Border(left:)`: Flutter draws
            // a rounded border only when every side has the same colour.
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ColoredBox(color: level, child: const SizedBox(width: 3)),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 1),
                            child: KitIcon(iconData, color: level, size: 16),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              message,
                              style: TextStyle(
                                fontFamily: AppTheme.fontSans,
                                color: t.fg,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
  }
}

/// One toast the host is showing: an activity event's title and sentence.
class _Raised {
  final String id;
  final String level;
  final String title;
  final String? text;
  const _Raised(this.id, this.level, this.title, this.text);
}

/// The on-screen channel (`spec/screens/activity.md` §Toasts and unread,
/// ADR-014; F-213) — the reference's `ToastHost` (`shell/notify.jsx`): a
/// newly-arriving activity event whose level an ENABLED `onscreen` channel
/// subscribes to raises a toast with the feed row's own title and sentence
/// ([activityDetail]). At most four stand, newest on top; they go together six
/// seconds after the last change, or one at a time from its ×.
///
/// Above every route (`app.dart`'s builder), with its own subscriptions to the
/// reader's channels and the feed (50, as the reference's). Both are
/// deliberately quiet (INV-24 asks why): a refused channel read means no
/// toasts, which is the same as having no onscreen channel, and the channel
/// screen draws that failure itself; a refused feed has nothing on screen to
/// replace, and the Activity screen draws it. A toast about not being able to
/// toast is a loop.
///
/// Not [AppToast.show]: that is the answer to a control the reader pressed.
class ActivityToastHost extends StatefulWidget {
  final Widget child;
  const ActivityToastHost({super.key, required this.child});

  /// How long the toasts stand after the last change (the reference's 6000).
  static const stand = Duration(seconds: 6);

  /// How many stand at once (the reference's `slice(0, 4)`).
  static const most = 4;

  @override
  State<ActivityToastHost> createState() => _ActivityToastHostState();
}

class _ActivityToastHostState extends State<ActivityToastHost> {
  final _feed = ToastFeed();
  Set<String> _levels = const {};
  List<_Raised> _toasts = const [];
  StreamSubscription<List<NotificationChannel>>? _channelSub;
  StreamSubscription<List<ActivityItem>>? _feedSub;
  Timer? _timer;
  String? _uid;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final uid = context.watch<AuthNotifier?>()?.user?.uid;
    if (uid == _uid) return;
    _uid = uid;
    _stop();
    if (uid == null) return;
    _channelSub = FirestoreService.instance
        .subscribeNotificationChannels()
        .listen((list) => _levels = onscreenLevels(list), onError: (_) {});
    _feedSub = FirestoreService.instance
        .subscribeActivity(maxItems: 50)
        .listen(_arrive, onError: (_) {});
  }

  void _arrive(List<ActivityItem> items) {
    final fresh = _feed.arrive(items, _levels);
    if (fresh.isEmpty || !mounted) return;
    _set([
      for (final i in fresh)
        _Raised(i.id, i.level, i.title, activityDetail(i)),
      ..._toasts,
    ].take(ActivityToastHost.most).toList());
  }

  /// Every change starts the six seconds again, as the reference's effect
  /// over `[toasts]` does.
  void _set(List<_Raised> next) {
    setState(() => _toasts = next);
    _timer?.cancel();
    if (next.isEmpty) return;
    _timer = Timer(ActivityToastHost.stand, () {
      if (mounted) setState(() => _toasts = const []);
    });
  }

  void _dismiss(String id) =>
      _set([for (final t in _toasts) if (t.id != id) t]);

  void _stop() {
    _channelSub?.cancel();
    _feedSub?.cancel();
    _channelSub = null;
    _feedSub = null;
    _timer?.cancel();
    _feed.reset();
    _levels = const {};
    _toasts = const [];
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_toasts.isEmpty) return widget.child;
    final inset = MediaQuery.viewPaddingOf(context);
    return Stack(
      children: [
        widget.child,
        Positioned(
          right: 20 + inset.right,
          bottom: 20 + inset.bottom,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: math.min(
                  360, MediaQuery.sizeOf(context).width - 40 - inset.horizontal),
            ),
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final (i, t) in _toasts.indexed) ...[
                    if (i > 0) const SizedBox(height: 10),
                    ActivityToastCard(
                      key: ValueKey(t.id),
                      level: t.level,
                      title: t.title,
                      text: t.text,
                      onDismiss: () => _dismiss(t.id),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// One on-screen toast: the level's token as a 3px rule and a 16px glyph, the
/// event's title, the feed row's sentence under it, and a × (the reference's
/// card in `ToastHost`). The level colours are the feed node's status tokens
/// (4.30.0, ADR-067): error `--critical-text`, warning `--warning`, success
/// `--positive`, info `--fg-muted`.
class ActivityToastCard extends StatelessWidget {
  final String level;
  final String title;
  final String? text;
  final VoidCallback onDismiss;

  const ActivityToastCard({
    super.key,
    required this.level,
    required this.title,
    this.text,
    required this.onDismiss,
  });

  /// The level's token and glyph. An unknown level draws as info, never as
  /// the accent (ADR-067: the accent is no status).
  static (Color, IconData) levelLook(Tokens t, String level) => switch (level) {
        'error' => (t.criticalText, Icons.warning_amber_rounded),
        'warning' => (t.warning, Icons.warning_amber_rounded),
        'success' => (t.positive, Icons.check),
        _ => (t.fgMuted, Icons.notifications_none),
      };

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final (color, glyph) = levelLook(t, level);
    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: t.surface,
          border: Border.all(color: t.border),
          borderRadius: AppRadius.mdR,
          boxShadow: AppShadows.s3,
        ),
        // The level rule is a child, not a `Border(left:)`: Flutter draws a
        // rounded border only when every side has the same colour.
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ColoredBox(color: color, child: const SizedBox(width: 3)),
              Flexible(
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: KitIcon(glyph, color: color, size: 16),
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: TextStyle(
                                fontFamily: AppTheme.fontSans,
                                color: t.fg,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (text != null) ...[
                              const SizedBox(height: 2),
                              Text(
                                text!,
                                style: TextStyle(
                                  fontFamily: AppTheme.fontSans,
                                  color: t.fgMuted,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Semantics(
                        button: true,
                        label: 'Dismiss',
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: onDismiss,
                          child: ExcludeSemantics(
                            child: KitIcon(Icons.close, size: 14, color: t.fgMuted),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
