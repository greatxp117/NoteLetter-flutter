import 'package:flutter/material.dart';
import '../../models/document.dart';
import '../../services/api.dart';
import '../../services/api_service.dart';
import '../../services/error_text.dart';
import '../../services/now_playing.dart';
import '../../shared/source_host.dart';
import '../../widgets/kit/kit.dart';
import 'listen_player.dart';
import 'reader_ui.dart';
import 'reading_cost.dart' show hasOwnAudio, isUploadedMedia;
import '../../theme/app_radius.dart';

/// Reader → Listen panel (reader.md §Sections, Listen; §The app's player;
/// web `pages/reader/ListenPanel.jsx`).
///
/// Real audio first: a podcast's enclosure (`source_audio_url`, a durable
/// public URL), or any other own audio (`hasOwnAudio`: an uploaded recording
/// or video, a short video's kept track) from `fn_get_raw_document_url`'s
/// `audio_url`, asked for at the press. Only a document with none is
/// narrated (`fn_generate_audio`, or `doc.audio_url` once generated). Handles
/// 413 (too long) / 422 (no text).
///
/// It plays through the app's player ([NowPlaying], component-kit §45), which
/// outlives this panel: the card is a VIEW of it while it holds this
/// document, and waits on Play otherwise — opening Listen never interrupts
/// what is playing.
class ListenPanel extends StatefulWidget {
  final String docId;
  final Document doc;
  final List<String> paras;

  /// Real per-line start times (seconds) for transcript sources; one entry per
  /// para, `null` where a chunk had no `data-start`. Used only when EVERY entry
  /// is present. Empty/absent → always fall back to proportional timing.
  final List<double?> lineStarts;

  /// Where a recipe step's time chip asked playback to start
  /// (`screens/reader.md` §Step jump, branch 1). It starts this document
  /// there when the app's player holds another, and the player seeks once its
  /// source has loaded — seeking a source that has not loaded clamps to zero,
  /// which looks exactly like a chip that did nothing.
  final double? seekTo;

  /// The player; the app's by default.
  final NowPlaying? player;

  const ListenPanel(
      {super.key,
      required this.docId,
      required this.doc,
      required this.paras,
      this.lineStarts = const [],
      this.seekTo,
      this.player});

  @override
  State<ListenPanel> createState() => _ListenPanelState();
}

class _ListenPanelState extends State<ListenPanel> {
  NowPlaying get _np => widget.player ?? NowPlaying.instance;

  String get _key => 'doc:${widget.docId}';

  /// The narration generated for this document, if any. Never set for a
  /// document with its own audio.
  late String? _narration = hasOwnAudio(widget.doc)
      ? null
      : ((widget.doc.audioUrl?.isNotEmpty ?? false) ? widget.doc.audioUrl : null);
  bool _generating = false;
  bool _starting = false;
  String? _error;

  /// The length a URL already in hand reports (a narration made before, a
  /// podcast's enclosure), read from its metadata alone.
  Duration _probed = Duration.zero;

  /// The podcast's enclosure: played directly, never signed.
  String? get _sourceAudio =>
      (widget.doc.sourceAudioUrl?.isNotEmpty ?? false) ? widget.doc.sourceAudioUrl : null;

  bool get _own => hasOwnAudio(widget.doc);

  @override
  void initState() {
    super.initState();
    _np.addListener(_onPlayer);
    _probe();
    final seek = widget.seekTo;
    if (seek != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _seekRequest(seek);
      });
    }
  }

  @override
  void didUpdateWidget(ListenPanel old) {
    super.didUpdateWidget(old);
    if (old.player != widget.player) {
      (old.player ?? NowPlaying.instance).removeListener(_onPlayer);
      _np.addListener(_onPlayer);
    }
    // A second chip tapped while this panel is already open.
    final seek = widget.seekTo;
    if (seek != null && seek != old.seekTo) _seekRequest(seek);
  }

  @override
  void dispose() {
    _np.removeListener(_onPlayer);
    super.dispose();
  }

  void _onPlayer() {
    if (mounted) setState(() {});
  }

  /// The length on the card before Play: a stored one for our own audio, else
  /// the metadata of a URL already in hand. Without it an unplayed card said
  /// "-0:00", a length nothing measured. A URL still to be signed is never
  /// asked for until Play.
  Future<void> _probe() async {
    if (_stored > Duration.zero) return;
    final url = _sourceAudio ?? (_own ? null : _narration);
    if (url == null) return;
    final d = await _np.probe(url);
    if (mounted && d != null && d > Duration.zero) setState(() => _probed = d);
  }

  Duration get _stored {
    if (!_own) return Duration.zero;
    final s = widget.doc.durationSeconds;
    return s != null && s > 0
        ? Duration(milliseconds: (s * 1000).round())
        : Duration.zero;
  }

  /// The document's own audio where we hold it, signed for the hour as
  /// `audio_url` (5.102.0, ADR-295). `signed_url` is the same URL for
  /// `audio`/`video` and answers a backend that predates the key.
  Future<String?> _ownAudioUrl() async {
    final res = await Api.instance.getRawDocumentUrl(widget.docId);
    final url = (res['audio_url'] as String?) ??
        (isUploadedMedia(widget.doc)
            ? (res['signed_url'] ?? res['signedUrl']) as String?
            : null);
    return url == null || url.isEmpty ? null : url;
  }

  Future<String?> _narrationUrl() async {
    final res = await Api.instance.generateAudio(widget.docId);
    final url = (res['audio_url'] ?? res['audioUrl'] ?? res['url']) as String?;
    return url == null || url.isEmpty ? null : url;
  }

  NowPlayingItem _item(String url) {
    final d = widget.doc;
    final author = d.author?.trim();
    return NowPlayingItem(
      kind: NowPlayingKind.source,
      id: widget.docId,
      url: url,
      title: d.title.isEmpty ? 'Untitled' : d.title,
      artist: (author != null && author.isNotEmpty)
          ? author
          : sourceHost(d.sourceUrl),
      artwork: (d.thumbnailUrl?.isNotEmpty ?? false) ? d.thumbnailUrl : null,
      // A lapsed URL is asked for again, once (§45 rule 2). A podcast's
      // enclosure is public and never lapses.
      refresh: _sourceAudio != null
          ? null
          : _own
              ? _ownAudioUrl
              : _narrationUrl,
    );
  }

  /// Starts this document in the app's player at [at], replacing what it
  /// held. Its URL is asked for at this press and never before.
  Future<void> _begin([double at = 0]) async {
    if (_starting) return;
    setState(() => _error = null);
    var url = _sourceAudio ?? (_own ? null : _narration);
    if (url == null && _own) {
      setState(() => _starting = true);
      try {
        url = await _ownAudioUrl();
      } on ApiException catch (e) {
        if (mounted) setState(() => _error = e.message);
        return;
      } catch (e) {
        if (mounted) setState(() => _error = describeSdkError(e));
        return;
      } finally {
        if (mounted) setState(() => _starting = false);
      }
      if (!mounted) return;
      if (url == null) {
        setState(() => _error = listenLoadFailed);
        return;
      }
    }
    if (url != null) await _np.start(_item(url), at: at, play: true);
  }

  /// A recipe step's time chip: it starts this document there when the app's
  /// player holds another (reader.md §The app's player).
  void _seekRequest(double t) {
    final playable = _sourceAudio != null || _own || _narration != null;
    if (!playable) return;
    if (_np.isCurrent(_key)) {
      _np.seek(t);
      if (!_np.playing) _np.resume();
    } else {
      _begin(t);
    }
  }

  Future<void> _generate() async {
    setState(() {
      _generating = true;
      _error = null;
    });
    try {
      final url = await _narrationUrl();
      if (url != null) {
        setState(() => _narration = url);
        // The card now waits on Play, with the length the file reports.
        _probe();
      } else {
        // `fn_generate_audio` is synchronous: a 200 always carries `audio_url`
        // (api/audio.md). A 200 without one is a failure, not a queue — the
        // "check back shortly" this used to write was a success sentence in
        // the failure slot for a state the backend cannot produce (C9/D6/F2).
        setState(() => _error = 'Narration could not be generated. Please try again.');
      }
    } on ApiException catch (e) {
      setState(() {
        if (e.statusCode == 413) {
          _error = 'This document is too long to narrate.';
        } else if (e.statusCode == 422) {
          _error = 'There is no readable text to narrate.';
        } else {
          _error = e.message;
        }
      });
    } catch (e) {
      // Not an `ApiException`: a request that never reached the endpoint.
      // "Failed to generate audio." named the narration failing when it was
      // never asked for — web and iOS say what the SDK said (D6, §14.3).
      setState(() => _error = describeSdkError(e));
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  /// Real transcript timestamps are usable only when every para has one.
  bool get _hasRealStarts =>
      widget.lineStarts.length == widget.paras.length &&
      widget.paras.isNotEmpty &&
      widget.lineStarts.every((s) => s != null && s.isFinite);

  List<double> _starts(Duration duration) {
    // Real transcript timestamps (podcast/video) when every line has one; else a
    // word-count-proportional approximation over the narration duration (TTS).
    if (_hasRealStarts) {
      return widget.lineStarts.map((s) => s!).toList();
    }
    final w = widget.paras
        .map((p) => p.trim().split(RegExp(r'\s+')).where((s) => s.isNotEmpty).length)
        .toList();
    final sum = w.fold<int>(0, (a, b) => a + b);
    final total = duration.inMilliseconds / 1000.0;
    var acc = 0;
    return w.map((x) {
      final s = sum == 0 ? 0.0 : (acc / sum) * total;
      acc += x;
      return s;
    }).toList();
  }

  /// The panel note, as the reference words it for each source of sound —
  /// keyed to WHOSE audio it is (F-199, web eca03fc): a podcast's episode, the
  /// reader's own recording or a reel's own track, or a narration of the text.
  String get _note => _sourceAudio != null
      ? 'The original episode, at your pace. The transcript follows along — tap any line to jump there.'
      : _own
          ? 'The recording itself, at your pace. The transcript follows along — tap any line to jump there.'
          : 'Hear the source read aloud, at your pace. The transcript follows along — tap any line to jump there.';

  @override
  Widget build(BuildContext context) {
    final ui = ReaderUi(context);
    final view = ListenView.of(_np, _key,
        begin: _begin, knownDuration: _stored > Duration.zero ? _stored : _probed);
    final shownError = _error ?? (view.current ? _np.error : null);
    final playable =
        _sourceAudio != null || _own || _narration != null || view.current;

    if (!playable) {
      // A document that HAS its own audio is never offered TTS — paying to
      // synthesize a voice reading a transcript of the user's own recording
      // is the wrong result, not a slower one (reader.md §Listen; F-184).
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ui.intro('Listen', _note),
        ui.empty(
          KitQuill.icon,
          'No narration yet.',
          'Generate an audio reading of this source.',
          action: KitButton.primary(
            _generating ? 'Generating…' : 'Generate audio',
            icon: Icons.auto_awesome,
            busy: _generating,
            onPressed: _generating ? null : _generate,
          ),
        ),
        if (shownError != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            // §14.2 — the inline rejection at the control that asked, in the
            // kit's widget (F-36); the PLAN_LIMIT refusal (4.79.0) is the
            // server's sentence and reads exactly as it does everywhere else.
            child: Center(child: KitFailureInline(shownError)),
          ),
      ]);
    }

    final duration = view.duration;
    final total = duration.inMilliseconds / 1000.0;
    final starts = _starts(duration);
    // Nothing is lit until this document is the one playing.
    var active = -1;
    if (view.current) {
      final t = view.time.inMilliseconds / 1000.0;
      active = 0;
      for (var i = 0; i < starts.length; i++) {
        if (t >= starts[i]) active = i;
      }
    }
    final t = ui.tokens;

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      // The note stays under the eyebrow in both states, as the reference
      // keeps it.
      ui.intro(
          duration == Duration.zero
              ? 'Listen'
              // ' narration' only for a voice reading the text: never the
              // reader's own recording (F-199).
              : 'Listen · ${listenTime(duration)}${_own ? '' : ' narration'}',
          _note),
      // `.player` — the card the transport sits on; the shared player's card
      // (listen_player.dart), and the one §45's bar stands down for.
      KitNowPlayingCard(
        itemKey: _key,
        player: widget.player,
        child: ListenPlayerCard(
          seal: KitQuill(size: 24, color: t.seal),
          eyebrow: 'NOW READING',
          title: widget.doc.title.isEmpty ? 'Untitled' : widget.doc.title,
          view: view,
          error: shownError,
        ),
      ),
      const SizedBox(height: 30),
      ui.eyebrow('Transcript'),
      const SizedBox(height: 12),
      // `.lt-line` — the reading serif at 18/30 in `--fg-muted`, `--fg-lede`
      // once spoken, and `--fg` on `--accent-chip-bg` with an accent rule at
      // its left edge while it is the line playing. A tapped line starts this
      // document there when the player holds another.
      ...List.generate(widget.paras.length, (i) {
        final isActive = i == active;
        final spoken = active >= 0 && i < active;
        final canSeek = view.current ? total > 0 : true;
        return InkWell(
          onTap: canSeek
              ? () => view.seek((i < starts.length ? starts[i] : 0) + 0.1)
              : null,
          borderRadius: AppRadius.smR,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            decoration: BoxDecoration(
              color: isActive ? t.accentChipBg : null,
              borderRadius: AppRadius.smR,
              border: Border(
                left: BorderSide(
                    width: 2,
                    color: isActive ? t.accent : Colors.transparent),
              ),
            ),
            child: Text(
              widget.paras[i],
              style: KitText.bodyReading(context,
                  color: isActive ? t.fg : (spoken ? t.fgLede : t.fgMuted)),
            ),
          ),
        );
      }),
    ]);
  }
}
