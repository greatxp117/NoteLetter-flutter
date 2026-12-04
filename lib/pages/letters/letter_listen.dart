import 'package:flutter/material.dart';

import '../../models/newsletter.dart';
import '../../services/api.dart';
import '../../services/api_service.dart';
import '../../services/error_text.dart';
import '../../theme/tokens.dart';
import '../../widgets/kit/kit.dart';
import '../reader/listen_player.dart';
import 'letter_reader.dart' show letterTitle;

/// The letter, read aloud (screens/letters.md §Listen, 5.100.0, ADR-293; web
/// `pages/letters/LetterListen.jsx`): the player at the head of an opened
/// letter. Drawn only for a letter [offersListen] offers it on — the caller
/// decides, so this never draws a control that can only be refused.
///
/// Before it is pressed it is one secondary button. Pressed, it asks
/// `fn_letter_audio` for the narration's signed URL — usually a moment, since
/// the build narrates ahead, and otherwise the 15–45 s of synthesis, held as
/// *Preparing the narration…*. Answered, it is the reader's player
/// (listen_player.dart). [autoStart] — the card's Listen, the widget's link —
/// presses it on arrival and plays as soon as the file is ready.
class LetterListen extends StatefulWidget {
  const LetterListen({super.key, required this.letter, this.autoStart = false});

  final Newsletter letter;
  final bool autoStart;

  @override
  State<LetterListen> createState() => _LetterListenState();
}

class _LetterListenState extends State<LetterListen> {
  late final ListenAudio _audio = ListenAudio(
    onChanged: () {
      if (mounted) setState(() {});
    },
    onFailed: () {
      if (mounted) setState(() => _error = listenLoadFailed);
    },
  );
  String? _url;
  bool _asking = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.autoStart) _ask(play: true);
  }

  @override
  void didUpdateWidget(LetterListen old) {
    super.didUpdateWidget(old);
    // A different letter opened in place starts over: its own URL, its own
    // press. An answer still in flight for the old one is dropped by [_ask].
    if (old.letter.id != widget.letter.id) {
      _audio.player.stop();
      setState(() {
        _url = null;
        _error = null;
        _asking = false;
      });
      if (widget.autoStart) _ask(play: true);
    }
  }

  @override
  void dispose() {
    _audio.dispose();
    super.dispose();
  }

  Future<void> _ask({required bool play}) async {
    final id = widget.letter.id;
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
      setState(() => _url = url);
      final ready = await _audio.load(url);
      if (ready && play && current()) await _audio.play();
    } on ApiException catch (e) {
      if (current()) setState(() => _error = e.message);
    } catch (e) {
      // Not an `ApiException`: a request that never reached the endpoint.
      if (current()) setState(() => _error = describeSdkError(e));
    } finally {
      if (current()) setState(() => _asking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    // `.dp-listen` — the player first in the letter's column, 22 above the
    // letter itself.
    final Widget child;
    if (_url == null) {
      child = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        KitButton.secondary(
          _asking ? 'Preparing the narration…' : 'Listen to this letter',
          key: const ValueKey('letter-listen'),
          icon: Icons.headset_outlined,
          busy: _asking,
          onPressed: _asking ? null : () => _ask(play: true),
        ),
        if (_error != null) ...[
          const SizedBox(height: 10),
          KitFailureInline(_error!),
        ],
      ]);
    } else {
      child = ListenPlayerCard(
        seal: Icon(Icons.headset_outlined, size: 24, color: t.seal),
        eyebrow: 'THE LETTER, READ ALOUD',
        title: letterTitle(widget.letter),
        audio: _audio,
        error: _error,
      );
    }
    return Padding(padding: const EdgeInsets.only(bottom: 22), child: child);
  }
}
