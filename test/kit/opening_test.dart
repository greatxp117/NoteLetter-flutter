// Component kit §52 — the opening (features/opening.md; redrawn 2026-12-22,
// UI-only at 5.121.0).
//
// Two clients play one signature, so this holds Flutter's to web's: the name's
// outlines to the contracts' wordmark.json (one source, build_wordmark.py), the
// three tracks to app-opening.css's, the lift rule to opening.js's.
// Then what only this client can get wrong: a test tree draws nothing unless
// armed, the first frame is the launch screen's (the quill, 44, centred), the
// layer lifts on the reads and never later than the cap, a late frame holds the
// move and never jumps it, and under reduced motion no name is drawn.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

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

/// A keyframes block's stops as (fraction, value).
List<(double, double)> _stops(String css, String name, String fn) {
  final body = RegExp(
    '@keyframes $name \\{((?:[^{}]*\\{[^}]*\\})+)',
  ).firstMatch(css);
  expect(body, isNotNull, reason: '$name is in app-opening.css');
  final stop = RegExp(
    r'(from|to|[\d.]+%)\s*\{[^}]*?' + fn + r'\((-?[\d.]+)(?:px|deg)?\)',
  );
  return [
    for (final m in stop.allMatches(body!.group(1)!))
      (
        switch (m.group(1)!) {
          'from' => 0,
          'to' => 1,
          final p => double.parse(p.replaceAll('%', '')) / 100,
        },
        double.parse(m.group(2)!),
      ),
  ];
}

/// A track is web's keyframes over web's own duration and delay.
void _same(String css, String name, String fn, List<KitKey> dart) {
  final run = RegExp(
    'animation: $name (\\d+)ms (?:var\\(--ease-in-out\\) )?(\\d+)ms both',
  ).firstMatch(css);
  expect(run, isNotNull, reason: '$name runs once, after a delay');
  final dur = int.parse(run!.group(1)!), wait = int.parse(run.group(2)!);
  final web = _stops(css, name, fn);
  expect(dart.length, web.length, reason: '$name: one key per web stop');
  for (var i = 0; i < web.length; i++) {
    final at = wait + web[i].$1 * dur;
    expect(dart[i].ms, closeTo(at, .5), reason: '$name stop $i: time');
    expect(dart[i].v, web[i].$2, reason: '$name stop $i: value');
  }
}

/// Signed in, the reads never answering: only the cap lifts it.
class _SignedIn extends ChangeNotifier implements AuthNotifier {
  @override
  bool get isLoggedIn => true;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

/// Counts how often the page under the opening is made.
class _Page extends StatefulWidget {
  const _Page();
  static int made = 0;
  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  @override
  void initState() {
    super.initState();
    _Page.made++;
  }

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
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

    // Web's opening was redrawn on 2026-12-29 (Xavier's third of six), and this one waits until they have seen it
    // there: QUEUE F-274. Until then the two below hold only to the drawing this client still plays.
    const held = 'F-274: web plays the new opening; held for Xavier';

    test('the tracks are app-opening.css\'s keyframes', skip: held, () {
      final css = File(_web).readAsStringSync();
      _same(css, 'op-x', 'translateX', KitOpeningTracks.x);
      _same(css, 'op-cover', 'translateX', KitOpeningTracks.cover);
      _same(css, 'op-r', 'rotate', KitOpeningTracks.r);
    });

    test('it lifts on opening.js\'s rule', () {
      bool due(int e, double p, int? r, [bool s = false]) =>
          KitOpening.due(elapsed: e, played: p, readyFor: r, still: s);
      expect(due(1200, 899, 200), isFalse, reason: 'the signature first');
      expect(due(1200, 900, 64), isTrue);
      expect(due(1200, 900, 20), isFalse, reason: "§40's quiet");
      expect(due(2000, 900, null), isFalse, reason: 'the reads are out');
      expect(due(2400, 300, null), isTrue, reason: 'never later than the cap');
      expect(due(80, 0, 64, true), isTrue, reason: 'still: only the page');
      final js = File(
        '../NoteLetter-web/src/shell/opening.js',
      ).readAsStringSync();
      expect(js, contains('CAP_MS = ${KitOpening.capMs};'));
      expect(js, contains('QUIET_MS = ${KitOpening.quietMs};'));
      expect(js, contains('OUT_MS = ${KitOpening.out.inMilliseconds};'));
    });

    test('the signature is opening.js\'s', skip: held, () {
      final js = File(
        '../NoteLetter-web/src/shell/opening.js',
      ).readAsStringSync();
      expect(js, contains('SIGN_MS = ${KitOpening.signMs};'));
    });

    test('it moves at a calm moment, and never waits past 1600', () {
      bool starts(int e, bool r, int c) =>
          KitOpening.starts(elapsed: e, ready: r, calm: c);
      expect(starts(60, true, 3), isTrue, reason: 'the reads are in');
      expect(starts(60, true, 2), isFalse, reason: 'the app is still building');
      expect(starts(499, false, 9), isFalse, reason: 'the reads may land');
      expect(starts(500, false, 3), isTrue);
      expect(starts(1599, true, 0), isFalse);
      expect(starts(1600, false, 0), isTrue);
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

    testWidgets('signed out, the quill draws aside, then it goes', (t) async {
      KitOpening.armed = true;
      await t.pumpWidget(_app());
      var last = t.getRect(_quill).left, most = 0.0;
      for (var i = 0; i < 52; i++) {
        await t.pump(const Duration(milliseconds: 16));
        final x = t.getRect(_quill).left;
        most = math.max(most, (x - last).abs());
        last = x;
      }
      expect(
        find.descendant(
          of: find.byType(KitOpening),
          matching: find.byWidgetPredicate(
            (w) =>
                w is DecoratedBox &&
                w.decoration is BoxDecoration &&
                (w.decoration as BoxDecoration).gradient != null,
          ),
        ),
        findsNothing,
        reason: 'the sheet is off the name, so it cannot blot the page',
      );
      // At rest: the logo's place, before the name.
      expect(t.getTopLeft(_quill).dx, closeTo(195 - 128, .5));
      expect(most, lessThan(28), reason: 'a frame can show every step');
      for (var i = 0; i < 40; i++) {
        await t.pump(const Duration(milliseconds: 16));
      }
      expect(_quill, findsNothing);
      expect(find.text('Home'), findsOneWidget);
    });

    testWidgets('a late frame holds the move, it never jumps it', (t) async {
      KitOpening.armed = true;
      await t.pumpWidget(_app());
      for (var i = 0; i < 20; i++) {
        await t.pump(const Duration(milliseconds: 16));
      }
      final before = t.getRect(_quill).left;
      expect(before, lessThan(195 - 22), reason: 'it is moving');
      await t.pump(const Duration(milliseconds: 400));
      expect((t.getRect(_quill).left - before).abs(), lessThan(20));
      await t.pump(const Duration(seconds: 3));
      await t.pumpAndSettle();
    });

    testWidgets('the app under it is made once: the layer goes, nothing '
        'under it is built again', (t) async {
      KitOpening.armed = true;
      _Page.made = 0;
      await t.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          // The scopes app.dart puts here hold state of their own.
          builder: (context, child) =>
              KitOpening(child: Stack(children: [const _Page(), child!])),
          home: const SizedBox.shrink(),
        ),
      );
      for (var i = 0; i < 90; i++) {
        await t.pump(const Duration(milliseconds: 16));
      }
      expect(_quill, findsNothing);
      expect(_Page.made, 1);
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

    testWidgets('reduced motion: it stands still, draws no name, goes when '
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
