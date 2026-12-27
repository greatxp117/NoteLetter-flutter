/// An overlay opens over the whole screen, never inside the shell (kit §15,
/// §30: an open overlay's scrim covers the tab bar).
///
/// The app's screens live in a `ShellRoute`, so the NEAREST navigator is the
/// shell's: a sheet opened on it sits between the app header and a live tab
/// bar, and the shorter space clips its body. `showDialog` and
/// `showGeneralDialog` go to the root navigator by default; `showModalBottomSheet`
/// does NOT, and must say so. `KitOverlay` learned it and fixed itself; the
/// split-shelf sheet, opened from For your review, never did. The kit pushes
/// its docked sheet itself now (`showKitSheet`, so the page behind blurs as
/// far as the sheet has come), and names the root there. The web's twin
/// (2026-12-11): `.main` isolates its stacking, so a §15 sheet rendered in
/// the routed view drew under the dock's head and the tab bar on a phone
/// (web `tests/contract/overlay-stacking.test.js`).
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_app/router.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit.dart';
import 'package:flutter_app/widgets/support_shell.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

/// The argument list of each call to [fn] in [src], balanced over parens.
Iterable<String> _calls(String src, String fn) sync* {
  for (final m in RegExp('\\b$fn\\s*(<[^>(]*>)?\\(').allMatches(src)) {
    var depth = 0;
    for (var i = m.end - 1; i < src.length; i++) {
      final c = src[i];
      if (c == '(') depth++;
      if (c == ')' && --depth == 0) {
        yield src.substring(m.end, i);
        break;
      }
    }
  }
}

void main() {
  final files = Directory('lib')
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'))
      .map((f) => MapEntry(f.path,
          f.readAsStringSync().replaceAll(RegExp(r'^\s*///?.*$', multiLine: true), '')));

  test('every bottom sheet opens on the root navigator', () {
    final wrong = <String>[];
    final routes = <String>[];
    var kit = 0;
    for (final f in files) {
      for (final args in _calls(f.value, 'showModalBottomSheet')) {
        if (!RegExp(r'useRootNavigator:\s*true').hasMatch(args)) wrong.add(f.key);
      }
      kit += _calls(f.value, 'showKitSheet').length;
      if (RegExp(r'\bModalBottomSheetRoute\b|\bshowBottomSheet\b')
          .hasMatch(f.value)) {
        routes.add(f.key);
      }
    }
    expect(wrong, isEmpty,
        reason: 'on the shell navigator the sheet sits under the tab bar');
    expect(kit, greaterThanOrEqualTo(2),
        reason: 'the reader read nothing: the kit opens it and declares it');
    expect(routes, ['lib/widgets/kit/kit_leave.dart'],
        reason: 'a sheet pushed anywhere else picks its own navigator; the '
            'kit\'s covers the screen (the next test)');
  });

  testWidgets('the kit\'s docked sheet, opened inside the shell, covers the '
      'header and the tab bar', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late BuildContext inShell;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Column(children: [
        const SizedBox(height: 90, child: Text('the header')),
        Expanded(
          child: Navigator(
            onGenerateRoute: (_) => MaterialPageRoute<void>(builder: (c) {
              inShell = c;
              return const SizedBox.expand();
            }),
          ),
        ),
        const SizedBox(height: 84, child: Text('the tab bar')),
      ]),
    ));
    KitOverlaySheet.show(
      inShell,
      icon: Icons.add,
      title: 'Add a source',
      phoneSheet: true,
      builder: (_) => const SizedBox(height: 200),
    );
    await tester.pumpAndSettle();
    expect(find.text('Add a source'), findsOneWidget);
    expect(tester.getRect(find.byType(ModalBarrier).last),
        const Rect.fromLTWH(0, 0, 390, 844));
    expect(find.text('the tab bar').hitTestable(), findsNothing);
    final sheet = tester.getRect(find.byType(KitOverlaySheet));
    expect(sheet.bottom, 844, reason: 'it stands at the screen\'s own foot');
  });

  test('no dialog is sent back into the shell', () {
    final wrong = <String>[];
    for (final f in files) {
      for (final fn in ['showDialog', 'showGeneralDialog', 'showModalBottomSheet']) {
        for (final args in _calls(f.value, fn)) {
          if (RegExp(r'useRootNavigator:\s*false').hasMatch(args)) wrong.add('${f.key} $fn');
        }
      }
    }
    expect(wrong, isEmpty);
  });

  // A proposal's Open source (UI-only at 5.110.0) pushes the Reader over its
  // review's sheet, so that sheet opens on the support shell's navigator —
  // the stack the Reader is pushed onto — and not the root's, which drew the
  // Reader UNDER the sheet (test/kit/proposal_open_source_test.dart). That is
  // still the whole screen only while the support shell HOLDS the rail-and-pane
  // shell: both halves are asserted here, on the app's own route table.
  test('a sheet a Reader is pushed over names the support shell, which holds '
      'the rail-and-pane shell and the Reader', () {
    final named = <String>[];
    for (final f in files) {
      for (final m in RegExp(r'\bnavigator:\s*([A-Za-z_][\w.]*)')
          .allMatches(f.value)) {
        named.add('${f.key} ${m.group(1)}');
      }
    }
    expect(named.where((n) => n.endsWith(' stack')).length,
        greaterThanOrEqualTo(3),
        reason: 'the reader read nothing: backfill, re-shelve and reorganize '
            'name the stack (the syllabus sheet is handed it)');
    final hosts = {
      for (final n in named)
        if (!n.endsWith(' navigator') && !n.endsWith(' stack')) n,
    };
    expect(hosts, isEmpty,
        reason: 'a sheet is hosted by the root or by the support shell only');
    final review = File('lib/pages/review/task_review.dart').readAsStringSync();
    expect(review, contains('final stack = supportShellNavigatorKey.currentState;'));

    final shell = appRoutes()
        .whereType<ShellRoute>()
        .singleWhere((r) => r.navigatorKey == supportShellNavigatorKey);
    expect(
        shell.routes.whereType<GoRoute>().map((r) => r.path),
        contains('/reader/:docId'),
        reason: 'the Reader is pushed onto the support shell\'s stack');
    final pane = shell.routes.whereType<ShellRoute>().single;
    expect(pane.routes.whereType<GoRoute>().map((r) => r.path),
        contains('/review'),
        reason: 'the rail-and-pane shell (and its tab bar) is UNDER a sheet on '
            'that stack, so its scrim still covers the whole screen');
  });
}
