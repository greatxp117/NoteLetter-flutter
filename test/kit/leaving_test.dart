// Kit §40 *Leaving*. Xavier, 2026-12-23: "the dismiss animations are too
// sudden/nonexistent right now, fix that". What comes in with a motion goes out
// with one, the way it came, and is SEEN to: each of these reads the thing off
// the frames drawn after it is closed. A settled tree proves nothing here — every
// one of them was gone in the end before this too.
//
// Mutants each was run against: `reverseCurve` dropped from the dialog's route;
// the bar's Escape wrapper mounted only while open; the popover, the picker and
// the reading menu hidden on the press; the panel dropped from the tree on the
// press; the notice given back to the framework; the picture not taken; the
// reduced-motion duration.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:flutter_app/models/tag.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/app_toast.dart';
import 'package:flutter_app/widgets/kit/kit.dart';

const _phone = Size(390, 844);

Future<void> _pump(WidgetTester tester, Widget home,
    {Size size = _phone, bool still = false}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.light,
    builder: (c, child) => MediaQuery(
        data: MediaQuery.of(c).copyWith(disableAnimations: still),
        child: child!),
    home: Scaffold(body: home),
  ));
  await tester.pump();
}

/// One frame of a thing on its way out: how much of it shows, and where it is.
typedef _Frame = ({double o, double y, double h});

double _opacity(WidgetTester tester, Finder f) {
  var o = 1.0;
  tester.element(f).visitAncestorElements((e) {
    final w = e.widget;
    if (w is FadeTransition) o *= w.opacity.value;
    if (w is Opacity) o *= w.opacity;
    return true;
  });
  return o;
}

/// The frames [f] is still drawn in, 16ms apart, from the press that closed it.
Future<List<_Frame>> _leaves(WidgetTester tester, Finder f) async {
  final seen = <_Frame>[];
  await tester.pump();
  for (var i = 0; i < 60; i++) {
    if (f.evaluate().isEmpty) break;
    final box = tester.renderObject(f) as RenderBox;
    seen.add((
      o: _opacity(tester, f),
      y: box.localToGlobal(Offset.zero).dy,
      h: box.size.height,
    ));
    await tester.pump(const Duration(milliseconds: 16));
  }
  expect(f, findsNothing, reason: 'it has gone in the end');
  return seen;
}

/// It fades all the way, over at least [ms], and no frame takes most of it.
void _fades(List<_Frame> seen, {required int ms}) {
  expect(seen.length * 16, greaterThanOrEqualTo(ms));
  expect(seen.first.o, greaterThan(.9), reason: 'it starts from where it was');
  expect(seen.last.o, lessThan(.15), reason: 'and is all but gone at the end');
  // The quill's curve run backwards holds still and then drops: at half its time
  // it still shows .97 of the thing.
  expect(seen[seen.length ~/ 2].o, inInclusiveRange(.2, .8),
      reason: 'half way through, it is half way gone');
  for (var i = 1; i < seen.length; i++) {
    expect(seen[i - 1].o - seen[i].o, lessThan(.35),
        reason: 'no frame is a cut (${seen[i - 1].o} to ${seen[i].o})');
  }
}

Widget _opener(void Function(BuildContext) open) => Builder(
    builder: (c) => Center(
        child: TextButton(onPressed: () => open(c), child: const Text('open'))));

Future<void> _open(WidgetTester tester) async {
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a sheet lifts off as it dropped in, over --dur-slow',
      (tester) async {
    await _pump(tester, _opener((c) => KitOverlaySheet.show(c,
        icon: Icons.search, title: 'A sheet', builder: (_) => const Text('body'))));
    await _open(tester);
    final at = tester.getTopLeft(find.text('body')).dy;
    await tester.tapAt(const Offset(4, 840));
    final seen = await _leaves(tester, find.text('body'));
    _fades(seen, ms: 320);
    expect(seen.last.y, lessThan(at - 7), reason: 'up, the way it came');
  });

  testWidgets('a phone\'s sheet goes back down to the foot', (tester) async {
    await _pump(tester, _opener((c) => KitOverlaySheet.show(c,
        icon: Icons.edit, title: 'A sheet', phoneSheet: true,
        builder: (_) => const Text('body'))));
    await _open(tester);
    final at = tester.getTopLeft(find.text('body')).dy;
    await tester.tapAt(const Offset(195, 40));
    final seen = await _leaves(tester, find.text('body'));
    expect(seen.length * 16, greaterThanOrEqualTo(320));
    expect(seen[1].y, lessThan(at + 30), reason: 'it does not jump off');
    expect(seen.map((s) => s.y.round()).toSet().length, greaterThan(8));
  });

  testWidgets('a confirm goes as a sheet does', (tester) async {
    await _pump(tester, _opener((c) => KitConfirm.show(c,
        title: 'Discard?', confirmLabel: 'Discard', cancelLabel: 'Keep',
        onConfirm: () async => null)));
    await _open(tester);
    await tester.tap(find.text('Keep'));
    _fades(await _leaves(tester, find.text('Discard?')), ms: 320);
  });

  testWidgets('the settings panel, and its scrim, go over --dur-slow; the page '
      'answers at once', (tester) async {
    await _pump(
        tester,
        KitDPage(
          folio: 'F',
          title: 'A page',
          settings: KitPageSettings(
              label: 'Page settings', body: (_, _) => const Text('the panel')),
          child: const SizedBox(height: 1600),
        ));
    await tester.tap(find.bySemanticsLabel('Page settings').first);
    await tester.pumpAndSettle();
    expect(find.text('the panel'), findsOneWidget);
    await tester.tapAt(const Offset(195, 780));
    await tester.pump();
    expect(find.byKey(const ValueKey('d-panel-scrim')).hitTestable(),
        findsNothing, reason: 'what is leaving answers nothing');
    _fades(await _leaves(tester, find.text('the panel')), ms: 320);
    expect(find.byKey(const ValueKey('d-panel-scrim')), findsNothing);
  });

  testWidgets('the bar\'s sheet unfolds, and folds: it is one bar, not one '
      'mounted anew', (tester) async {
    await _pump(
        tester,
        const KitDPage(
          folio: 'F',
          title: 'A page',
          sheet: KitDSheet(
              label: 'In this page',
              peek: Text('the line'),
              body: SizedBox(height: 240, child: Text('the sheet'))),
          child: SizedBox(height: 1600),
        ));
    double bar() => tester.getSize(find.byKey(const ValueKey('d-bar-fill'))).height;
    final shut = bar();
    await tester.tap(find.byKey(const ValueKey('d-bar-sheet')));
    await tester.pump();
    final opening = <int>{};
    for (var i = 0; i < 24; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      opening.add(bar().round());
    }
    expect(opening.length, greaterThan(6), reason: 'it is seen to open');
    await tester.pumpAndSettle();
    final open = bar();
    expect(open, greaterThan(shut + 200));
    await tester.tapAt(const Offset(195, 800));
    await tester.pump();
    final folding = <double>[];
    for (var i = 0; i < 24; i++) {
      folding.add(bar());
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(folding.map((h) => h.round()).toSet().length, greaterThan(8));
    // 90ms in, the quill would have four fifths of it done.
    expect(folding[5], greaterThan(shut + (open - shut) * .6));
    await tester.pumpAndSettle();
    expect(bar(), closeTo(shut, 1));
  });

  testWidgets('a picker goes over --dur-base, and its field is dead meanwhile',
      (tester) async {
    await _pump(
        tester,
        StatefulBuilder(
          builder: (c, set) => Align(
            alignment: Alignment.topLeft,
            child: KitShelfSelect(
              value: '',
              shelves: const [Tag(id: 'a', title: 'Recipes', userId: 'u')],
              none: 'Top level',
              label: 'The shelf',
              onChanged: (_) {},
              onCreate: (_) {},
            ),
          ),
        ));
    await tester.tap(find.text('Top level').first);
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    await tester.tapAt(const Offset(300, 800));
    await tester.pump();
    expect(find.byType(TextField).hitTestable(), findsNothing);
    _fades(await _leaves(tester, find.byType(TextField)), ms: 180);
  });

  testWidgets('a popover goes over --dur-base', (tester) async {
    await _pump(
        tester,
        const Align(
          alignment: Alignment.topCenter,
          child: KitAnchoredPopover(
            headLabel: 'Match',
            headValue: '81',
            semanticsLabel: 'Why it matched',
            body: [Text('the figures')],
            child: Padding(padding: EdgeInsets.all(12), child: Text('81%')),
          ),
        ));
    await tester.tap(find.text('81%'));
    await tester.pumpAndSettle();
    expect(find.text('the figures'), findsOneWidget);
    await tester.tap(find.text('81%'));
    _fades(await _leaves(tester, find.text('the figures')), ms: 180);
  });

  testWidgets('the reading controls go over --dur-base', (tester) async {
    await _pump(
        tester,
        Align(
          alignment: Alignment.topRight,
          child: KitTypeControls(groups: [
            KitTypeGroup(
                label: 'Text size',
                options: const ['Smaller', 'Larger'],
                selected: 0,
                onChanged: (_) {}),
          ]),
        ));
    await tester.tap(find.byType(KitTypeControls));
    await tester.pumpAndSettle();
    expect(find.text('Larger'), findsOneWidget);
    await tester.tapAt(const Offset(195, 800));
    _fades(await _leaves(tester, find.text('Larger')), ms: 180);
  });

  testWidgets('a notice goes over --dur-base', (tester) async {
    await _pump(tester, _opener((c) => AppToast.show(c, 'It is saved')));
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(_opacity(tester, find.text('It is saved')), 1);
    ScaffoldMessenger.of(tester.element(find.text('open'))).hideCurrentSnackBar();
    _fades(await _leaves(tester, find.text('It is saved')), ms: 180);
  });

  testWidgets('a back control that goes to a page not beneath slides the page '
      'it left off over it', (tester) async {
    tester.view.physicalSize = _phone;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(initialLocation: '/home', routes: [
      GoRoute(path: '/home', builder: (_, _) => const Text('Home')),
      GoRoute(path: '/study', builder: (_, _) => const Scaffold(body: Text('Study'))),
      GoRoute(
        path: '/one',
        pageBuilder: (c, s) => KitPushPage(
          key: s.pageKey,
          child: Builder(
            builder: (c) => KitDPage(
              folio: 'F',
              title: 'A session',
              back: KitDBackControl('Study programs',
                  onTap: () => KitNav.back(c, '/study')),
              child: const SizedBox(height: 900),
            ),
          ),
        ),
      ),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(
        MaterialApp.router(theme: AppTheme.light, routerConfig: router));
    await tester.pumpAndSettle();
    router.push('/one');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('d-bar-back')));
    await tester.pump();
    await tester.pump();
    final left = find.byKey(const ValueKey('kit-left-page'));
    expect(left, findsOneWidget);
    expect(find.text('Study'), findsOneWidget, reason: 'under it already');
    expect(router.state.uri.path, '/study');
    final xs = <double>[];
    for (var i = 0; i < 40 && left.evaluate().isNotEmpty; i++) {
      final raw = find.descendant(of: left, matching: find.byType(RawImage));
      xs.add(tester.getTopLeft(raw).dx);
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(left, findsNothing);
    expect(xs.first, lessThan(20));
    expect(xs.last, greaterThan(330));
    expect(xs.length * 16, greaterThanOrEqualTo(320));
  });

  testWidgets('under reduced motion a thing goes at once', (tester) async {
    await _pump(
        tester,
        _opener((c) => KitOverlaySheet.show(c,
            icon: Icons.search, title: 'A sheet', builder: (_) => const Text('body'))),
        still: true);
    await _open(tester);
    await tester.tapAt(const Offset(4, 840));
    await tester.pump();
    await tester.pump();
    expect(find.text('body'), findsNothing);

    await _pump(
        tester,
        KitDPage(
          folio: 'F',
          title: 'A page',
          settings: KitPageSettings(
              label: 'Page settings', body: (_, _) => const Text('the panel')),
          child: const SizedBox(height: 1600),
        ),
        still: true);
    await tester.tap(find.bySemanticsLabel('Page settings').first);
    await tester.pump();
    await tester.tapAt(const Offset(195, 780));
    await tester.pump();
    await tester.pump();
    expect(find.text('the panel'), findsNothing);
  });
}
