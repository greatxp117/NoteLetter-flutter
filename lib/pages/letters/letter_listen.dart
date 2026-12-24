import 'package:flutter/material.dart';

import '../../models/newsletter.dart';
import '../../services/api.dart';
import '../../services/api_service.dart';
import '../../services/error_text.dart';
import '../../services/now_playing.dart';
import '../../theme/tokens.dart';
import '../../widgets/kit/kit.dart';
import '../reader/listen_player.dart';
import 'heard_passage.dart';
import 'letter_reader.dart' show letterTitle;

/// The letter, read aloud (screens/letters.md §Listen, 5.100.0, ADR-293; web
/// `pages/letters/LetterListen.jsx`): the player at the head of an opened
/// letter. Drawn only for a letter [offersListen] offers it on — the caller
/// decides, so this never draws a control that can only be refused.
///
/// It is a view of the app's player ([NowPlaying], component-kit §45,
/// 5.102.0, ADR-295): the letter keeps playing when the reader leaves
/// Letters, the Now playing bar stands in for this card everywhere else, and
/// the system's media controls show it. While the app's player holds this
/// letter, the card is drawn at once, where it is — the bar's title reopens
/// the letter that way.
///
/// Otherwise it is one secondary button. Pressed, it asks `fn_letter_audio`
/// for the narration's signed URL — usually a moment, since the build
/// narrates ahead, and otherwise the 15–45 s of synthesis, held as
/// *Preparing the narration…* — and starts it in the app's player.
/// [autoStart] — the card's Listen, the widget's link — presses it on arrival,
/// unless the app's player already holds it.
class LetterListen extends StatefulWidget {
  const LetterListen(
      {super.key, required this.letter, this.autoStart = false, this.player});

  final Newsletter letter;
  final bool autoStart;

  /// The player; the app's by default.
  final NowPlaying? player;

  @override
  State<LetterListen> createState() => _LetterListenState();
}

class _LetterListenState extends State<LetterListen> {
  NowPlaying get _np => widget.player ?? NowPlaying.instance;
  String get _key => 'letter:${widget.letter.id}';

  bool _asking = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _np.addListener(_onPlayer);
    if (widget.autoStart && !_np.isCurrent(_key)) _ask();
  }

  @override
  void didUpdateWidget(LetterListen old) {
    super.didUpdateWidget(old);
    if (old.player != widget.player) {
      (old.player ?? NowPlaying.instance).removeListener(_onPlayer);
      _np.addListener(_onPlayer);
    }
    // A different letter opened in place starts over: its own press. An
    // answer still in flight for the old one is dropped by [_ask]. What the
    // app's player holds plays on.
    if (old.letter.id != widget.letter.id) {
      setState(() {
        _error = null;
        _asking = false;
      });
      if (widget.autoStart && !_np.isCurrent(_key)) _ask();
    }
  }

  @override
  void dispose() {
    _np.removeListener(_onPlayer);
    super.dispose();
  }

  void _onPlayer() {
    if (mounted) setState(() {});
  }

  Future<void> _ask() async {
    final letter = widget.letter;
    final id = letter.id;
    setState(() {
      _asking = true;
      _error = null;
    });
    bool current() => mounted && widget.letter.id == id;
    try {
      final res = await Api.instance.letterAudio(id);
      if (!current()) return;
      final url = res['audio_url'] as String?;
      // fn_letter_audio is synchronous: a 200 always carries `audio_url`
      // (api/audio.md). A 200 without one is a failure, never a queue.
      if (url == null || url.isEmpty) {
        setState(() => _error = listenLoadFailed);
        return;
      }
      setState(() => _asking = false);
      await _np.start(
        NowPlayingItem(
          kind: NowPlayingKind.letter,
          id: id,
          url: url,
          title: letterTitle(letter),
          artist: letterReadAloud,
          passages: HeardPassage.listFrom(res['passages']),
          // A lapsed URL is asked for again, once (§45 rule 2).
          refresh: () async {
            final r = await Api.instance.letterAudio(id);
            final u = r['audio_url'] as String?;
            return u == null || u.isEmpty ? null : u;
          },
        ),
        play: true,
      );
    } on ApiException catch (e) {
      if (current()) setState(() => _error = e.message);
    } catch (e) {
      // Not an `ApiException`: a request that never reached the endpoint.
      if (current()) setState(() => _error = describeSdkError(e));
    } finally {
      if (current() && _asking) setState(() => _asking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final view = ListenView.of(_np, _key, begin: (_) => _ask());
    // `.dp-listen` — the player first in the letter's column, 22 above the
    // letter itself.
    final Widget child;
    if (!view.current) {
      child = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        KitButton.secondary(
          _asking ? 'Preparing the narration' : 'Listen to this letter',
          key: const ValueKey('letter-listen'),
          icon: Icons.headset_outlined,
          busy: _asking,
          onPressed: _asking ? null : _ask,
        ),
        if (_error != null) ...[
          const SizedBox(height: 10),
          KitFailureInline(_error!),
        ],
      ]);
    } else {
      child = KitNowPlayingCard(
        itemKey: _key,
        player: widget.player,
        child: ListenPlayerCard(
          seal: KitIcon(Icons.headset_outlined, size: 24, color: t.seal),
          eyebrow: letterReadAloud.toUpperCase(),
          title: letterTitle(widget.letter),
          view: view,
          error: _error ?? _np.error,
          child: switch (_np.item?.passages) {
            final List<HeardPassage> p when p.isNotEmpty => LetterHeardPassage(
              passages: p,
              time: view.time,
            ),
            _ => null,
          },
        ),
      );
    }
    return Padding(padding: const EdgeInsets.only(bottom: 22), child: child);
  }
}
