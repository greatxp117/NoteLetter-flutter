import 'package:flutter/services.dart';

/// The home-screen widget's reload (5.100.0, ADR-293; screens/widget.md
/// §Reloads). The widget reads its own data and reloads itself hourly; the
/// app asks it to reload sooner whenever it knows the widget is out of date —
/// a newer letter, `readAloud` changed, a sign-in or sign-out — so a new
/// letter appears promptly rather than within the hour.
///
/// Native side: `xp.noteletter/widget` in ios/Runner/AppDelegate.swift
/// (`WidgetCenter.reloadAllTimelines`) and in the Android MainActivity
/// (an `APPWIDGET_UPDATE` broadcast).
class HomeWidget {
  HomeWidget._();

  static const _channel = MethodChannel('xp.noteletter/widget');

  /// The newest letter id the app last told the widget about.
  static String? _lastLetterId;

  /// Asks the widget to redraw. Best effort by construction: WidgetKit's daily
  /// budget may decline it, and a platform with no widget has no handler.
  static Future<void> reload() async {
    try {
      await _channel.invokeMethod<void>('reload');
    } catch (_) {
      // Nothing to tell the reader: the widget still reloads on its own hour,
      // and a test or a web build has no native side to answer.
    }
  }

  /// [reload], once per newest letter the app sees: the first in a launch
  /// (after a sign-in the widget may be drawing nobody's letter) and each one
  /// that arrives after it.
  static void sawLetter(String? id) {
    if (id == null || id == _lastLetterId) return;
    _lastLetterId = id;
    reload();
  }

  /// A sign-out or a sign-in: the widget's reader changed.
  static void accountChanged() {
    _lastLetterId = null;
    reload();
  }
}
