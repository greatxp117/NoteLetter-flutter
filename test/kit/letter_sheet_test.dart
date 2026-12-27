// The full letter's sheet on a phone (screens/letters.md §The full letter;
// component-kit §15 *A page on a sheet*, §30.1), in the app's own nesting: the
// sheet is pushed on the support shell's stack, over the shell's paper.
//
// Three things the platform's sheet got wrong here from 2026-12-21, and no test
// could see: none read what the clock stands on, none looked at the night, and
// none turned the phone. By day the clock was white on white; at night the
// grabber was all but the page's own color; on its side the letter began under
// the camera. The first was found in the real app on a simulator.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_app/app.dart';
import 'package:flutter_app/models/newsletter.dart';
import 'package:flutter_app/pages/letters/letter_reader.dart';
import 'package:flutter_app/state/support_notifier.dart';
import 'package:flutter_app/state/theme_notifier.dart';
import 'package:flutter_app/widgets/support_shell.dart';

/// Never opens its subscription.
class _QuietSupport extends SupportNotifier {
  @override
  void start() {}
}

double _contrast(Color a, Color b) {
  final (x, y) = (a.computeLuminance(), b.computeLuminance());
  return (x > y ? x + .05 : y + .05) / (x > y ? y + .05 : x + .05);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  /// A letter opened over a page of the shell.
  Future<void> open(
    WidgetTester tester, {
    required Brightness hour,
    Size size = const Size(390, 844),
    FakeViewPadding padding = const FakeViewPadding(top: 59, bottom: 34),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.view.padding = padding;
    tester.view.viewPadding = padding;
    tester.platformDispatcher.platformBrightnessTestValue = hour;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final router = GoRouter(
      initialLocation: '/letters',
      routes: [
        ShellRoute(
          navigatorKey: supportShellNavigatorKey,
          builder: (_, _, child) =>
              SupportShell(route: '/letters', child: child),
          routes: [
            GoRoute(
              path: '/letters',
              builder: (_, _) => const Scaffold(body: Text('letters')),
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ThemeNotifier>(create: (_) => ThemeNotifier()),
          ChangeNotifierProvider<SupportNotifier>(
            create: (_) => _QuietSupport(),
          ),
        ],
        child: NoteLetterApp(router: router),
      ),
    );
    await tester.pumpAndSettle();
    showLetterSheet(
      tester.element(find.text('letters')),
      Newsletter.fromJson('n1', const {
        'subject': 'On quiet rooms',
        'html': '<p>A letter.</p>',
      }),
      backLabel: 'Letters',
    );
    await tester.pumpAndSettle();
    expect(find.byType(LetterReaderView), findsOneWidget);
  }

  /// The pixel painted at [at].
  Future<Color> painted(WidgetTester tester, Offset at) async {
    final layer =
        tester.binding.renderViews.first.debugLayer! as OffsetLayer;
    late final ByteData px;
    await tester.runAsync(() async {
      final image = await layer.toImage(at & const Size(1, 1));
      px = (await image.toByteData())!;
      image.dispose();
    });
    final c = Color.fromARGB(
      px.getUint8(3),
      px.getUint8(0),
      px.getUint8(1),
      px.getUint8(2),
    );
    expect(c.a, 1, reason: 'nothing is painted at $at');
    return c;
  }

  for (final hour in Brightness.values) {
    testWidgets('the clock is light, as iOS draws it over every sheet, and '
        'stands on the dark (${hour.name})', (tester) async {
      await open(tester, hour: hour);
      final style = SystemChrome.latestStyle!;
      expect(style.statusBarBrightness, Brightness.dark, reason: 'iOS');
      expect(style.statusBarIconBrightness, Brightness.light, reason: 'Android');
      final ground = await painted(tester, const Offset(60, 30));
      expect(
        _contrast(const Color(0xFFFFFFFF), ground),
        greaterThan(7),
        reason: 'white glyphs on $ground',
      );
    });

    testWidgets('the grabber can be seen (${hour.name})', (tester) async {
      await open(tester, hour: hour);
      final grabber = tester.getRect(
        find.byKey(const ValueKey('d-letter-grabber')),
      );
      expect(grabber.size, const Size(36, 5));
      final bar = await painted(tester, grabber.center);
      final paper = await painted(tester, grabber.center.translate(40, 0));
      expect(_contrast(bar, paper), greaterThan(1.4), reason: '$bar on $paper');
    });
  }

  testWidgets('on its side the letter stands clear of the camera, and its '
      'paper reaches both edges', (tester) async {
    await open(
      tester,
      hour: Brightness.light,
      size: const Size(844, 390),
      padding: const FakeViewPadding(left: 59, right: 59, bottom: 21),
    );
    final page = tester.getRect(find.byType(LetterReaderView));
    expect((page.left, page.right), (0, 844));
    for (final words in [find.text('On quiet rooms'), find.text('Letters')]) {
      for (final e in words.evaluate()) {
        final r = tester.getRect(find.byWidget(e.widget).first);
        expect(r.left, greaterThanOrEqualTo(59), reason: '${e.widget}');
        expect(r.right, lessThanOrEqualTo(844 - 59), reason: '${e.widget}');
      }
    }
  });
}
