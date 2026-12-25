// F-260 — the serif's seven roles (contracts design-tokens.md §Type, ADR-316,
// 5.124.0): what a line is for decides its weight, its optical size and its
// tracking. Two ways that comes apart with nothing failing: the theme and the
// spec say different numbers, or a screen picks a number of its own again.
// Web's twin is tests/contract/type-roles.test.js.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/theme/tokens.dart';
import 'package:flutter_app/widgets/kit/kit.dart';

import 'fixtures.dart';

double? _opsz(TextStyle? s) {
  for (final v in s?.fontVariations ?? const <FontVariation>[]) {
    if (v.axis == 'opsz') return v.value;
  }
  return null;
}

/// Every run of [root] with the style it is drawn in, inheritance resolved.
Iterable<(String, TextStyle)> _runs(InlineSpan root,
    [TextStyle ambient = const TextStyle()]) sync* {
  final style = ambient.merge(root.style);
  if (root is! TextSpan) return;
  if ((root.text ?? '').trim().isNotEmpty) yield (root.text!, style);
  for (final child in root.children ?? const <InlineSpan>[]) {
    yield* _runs(child, style);
  }
}

Iterable<(String, TextStyle)> _drawn(WidgetTester tester) => tester
    .widgetList<RichText>(find.byType(RichText))
    .expand((r) => _runs(r.text));

void main() {
  final spec =
      File('${contractsRoot()}/spec/design-tokens.md').readAsStringSync();
  final table = RegExp(
          r'^\| `(\w+)` \| (\d+) / (\d+) \| (\d+) \| (none|-0\.\d+em) \|',
          multiLine: true)
      .allMatches(spec)
      .map((m) => (
            m.group(1)!,
            int.parse(m.group(2)!),
            int.parse(m.group(3)!),
            double.parse(m.group(4)!),
            m.group(5) == 'none'
                ? null
                : double.parse(m.group(5)!.replaceAll('em', '')),
          ))
      .toList();

  group('the serif has seven roles', () {
    test('the theme is the spec\'s table: weights, optical size, tracking', () {
      expect(table, hasLength(7), reason: 'the table was read');
      expect([
        for (final r in SerifRole.values)
          (r.name, r.light, r.dark, r.opsz, r.track)
      ], table);
    });

    test('a style is its role, in the theme it is drawn in', () {
      for (final r in SerifRole.values) {
        final light = AppTheme.serif(r, Tokens.light, fontSize: 20);
        final dark = AppTheme.serif(r, Tokens.dark, fontSize: 20);
        expect(light.fontWeight!.value, r.light, reason: r.name);
        expect(dark.fontWeight!.value, r.dark, reason: r.name);
        expect(_opsz(light), r.opsz, reason: r.name);
        expect(light.fontVariations!.map((v) => v.axis), ['opsz'],
            reason: 'a weight on the axis would pin every bolder run inside '
                'the line, and the engine then smears it to look bold');
      }
    });

    test('display and heading track; a title where the reference does', () {
      double? track(SerifRole r, {bool tracked = false}) =>
          AppTheme.serif(r, Tokens.light, fontSize: 10, tracked: tracked)
              .letterSpacing;
      expect(track(SerifRole.display), closeTo(-.24, 1e-9));
      expect(track(SerifRole.heading), closeTo(-.16, 1e-9));
      expect(track(SerifRole.title), isNull);
      expect(track(SerifRole.title, tracked: true), closeTo(-.08, 1e-9));
      expect(track(SerifRole.reading), isNull);
      expect(
          AppTheme.serif(SerifRole.display, Tokens.light,
                  fontSize: 10, letterSpacing: .8)
              .letterSpacing,
          .8,
          reason: 'a line that states its own keeps it');
    });

    testWidgets('the kit\'s named styles take them', (tester) async {
      late BuildContext ctx;
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Builder(builder: (c) {
          ctx = c;
          return const SizedBox();
        }),
      ));
      for (final (name, style, role) in [
        ('h1', KitText.h1(ctx), SerifRole.display),
        ('h2', KitText.h2(ctx), SerifRole.display),
        ('h3', KitText.h3(ctx), SerifRole.heading),
        ('h4', KitText.h4(ctx), SerifRole.title),
        ('lede', KitText.lede(ctx), SerifRole.aside),
        ('pullQuote', KitText.pullQuote(ctx), SerifRole.aside),
        ('bodyReading', KitText.bodyReading(ctx), SerifRole.reading),
        ('title', KitText.title(ctx, fontSize: 18), SerifRole.title),
        ('the drop cap', KitDropCap.capStyle(ctx), SerifRole.display),
      ]) {
        expect(style.fontWeight!.value, role.light, reason: name);
        expect(_opsz(style), role.opsz, reason: name);
      }
      final sans = KitText.bodyReading(ctx, sans: true);
      expect(_opsz(sans), isNull,
          reason: 'the reader\'s sans has no axis to set');
      expect(sans.fontWeight, FontWeight.w400);
    });
  });

  group('a line names a role, never a number', () {
    // What keeps numbers of its own: the wordmark, a drawing and not a role;
    // and the day's landing, which F-261 replaces.
    const own = [
      'lib/theme/app_theme.dart',
      'lib/widgets/kit/kit_shell.dart',
      'lib/site/landing_parts.dart',
    ];
    final files = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart') && !own.contains(f.path));
    String code(File f) =>
        f.readAsStringSync().replaceAll(RegExp(r'//[^\n]*'), '');

    /// The argument lists of every call to one of [names] in [src].
    Iterable<(int, String, String)> calls(String src, String names) sync* {
      for (final m in RegExp('(?:$names)\\(').allMatches(src)) {
        var i = m.end, depth = 1;
        while (depth > 0 && i < src.length) {
          if (src[i] == '(') depth++;
          if (src[i] == ')') depth--;
          i++;
        }
        final rest = src.substring(i).trimLeft();
        yield (
          '\n'.allMatches(src.substring(0, m.start)).length + 1,
          src.substring(m.end, i - 1),
          rest.startsWith('.copyWith(')
              ? rest.substring(0, rest.length.clamp(0, 220)).split(');').first
              : '',
        );
      }
    }

    test('no axis is written out', () {
      expect([
        for (final f in files)
          if (code(f).contains('FontVariation(')) f.path
      ], isEmpty);
    });

    test('no serif is spelled out beside a weight', () {
      expect([
        for (final f in files)
          for (final (line, args, _) in calls(code(f), 'TextStyle|Style'))
            if (args.contains('fontSerif') &&
                RegExp(r'fontWeight:\s*FontWeight\.').hasMatch(args) &&
                !args.contains('fontSans'))
              '${f.path}:$line'
      ], isEmpty);
    });

    test('and none is re-weighted after it is made, but for a bolder run', () {
      // `<strong>` in a serif line is `bolder`, 700; the specimen page shows
      // the face's own weights on purpose.
      const allowed = {
        'lib/pages/sources/suggestion_queue.dart',
        'lib/pages/branding_page.dart',
      };
      expect([
        for (final f in files)
          if (!allowed.contains(f.path))
            for (final (line, _, after) in calls(code(f),
                r'AppTheme\.serif|KitText\.(?:h[1-4]|title|lede|bodyReading|pullQuote|reviewLede)'))
              if (after.contains('fontWeight:')) '${f.path}:$line'
      ], isEmpty);
    });
  });

  group('inside a serif body', () {
    const html = '<h2>A heading</h2><p>Words, <em>some</em> and '
        '<strong>bold</strong>.</p><table><tr><th>Quarter</th><td>4</td></tr>'
        '</table><p><span class="x-mark-inline"><span class="x-mark-label">'
        'Image</span><span class="x-mark-body">A chart</span></span></p>'
        '<div class="x-mark-aside"><span class="x-mark-label">On screen</span>'
        '<div class="x-mark-body">Five words</div></div>';

    testWidgets('the optical size reaches every run, and a bold one is bold',
        (tester) async {
      for (final (theme, dark) in [(AppTheme.light, false), (AppTheme.dark, true)]) {
        await tester.pumpWidget(MaterialApp(
          theme: theme,
          home: const Scaffold(
              body: SingleChildScrollView(child: KitLetterBody(html))),
        ));
        await tester.pumpAndSettle();
        final runs = {
          for (final (text, style) in _drawn(tester)) text.trim(): style
        };
        final reading = dark ? SerifRole.reading.dark : SerifRole.reading.light;
        expect(runs['Words,']!.fontWeight!.value, reading);
        expect(_opsz(runs['Words,']), 18);
        expect(runs['some']!.fontWeight!.value, reading);
        expect(runs['bold']!.fontWeight, FontWeight.w700);
        expect(runs['bold']!.fontVariations!.map((v) => v.axis), ['opsz'],
            reason: 'an inherited `wght` pinned the bold at the body\'s own '
                'weight, and the engine smeared it');
      }
    });

    testWidgets('a sans or a mono run names a weight its files have',
        (tester) async {
      // Geist and Geist Mono are bundled at fixed weights. Asked for the 430
      // of the serif around them, both answer with their Medium.
      final declared = <String, Set<int>>{};
      var family = '';
      for (final line in const LineSplitter()
          .convert(File('pubspec.yaml').readAsStringSync())) {
        final f = RegExp(r'- family: (.+)').firstMatch(line);
        if (f != null) family = f.group(1)!.trim();
        final w = RegExp(r'^\s+weight: (\d+)').firstMatch(line);
        if (w != null) {
          declared.putIfAbsent(family, () => {}).add(int.parse(w.group(1)!));
        }
      }
      expect(declared.keys, containsAll(['Geist', 'Geist Mono']));
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(
            body: SingleChildScrollView(child: KitLetterBody(html))),
      ));
      await tester.pumpAndSettle();
      final sans = _drawn(tester)
          .where((r) => declared.containsKey(r.$2.fontFamily))
          .toList();
      expect(sans.map((r) => r.$1.trim()), containsAll(['A chart', 'Five words']),
          reason: 'the runs this is about were drawn');
      for (final (text, style) in sans) {
        expect(declared[style.fontFamily],
            contains((style.fontWeight ?? FontWeight.w400).value),
            reason: '"$text" in ${style.fontFamily}');
      }
    });
  });

  test('the wordmark is the cut the opening\'s outlines were drawn from', () {
    final cut = jsonDecode(
        File('${contractsRoot()}/assets/opening/wordmark.json').readAsStringSync());
    expect(KitWordmark.weight, cut['weight']);
    expect(KitWordmark.opsz, cut['opsz']);
    expect(KitWordmark.initial, cut['initial']);
    expect(KitWordmark.tracking, closeTo(cut['track'] / cut['size'], 1e-9));
    final generated = File('lib/widgets/kit/kit_wordmark_path.g.dart')
        .readAsStringSync();
    expect(generated, contains('weight ${cut['weight']},'));
    // One component draws it: nothing else sets the name in capitals.
    expect([
      for (final f in Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart')))
        if (f.readAsStringSync().contains("'ETTER'")) f.path
    ], ['lib/widgets/kit/kit_shell.dart']);
  });
}
