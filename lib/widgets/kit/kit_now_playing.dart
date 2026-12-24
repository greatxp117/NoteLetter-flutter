import 'dart:async' show scheduleMicrotask;

import 'package:flutter/material.dart';
import 'package:visibility_detector/visibility_detector.dart';

import '../../services/now_playing.dart';
import '../../theme/app_radius.dart';
import '../../theme/tokens.dart';
import 'kit_failure.dart';
import 'kit_lift.dart';
import 'kit_shell.dart' show KitQuill, KitShellCompact;
import 'kit_text.dart';
import 'kit_icon.dart';

/// §45 — *Now playing* (5.102.0, ADR-295; web `NowPlayingBar`, `.np-bar`).
///
/// The app's player ([NowPlaying]) outlives the screen that started it. While
/// it holds an item, this one-line bar is drawn at the foot of the main pane
/// on every screen — above the tab bar on a phone — unless the item's own
/// card is on screen ([KitNowPlayingCard]): one transport per item per
/// screen. It takes its own height, so it covers nothing.
///
/// Required parts, in order: the progress rule along its top edge (no handle,
/// not seekable); the artwork, else the item's seal; what it is over its
/// title, together one button that opens the item; Back 15 (above 680 only),
/// play/pause and close. A failure the player meets is §14.2's inline
/// rejection in the title's place.
class NowPlayingBar extends StatelessWidget {
  const NowPlayingBar({super.key, required this.onOpen, this.player});

  /// Opens the item: a source at its Listen section, a letter on Letters.
  final ValueChanged<NowPlayingItem> onOpen;

  /// The player; the app's by default.
  final NowPlaying? player;

  /// Back 15 is not drawn at 680 or narrower (web `.np-back`).
  static const double backMin = 680;

  @override
  Widget build(BuildContext context) {
    final np = player ?? NowPlaying.instance;
    return ListenableBuilder(
      listenable: np,
      builder: (context, _) {
        final item = np.item;
        if (item == null || np.cardOnScreen) return const SizedBox.shrink();
        return _Bar(np: np, item: item, onOpen: onOpen);
      },
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.np, required this.item, required this.onOpen});

  final NowPlaying np;
  final NowPlayingItem item;
  final ValueChanged<NowPlayingItem> onOpen;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final total = np.duration.inMilliseconds;
    final progress =
        total > 0 ? (np.time.inMilliseconds / total).clamp(0.0, 1.0) : 0.0;
    final title = item.title.isEmpty ? 'Untitled' : item.title;
    final wide = MediaQuery.sizeOf(context).width > NowPlayingBar.backMin;
    // Below the pane's foot on a screen with no tab bar (the reader on a
    // phone) the home indicator's inset is the bar's to keep.
    final inset = MediaQuery.paddingOf(context).bottom;
    // A phone on its side: the fill runs to the screen's edges, as the tab
    // bar's does; the player stands inside the safe area.
    final sides = KitShellCompact.sidesOf(context);
    return Semantics(
      container: true,
      label: 'Now playing',
      child: Stack(clipBehavior: Clip.none, children: [
        Container(
          key: const ValueKey('np-bar'),
          padding: EdgeInsets.fromLTRB(
              12 + sides.left, 10, 14 + sides.right, 10 + inset),
          decoration: BoxDecoration(
            color: t.surface,
            border: Border(top: BorderSide(color: t.border)),
          ),
          child: Row(children: [
            _Art(item: item),
            const SizedBox(width: 12),
            Expanded(
              child: Semantics(
                button: true,
                label: 'Open $title',
                excludeSemantics: true,
                // §49's row face (`.np-open`, F-227): a surface card with the
                // edge while it is up, 6 of side room past its own 4.
                child: KitLift(
                  face: KitLiftFace.row,
                  radius: AppRadius.smR,
                  room: 6,
                  child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    key: const ValueKey('np-open'),
                    borderRadius: AppRadius.smR,
                    hoverColor: t.surfaceSunken,
                    onTap: () => onOpen(item),
                    child: Padding(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(item.eyebrow.toUpperCase(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              softWrap: false,
                              style: KitText.monoCaps(context,
                                  letterSpacing: 0.14)),
                          const SizedBox(height: 2),
                          np.error != null
                              ? KitFailureInline(np.error!, oneLine: true)
                              : Text(title,
                                  key: const ValueKey('np-title'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  softWrap: false,
                                  style: KitText.title(context,
                                      fontSize: 15, height: 1.25)),
                        ],
                      ),
                    ),
                  ),
                ),
                ),
              ),
            ),
            if (wide) ...[
              const SizedBox(width: 12),
              _Btn(
                tooltip: 'Back 15s',
                semantics: 'Back 15 seconds',
                onTap: () => np.skip(-nowPlayingSkip),
                child: KitIcon(Icons.replay_10, size: 22, color: t.fgMuted),
              ),
            ],
            const SizedBox(width: 12),
            _Play(playing: np.playing, onTap: np.toggle),
            const SizedBox(width: 12),
            _Btn(
              tooltip: 'Close',
              semantics: 'Close the player',
              onTap: np.stop,
              child: KitIcon(Icons.close, size: 18, color: t.fgMuted),
            ),
          ]),
        ),
        // `.np-rule` — 2px at `top: -1px`, over the bar's own border.
        Positioned(
          left: 0,
          right: 0,
          top: -1,
          height: 2,
          child: ColoredBox(
            color: t.rule,
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: FractionallySizedBox(
                key: const ValueKey('np-fill'),
                widthFactor: progress,
                heightFactor: 1,
                child: ColoredBox(color: t.accent),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

/// `.np-art` — the source's thumbnail, 40×40 at `--r-sm` on
/// `--surface-sunken`; else (no artwork, or one that will not load) the
/// item's seal: `.np-seal`, round, `--accent-soft` with a 1px
/// `--accent-chip-border`, the glyph 18 in `--seal`.
class _Art extends StatelessWidget {
  const _Art({required this.item});

  final NowPlayingItem item;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final seal = Container(
      key: const ValueKey('np-seal'),
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: t.accentSoft,
        border: Border.all(color: t.accentChipBorder),
      ),
      alignment: Alignment.center,
      child: item.kind == NowPlayingKind.letter
          ? KitIcon(Icons.headset_outlined, size: 18, color: t.seal)
          : KitQuill(size: 18, color: t.seal),
    );
    final art = item.artwork;
    if (art == null || art.isEmpty) return seal;
    return ClipRRect(
      borderRadius: AppRadius.smR,
      child: Container(
        key: const ValueKey('np-art'),
        width: 40,
        height: 40,
        color: t.surfaceSunken,
        child: Image.network(
          art,
          fit: BoxFit.cover,
          errorBuilder: (context, _, _) => seal,
        ),
      ),
    );
  }
}

/// `.np-btn` — 36×36, the glyph at `--fg-muted`.
class _Btn extends StatelessWidget {
  const _Btn(
      {required this.tooltip,
      required this.semantics,
      required this.onTap,
      required this.child});

  final String tooltip;
  final String semantics;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: semantics,
        excludeSemantics: true,
        child: Tooltip(
          message: tooltip,
          // §49's ghost face (`.np-btn`, F-227): its round hitbox shows while
          // it is up.
          child: KitLift(
            face: KitLiftFace.ghost,
            radius: BorderRadius.circular(18),
            child: Material(
              type: MaterialType.transparency,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onTap,
                child: SizedBox(
                    width: 36, height: 36, child: Center(child: child)),
              ),
            ),
          ),
        ),
      );
}

/// `.np-play` — 40×40, round, `--accent`, the glyph 18 in `--accent-fg`;
/// the play triangle nudged right of its box's centre, as `.is-play`.
class _Play extends StatelessWidget {
  const _Play({required this.playing, required this.onTap});

  final bool playing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final label = playing ? 'Pause' : 'Play';
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        // §49: the accent disc casts the lift shadow (ground).
        child: KitLift(
          radius: BorderRadius.circular(20),
          child: Material(
          key: const ValueKey('np-play'),
          color: t.accent,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            hoverColor: t.accentHover,
            onTap: onTap,
            child: SizedBox(
              width: 40,
              height: 40,
              child: Center(
                child: Padding(
                  padding: EdgeInsets.only(left: playing ? 0 : 2),
                  child: KitIcon(playing ? Icons.pause : Icons.play_arrow,
                      size: 18, color: t.accentFg),
                ),
              ),
            ),
          ),
        ),
        ),
      ),
    );
  }
}

/// The foot of a pane: its routed view, then the bar under it, so the bar
/// takes its own height and covers nothing. While the bar shows, the pane
/// gives the bottom inset to it (the home indicator, where no tab bar has
/// taken it).
class KitNowPlayingFoot extends StatelessWidget {
  const KitNowPlayingFoot(
      {super.key, required this.child, required this.onOpen, this.player});

  final Widget child;
  final ValueChanged<NowPlayingItem> onOpen;
  final NowPlaying? player;

  @override
  Widget build(BuildContext context) {
    final np = player ?? NowPlaying.instance;
    return ListenableBuilder(
      listenable: np,
      builder: (context, _) {
        final showing = np.item != null && !np.cardOnScreen;
        final mq = MediaQuery.of(context);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // One MediaQuery either way: the page under the bar keeps its
            // place in the tree, so a bar appearing never builds the page
            // again from nothing (it would lose its scroll and its state).
            Expanded(
              child: MediaQuery(
                data: showing
                    ? mq.copyWith(
                        padding: mq.padding.copyWith(bottom: 0),
                        viewPadding: mq.viewPadding.copyWith(bottom: 0))
                    : mq,
                child: child,
              ),
            ),
            NowPlayingBar(onOpen: onOpen, player: np),
          ],
        );
      },
    );
  }
}

/// A card that is the full player for [itemKey] (a source's Listen card, an
/// opened letter's): it tells the player whether any part of it is on
/// screen, so the bar stands down while it is (§45; web
/// `useNowPlayingCard`'s IntersectionObserver).
class KitNowPlayingCard extends StatefulWidget {
  const KitNowPlayingCard(
      {super.key, required this.itemKey, required this.child, this.player});

  final String itemKey;
  final Widget child;
  final NowPlaying? player;

  @override
  State<KitNowPlayingCard> createState() => _KitNowPlayingCardState();
}

class _KitNowPlayingCardState extends State<KitNowPlayingCard> {
  bool _shown = false;
  late String _key = widget.itemKey;

  NowPlaying get _np => widget.player ?? NowPlaying.instance;

  /// The detector's word, after a frame: the player is told at once.
  void _show(bool v) {
    if (v == _shown) return;
    _shown = v;
    _np.setCardOnScreen(_key, v);
  }

  /// A change made while the tree is being built or taken down: the player
  /// (and the bar listening to it) is told once that is over.
  void _tellLater(NowPlaying np, String key, bool v) =>
      scheduleMicrotask(() => np.setCardOnScreen(key, v));

  @override
  void didUpdateWidget(KitNowPlayingCard old) {
    super.didUpdateWidget(old);
    if (old.itemKey != widget.itemKey && _shown) {
      _tellLater(_np, _key, false);
      _key = widget.itemKey;
      _tellLater(_np, _key, true);
    } else {
      _key = widget.itemKey;
    }
  }

  @override
  void dispose() {
    // A card that goes is no longer on screen — told now, since the
    // detector's last word can arrive after the card is gone.
    if (_shown) {
      _shown = false;
      _tellLater(_np, _key, false);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => VisibilityDetector(
        // Unique per card: two cards for one item may both be mounted.
        key: ValueKey('np-card-$_key-${identityHashCode(this)}'),
        onVisibilityChanged: (info) {
          if (!mounted) return;
          _show(info.visibleFraction > 0);
        },
        child: widget.child,
      );
}
