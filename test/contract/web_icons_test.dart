// The kit's icons are web's (ADR-309 part 5, features/native-phone.md): a
// mirror of NoteLetter-web/src/icons.jsx, never a redrawing. This file is what
// keeps it a mirror.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_app/widgets/kit/kit_icon.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('kit_web_icons.g.dart is current with icons.jsx', () {
    final r = Process.runSync('python3', ['tool/gen_web_icons.py', '--check']);
    expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
  });

  test('the mirror holds web\'s set: every Ico but the filled feather', () {
    final jsx = File('../NoteLetter-web/src/icons.jsx').readAsStringSync();
    final names = RegExp(r'^export const (Ico\w+)', multiLine: true)
        .allMatches(jsx)
        .map((m) => m.group(1)!)
        .where((n) => n != 'IcoFeather')
        .toSet();
    expect(names.length, greaterThan(60), reason: 'the file was read');
    expect(kitWebIcons.keys.toSet(), names);
  });

  test('every Material icon the kit stands a web glyph in for names one that '
      'exists', () {
    // A name the mirror lacks would fall back to Material silently.
    for (final i in [
      Icons.add, Icons.close, Icons.check, Icons.search, Icons.menu,
      Icons.home_outlined, Icons.menu_book_outlined, Icons.mail_outlined,
      Icons.chat_bubble_outline, Icons.settings_outlined, Icons.chevron_left,
      Icons.chevron_right, Icons.keyboard_arrow_down, Icons.tune,
      Icons.more_horiz, Icons.warning_amber_rounded,
      Icons.star_rounded, Icons.star_border_rounded, Icons.delete_outline,
    ]) {
      final name = kitWebIconFor(i);
      expect(name, isNotNull, reason: '$i has a web glyph');
      expect(kitWebIcons[name], isNotNull, reason: '$name is mirrored');
    }
  });

  test('every kind of activity draws the glyph web draws for it', () {
    // Seventeen of the forty-seven were Material's or another of web's until
    // 2026-12-27: nothing compared the two tables.
    final web = {
      for (final m in RegExp(r"^\s*(\w+):\s*\{\s*family:.*icon:\s*(Ico\w+)",
              multiLine: true)
          .allMatches(File('../NoteLetter-web/src/shared/activityKinds.jsx')
              .readAsStringSync()))
        m.group(1)!: m.group(2)!,
    };
    final names = {
      for (final m in RegExp(r"Icons\.(\w+):\s*'(Ico\w+)'").allMatches(
          File('lib/widgets/kit/kit_icon.dart').readAsStringSync()))
        m.group(1)!: m.group(2)!,
    };
    final app = {
      for (final m in RegExp(r"'(\w+)': \(family: .*icon: Icons\.(\w+)\)")
          .allMatches(
              File('lib/pages/activity_page.dart').readAsStringSync()))
        m.group(1)!: m.group(2)!,
    };
    expect(web.length, greaterThan(40), reason: 'the file was read');
    expect(app.keys.toSet(), web.keys.toSet());
    // By drawing, not by name: web's *Send* and *Arrow* are one arrow.
    String drawn(String? ico) => [
          for (final s in kitWebIcons[ico] ?? const <KitWebShape>[])
            [s.d, s.x, s.y, s.w, s.h, s.rx, s.cx, s.cy, s.r, s.fill, s.stroke],
        ].toString();
    for (final MapEntry(key: kind, value: ico) in web.entries) {
      final ours = names[app[kind]];
      expect(ours, isNotNull,
          reason: '$kind: Icons.${app[kind]} has no web glyph');
      expect(drawn(ours), drawn(ico), reason: '$kind is $ico on web');
    }
  });

  testWidgets('a KitIcon with a web glyph paints it, in Icon\'s box',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Center(child: KitIcon(Icons.search, size: 22, color: Colors.red)),
    ));
    expect(find.byType(Icon), findsNothing, reason: 'not Material\'s glyph');
    final paint = tester.widget<CustomPaint>(find.descendant(
        of: find.byType(KitIcon), matching: find.byType(CustomPaint)));
    final p = paint.painter! as KitWebIconPainter;
    expect(p.shapes, kitWebIcons['IcoSearch']);
    expect(p.color, Colors.red);
    expect(tester.getSize(find.byType(KitIcon)), const Size(22, 22));
  });

  testWidgets('where web has none, KitIcon is Material\'s Icon', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Center(child: KitIcon(Icons.mic_none, size: 20)),
    ));
    expect(kitWebIconFor(Icons.mic_none), isNull);
    expect(find.byIcon(Icons.mic_none), findsOneWidget);
  });

  test('the app draws its icons as KitIcon, never Icon', () {
    // lib/site (the landing's film) keeps its own; two files belonged to
    // another lane mid-edit on 2026-12-14 and follow it.
    const exempt = {
      'lib/widgets/kit/kit_icon.dart',
      'lib/pages/letters/pinned_sources.dart',
      'lib/widgets/kit/kit_d_letters.dart',
    };
    final hits = <String>[];
    for (final d in ['lib/widgets', 'lib/pages']) {
      for (final f in Directory(d)
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))) {
        if (exempt.contains(f.path)) continue;
        final lines = f.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          final code = lines[i].split('//').first;
          if (RegExp(r'(?<![A-Za-z0-9_])Icon\(').hasMatch(code)) {
            hits.add('${f.path}:${i + 1}');
          }
        }
      }
    }
    expect(hits, isEmpty, reason: 'use KitIcon, which draws web\'s glyph');
  });
}
