/// The car (features/carplay.md): the letters that can be listened to, the one
/// playing, its passages, *Less* and *More* from the source being read, and
/// the speed. This side decides everything the car shows and says; the native
/// side (ios/Runner/CarPlay) draws it with CarPlay's own templates.
///
/// It stands apart from the widget tree on purpose: a car opens the app with
/// the phone locked in a pocket, and then there is no window and no screen,
/// only this and the app's player ([NowPlaying]).
///
/// Nothing is read until a car is there, and nothing after it has gone.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/newsletter.dart';
import '../models/newsletter_settings.dart';
import '../pages/letters/letter_reader.dart' show letterTitle;
import '../pages/reader/reader_prefs.dart';
import '../widgets/kit/kit_d_format.dart' show kitLongDay;
import 'firestore_service.dart';
import 'letter_audio.dart';
import 'now_playing.dart';
import 'source_weights.dart';

class CarPlay {
  CarPlay({
    required Listenable session,
    required String? Function() reader,
    NowPlaying? player,
    SourceWeights? weights,
    this.tryAgain = const Duration(seconds: 30),
  }) : _session = session,
       _reader = reader,
       _np = player ?? NowPlaying.instance,
       _weights = weights ?? SourceWeights.instance;

  static const channel = MethodChannel('xp.noteletter/carplay');

  // Every sentence the car can show. A driver reads them, so each says how
  // things stand and none asks for the phone (Apple's CarPlay guide).
  static const signedOut = ('NoteLetter is signed out.', '');
  static const opening = ('Opening your letters…', '');
  static const unread = ('Your letters could not be read.', '');
  static const readAloudOff = (
    'Read aloud is off.',
    'Letters play here when it is on in Letter settings.',
  );
  static const noLetters = (
    'No letters to play yet.',
    'Each one is here once it has been written.',
  );
  static const notPlayed = 'This letter could not be played.';
  static const notSaved = 'That could not be saved.';

  /// The reader's session, and who it is: null is signed out.
  final Listenable _session;
  final String? Function() _reader;
  final NowPlaying _np;
  final SourceWeights _weights;

  /// How long after a refused read it is asked again. The car has no control
  /// for it, and the sentence stood for the whole drive.
  final Duration tryAgain;
  Timer? _again;

  bool _car = false;
  String? _uid;
  List<Newsletter>? _letters;
  NewsletterSettings? _settings;
  bool _lettersFailed = false;
  bool _settingsFailed = false;
  StreamSubscription<List<Newsletter>>? _sub;

  /// Bumped with each car and each reader: an answer for the last one is
  /// dropped.
  int _gen = 0;

  /// The letter pressed last, while its narration is asked for.
  int _press = 0;

  /// The sources whose priority this drive has read.
  final Set<String> _read = {};
  String? _sent;

  /// Tells the native side this one is listening, and learns whether a car is
  /// already there. A platform with no such side answers nothing.
  Future<void> start() async {
    channel.setMethodCallHandler(_call);
    try {
      final now = await channel.invokeMapMethod<String, Object?>('ready');
      if (now?['connected'] == true) _arrive();
    } on MissingPluginException {
      // Android, and an iOS build with no car screens.
    } on PlatformException catch (e) {
      debugPrint('NoteLetter: the car’s screens did not answer: $e');
    }
  }

  Future<Object?> _call(MethodCall call) async {
    switch (call.method) {
      case 'connected':
        _arrive();
      case 'disconnected':
        _leave();
      case 'play':
        return _play(call.arguments as String);
      case 'passage':
        final passages = _np.item?.passages ?? const [];
        final i = call.arguments as int;
        if (i < passages.length) {
          await _np.seek(passages[i].startsAt);
          await _np.resume();
        }
      case 'choose':
        final p = _heard;
        if (p == null) return null;
        final refused = await _weights.press(
          p.documentId,
          call.arguments as String,
        );
        return refused == null ? null : notSaved;
      case 'rate':
        final p = ReaderPrefs.current.value;
        final i = ReaderPrefs.rates.indexOf(p.rate);
        await ReaderPrefs.set(
          p.copyWith(
            rate: ReaderPrefs.rates[(i + 1) % ReaderPrefs.rates.length],
          ),
        );
      default:
        throw MissingPluginException();
    }
    return null;
  }

  // ── A drive ──────────────────────────────────────────────────────────────

  void _arrive() {
    if (_car) {
      // The car is there again, and shows nothing until it is told.
      _sent = null;
      return _tell();
    }
    _car = true;
    _sent = null;
    _np.namesPassages = true;
    _session.addListener(_onSession);
    _np.addListener(_tell);
    _weights.addListener(_tell);
    _open();
  }

  void _leave() {
    if (!_car) return;
    _car = false;
    _np.namesPassages = false;
    _session.removeListener(_onSession);
    _np.removeListener(_tell);
    _weights.removeListener(_tell);
    _close();
  }

  void _onSession() {
    if (_reader() == _uid) return;
    _close();
    _open();
  }

  void _close() {
    _gen++;
    _press++;
    _again?.cancel();
    _again = null;
    _sub?.cancel();
    _sub = null;
    _letters = null;
    _settings = null;
    _lettersFailed = false;
    _settingsFailed = false;
    _read.clear();
  }

  void _open() {
    _uid = _reader();
    if (_uid != null) {
      _readLetters();
      _readSettings();
    }
    _tell();
  }

  void _readLetters() {
    _sub?.cancel();
    _sub = FirestoreService.instance.subscribeNewsletters().listen(
      (rows) {
        _letters = rows;
        _lettersFailed = false;
        _tell();
      },
      onError: (_) {
        _lettersFailed = true;
        _askAgain();
        _tell();
      },
    );
  }

  void _readSettings() {
    final gen = _gen;
    FirestoreService.instance.getNewsletterSettings().then(
      (s) {
        if (gen != _gen) return;
        _settings = s;
        _settingsFailed = false;
        _tell();
      },
      onError: (_) {
        if (gen != _gen) return;
        _settingsFailed = true;
        _askAgain();
        _tell();
      },
    );
  }

  void _askAgain() => _again ??= Timer(tryAgain, () {
    _again = null;
    if (_lettersFailed) _readLetters();
    if (_settingsFailed) _readSettings();
  });

  // ── What it shows ────────────────────────────────────────────────────────

  /// The passage being read, when a letter with placed passages plays.
  HeardPassage? get _heard {
    final passages = _np.item?.passages ?? const <HeardPassage>[];
    if (passages.isEmpty) return null;
    final at = HeardPassage.indexAt(passages, _np.time);
    return passages[at < 0 ? 0 : at];
  }

  List<Newsletter> get _playable => [
    for (final n in _letters ?? const <Newsletter>[])
      if (offersListen(_settings?.readAloud, n)) n,
  ];

  (String, String)? get _message {
    if (_uid == null) return signedOut;
    final settings = _settings;
    if (_letters == null || settings == null) {
      // Letters read before a refusal are still there to play.
      return (_letters == null && _lettersFailed) || _settingsFailed
          ? unread
          : opening;
    }
    if (!settings.readAloud) return readAloudOff;
    return _playable.isEmpty ? noLetters : null;
  }

  @visibleForTesting
  Map<String, Object?> get state {
    final message = _message;
    final item = _np.item;
    final heard = _heard;
    final choice = heard == null ? null : _weights.chosen(heard.documentId);
    return {
      if (message != null)
        'message': {'title': message.$1, 'detail': message.$2},
      'letters': [
        if (message == null)
          for (final n in _playable)
            {
              'id': n.id,
              'title': letterTitle(n),
              'date': n.generatedAt == null ? '' : kitLongDay(n.generatedAt!),
              'playing': _np.isCurrent('letter:${n.id}'),
            },
      ],
      if (item != null)
        'now': {
          'passages': [
            for (final p in item.passages) {'source': p.name, 'title': p.title},
          ],
          'at': HeardPassage.indexAt(item.passages, _np.time),
          'choice': choice == 'high' || choice == 'low' ? choice : null,
          'canChoose': heard != null && _weights.offers(heard.documentId),
        },
    };
  }

  void _tell() {
    if (!_car) return;
    final heard = _heard;
    if (heard != null && _read.add(heard.documentId)) {
      _weights.read(heard.documentId);
    }
    // The player speaks several times a second, and almost never of anything
    // the car shows.
    final next = state;
    final said = jsonEncode(next);
    if (said == _sent) return;
    _sent = said;
    unawaited(
      channel.invokeMethod<void>('state', next).catchError((Object e) {
        debugPrint('NoteLetter: the car was not told: $e');
      }),
    );
  }

  /// Starts a letter; null once it plays, else the sentence to show.
  Future<String?> _play(String id) async {
    final press = ++_press;
    if (_np.isCurrent('letter:$id') && _np.error == null) {
      await _np.resume();
      return null;
    }
    final letter = _playable.where((n) => n.id == id).firstOrNull;
    if (letter == null) return notPlayed;
    final NowPlayingItem? item;
    try {
      item = await letterItem(letter);
    } catch (_) {
      return press == _press ? notPlayed : null;
    }
    // Another letter was pressed while this one was narrated, or the reader
    // changed.
    if (press != _press) return null;
    if (item == null) return notPlayed;
    _read.clear();
    await _np.start(item);
    return _np.error == null ? null : notPlayed;
  }
}
