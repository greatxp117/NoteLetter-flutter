import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/models/document.dart';
import 'package:flutter_app/theme/app_colors.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/theme/oklab.dart';
import 'package:flutter_app/theme/tokens.dart';
import 'package:flutter_app/widgets/kit/kit_controls.dart';
import 'package:flutter_app/widgets/kit/kit_d_covers.dart';

/// component-kit §33 — direction D's covers.
///
/// The vocabulary is asserted in BOTH directions (umbrella trap: a bucket
/// nothing enumerates is a bucket that vanishes); the color maths
/// against known OKLab values, and each cloth; every object is pumped in both themes.
Document _doc(
  String type, {
  String id = 'doc-1',
  String title = 'The Name of the Rose',
  String? author = 'Umberto Eco',
  int viewCount = 0,
  int? createdAt = 1793318400000, // 2026-10-30
}) =>
    Document(
      id: id,
      userId: 'u',
      title: title,
      type: type,
      status: DocumentStatus.complete,
      author: author,
      viewCount: viewCount,
      createdAt: createdAt,
    );

void main() {
  group('§33 vocabulary', () {
    test('every kind-map type has a cover, and every cover is a known type',
        () {
      for (final t in kKindByType.keys) {
        expect(kCovers.containsKey(t), isTrue, reason: '$t draws no object');
      }
      for (final t in kCovers.keys) {
        expect(kKindByType.containsKey(t), isTrue,
            reason: '$t is a cover for a type the kind map does not know');
      }
      expect(kitKnownTypes.toSet(), kKindByType.keys.toSet());
      expect(kitKnownTypes, hasLength(17)); // notes joined at 5.105.0 (ADR-297), as web COVERS
    });

    test('social_video takes the film strip and reads Video', () {
      expect(kitCoverOf('social_video'), ('reel', 'Video'));
      expect(kitTypeLabel('social_video'), 'Video');
      expect(kitCoverOf('podcast'), ('sleeve', 'Podcast'));
      expect(kitCoverOf('audio'), ('tape', 'Recording'));
    });

    test('an unknown type falls back through its kind to an object and a word',
        () {
      expect(kitCoverOf('zzz'), ('note', 'Note'));
      expect(kitTypeLabel('zzz'), 'Note');
    });
  });

  group('hash', () {
    // Expected values from web's formula, run in node:
    // h = (h * 31 + s.charCodeAt(i)) >>> 0
    test('matches web hash()', () {
      expect(kitCoverHash(''), 0);
      expect(kitCoverHash('a'), 97);
      expect(kitCoverHash('doc-1'), 95755484);
      expect(kitCoverHash('Xq8F2mLp0aZr9tYb3kWc'), 2841389655);
      expect(kitCoverHash('the quick brown fox jumps over the lazy dog'),
          2212148595);
      expect(kitCoverHash('épée—✓'), 2486362178);
      expect(kitCoverHash('Xq8F2mLp0aZr9tYb3kWc') % 4, 3);
    });
  });

  group('OKLab', () {
    const white = Color(0xFFFFFFFF); // literal-ok: a reference value for the colour maths
    const black = Color(0xFF000000); // literal-ok: a reference value for the colour maths
    const red = Color(0xFFFF0000); // literal-ok: a reference value for the colour maths

    test('known values', () {
      final (lw, aw, bw) = toOklab(white);
      expect(lw, closeTo(1.0, 1e-4));
      expect(aw, closeTo(0, 1e-4));
      expect(bw, closeTo(0, 1e-4));
      final (lr, ar, br) = toOklab(red);
      expect(lr, closeTo(0.62796, 1e-4));
      expect(ar, closeTo(0.22486, 1e-4));
      expect(br, closeTo(0.12585, 1e-4));
    });

    test('a 50% white/black mix is L .5 — rgb(99, 99, 99)', () {
      final mid = mixOklab(white, black, 0.5);
      expect(toOklab(mid).$1, closeTo(0.5, 1e-4));
      expect((mid.r * 255).round(), 99);
      expect((mid.g * 255).round(), 99);
      expect((mid.b * 255).round(), 99);
    });

    test('round trip', () {
      const teal = Color(0xFF2E7774); // literal-ok: a reference value for the colour maths
      final (l, a, b) = toOklab(teal);
      final back = fromOklab(l, a, b);
      expect(back.r, closeTo(teal.r, 1e-6));
      expect(back.g, closeTo(teal.g, 1e-6));
      expect(back.b, closeTo(teal.b, 1e-6));
    });
  });

  // One strong cloth to a name, the same in both themes, and no mixing of the
  // shelf's color into the ink: that is what made every cover a shade of mud
  // (ADR-319). The cloths themselves are held to web's by
  // `test/contract/shelf_colors_test.dart`.
  group('cloth', () {
    const cream = AppColors.coverPaper50, dark = AppColors.clothDark;

    test('a name is its cloth, printed in paper; the two pale ones in the dark',
        () {
      for (final name in AppColors.shelfColors.keys) {
        final c = KitCloth.of(name), pale = AppColors.paleCloths.contains(name);
        expect(c.cloth, AppColors.coverCloths[name], reason: name);
        expect(c.print, pale ? dark : cream, reason: name);
        expect(c.pale, pale, reason: name);
        // Where cloth is an ink itself (a title plate), a pale one is pressed
        // into the dark: ochre words on paper are not words.
        if (pale) {
          expect(toOklab(c.deep).$1, lessThan(toOklab(c.cloth).$1 - .2));
        } else {
          expect(c.deep, c.cloth);
        }
      }
    });

    test('four depths of one dye: only the lightness moves', () {
      const steps = [0.0, -.03, .018, -.06];
      for (final name in AppColors.shelfColors.keys) {
        final c = KitCloth.of(name);
        final (l, a, b) = toOklab(c.cloth);
        for (var tone = 0; tone < 4; tone++) {
          final (cl, ca, cb) = toOklab(c.toned(tone).cloth);
          final why = '$name tone $tone';
          expect(cl, closeTo(l + steps[tone], .012), reason: why);
          expect(math.atan2(cb, ca), closeTo(math.atan2(b, a), .06), reason: why);
          expect(c.toned(tone).print, c.print, reason: why);
        }
      }
    });

    test('a source on no shelf, a name nobody offers, and a legacy hex', () {
      expect(KitCloth.of(null), KitCloth.none);
      expect(KitCloth.of('mauve-500'), KitCloth.none);
      expect(KitCloth.none.cloth, AppColors.clothNone);
      expect(KitCloth.none.print, cream);
      // A hex has no cloth of its own: pressed into the ink until paper reads.
      final hex = KitCloth.of('#6B7280');
      expect(hex.cloth, mixOklab(AppColors.legacyHex('#6B7280')!, AppColors.coverInk700, .38));
      expect(hex.print, cream);
    });

    test('what is printed reads on every cloth, at every depth, 4.5 to 1', () {
      double ratio(Color a, Color b) {
        final x = a.computeLuminance(), y = b.computeLuminance();
        return (math.max(x, y) + .05) / (math.min(x, y) + .05);
      }

      for (final name in [null, '#6B7280', ...AppColors.shelfColors.keys]) {
        for (var tone = 0; tone < 4; tone++) {
          final c = KitCloth.of(name).toned(tone);
          final dim = Color.alphaBlend(c.print.withValues(alpha: .94), c.cloth);
          expect(ratio(dim, c.cloth), greaterThanOrEqualTo(4.5),
              reason: '$name tone $tone');
        }
      }
    });
  });

  group('render', () {
    Future<void> pumpBoth(
      WidgetTester tester,
      Widget child, {
      Size size = const Size(1200, 900),
      Future<void> Function(Brightness)? check,
    }) async {
      for (final brightness in Brightness.values) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        // Unmount first: re-pumping MaterialApp with the other theme
        // cross-fades to it (F-17).
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpWidget(
          TokenScope(
            brightness: brightness,
            child: MaterialApp(
              theme:
                  brightness == Brightness.dark ? AppTheme.dark : AppTheme.light,
              home: Scaffold(body: SingleChildScrollView(child: child)),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 50));
        expect(tester.takeException(), isNull, reason: 'threw in $brightness');
        if (check != null) await check(brightness);
      }
    }

    const shelf = 'rose-500';

    testWidgets('every type draws as a cover item, in both themes',
        (tester) async {
      final types = [...kitKnownTypes, 'zzz'];
      await pumpBoth(
        tester,
        Wrap(
          spacing: 24,
          runSpacing: 24,
          children: [
            for (var i = 0; i < types.length; i++)
              KitCoverItem(
                doc: _doc(types[i],
                    id: 'id-$i',
                    viewCount: i.isEven ? 0 : 3,
                    // a long title and no author on some, to fill every slot
                    title: i % 3 == 0
                        ? 'A very long title that runs on and on past where any '
                            'cover could hold it in five lines of serif type'
                        : 'Short',
                    author: i % 4 == 0 ? null : 'Someone'),
                shelf: i % 5 == 0 ? null : shelf,
                meta: Text('${i * 12} passages'),
                onOpen: () {},
              ),
            // the source page's sheet draws the same cover at 52
            SizedBox(width: 52, child: KitCover(doc: _doc('epub'))),
          ],
        ),
      );
      expect(find.byType(KitCover), findsNWidgets(kitKnownTypes.length + 2));
    });

    // §33 (Xavier, 2026-11-05): .94 is the smallest dim that clears 4.5:1 on
    // every cloth. At .88 and .85 five pairs on Slate and Sand were under it.
    testWidgets('the eyebrow and a flat caption are paper at .94', (tester) async {
      Future<Text> printed(String type, String text) async {
        await tester.pumpWidget(MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: Center(
                child: SizedBox(width: 200, child: KitCover(doc: _doc(type)))),
          ),
        ));
        return tester.widget<Text>(find.text(text));
      }

      final (_, label) = kitCoverOf('epub');
      final eyebrow = await printed('epub', label.toUpperCase());
      expect(eyebrow.style!.color!.a, closeTo(.94, .001));
      final caption = await printed('pptx', 'UMBERTO ECO');
      expect(caption.style!.color!.a, closeTo(.94, .001));
    });

    testWidgets('the strip draws one row of as many as fit, in both themes',
        (tester) async {
      final items = [
        for (var i = 0; i < 12; i++)
          _doc(kitKnownTypes[i % kitKnownTypes.length],
              id: 'strip-$i', viewCount: i % 2),
      ];
      ({String title, String? color})? homeOf(Document d) =>
          d.id.endsWith('3') ? null : (title: 'Medieval', color: shelf);

      for (final (width, expected) in [(390.0, 3), (1200.0, 6)]) {
        await pumpBoth(
          tester,
          SizedBox(
            width: width,
            child: KitCoverStrip(items: items, homeOf: homeOf, onOpen: (_) {}),
          ),
          size: Size(width, 900),
          check: (_) async {
            expect(find.byType(KitCoverItem), findsNWidgets(expected),
                reason: 'at $width');
            expect(find.text('Medieval'), findsWidgets);
          },
        );
      }
      // strip-3 has no home shelf: its line says so.
      expect(find.text('Unshelved'), findsOneWidget);
    });

    testWidgets('the ribbon marks an unread source and only an unread one',
        (tester) async {
      await pumpBoth(
        tester,
        KitCoverItem(doc: _doc('pdf', viewCount: 0)),
        check: (_) async {
          expect(find.byKey(const ValueKey('cover-ribbon')), findsOneWidget);
        },
      );
      await pumpBoth(
        tester,
        KitCoverItem(doc: _doc('pdf', viewCount: 2)),
        check: (_) async {
          expect(find.byKey(const ValueKey('cover-ribbon')), findsNothing);
        },
      );
    });

    testWidgets('the item reads the title and (unread); the cover is hidden',
        (tester) async {
      final handle = tester.ensureSemantics();
      await pumpBoth(
        tester,
        Column(children: [
          KitCoverItem(doc: _doc('epub', title: 'Moby Dick', viewCount: 0)),
          KitCoverItem(
              doc: _doc('epub', id: 'b', title: 'Middlemarch', viewCount: 4)),
        ]),
      );
      expect(find.bySemanticsLabel(RegExp(r'^Moby Dick \(unread\)')),
          findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r'^Middlemarch$')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r'Middlemarch \(unread\)')),
          findsNothing);
      // The eyebrow is printed on the cover, never announced.
      expect(find.bySemanticsLabel(RegExp('BOOK')), findsNothing);
      handle.dispose();
    });

    testWidgets('a tap opens the source', (tester) async {
      var opened = 0;
      await pumpBoth(
        tester,
        KitCoverItem(doc: _doc('youtube'), onOpen: () => opened++),
      );
      await tester.tap(find.byType(KitCover));
      expect(opened, 1);
    });
  });
}
