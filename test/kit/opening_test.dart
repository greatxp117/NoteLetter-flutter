// Component kit §52 — the opening (features/opening.md; UI-only at 5.117.0).
//
// Two clients play one signature, so this holds Flutter's to web's: the name's
// outlines to the contracts' wordmark.json (one source, build_wordmark.py), the
// five tracks to app-opening.css's keyframes, the lift rule to opening.js's.
// Then what only this client can get wrong: a test tree draws nothing unless
// armed, the first frame is the launch screen's (the quill, 44, centred), the
// layer lifts on the reads and never later than the cap, and under reduced
// motion nothing writes.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:flutter_app/state/auth_notifier.dart';
import 'package:flutter_app/state/documents_notifier.dart';
import 'package:flutter_app/theme/app_colors.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit.dart';
import 'package:flutter_app/widgets/kit/kit_wordmark_path.g.dart';

const _web = '../NoteLetter-web/src/styles/app-opening.css';
const _json = '../NoteLetter-contracts/assets/opening/wordmark.json';

/// A keyframes block's stops as (ms, value), every stop of a "0%, 12.31%"
/// list included.
List<(double, double)> _stops(String css, String name, String fn) {
  final start = css.indexOf('@keyframes $name {');
  expect(start, isNot(-1), reason: '$name is in app-opening.css');
  var depth = 0, end = start;
  for (var i = css.indexOf('{', start); i < css.length; i++) {
    if (css[i] == '{') depth++;
    if (css[i] == '}' && --depth == 0) {
      end = i;
      break;
    }
  }
  final body = css.substring(start, end);
  final out = <(double, double)>[];
  final stop = RegExp(
    r'([\d.]+%(?:,\s*[\d.]+%)*)\s*\{[^}]*?' + fn + r'\((-?[\d.]+)(?:px|deg)?\)',
  );
  for (final m in stop.allMatches(body)) {
    final v = double.parse(m.group(2)!);
    for (final p in m.group(1)!.split(',')) {
      final pct = double.parse(p.trim().replaceAll('%', ''));
      out.add((pct / 100 * KitOpening.signMs, v));
    }
  }
  return out;
}

void _same(List<(double, double)> web, List<KitKey> dart, String name) {
  expect(dart.length, web.length, reason: '$name: one key per web stop');
  for (var i = 0; i < web.length; i++) {
    expect(dart[i].ms, closeTo(web[i].$1, 1), reason: '$name stop $i: time');
    expect(dart[i].v, closeTo(web[i].$2, 0.01), reason: '$name stop $i: value');
  }
}

/// Signed in, the reads never answering: only the cap lifts it.
class _SignedIn extends ChangeNotifier implements AuthNotifier {
  @override
  bool get isLoggedIn => true;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Widget _app({bool still = false, AuthNotifier? auth}) {
  Widget app = MaterialApp(
    theme: AppTheme.light,
    builder: (context, child) => KitOpening(child: child!),
    home: const Scaffold(body: Center(child: Text('Home'))),
  );
  if (still) {
    app = MediaQuery(
      data: const MediaQueryData(disableAnimations: true),
      child: app,
    );
  }
  if (auth == null) return app;
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthNotifier>.value(value: auth),
      // Loading until it starts — and nothing starts it here.
      ChangeNotifierProvider<DocumentsNotifier>(
        create: (_) => DocumentsNotifier(),
      ),
    ],
    child: app,
  );
}

Finder get _quill => find.descendant(
  of: find.byType(KitOpening),
  matching: find.byType(KitQuill),
);

void main() {
  tearDown(() => KitOpening.armed = false);

  group('one signature, two clients', () {
    test('the name is the contracts\' wordmark', () {
      final j = jsonDecode(File(_json).readAsStringSync()) as Map;
      expect(kWordmarkInkLeft, closeTo((j['inkLeft'] as num).toDouble(), .01));
      expect(kWordmarkWidth, closeTo((j['width'] as num).toDouble(), .01));
      expect(kWordmarkCapTop, closeTo((j['capTop'] as num).toDouble(), .01));
      final b = kWordmarkPath().getBounds();
      expect(b.left, closeTo(kWordmarkInkLeft, .5));
      expect(b.top, closeTo(kWordmarkCapTop, .5));
      expect(
        b.right,
        closeTo(kWordmarkWidth, .5),
        reason: 'the ink\'s right edge',
      );
      final d = j['d'] as String;
      final src = File(
        'lib/widgets/kit/kit_wordmark_path.g.dart',
      ).readAsStringSync();
      expect(
        '..moveTo('.allMatches(src).length,
        'M'.allMatches(d).length,
        reason: 'one contour per web subpath',
      );
    });

    test('the tracks are app-opening.css\'s keyframes', () {
      final css = File(_web).readAsStringSync();
      _same(_stops(css, 'op-x', 'translateX'), KitOpeningTracks.x, 'op-x');
      _same(_stops(css, 'op-y', 'translateY'), KitOpeningTracks.y, 'op-y');
      _same(_stops(css, 'op-r', 'rotate'), KitOpeningTracks.r, 'op-r');
      expect(css, contains('animation: op-wet 1300ms'));
      expect(css, contains('29.23% { clip-path: inset(0 100% 0 0)'));
      expect(KitOpeningTracks.wet.first.ms, closeTo(380, 1));
      expect(KitOpeningTracks.wet.last.ms, closeTo(900, 1));
      expect(KitOpeningTracks.dry.first.ms, closeTo(600, 1));
      expect(KitOpeningTracks.dry.last.ms, closeTo(1120, 1));
      expect(KitOpeningTracks.fade.first.ms, closeTo(1120, 1));
    });

    test('it lifts on opening.js\'s rule', () {
      bool due(int e, int? r, [bool s = false]) =>
          KitOpening.due(elapsed: e, readyFor: r, still: s);
      expect(due(100, 200), isFalse, reason: 'the signature first');
      expect(due(1300, 64), isTrue);
      expect(due(1300, 20), isFalse, reason: "§40's quiet");
      expect(due(2000, null), isFalse, reason: 'the reads are out');
      expect(due(2400, null), isTrue, reason: 'never later than the cap');
      expect(due(80, 64, true), isTrue, reason: 'still: only the page');
      expect(KitOpening.signMs, 1300);
      expect(KitOpening.capMs, 2400);
      expect(KitOpening.out.inMilliseconds, 360);
    });
  });

  // The system draws these before the first frame; the opening's first frame
  // is the quill at 44 on --bg, so they must be exactly that (build_launch.py).
  group('the launch screens', () {
    String hex(Color c) =>
        '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';
    const res = 'android/app/src/main/res';

    test('iOS: the quill at 44pt on the ground colour', () {
      final sb = File(
        'ios/Runner/Base.lproj/LaunchScreen.storyboard',
      ).readAsStringSync();
      expect(
        sb,
        contains('<color key="backgroundColor" name="LaunchGround"/>'),
      );
      expect(
        sb,
        contains('<image name="LaunchImage" width="44" height="44"/>'),
      );
      final img = jsonDecode(
        File(
          'ios/Runner/Assets.xcassets/LaunchImage.imageset/Contents.json',
        ).readAsStringSync(),
      );
      final files = [for (final i in img['images']) i['filename'] as String];
      expect(
        files,
        containsAll(['LaunchImage@3x.png', 'LaunchImage-dark@3x.png']),
      );
      final ground = jsonDecode(
        File(
          'ios/Runner/Assets.xcassets/LaunchGround.colorset/Contents.json',
        ).readAsStringSync(),
      );
      String rgb(Map c) {
        final k = c['color']['components'] as Map;
        return '#${[
          for (final n in ['red', 'green', 'blue']) (k[n] as String).substring(2),
        ].join()}';
      }

      expect(rgb(ground['colors'][0]), hex(AppColors.backgroundLight));
      expect(rgb(ground['colors'][1]), hex(AppColors.backgroundDark));
    });

    test('Android: --bg and --fg, light and night, and the splash', () {
      final day = File('$res/values/launch.xml').readAsStringSync();
      final night = File('$res/values-night/launch.xml').readAsStringSync();
      expect(
        day,
        contains('"launch_ground">${hex(AppColors.backgroundLight)}<'),
      );
      expect(day, contains('"launch_ink">${hex(AppColors.foregroundLight)}<'));
      expect(
        night,
        contains('"launch_ground">${hex(AppColors.backgroundDark)}<'),
      );
      expect(night, contains('"launch_ink">${hex(AppColors.foregroundDark)}<'));
      expect(
        File('$res/drawable-v23/launch_background.xml').readAsStringSync(),
        contains('@drawable/launch_quill'),
      );
      for (final v in ['values-v31', 'values-night-v31']) {
        final st = File('$res/$v/styles.xml').readAsStringSync();
        expect(
          st,
          contains(
            'windowSplashScreenAnimatedIcon">@drawable/launch_splash_quill',
          ),
        );
        expect(
          st,
          contains('windowSplashScreenBackground">@color/launch_ground'),
        );
      }
      final q = File('$res/drawable/launch_quill.xml').readAsStringSync();
      expect(q, contains('android:width="44dp"'));
    });

    test('no XML comment in them holds a double hyphen (a build error, '
        'not a lint)', () {
      final files = [
        File('ios/Runner/Base.lproj/LaunchScreen.storyboard'),
        ...Directory(res)
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.xml')),
      ];
      for (final f in files) {
        for (final m in RegExp(
          r'<!--(.*?)-->',
          dotAll: true,
        ).allMatches(f.readAsStringSync())) {
          expect(m.group(1)!.contains('--'), isFalse, reason: f.path);
        }
      }
    });
  });

  group('the launch layer', () {
    setUp(() {
      final v =
          TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
      v.physicalSize = const Size(390, 844);
      v.devicePixelRatio = 1;
    });
    tearDown(() {
      final v =
          TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
      v.resetPhysicalSize();
      v.resetDevicePixelRatio();
    });

    testWidgets('not armed, it draws nothing', (t) async {
      await t.pumpWidget(_app());
      expect(_quill, findsNothing);
      expect(find.text('Home'), findsOneWidget);
    });

    testWidgets('its first frame is the launch screen: the quill, 44, '
        'centred', (t) async {
      KitOpening.armed = true;
      await t.pumpWidget(_app());
      final r = t.getRect(_quill);
      expect(r.size, const Size(44, 44));
      expect(r.center.dx, closeTo(195, .5));
      expect(r.center.dy, closeTo(422, .5));
      await t.pump(const Duration(seconds: 3));
      await t.pumpAndSettle();
    });

    testWidgets('signed out, it rests before the name, then goes', (t) async {
      KitOpening.armed = true;
      await t.pumpWidget(_app());
      await t.pump(const Duration(milliseconds: 1250));
      expect(_quill, findsOneWidget, reason: 'the signature plays out');
      await t.pump(const Duration(milliseconds: 60));
      // At rest: the logo's place, before the name.
      final r = t.getRect(_quill);
      expect(r.left, closeTo(195 - 128, .5));
      for (var i = 0; i < 30; i++) {
        await t.pump(const Duration(milliseconds: 16));
      }
      await t.pump(const Duration(milliseconds: 400));
      expect(_quill, findsNothing);
      expect(find.text('Home'), findsOneWidget);
    });

    testWidgets('signed in with the reads out, the cap lifts it', (t) async {
      KitOpening.armed = true;
      await t.pumpWidget(_app(auth: _SignedIn()));
      for (var ms = 0; ms < 2300; ms += 50) {
        await t.pump(const Duration(milliseconds: 50));
      }
      expect(_quill, findsOneWidget, reason: 'waiting on the library');
      await t.pump(const Duration(milliseconds: 150));
      await t.pump(const Duration(milliseconds: 400));
      expect(_quill, findsNothing);
    });

    testWidgets('reduced motion: it stands still, writes nothing, goes when '
        'the page is ready', (t) async {
      KitOpening.armed = true;
      await t.pumpWidget(_app(still: true));
      expect(t.getRect(_quill).center.dx, closeTo(195, .5));
      expect(
        find.descendant(
          of: find.byType(KitOpening),
          matching: find.byWidgetPredicate(
            (w) =>
                w is CustomPaint &&
                w.painter.runtimeType.toString() == '_NamePainter',
          ),
        ),
        findsNothing,
      );
      for (var i = 0; i < 8; i++) {
        await t.pump(const Duration(milliseconds: 16));
      }
      await t.pump(const Duration(milliseconds: 16));
      expect(_quill, findsNothing);
    });
  });
}
