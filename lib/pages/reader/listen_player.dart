import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

import '../../theme/app_radius.dart';
import '../../theme/app_shadows.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/kit/kit.dart';
import 'reader_prefs.dart';
import 'reader_ui.dart';

/// The player a source's Listen panel and a letter's Listen both draw
/// (screens/reader.md §Listen follow-along; screens/letters.md §Listen,
/// 5.100.0, ADR-293; web `pages/reader/Player.jsx`). One card and one clock in
/// one place, so the two cannot drift: the letter's copy would otherwise have
/// been the panel's transport written out a second time.

/// One sentence for every way a recording fails to reach the ear — web's own,
/// word for word. Before it, `setSourceUrl` ran unawaited, so a dead or
/// expired URL drew 0:00 under a Play button that did nothing; and a load that
/// failed after a successful generation was reported as the GENERATION failing
/// (TODO D, 2026-09-22).
const listenLoadFailed = 'This recording could not be loaded.';

/// The audio a Listen player plays and its clock: one [AudioPlayer], where it
/// is, how long it is, whether it plays, and the reader's Speed applied on
/// every change and every load. [onChanged] repaints the owner; [onFailed]
/// hears a source the platform cannot play.
class ListenAudio {
  ListenAudio({required this.onChanged, required this.onFailed}) {
    ReaderPrefs.current.addListener(_onPrefs);
    _applyRate();
    ReaderPrefs.ensureLoaded().then((_) => _onPrefs());
    // The player reports a source it cannot play as an ERROR on these
    // streams. With no `onError` that error was uncaught — a zone error on a
    // device, and no word on the screen.
    void failed(Object _) {
      if (!_disposed) onFailed();
    }

    player.onPositionChanged.listen((p) {
      if (_disposed) return;
      pos = p;
      onChanged();
    }, onError: failed);
    player.onDurationChanged.listen((d) {
      if (_disposed) return;
      dur = d;
      onChanged();
      onDuration?.call();
    }, onError: failed);
    player.onPlayerStateChanged.listen((s) {
      if (_disposed) return;
      playing = s == PlayerState.playing;
      onChanged();
    }, onError: failed);
  }

  final VoidCallback onChanged;
  final VoidCallback onFailed;

  /// Called once the duration is known (a seek waiting for it, a play the
  /// letter's card asked for).
  VoidCallback? onDuration;

  final AudioPlayer player = AudioPlayer();
  Duration pos = Duration.zero;
  Duration dur = Duration.zero;
  bool playing = false;
  bool _disposed = false;

  /// Listen's playback speed (reader.md §Playback speed) — the reader
  /// preference, read live: a choice made on another document, a letter, or
  /// before this audio loaded, is the one that plays.
  double get rate => ReaderPrefs.current.value.rate;
  double? _appliedRate;

  void _onPrefs() {
    if (_disposed) return;
    if (rate != _appliedRate) _applyRate();
    onChanged();
  }

  /// Sets the player's rate and nothing else: pitch stays the platform's,
  /// the times beside the bar stay media time, so speed never changes where a
  /// seek lands. Applied on every change AND on every load — the plugin holds
  /// a rate set before its source and applies it when it plays, and a rate it
  /// refuses (an Android before M) leaves the audio at 1× rather than failing.
  Future<void> _applyRate() async {
    final r = rate;
    _appliedRate = r;
    try {
      await player.setPlaybackRate(r);
    } catch (_) {}
  }

  /// Awaits the player's own answer: `setSourceUrl` completes when the source
  /// is prepared and throws when it cannot be. False when it could not.
  Future<bool> load(String url) async {
    try {
      await player.setSourceUrl(url);
    } catch (_) {
      if (!_disposed) onFailed();
      return false;
    }
    // A new source may reset the rate; it is applied again on every load.
    if (!_disposed) _applyRate();
    return true;
  }

  Future<void> play() async {
    try {
      await player.resume();
    } catch (_) {
      if (!_disposed) onFailed();
    }
  }

  Future<void> toggle() async {
    if (playing) {
      await player.pause();
      return;
    }
    await play();
  }

  Future<void> seek(double seconds) async {
    final clamped = seconds.clamp(0, dur.inSeconds.toDouble());
    await player.seek(Duration(milliseconds: (clamped * 1000).round()));
  }

  void dispose() {
    _disposed = true;
    ReaderPrefs.current.removeListener(_onPrefs);
    player.dispose();
  }
}

String listenTime(Duration d) {
  final s = d.inSeconds;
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
    required this.audio,
    this.error,
  });

  final Widget seal;
  final String eyebrow;
  final String title;
  final ListenAudio audio;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final ui = ReaderUi(context);
    final t = ui.tokens;
    final total = audio.dur.inMilliseconds / 1000.0;
    final progress =
        total == 0 ? 0.0 : (audio.pos.inMilliseconds / 1000.0) / total;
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
                  style: KitText.title(context, fontSize: 21, height: 1.15),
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
            Text(listenTime(audio.pos),
                style: KitText.monoMeta(context, letterSpacing: 0)),
            Text('-${listenTime(audio.dur - audio.pos)}',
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
    final glyph = Icon(Icons.replay, size: 26, color: ui.muted);
    return IconButton(
      tooltip: back ? 'Back 15s' : 'Forward 15s',
      onPressed: () =>
          audio.seek(audio.pos.inSeconds + (back ? -15 : 15).toDouble()),
      icon: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
        back ? glyph : Transform.flip(flipX: true, child: glyph),
        Positioned(
          bottom: -4,
          child: Text('15',
              style: KitText.monoMeta(context,
                  fontSize: 8, letterSpacing: 0, color: ui.muted)),
        ),
      ]),
    );
  }
}
