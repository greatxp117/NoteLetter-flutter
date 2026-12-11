import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/models/document.dart';
import 'package:flutter_app/shared/hyphenate.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit_d_covers.dart';

import 'home_harness.dart' show loadHomeFonts;

/// §33 (F-229): a cover's title breaks as web's `.cv-t` does — `hyphens:
/// auto` under `lang="en"`, which Blink never applies to a capitalized word.
/// At web's width an image set's "Kitchen notebook, three pages" is two lines,
/// "Kitchen note-" and "book, three pages"; Flutter, which cannot hyphenate,
/// drew three, and the bottom-anchored caption climbed into the prints.

// A fake measure: a line fits when it has at most [n] characters.
bool Function(String) _chars(int n) => (s) => s.length <= n;

void main() {
  group('the en-US patterns (Liang, TeX hyph-en-us)', () {
    test('find where a word may break', () {
      expect(hyphenPoints('notebook'), [4], reason: 'note-book');
      expect(hyphenPoints('hyphenation'), [2, 6], reason: 'hy-phen-ation');
      expect(hyphenPoints('Notebook'), [4], reason: 'case is not a word');
    });

    test('the exceptions win over the patterns', () {
      expect(hyphenPoints('associate'), [2, 4], reason: 'as-so-ciate');
      expect(hyphenPoints('table'), [2], reason: 'ta-ble');
      expect(hyphenPoints('present'), isEmpty, reason: 'never pre-sent');
    });

    test('two letters before a break, three after; plain letters only', () {
      for (final w in ['notebook', 'hyphenation', 'unbelievable']) {
        for (final p in hyphenPoints(w)) {
          expect(p, greaterThanOrEqualTo(2), reason: w);
          expect(w.length - p, greaterThanOrEqualTo(3), reason: w);
        }
      }
      expect(hyphenPoints('cat'), isEmpty);
      expect(hyphenPoints("don't"), isEmpty);
      expect(hyphenPoints('café'), isEmpty);
    });
  });

  group('greedy lines, as hyphens: auto lays them out', () {
    test('a word that does not fit breaks at its last point that does', () {
      final lines =
          hyphenatedLines('Kitchen notebook, three pages', _chars(17 - 1));
      expect(lines.first, (text: 'Kitchen note-', broke: true));
      expect(lines[1].text, startsWith('book,'));
    });

    test('a capitalized word never hyphenates (Blink)', () {
      final lines = hyphenatedLines('Pasta Fundamentals', _chars(11));
      expect(lines.any((l) => l.broke), isFalse);
      expect(lines.map((l) => l.text), ['Pasta', 'Fundamentals'],
          reason: 'too wide alone: the engine breaks it, as break-word does');
    });

    test('a word that fits moves whole; nothing breaks that need not', () {
      // Words under five letters have no points: these can only move.
      final lines = hyphenatedLines('A cat and a dog ran', _chars(9));
      expect(lines.map((l) => l.text), ['A cat and', 'a dog ran']);
      expect(lines.any((l) => l.broke), isFalse);
    });

    test('a long word breaks as often as it must', () {
      final lines = hyphenatedLines('unbelievable', _chars(6));
      expect(lines.length, greaterThan(1));
      expect(lines.take(lines.length - 1).every((l) => l.broke), isTrue);
      expect(lines.map((l) => l.text.replaceAll('-', '')).join(),
          'unbelievable');
    });

    test('a clamp joins a word back across its boundary', () {
      const lines = <HyphenLine>[
        (text: 'Kitchen note-', broke: true),
        (text: 'book, three', broke: false),
        (text: 'pages', broke: false),
      ];
      expect(clampHyphenated(lines, 3), 'Kitchen note-\nbook, three\npages');
      expect(clampHyphenated(lines, 2), 'Kitchen note-\nbook, three pages');
      expect(clampHyphenated(lines, 1), 'Kitchen notebook, three pages');
    });
  });

  group('the cover, at web\'s width, in the real faces', () {
    setUpAll(loadHomeFonts);

    Future<void> pump(WidgetTester tester, String type, String title,
        {double width = 168}) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: width,
              child: KitCover(
                doc: Document(
                  id: 'shot-image-set',
                  userId: 'u',
                  title: title,
                  type: type,
                  status: DocumentStatus.complete,
                  createdAt: 1788220800000,
                ),
              ),
            ),
          ),
        ),
      ));
    }

    testWidgets('an image set\'s title is two lines, clear of its prints',
        (tester) async {
      await pump(tester, 'image_set', 'Kitchen notebook, three pages');
      final title = find.textContaining('Kitchen');
      expect(tester.widget<Text>(title).data, 'Kitchen note-\nbook, three pages');
      // `.cv-prints`: the stack is 72% of the width at 3:4, its top 22% down.
      final cover = tester.getRect(find.byType(KitCover));
      final printsBottom = cover.top + 0.22 * cover.height + 0.72 * cover.width * 3 / 4;
      expect(tester.getRect(title).top, greaterThan(printsBottom),
          reason: 'the caption stays under the prints');
    });

    testWidgets('the title and a serif byline carry no tracking (.cv-t)',
        (tester) async {
      await pump(tester, 'image_set', 'Kitchen notebook, three pages');
      final title = find.textContaining('Kitchen');
      final style = DefaultTextStyle.of(tester.element(title))
          .style
          .merge(tester.widget<Text>(title).style);
      expect(style.letterSpacing, 0,
          reason: 'the page\'s body tracking is not the cover\'s');
    });

    testWidgets('a title that needs no hyphen is the title, byte for byte',
        (tester) async {
      await pump(tester, 'image_set', 'Short notes');
      expect(find.text('Short notes'), findsOneWidget);
      await pump(tester, 'url', 'Pasta Fundamentals');
      expect(find.text('Pasta Fundamentals'), findsOneWidget,
          reason: 'capitalized: no hyphen, so the engine wraps it');
    });
  });
}
