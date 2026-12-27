/// The app's player (component-kit §45, 5.102.0, ADR-295; web
/// `shell/NowPlaying.jsx`). ONE player for the whole app, created above the
/// router, so what Listen plays outlives the screen that started it: a
/// source's Listen panel and an opened letter's player are VIEWS of it, the
/// §45 bar stands in for them on every other screen, and the system's player
/// — iOS's Now Playing (the lock screen, Control Center) and Android's media
/// notification, through `audio_service` — is told what is playing.
///
/// Until 5.102.0 each card made its own `AudioPlayer` (listen_player.dart's
/// `ListenAudio`): leaving the source or the letter disposed it, and nothing
/// told the platform what was playing, so the lock screen had no title, no
/// artwork and no controls of ours — on a phone that already played on with
/// the screen locked (5.100.0).
library;

import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';

import '../pages/reader/reader_prefs.dart';

/// The card's sentence for every way a recording fails to reach the ear
/// (reader.md §Listen) — web's own, word for word. The player owns it now;
/// listen_player.dart re-exports it.
const listenLoadFailed = 'This recording could not be loaded.';

/// Back and forward, in seconds (§45: back 15 s and forward 15 s).
const nowPlayingSkip = 15;

/// The system player's album line (§45).
const nowPlayingAlbum = 'NoteLetter';

/// A letter's first line on the bar, and its artist in the system's player.
const letterReadAloud = 'The letter, read aloud';

/// A source's first line on the bar: the card's own eyebrow.
const sourceNowReading = 'Now reading';

enum NowPlayingKind { source, letter }

/// Where one passage of a letter begins in its narration (`api/audio.md`
/// §fn_letter_audio `passages`, 5.123.0, ADR-315).
@immutable
class HeardPassage {
  const HeardPassage({
    required this.documentId,
    required this.title,
    required this.source,
    required this.startsAt,
  });

  final String documentId;
  final String title;
  final String source;

  /// Seconds from the start of the recording.
  final double startsAt;

  /// The source's title, the passage's own when the source has none.
  String get name => source.isNotEmpty
      ? source
      : title.isNotEmpty
      ? title
      : 'Untitled';

  /// The answer's list, in letter order. Anything that is not one, or an entry
  /// with no start, places nothing.
  static List<HeardPassage> listFrom(Object? raw) => [
    if (raw is List)
      for (final p in raw)
        if (p is Map && p['starts_at'] is num)
          HeardPassage(
            documentId: p['document_id'] as String? ?? '',
            title: p['title'] as String? ?? '',
            source: p['source'] as String? ?? '',
            startsAt: (p['starts_at'] as num).toDouble(),
          ),
  ];

  /// The passage playing at [time]: the last one that has begun, or -1 while
  /// the letter's opening is read. The closing belongs to the last passage.
  static int indexAt(List<HeardPassage> passages, Duration time) =>
      passages.lastIndexWhere((p) => p.startsAt * 1000 <= time.inMilliseconds);
}

/// What the player holds: a source (its own audio or its narration) or a
/// letter. [key] is `doc:{id}` or `letter:{id}`, as web's.
@immutable
class NowPlayingItem {
  const NowPlayingItem({
    required this.kind,
    required this.id,
    required this.url,
    required this.title,
    this.artist,
    this.artwork,
    this.refresh,
    this.passages = const [],
  });

  final NowPlayingKind kind;
  final String id;
  final String url;
  final String title;

  /// A source's `author`, else its site's host, else nothing; *The letter,
  /// read aloud* for a letter (§45 The system player).
  final String? artist;

  /// A source's `thumbnail_url`; null draws the item's seal on the bar and
  /// hands the system the app icon.
  final String? artwork;

  /// Asks the item's endpoint for a fresh URL (§45 rule 2: every URL Listen
  /// plays but a podcast's enclosure is signed for an hour). Null for a URL
  /// that never lapses.
  final Future<String?> Function()? refresh;

  /// A letter's passages and where each begins; empty for a source, and for a
  /// letter whose passages cannot be placed.
  final List<HeardPassage> passages;

  String get key => '${kind == NowPlayingKind.letter ? 'letter' : 'doc'}:$id';

  /// The bar's first line: the card's own eyebrow.
  String get eyebrow =>
      kind == NowPlayingKind.letter ? letterReadAloud : sourceNowReading;

  NowPlayingItem withUrl(String next) => NowPlayingItem(
      kind: kind,
      id: id,
      url: next,
      title: title,
      artist: artist,
      artwork: artwork,
      refresh: refresh,
      passages: passages);
}

/// The audio engine under the player: one source at a time. A seam, so the
/// player's rules can be asserted without a platform; [AudioplayersEngine]
/// is the app's.
abstract class NowPlayingEngine {
  /// The player's ears. Called once, before anything plays.
  void attach({
    required ValueChanged<Duration> onPosition,
    required ValueChanged<Duration> onDuration,
    required ValueChanged<bool> onPlaying,
    required VoidCallback onCompleted,
    required VoidCallback onError,
  });

  /// Completes when the source is ready to play; throws when it cannot be.
  Future<void> load(String url);
  Future<void> play();
  Future<void> pause();
  Future<void> seek(Duration to);
  Future<void> setRate(double rate);

  /// Stops and lets go of the source.
  Future<void> release();

  /// A source's length from its metadata alone, never played; null when it
  /// cannot be read (reader.md §The app's player: the card before Play).
  Future<Duration?> probe(String url);
}

/// The app's engine: one `audioplayers` [AudioPlayer], made on first use (a
/// screen that never plays makes none). `audioplayers` sets the playback
/// audio session and touches neither Now Playing nor the remote commands, so
/// `audio_service` drives those alone.
class AudioplayersEngine implements NowPlayingEngine {
  AudioPlayer? _p;
  ValueChanged<Duration>? _onPosition;
  ValueChanged<Duration>? _onDuration;
  ValueChanged<bool>? _onPlaying;
  VoidCallback? _onCompleted;
  VoidCallback? _onError;

  @override
  void attach({
    required ValueChanged<Duration> onPosition,
    required ValueChanged<Duration> onDuration,
    required ValueChanged<bool> onPlaying,
    required VoidCallback onCompleted,
    required VoidCallback onError,
  }) {
    _onPosition = onPosition;
    _onDuration = onDuration;
    _onPlaying = onPlaying;
    _onCompleted = onCompleted;
    _onError = onError;
  }

  AudioPlayer get _player => _p ??= _make();

  AudioPlayer _make() {
    final p = AudioPlayer();
    // The end is not a close (§45 rule 4): the source stays, so Play starts
    // it again from the beginning without asking for its URL.
    p.setReleaseMode(ReleaseMode.stop);
    // The platform reports a source it cannot play as an ERROR on these
    // streams; with no `onError` it was a zone error and no word on screen.
    void failed(Object _) => _onError?.call();
    p.onPositionChanged.listen((d) => _onPosition?.call(d), onError: failed);
    p.onDurationChanged.listen((d) => _onDuration?.call(d), onError: failed);
    p.onPlayerStateChanged.listen(
        (s) => _onPlaying?.call(s == PlayerState.playing),
        onError: failed);
    p.onPlayerComplete.listen((_) => _onCompleted?.call(), onError: failed);
    return p;
  }

  @override
  Future<void> load(String url) => _player.setSourceUrl(url);

  @override
  Future<void> play() => _player.resume();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> seek(Duration to) => _player.seek(to);

  /// A rate the platform refuses (an Android before M) leaves the audio at
  /// 1× rather than failing.
  @override
  Future<void> setRate(double rate) async {
    try {
      await _player.setPlaybackRate(rate);
    } catch (_) {}
  }

  @override
  Future<void> release() async {
    final p = _p;
    if (p == null) return;
    try {
      await p.release();
    } catch (_) {}
  }

  @override
  Future<Duration?> probe(String url) async {
    final p = AudioPlayer();
    try {
      await p.setSourceUrl(url);
      final d = await p.getDuration();
      return d != null && d > Duration.zero ? d : null;
    } catch (_) {
      return null;
    } finally {
      unawaited(p.dispose().catchError((_) {}));
    }
  }
}

/// The platform's player: what it is told, and nothing it answers (that is
/// the player's own API). A seam for the same reason as [NowPlayingEngine];
/// [NowPlayingHandler] is the app's.
abstract class NowPlayingSystem {
  /// What plays and where it is. [ended] is §45 rule 4's state.
  void show(NowPlayingItem item,
      {required Duration position,
      required Duration duration,
      required bool playing,
      required bool ended,
      required double rate});

  /// Close and sign-out: the entry goes.
  void clear();
}

/// The one player (§45). A [ChangeNotifier]: the cards and the bar rebuild on
/// it. [instance] is the app's; a test puts its own in place with a fake
/// [NowPlayingEngine].
class NowPlaying extends ChangeNotifier {
  NowPlaying({NowPlayingEngine? engine})
      : _engine = engine ?? AudioplayersEngine() {
    _engine.attach(
      onPosition: _onPosition,
      onDuration: _onDuration,
      onPlaying: _onPlaying,
      onCompleted: _onCompleted,
      onError: _onEngineError,
    );
    ReaderPrefs.current.addListener(_onPrefs);
  }

  static NowPlaying instance = NowPlaying();

  final NowPlayingEngine _engine;

  /// The platform's player, once [connectSystem] has one.
  NowPlayingSystem? system;

  NowPlayingItem? _item;
  Duration _time = Duration.zero;
  Duration _duration = Duration.zero;
  bool _playing = false;
  String? _error;

  /// The source in the engine is [_item]'s and ready.
  bool _loaded = false;

  /// A load is in flight: an engine error now is the load's to report.
  bool _loading = false;

  /// Bumped by every load and by close: an answer for a load since replaced
  /// is dropped.
  int _gen = 0;

  /// One re-ask per lapse (§45 rule 2); reset once the audio actually moves.
  bool _reasked = false;
  Duration? _reaskAt;

  /// At its end, paused there (§45 rule 4).
  bool _ended = false;

  /// Where the last seek sent the audio, until the engine reports it there.
  /// A position the engine reports for an EARLIER seek can land after a newer
  /// one — and while paused nothing follows to correct it, so the bar, the
  /// system's entry and the next ±15 s all read the stale place (F-219's
  /// device run: the lock screen's +15 s after a seek to 5 s left 5 s). A
  /// report that disagrees is dropped, at most [_seekMaxDrops] times, so a
  /// seek the engine could not make never freezes the clock.
  Duration? _seekTo;
  int _seekDrops = 0;
  static const _seekNear = Duration(seconds: 1);
  static const _seekMaxDrops = 4;

  /// Tells the engine to seek, remembering where.
  Future<void> _engineSeek(Duration to) {
    _seekTo = to;
    _seekDrops = 0;
    return _engine.seek(to);
  }

  NowPlayingItem? get item => _item;
  Duration get time => _time;
  Duration get duration => _duration;
  bool get playing => _playing;
  String? get error => _error;

  /// While a car is connected ([CarPlay], features/carplay.md) the system's
  /// entry names the source being read where the lock screen says *The letter,
  /// read aloud*: it is what the car's *Less* and *More* are about.
  bool _namesPassages = false;
  int _named = -1;
  set namesPassages(bool on) {
    if (on == _namesPassages) return;
    _namesPassages = on;
    _sync();
  }

  /// The system entry's second line.
  String? get systemArtist {
    final it = _item;
    if (it == null || !_namesPassages || it.passages.isEmpty) return it?.artist;
    final at = HeardPassage.indexAt(it.passages, _time);
    return it.passages[at < 0 ? 0 : at].name;
  }

  /// Speed (reader.md §Playback speed; §45 rule 3): the reader's stored rate,
  /// read live, so the Speed on a card and the system's rate are one value.
  double get rate => ReaderPrefs.current.value.rate;

  bool isCurrent(String key) => _item?.key == key;

  // ── What the cards and the bar call ──────────────────────────────────────

  /// Starts [next] at [at] seconds, replacing what the player held — or, for
  /// the item it already holds at the same URL, moves there (and plays).
  Future<void> start(NowPlayingItem next,
      {double at = 0, bool play = true}) async {
    _error = null;
    final cur = _item;
    if (cur != null && cur.key == next.key && cur.url == next.url && _loaded) {
      await seek(at);
      if (play) await resume();
      return;
    }
    _reasked = false;
    _item = next;
    _time = _secs(at);
    _duration = Duration.zero;
    _playing = false;
    _ended = false;
    notifyListeners();
    _sync();
    await _load(next.url, at: _time, play: play);
  }

  /// Whether the source being loaded plays when it is in. Play and pause set
  /// it, so what is pressed during a load is what happens after it.
  bool _playWhenLoaded = false;

  Future<void> _load(String url,
      {required Duration at, required bool play}) async {
    final gen = ++_gen;
    _loaded = false;
    _loading = true;
    _seekTo = null;
    _time = at;
    _playWhenLoaded = play;
    try {
      await _engine.load(url);
    } catch (_) {
      if (gen != _gen) return;
      _loading = false;
      await _failed(play: _playWhenLoaded);
      return;
    }
    if (gen != _gen) return;
    _loading = false;
    _loaded = true;
    _error = null;
    // A new source may reset the rate: it is applied on every load.
    await _engine.setRate(rate);
    final from = _time;
    if (from > Duration.zero) {
      final to =
          _duration > Duration.zero && from > _duration ? _duration : from;
      _time = to;
      await _engineSeek(to);
    }
    _reaskAt = _time;
    notifyListeners();
    _sync();
    if (_playWhenLoaded && gen == _gen) await _engine.play();
  }

  /// The URL in hand would not load. Ask the item's endpoint once (§45 rule
  /// 2) and go on where it was; a second failure is the sentence.
  Future<void> _failed({bool? play}) async {
    final it = _item;
    if (it == null) return;
    _playWhenLoaded = play ?? _playing;
    final refresh = it.refresh;
    if (refresh != null && !_reasked) {
      _reasked = true;
      String? url;
      try {
        url = await refresh();
      } catch (_) {}
      if (_item?.key != it.key) return;
      if (url != null && url.isNotEmpty) {
        _item = it.withUrl(url);
        await _load(url, at: _time, play: _playWhenLoaded);
        return;
      }
    }
    _playing = false;
    _error = listenLoadFailed;
    notifyListeners();
    _sync();
  }

  /// Play/pause, as the card's and the bar's control.
  Future<void> toggle() async {
    if (_item == null) return;
    if (_playing) return pause();
    return resume();
  }

  Future<void> resume() async {
    final it = _item;
    if (it == null || _playing) return;
    _playWhenLoaded = true;
    _error = null;
    if (!_loaded) {
      notifyListeners();
      if (!_loading) await _load(it.url, at: _time, play: true);
      return;
    }
    // Play at the end starts it again from the beginning (§45 rule 4).
    if (_ended) {
      _ended = false;
      _time = Duration.zero;
      await _engineSeek(Duration.zero);
    }
    notifyListeners();
    await _engine.play();
  }

  Future<void> pause() async {
    if (_item == null) return;
    _playWhenLoaded = false;
    await _engine.pause();
  }

  /// Seek to [seconds], clamped to the length.
  Future<void> seek(double seconds) async {
    if (_item == null) return;
    var to = _secs(seconds < 0 ? 0 : seconds);
    if (_duration > Duration.zero && to > _duration) to = _duration;
    _ended = false;
    _time = to;
    notifyListeners();
    if (_loaded) await _engineSeek(to);
    _sync();
  }

  Future<void> skip(int seconds) =>
      seek(_time.inMilliseconds / 1000 + seconds);

  /// Close (§45): stop the audio and clear the item, so the bar and the
  /// system's entry go.
  Future<void> stop() async {
    _gen++;
    final had = _item != null;
    _item = null;
    _time = Duration.zero;
    _duration = Duration.zero;
    _playing = false;
    _error = null;
    _loaded = false;
    _loading = false;
    _ended = false;
    _reasked = false;
    _seekTo = null;
    if (had) notifyListeners();
    system?.clear();
    await _engine.release();
  }

  /// Sign-out and an account switch (§45 rule 1): one reader's audio never
  /// plays, or names its title, in another's session.
  Future<void> accountChanged() => stop();

  /// The length of [url] from its metadata, for a card before Play.
  Future<Duration?> probe(String url) => _engine.probe(url);

  // ── The cards on screen (§45: the bar stands down while one shows) ──────

  final Map<String, int> _onScreen = {};

  /// A card that is the full player for [key] says whether it is on screen.
  void setCardOnScreen(String key, bool visible) {
    final n = (_onScreen[key] ?? 0) + (visible ? 1 : -1);
    final before = cardOnScreen;
    if (n > 0) {
      _onScreen[key] = n;
    } else {
      _onScreen.remove(key);
    }
    if (cardOnScreen != before) notifyListeners();
  }

  /// The held item's own card is on screen.
  bool get cardOnScreen => _item != null && (_onScreen[_item!.key] ?? 0) > 0;

  // ── The bar's title: open the item, and tell the screen it lands on ─────

  String? _intent;

  /// Bumped each time the bar's title opens the item, so a screen already
  /// showing it (the same source, Letters) takes it too.
  final ValueNotifier<int> openIntents = ValueNotifier(0);

  void markOpenIntent() {
    final it = _item;
    if (it == null) return;
    _intent = it.key;
    openIntents.value++;
  }

  /// The screen an open landed on takes its intent, once. [prefix] is a key
  /// (`doc:{id}`) or a kind (`letter:`); answers the id, or null.
  String? takeOpenIntent(String prefix) {
    final key = _intent;
    if (key == null || !key.startsWith(prefix)) return null;
    _intent = null;
    return key.substring(key.indexOf(':') + 1);
  }

  // ── The engine's events ─────────────────────────────────────────────────

  void _onPosition(Duration d) {
    if (_item == null || !_loaded) return;
    final want = _seekTo;
    if (want != null) {
      if ((d - want).abs() > _seekNear && _seekDrops < _seekMaxDrops) {
        _seekDrops++;
        return;
      }
      _seekTo = null;
    }
    _time = d;
    // The audio moved: the URL it holds works, so a later lapse may be
    // asked about again.
    final from = _reaskAt;
    if (_reasked && _playing && from != null &&
        d - from > const Duration(milliseconds: 500)) {
      _reasked = false;
    }
    notifyListeners();
    if (_namesPassages && _passageNow != _named) _sync();
  }

  int get _passageNow =>
      HeardPassage.indexAt(_item?.passages ?? const [], _time);

  void _onDuration(Duration d) {
    if (_item == null) return;
    _duration = d;
    notifyListeners();
    _sync();
  }

  void _onPlaying(bool p) {
    if (_item == null || p == _playing) return;
    _playing = p;
    if (p) _ended = false;
    notifyListeners();
    _sync();
  }

  void _onCompleted() {
    if (_item == null) return;
    _playing = false;
    _ended = true;
    if (_duration > Duration.zero) _time = _duration;
    notifyListeners();
    _sync();
  }

  void _onEngineError() {
    // A failing LOAD is reported by the load itself, and one failure can be
    // reported on more than one of the platform's streams.
    if (_item == null || !_loaded) return;
    _loaded = false;
    _failed();
  }

  void _onPrefs() {
    if (_item == null) return;
    if (_loaded) _engine.setRate(rate);
    notifyListeners();
    _sync();
  }

  void _sync() {
    final it = _item;
    final s = system;
    if (s == null) return;
    if (it == null) {
      s.clear();
      return;
    }
    _named = _passageNow;
    s.show(it,
        position: _time,
        duration: _duration,
        playing: _playing,
        ended: _ended,
        rate: rate);
  }

  static Duration _secs(num s) => Duration(milliseconds: (s * 1000).round());

  @override
  void dispose() {
    ReaderPrefs.current.removeListener(_onPrefs);
    openIntents.dispose();
    super.dispose();
  }

  // ── The system player ───────────────────────────────────────────────────

  static Future<void>? _connecting;

  /// Connects [instance] to the platform's player, once per process: iOS's
  /// Now Playing and remote commands, Android's media session and its
  /// notification. A platform that refuses leaves the app playing with no
  /// system entry, said in the log — never a launch that fails.
  static Future<void> connectSystem() => _connecting ??= () async {
        try {
          final handler = await AudioService.init(
            builder: () => NowPlayingHandler(instance),
            config: const AudioServiceConfig(
              androidNotificationChannelId: 'xp.NoteLetter.Flutter.listen',
              androidNotificationChannelName: 'Listen',
              androidNotificationIcon: 'drawable/ic_launcher_monochrome',
              fastForwardInterval: Duration(seconds: nowPlayingSkip),
              rewindInterval: Duration(seconds: nowPlayingSkip),
            ),
          );
          instance.system = handler;
          instance._sync();
        } catch (e) {
          debugPrint('NoteLetter: the system player did not connect: $e');
        }
      }();
}

/// The bridge to `audio_service`: it tells the platform what [NowPlaying]
/// holds, and hands the platform's controls — the lock screen, Control
/// Center, a headset, the notification — back to it.
class NowPlayingHandler extends BaseAudioHandler
    with SeekHandler
    implements NowPlayingSystem {
  NowPlayingHandler(this._np);

  final NowPlaying _np;

  @override
  Future<void> play() => _np.resume();

  @override
  Future<void> pause() => _np.pause();

  @override
  Future<void> stop() => _np.stop();

  @override
  Future<void> seek(Duration position) =>
      _np.seek(position.inMilliseconds / 1000);

  @override
  Future<void> rewind() => _np.skip(-nowPlayingSkip);

  @override
  Future<void> fastForward() => _np.skip(nowPlayingSkip);

  // A headset's or a car's next and previous are the same ±15 s.
  @override
  Future<void> skipToPrevious() => rewind();

  @override
  Future<void> skipToNext() => fastForward();

  /// The app icon as a file the platform can read: the artwork of an item
  /// with no thumbnail (§45). Written once.
  static Future<Uri?>? _appIcon;
  Uri? _icon;

  Future<Uri?> _appIconUri() => _appIcon ??= () async {
        try {
          final bytes = await rootBundle.load('assets/now-playing/app-icon.png');
          final dir = await getTemporaryDirectory();
          final f = File('${dir.path}/now-playing-app-icon.png');
          await f.writeAsBytes(bytes.buffer.asUint8List(), flush: true);
          return f.uri;
        } catch (_) {
          return null;
        }
      }();

  /// What this handler last told the platform, so a tick that changes
  /// nothing sends nothing.
  MediaItem? _sent;

  @override
  void show(NowPlayingItem item,
      {required Duration position,
      required Duration duration,
      required bool playing,
      required bool ended,
      required double rate}) {
    final art = item.artwork;
    if (art == null && _icon == null) {
      _appIconUri().then((u) {
        if (u == null) return;
        _icon = u;
        if (_np.item != null) _np._sync();
      });
    }
    final next = MediaItem(
      id: item.key,
      title: item.title.isEmpty ? 'Untitled' : item.title,
      artist: _np.isCurrent(item.key) ? _np.systemArtist : item.artist,
      album: nowPlayingAlbum,
      artUri: art != null ? Uri.tryParse(art) : _icon,
      duration: duration > Duration.zero ? duration : null,
    );
    final was = _sent;
    if (was == null ||
        was.id != next.id ||
        was.title != next.title ||
        was.artist != next.artist ||
        was.artUri != next.artUri ||
        was.duration != next.duration) {
      _sent = next;
      mediaItem.add(next);
    }
    playbackState.add(PlaybackState(
      controls: [
        MediaControl.rewind,
        playing ? MediaControl.pause : MediaControl.play,
        MediaControl.fastForward,
        MediaControl.stop,
      ],
      systemActions: const {
        MediaAction.seek,
        MediaAction.rewind,
        MediaAction.fastForward,
        MediaAction.stop,
      },
      androidCompactActionIndices: const [0, 1, 2],
      processingState: ended
          ? AudioProcessingState.completed
          : duration > Duration.zero
              ? AudioProcessingState.ready
              : AudioProcessingState.loading,
      playing: playing,
      updatePosition: position,
      speed: rate,
    ));
  }

  @override
  void clear() {
    _sent = null;
    playbackState.add(PlaybackState(
      processingState: AudioProcessingState.idle,
      playing: false,
    ));
    mediaItem.add(null);
  }
}
