import 'package:flutter/material.dart';

import '../../services/now_playing.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_shadows.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/kit/kit.dart';
import 'reader_prefs.dart';
import 'reader_ui.dart';

export '../../services/now_playing.dart' show listenLoadFailed;

/// The player a source's Listen panel and a letter's Listen both draw
/// (screens/reader.md §Listen follow-along; screens/letters.md §Listen,
/// 5.100.0, ADR-293; web `pages/reader/Player.jsx`). One card and one clock in
/// one place, so the two cannot drift: the letter's copy would otherwise have
/// been the panel's transport written out a second time.
///
/// The audio is the app's player's (component-kit §45, 5.102.0, ADR-295;
/// `services/now_playing.dart`): until then each card made its own
/// `AudioPlayer`, so leaving the source or the letter stopped it. A card
/// draws a [ListenView] of the player — web's `usePlayerView`.

/// What a card draws: the app's player when it holds the card's item, else a
/// waiting card whose Play and seek start the item ([current] false).
class ListenView {
  const ListenView({
    required this.current,
    required this.time,
    required this.duration,
    required this.playing,
    required this.seek,
    required this.toggle,
  });

  /// The app's player holds this card's item.
  final bool current;
  final Duration time;
  final Duration duration;
  final bool playing;

  /// Seconds. On a waiting card it starts the item there.
  final void Function(double seconds) seek;
  final VoidCallback toggle;

  /// The card's view of [np] for [key]: the player's state when it holds
  /// [key]; else this card's waiting state — [knownDuration] (a stored or
  /// probed length, zero when none is measured) and [begin] for Play and a
  /// seek (reader.md §The app's player).
  factory ListenView.of(NowPlaying np, String key,
      {required void Function(double at) begin,
      Duration knownDuration = Duration.zero}) {
    if (np.isCurrent(key)) {
      return ListenView(
        current: true,
        time: np.time,
        duration: np.duration > Duration.zero ? np.duration : knownDuration,
        playing: np.playing,
        seek: (s) => np.seek(s),
        toggle: () => np.toggle(),
      );
    }
    return ListenView(
      current: false,
      time: Duration.zero,
      duration: knownDuration,
      playing: false,
      seek: (s) => begin(s < 0 ? 0 : s),
      toggle: () => begin(0),
    );
  }
}

String listenTime(Duration d) {
  final s = d.inSeconds < 0 ? 0 : d.inSeconds;
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

/// `.player` — the card the transport sits on: the seal and its eyebrow over
/// the title, the track, the times, §14.2's failure slot, back 15 · play ·
/// forward 15, and Speed. [eyebrow] arrives upper-cased: the CALLER cases a
/// caps label (F-33).
class ListenPlayerCard extends StatelessWidget {
  const ListenPlayerCard({
    super.key,
    required this.seal,
    required this.eyebrow,
    required this.title,
    required this.view,
    this.error,
    this.child,
  });

  final Widget seal;
  final String eyebrow;
  final String title;
  final ListenView view;
  final String? error;

  /// Between the transport and Speed: the letter's passage being heard.
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final ui = ReaderUi(context);
    final t = ui.tokens;
    final audio = view;
    final total = audio.duration.inMilliseconds / 1000.0;
    final progress = total == 0
        ? 0.0
        : ((audio.time.inMilliseconds / 1000.0) / total).clamp(0.0, 1.0);
    return Container(
      width: double.infinity,
      // `.player { padding: 22px 18px }` under 680: the Speed track needs
      // the width a phone's card leaves only at 18.
      padding: MediaQuery.sizeOf(context).width <= 680
          ? const EdgeInsets.symmetric(horizontal: 18, vertical: 22)
          : const EdgeInsets.symmetric(horizontal: 28, vertical: 26),
      decoration: BoxDecoration(
        color: ui.card,
        borderRadius: AppRadius.lgR,
        border: Border.all(color: ui.border),
        boxShadow: AppShadows.s2,
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // `.player-top` — the seal, then the eyebrow over the title.
        Row(children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: t.accentSoft,
              border: Border.all(color: t.accentChipBorder),
            ),
            alignment: Alignment.center,
            child: seal,
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(eyebrow, style: KitText.monoCaps(context, letterSpacing: 0.14)),
              const SizedBox(height: 3),
              Text(title,
                  // `.player-title`
                  style: KitText.title(context,
                      role: SerifRole.heading, fontSize: 21, height: 1.15),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis),
            ]),
          ),
        ]),
        const SizedBox(height: 22),
        ui.track(progress,
            onSeek: total == 0 ? null : (f) => audio.seek(f * total)),
        const SizedBox(height: 4),
        // `.player-times` — mono 11 at `--fg-subtle`.
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(listenTime(audio.time),
                style: KitText.monoMeta(context, letterSpacing: 0)),
            Text('-${listenTime(audio.duration - audio.time)}',
                style: KitText.monoMeta(context, letterSpacing: 0)),
          ],
        ),
        // §14.2 under the times, as web draws it.
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Align(
                alignment: Alignment.centerLeft,
                child: KitFailureInline(error!)),
          ),
        const SizedBox(height: 18),
        // `.player-controls` — back 15, play, forward 15, 22 apart.
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          _skip(context, ui, back: true),
          const SizedBox(width: 22),
          // `is-play` (web 13c910c): the play triangle's mass sits left of
          // its box, so it is nudged to the optical centre while the Play
          // glyph shows. Material's triangle already sits 1.5px right of
          // centre; 2px more lands it where web's 3px nudge puts IcoPlay.
          ui.playButton(
            icon: audio.playing ? Icons.pause : Icons.play_arrow,
            nudge: audio.playing ? 0 : 2,
            tooltip: audio.playing ? 'Pause' : 'Play',
            onTap: audio.toggle,
          ),
          const SizedBox(width: 22),
          _skip(context, ui, back: false),
        ]),
        ?child,
        _speedRow(context, ui),
      ]),
    );
  }

  /// `.player-foot` — the Speed row under the controls, over a `--rule`
  /// hairline: its `.pf-label` and kit §34's switch of six rates, one chosen
  /// (reader.md §Playback speed). A reader preference, so nothing is written
  /// to the server and the fill slides on the press. Beside its label on a
  /// desk; on a phone the track takes a line of its own under it, where
  /// beside the label it ran past the card's edge (web `.player-foot
  /// .pf-group`). The one breakpoint, as §6.8's track stacks (CLAUDE.md
  /// §Composition deviations).
  Widget _speedRow(BuildContext context, ReaderUi ui) {
    final p = ReaderPrefs.current.value;
    final label = Text('SPEED', style: KitText.monoCaps(context));
    // Six rates need about 300 of the card; a narrower phone scales the
    // track down rather than drawing it past the card.
    final track = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: KitSlideSwitch<double>(
        label: 'Speed',
        value: p.rate,
        options: [
          for (final r in ReaderPrefs.rates)
            KitSlideOption(r, ReaderPrefs.rateLabel(r)),
        ],
        onChanged: (r) => ReaderPrefs.set(p.copyWith(rate: r)),
      ),
    );
    final stacked =
        MediaQuery.sizeOf(context).width < AppSpacing.compactWidth;
    return Container(
      margin: const EdgeInsets.only(top: 22),
      padding: const EdgeInsets.only(top: 18),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: ui.tokens.rule)),
      ),
      child: stacked
          ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              ExcludeSemantics(child: label),
              const SizedBox(height: AppSpacing.s2),
              track,
            ])
          : Row(children: [
              ExcludeSemantics(child: label),
              const SizedBox(width: AppSpacing.s2),
              Flexible(child: track),
            ]),
    );
  }

  /// `.pbtn` with its `.skip-n` — the circular arrow at `--fg-muted` and the
  /// mono "15" under it. Material has no fifteen-second glyph, so the arrow is
  /// `replay`, mirrored for forward.
  Widget _skip(BuildContext context, ReaderUi ui, {required bool back}) {
    // Web's IcoBack15 and IcoFwd15: until 5.123.0 both drew the retry glyph,
    // whose arrow runs the other way.
    final glyph = KitIcon(back ? Icons.replay_10 : Icons.forward_10,
        size: 26, color: ui.muted);
    // §49's ghost face (F-227): a round hitbox with nothing drawn at rest,
    // shown while it is up.
    return KitLift(
      face: KitLiftFace.ghost,
      radius: BorderRadius.circular(24),
      child: IconButton(
      tooltip: back ? 'Back 15s' : 'Forward 15s',
      onPressed: () => view
          .seek(view.time.inMilliseconds / 1000 + (back ? -15 : 15)),
      icon: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
        glyph,
        Positioned(
          bottom: -4,
          child: Text('15',
              style: KitText.monoMeta(context,
                  fontSize: 8, letterSpacing: 0, color: ui.muted)),
        ),
      ]),
      ),
    );
  }
}
