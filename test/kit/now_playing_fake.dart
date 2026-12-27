/// A stand-in for the app's player's engine and for the platform's player
/// (component-kit §45), so the player's rules are asserted with no platform:
/// the engine loads what it is handed (or refuses the URLs it is told to),
/// and the system records what it was told.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_app/services/now_playing.dart';

class FakeEngine implements NowPlayingEngine {
  FakeEngine({this.length = const Duration(seconds: 12)});

  /// The length every source reports when it loads.
  Duration length;

  /// URLs that will not load, as a lapsed signed URL will not.
  final Set<String> refuse = {};

  /// While set, a load waits for it, as one over a slow connection does.
  Completer<void>? slow;

  /// What a URL's metadata says, for a card before Play.
  final Map<String, Duration> probes = {};

  final List<String> loaded = [];
  final List<String> probed = [];
  final List<double> rates = [];
  final List<Duration> seeks = [];
  final List<String> calls = [];
  bool playing = false;
  Duration position = Duration.zero;

  /// A real engine reports a seek's position later, on its own schedule;
  /// this one reports it at once unless told not to.
  bool echoSeeks = true;

  late ValueChanged<Duration> _onPosition;
  late ValueChanged<Duration> _onDuration;
  late ValueChanged<bool> _onPlaying;
  late VoidCallback _onCompleted;
  late VoidCallback _onError;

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

  @override
  Future<void> load(String url) async {
    calls.add('load');
    loaded.add(url);
    position = Duration.zero;
    await slow?.future;
    if (refuse.contains(url)) throw Exception('HTTP 403');
    _onDuration(length);
  }

  @override
  Future<void> play() async {
    calls.add('play');
    playing = true;
    _onPlaying(true);
  }

  @override
  Future<void> pause() async {
    calls.add('pause');
    playing = false;
    _onPlaying(false);
  }

  @override
  Future<void> seek(Duration to) async {
    calls.add('seek');
    seeks.add(to);
    position = to;
    if (echoSeeks) _onPosition(to);
  }

  @override
  Future<void> setRate(double rate) async {
    rates.add(rate);
  }

  @override
  Future<void> release() async {
    calls.add('release');
    playing = false;
  }

  @override
  Future<Duration?> probe(String url) async {
    probed.add(url);
    return probes[url];
  }

  // ── What the platform does on its own ──────────────────────────────────

  void tick(Duration to) {
    position = to;
    _onPosition(to);
  }

  /// The source fails mid-play (a lapsed URL paused past its hour).
  void fail() => _onError();

  void complete() {
    playing = false;
    _onPlaying(false);
    _onCompleted();
  }
}

/// The platform's player, as told.
class FakeSystem implements NowPlayingSystem {
  NowPlayingItem? item;
  Duration position = Duration.zero;
  Duration duration = Duration.zero;
  bool playing = false;
  bool ended = false;
  double rate = 1;
  int clears = 0;

  @override
  void show(NowPlayingItem item,
      {required Duration position,
      required Duration duration,
      required bool playing,
      required bool ended,
      required double rate}) {
    this.item = item;
    this.position = position;
    this.duration = duration;
    this.playing = playing;
    this.ended = ended;
    this.rate = rate;
  }

  @override
  void clear() {
    item = null;
    clears++;
  }
}

/// A fresh app's player over [engine], put in place as the app's.
NowPlaying installFakePlayer(FakeEngine engine, {FakeSystem? system}) {
  final np = NowPlaying(engine: engine)..system = system;
  NowPlaying.instance = np;
  return np;
}
