import 'package:flutter/material.dart';
import '../../models/document.dart';
import '../../services/api.dart';
import '../../services/api_service.dart';
import '../../services/error_text.dart';
import '../../widgets/kit/kit.dart';
import 'listen_player.dart';
import 'reader_ui.dart';
import 'reading_cost.dart' show hasOwnAudio;
import '../../theme/app_radius.dart';

/// Reader → Listen panel. A podcast/video carries its real source audio
/// (`source_audio_url`, 2.7.0/ADR-016) + real per-line transcript timestamps
/// (`lineStarts`) — prefer those. Otherwise TTS via `fn_generate_audio` with
/// line starts estimated proportionally to word counts (mirrors the web
/// ListenPanel). Handles 413 (too long) / 422 (no text). Per reader.md.
class ListenPanel extends StatefulWidget {
  final String docId;
  final Document doc;
  final List<String> paras;

  /// Real per-line start times (seconds) for transcript sources; one entry per
  /// para, `null` where a chunk had no `data-start`. Used only when EVERY entry
  /// is present. Empty/absent → always fall back to proportional timing.
  final List<double?> lineStarts;

  /// Where a recipe step's time chip asked playback to start
  /// (`screens/reader.md` §Step jump, branch 1). Applied **once**, when the
  /// player knows its duration — seeking a source that has not loaded clamps
  /// to zero, which lands the reader at the top of the recording and looks
  /// exactly like a chip that did nothing.
  final double? seekTo;

  const ListenPanel(
      {super.key,
      required this.docId,
      required this.doc,
      required this.paras,
      this.lineStarts = const [],
      this.seekTo});

  @override
  State<ListenPanel> createState() => _ListenPanelState();
}

/// The shared player's sentence (listen_player.dart), web's word for word.
const _loadFailed = listenLoadFailed;

class _ListenPanelState extends State<ListenPanel> {
  /// The player, its clock and the reader's Speed: the shared player's
  /// (listen_player.dart), which the letter's Listen draws too (5.100.0).
  late final ListenAudio _audio = ListenAudio(
    onChanged: () {
      if (mounted) setState(() {});
    },
    onFailed: () {
      if (mounted) setState(() => _error = _loadFailed);
    },
  );
  String? _audioUrl;
  bool _generating = false;
  String? _error;
  Duration get _pos => _audio.pos;
  Duration get _dur => _audio.dur;

  /// The real episode audio (podcast/video), when present — played directly
  /// instead of TTS narration.
  String? get _sourceAudio =>
      (widget.doc.sourceAudioUrl?.isNotEmpty ?? false) ? widget.doc.sourceAudioUrl : null;

  /// An uploaded recording (`audio`, ADR-046) or video (`video`, ADR-049):
  /// its `source_audio_url` is null BY DESIGN — a stored signed URL would be
  /// dead an hour after ingest — so its URL is minted per request by
  /// `fn_get_raw_document_url` (F-184; web `isUploadedMedia`).
  bool get _uploadedMedia =>
      widget.doc.type == 'audio' || widget.doc.type == 'video';

  /// Mints the recording's URL and plays it. Not cached across the hour it is
  /// valid for: a remount asks again, as web's does.
  Future<void> _fetchRecording() async {
    try {
      final res = await Api.instance.getRawDocumentUrl(widget.docId);
      final url = (res['signed_url'] ?? res['signedUrl']) as String?;
      if (!mounted) return;
      if (url == null || url.isEmpty) {
        setState(() => _error = _loadFailed);
        return;
      }
      setState(() => _audioUrl = url);
      await _load(url);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = describeSdkError(e));
    }
  }

  /// Real transcript timestamps are usable only when every para has one.
  bool get _hasRealStarts =>
      widget.lineStarts.length == widget.paras.length &&
      widget.paras.isNotEmpty &&
      widget.lineStarts.every((s) => s != null && s.isFinite);

  /// The step jump waiting for the player to be ready, if any.
  double? _pendingSeek;

  @override
  void initState() {
    super.initState();
    _audio.onDuration = _applyPendingSeek;
    _pendingSeek = widget.seekTo;
    // Podcast/video: the real episode is already available — load it directly,
    // no "Generate audio" step. Otherwise a narration generated before is
    // played, as web does (`sourceAudio || doc.audio_url`); asking to generate
    // one that exists would pay for the same audio twice.
    final src = _sourceAudio ??
        ((widget.doc.audioUrl?.isNotEmpty ?? false) ? widget.doc.audioUrl : null);
    if (src != null) {
      _audioUrl = src;
      _load(src);
    } else if (_uploadedMedia) {
      _fetchRecording();
    }
  }

  @override
  void didUpdateWidget(ListenPanel old) {
    super.didUpdateWidget(old);
    // A second chip tapped while this panel is already open.
    if (widget.seekTo != null && widget.seekTo != old.seekTo) {
      _pendingSeek = widget.seekTo;
      _applyPendingSeek();
    }
  }

  void _applyPendingSeek() {
    final target = _pendingSeek;
    if (target == null || _dur.inMilliseconds == 0) return;
    _pendingSeek = null;
    _seek(target);
  }

  @override
  void dispose() {
    _audio.dispose();
    super.dispose();
  }

  /// Awaits the player's own answer (ListenAudio.load): a source that cannot
  /// be prepared says so in the player.
  Future<void> _load(String url) => _audio.load(url);

  Future<void> _generate() async {
    setState(() {
      _generating = true;
      _error = null;
    });
    try {
      final res = await Api.instance.generateAudio(widget.docId);
      final url = (res['audio_url'] ?? res['audioUrl'] ?? res['url']) as String?;
      if (url != null && url.isNotEmpty) {
        setState(() => _audioUrl = url);
        // Its own failure, not this call's: the narration WAS generated.
        await _load(url);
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

  List<double> get _starts {
    // Real transcript timestamps (podcast/video) when every line has one; else a
    // word-count-proportional approximation over the narration duration (TTS).
    if (_hasRealStarts) {
      return widget.lineStarts.map((s) => s!).toList();
    }
    final w = widget.paras
        .map((p) => p.trim().split(RegExp(r'\s+')).where((s) => s.isNotEmpty).length)
        .toList();
    final sum = w.fold<int>(0, (a, b) => a + b);
    final total = _dur.inMilliseconds / 1000.0;
    var acc = 0;
    return w.map((x) {
      final s = sum == 0 ? 0.0 : (acc / sum) * total;
      acc += x;
      return s;
    }).toList();
  }

  int get _activeLine {
    final starts = _starts;
    final t = _pos.inMilliseconds / 1000.0;
    var idx = 0;
    for (var i = 0; i < starts.length; i++) {
      if (t >= starts[i]) idx = i;
    }
    return idx;
  }

  String _fmt(Duration d) => listenTime(d);

  Future<void> _seek(double seconds) => _audio.seek(seconds);

  /// The panel note, as the reference words it for each source of sound —
  /// keyed to WHOSE audio it is (F-199, web eca03fc): a podcast's episode, the
  /// reader's own uploaded recording (`source_audio_url` null by design), or
  /// a narration of the text.
  String get _note => _sourceAudio != null
      ? 'The original episode, at your pace. The transcript follows along — tap any line to jump there.'
      : hasOwnAudio(widget.doc)
          ? 'The recording itself, at your pace. The transcript follows along — tap any line to jump there.'
          : 'Hear the source read aloud, at your pace. The transcript follows along — tap any line to jump there.';

  @override
  Widget build(BuildContext context) {
    final ui = ReaderUi(context);

    if (_audioUrl == null) {
      // A document that HAS its own audio is never offered TTS — paying to
      // synthesize a voice reading a transcript of the user's own recording
      // is the wrong result, not a slower one (reader.md §Listen; F-184).
      final own = hasOwnAudio(widget.doc);
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ui.intro('Listen', _note),
        own
            ? ui.empty(KitQuill.icon, 'Loading the recording…', '')
            : ui.empty(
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
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            // §14.2 — the inline rejection at the control that asked, in the
            // kit's widget. This composed its own TextStyle until F-36, which
            // is inline composition by definition (ADR-041) and drew the
            // sentence a step off the pattern; the PLAN_LIMIT refusal (4.79.0)
            // is the case that made it visible, since that sentence is the
            // server's and is meant to read exactly as it does everywhere else.
            child: Center(child: KitFailureInline(_error!)),
          ),
      ]);
    }

    final total = _dur.inMilliseconds / 1000.0;
    final active = _activeLine;
    final starts = _starts;
    final t = ui.tokens;

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      // The note stays under the eyebrow once there is something to play —
      // the reference keeps it in both states; this client dropped it here.
      ui.intro(
          _dur == Duration.zero
              ? 'Listen'
              // ' narration' only for a voice reading the text: never the
              // reader's own recording (F-199).
              : 'Listen · ${_fmt(_dur)}${hasOwnAudio(widget.doc) ? '' : ' narration'}',
          _note),
      // `.player` — the card the transport sits on (F-43: this was a flat
      // `--r-md` box with a Material slider and a waveform glyph). The shared
      // player's card (listen_player.dart).
      ListenPlayerCard(
        seal: KitQuill(size: 24, color: t.seal),
        eyebrow: 'NOW READING',
        title: widget.doc.title.isEmpty ? 'Untitled' : widget.doc.title,
        audio: _audio,
        error: _error,
      ),
      const SizedBox(height: 30),
      ui.eyebrow('Transcript'),
      const SizedBox(height: 12),
      // `.lt-line` — the reading serif at 18/30 in `--fg-muted`, `--fg-lede`
      // once spoken, and `--fg` on `--accent-chip-bg` with an accent rule at
      // its left edge while it is the line playing. F-43: these were serif 16
      // with the active line BOLDED, a weight the reference never sets.
      ...List.generate(widget.paras.length, (i) {
        final isActive = i == active;
        final spoken = i < active;
        return InkWell(
          onTap: total == 0 ? null : () => _seek(starts[i] + 0.1),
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
