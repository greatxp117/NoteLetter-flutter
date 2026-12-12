import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/shared/upload_types.dart';
import 'package:flutter_app/theme/app_colors.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit_d_covers.dart';
import 'package:flutter_app/widgets/kit/kit_quick_add.dart'
    show KitQaRow, KitQaState;
import 'package:flutter_app/widgets/kit/kit_shell.dart' show KitQuill;

/// component-kit §33 **Cover lead** — the one mark for a source since ADR-306
/// retired §6.4's plate (web `CoverLead`, `.cvl`, `.cvl-s`, `.cvl-l`;
/// `tests/contract/cover-lead-everywhere.test.js`).
///
/// What a lead must never be is the thing it replaced: a blank block in its
/// shelf's colour. So every object is drawn at every width, its title is SET
/// as two lines, and the words themselves draw nothing.
Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  Map<String, String?>? homes,
  bool dark = false,
}) async {
  final body = Center(child: child);
  await tester.pumpWidget(
    MaterialApp(
      theme: dark ? AppTheme.dark : AppTheme.light,
      home: Scaffold(
        body: homes == null ? body : KitHomeShelf(colorOf: homes, child: body),
      ),
    ),
  );
}

Finder _set() => find.byKey(const ValueKey('cover-set-title'));

void main() {
  group('§33 Cover lead: three widths, one per host', () {
    for (final size in KitCoverLeadSize.values) {
      testWidgets('${size.name} is ${size.width} wide at 7/10', (tester) async {
        await _pump(tester, KitCoverLead(id: 'd1', type: 'pdf', size: size));
        final r = tester.getRect(find.byType(KitCoverLead));
        expect(r.width, size.width);
        expect(r.height, closeTo(size.width * 10 / 7, 0.01));
      });
    }

    test('row 30 · small 22 · line 16', () {
      expect(KitCoverLeadSize.row.width, 30);
      expect(KitCoverLeadSize.small.width, 22);
      expect(KitCoverLeadSize.line.width, 16);
    });
  });

  group('every object, at every width, carries its set title', () {
    // The first web draft hid the words and nothing else, and below 30 this
    // kit drew only the cloth: either way a book in a brick shelf was a red
    // block — the plate again (ADR-306 §3).
    for (final size in KitCoverLeadSize.values) {
      testWidgets('${size.name}: one set title per type, in both themes', (
        tester,
      ) async {
        for (final dark in [false, true]) {
          for (final type in kitKnownTypes) {
            await _pump(
              tester,
              KitCoverLead(id: 'd-$type', type: type, size: size),
              dark: dark,
            );
            expect(tester.takeException(), isNull, reason: type);
            expect(_set(), findsOneWidget, reason: '$type at ${size.width}');
          }
        }
      });
    }

    testWidgets('two bars: 84% then 56% of the title, max(1, 30%) of a '
        'max(3, 15%) box', (tester) async {
      for (final size in KitCoverLeadSize.values) {
        await _pump(
          tester,
          KitCoverLead(id: 'd1', type: 'article', size: size),
        );
        final box = tester.getRect(_set());
        final w = size.width;
        final h = (0.15 * w) < 3 ? 3.0 : 0.15 * w;
        final bar = (0.3 * h) < 1 ? 1.0 : 0.3 * h;
        expect(box.height, closeTo(h, 0.01), reason: '${size.name} box');
        final bars = tester
            .widgetList<ColoredBox>(
              find.descendant(of: _set(), matching: find.byType(ColoredBox)),
            )
            .toList();
        expect(bars, hasLength(2));
        final rects = [
          for (final b
              in find
                  .descendant(of: _set(), matching: find.byType(ColoredBox))
                  .evaluate())
            tester.getRect(find.byWidget(b.widget)),
        ];
        expect(
          rects[0].top,
          closeTo(box.top, 0.01),
          reason: 'the first at top',
        );
        expect(
          rects[1].bottom,
          closeTo(box.bottom, 0.01),
          reason: 'the second at the foot',
        );
        expect(rects[0].height, closeTo(bar, 0.01));
        expect(rects[0].width / box.width, closeTo(0.84, 0.01));
        expect(rects[1].width / box.width, closeTo(0.56, 0.01));
        expect(
          rects[0].left,
          closeTo(box.left, 0.01),
          reason: 'a web clip sets its title from the start',
        );
      }
    });

    testWidgets('centred on a book', (tester) async {
      await _pump(tester, const KitCoverLead(id: 'd1', type: 'epub'));
      final box = tester.getRect(_set());
      for (final b
          in find
              .descendant(of: _set(), matching: find.byType(ColoredBox))
              .evaluate()) {
        expect(
          tester.getRect(find.byWidget(b.widget)).center.dx,
          closeTo(box.center.dx, 0.01),
        );
      }
    });

    testWidgets('paper at .8 on cloth, ink at .4 on a paper face', (
      tester,
    ) async {
      Color barOf() => tester
          .widget<ColoredBox>(
            find
                .descendant(of: _set(), matching: find.byType(ColoredBox))
                .first,
          )
          .color;
      // `.cvl :is(.cv-note, .cv-band, .cv-pg, .cv-sl, .cv-print, .cv-lab)`.
      for (final type in [
        'plain',
        'pdf',
        'docx',
        'pptx',
        'instagram',
        'audio',
      ]) {
        await _pump(tester, KitCoverLead(id: 'd1', type: type));
        expect(
          barOf(),
          AppColors.coverInk700.withValues(alpha: 0.4),
          reason: '$type prints its title on paper',
        );
      }
      for (final type in [
        'epub',
        'article',
        'youtube',
        'video',
        'podcast',
        'image',
        'image_set',
        'tiktok',
      ]) {
        await _pump(tester, KitCoverLead(id: 'd1', type: type));
        expect(
          barOf(),
          AppColors.coverPaper50.withValues(alpha: 0.8),
          reason: '$type prints its title on cloth',
        );
      }
    });
  });

  group('the words are hidden, the seal goes below 30', () {
    testWidgets('no word of a lead is painted', (tester) async {
      for (final type in kitKnownTypes) {
        await _pump(tester, KitCoverLead(id: 'd1', type: type));
        for (final t
            in find
                .descendant(
                  of: find.byType(KitCoverLead),
                  matching: find.byType(Text),
                )
                .evaluate()) {
          final hidden = t.findAncestorWidgetOfExactType<Opacity>()?.opacity;
          expect(hidden, 0, reason: '$type: "${(t.widget as Text).data}"');
        }
      }
    });

    testWidgets('a document keeps its seal at 30 and drops it at 22 and 16', (
      tester,
    ) async {
      await _pump(tester, const KitCoverLead(id: 'd1', type: 'pdf'));
      expect(find.byType(KitQuill), findsOneWidget);
      for (final size in [KitCoverLeadSize.small, KitCoverLeadSize.line]) {
        await _pump(tester, KitCoverLead(id: 'd1', type: 'pdf', size: size));
        expect(find.byType(KitQuill), findsNothing, reason: size.name);
      }
    });

    testWidgets('below 30 the radii shrink: 1/3/3/1, a flat object 2', (
      tester,
    ) async {
      BorderRadius radius() =>
          (tester
                          .widget<DecoratedBox>(
                            find
                                .descendant(
                                  of: find.byType(KitCoverLead),
                                  matching: find.byType(DecoratedBox),
                                )
                                .first,
                          )
                          .decoration
                      as BoxDecoration)
                  .borderRadius!
              as BorderRadius;
      await _pump(
        tester,
        const KitCoverLead(id: 'd1', type: 'pdf', size: KitCoverLeadSize.small),
      );
      expect(radius().topLeft, const Radius.circular(1));
      expect(radius().topRight, const Radius.circular(3));
      await _pump(
        tester,
        const KitCoverLead(
          id: 'd1',
          type: 'audio',
          size: KitCoverLeadSize.line,
        ),
      );
      expect(radius(), BorderRadius.circular(2));
      await _pump(tester, const KitCoverLead(id: 'd1', type: 'pdf'));
      expect(
        radius().topRight,
        const Radius.circular(5),
        reason: '30 keeps §33',
      );
    });
  });

  group('the cloth is the home shelf\'s, looked up app-wide', () {
    Color clothOf(WidgetTester tester) => tester
        .widget<ColoredBox>(
          find
              .descendant(
                of: find.byType(KitCoverLead),
                matching: find.byType(ColoredBox),
              )
              .first,
        )
        .color;
    final ink = kitCoverCloth(null, kitCoverHash('d1') % 4, dark: false);
    final sage = kitCoverCloth(
      AppColors.shelfColor('sage-500', dark: false),
      kitCoverHash('d1') % 4,
      dark: false,
    );

    testWidgets('a source on a shelf takes its cloth from the scope', (
      tester,
    ) async {
      await _pump(
        tester,
        const KitCoverLead(id: 'd1', type: 'pdf'),
        homes: {'d1': 'sage-500'},
      );
      expect(clothOf(tester), sage);
    });

    testWidgets('unshelved, no document yet, or no scope: ink', (tester) async {
      await _pump(
        tester,
        const KitCoverLead(id: 'd1', type: 'pdf'),
        homes: {'other': 'sage-500'},
      );
      expect(clothOf(tester), ink, reason: 'not in the lookup');
      await _pump(tester, const KitCoverLead(id: 'd1', type: 'pdf'));
      expect(clothOf(tester), ink, reason: 'outside any scope');
    });

    testWidgets('a cloth the host holds wins', (tester) async {
      final teal = AppColors.shelfColor('teal-500', dark: false);
      await _pump(
        tester,
        KitCoverLead(id: 'd1', type: 'pdf', shelf: teal),
        homes: {'d1': 'sage-500'},
      );
      expect(
        clothOf(tester),
        kitCoverCloth(teal, kitCoverHash('d1') % 4, dark: false),
      );
    });
  });

  group("Quick Add's rows", _quickAddRows);

  group('before a document exists, the row draws what it will become', () {
    // ADR-306 §6: the plate guessed PDF or NOTE from the MIME, so a Word
    // file, an EPUB and a recording all read NOTE.
    test('by MIME, then by extension, falling to plain', () {
      expect(
        uploadSourceType(name: 'a.pdf', mimeType: 'application/pdf'),
        'pdf',
      );
      expect(
        uploadSourceType(
          name: 'brief.docx',
          mimeType:
              'application/vnd.openxmlformats-officedocument'
              '.wordprocessingml.document',
        ),
        'docx',
      );
      expect(
        uploadSourceType(name: 'b.epub', mimeType: 'application/epub+zip'),
        'epub',
      );
      expect(
        uploadSourceType(name: 'memo.m4a', mimeType: 'audio/mp4'),
        'audio',
      );
      expect(
        uploadSourceType(name: 'talk.mov', mimeType: 'video/quicktime'),
        'video',
      );
      expect(uploadSourceType(name: 'p.png', mimeType: 'image/png'), 'image');
      expect(uploadSourceType(name: 'n.md', mimeType: 'text/plain'), 'plain');
      // The picker and the share sheet often type nothing: the extension.
      expect(uploadSourceType(name: 'b.epub'), 'epub');
      expect(
        uploadSourceType(
          name: 'deck.pptx',
          mimeType: 'application/octet-stream',
        ),
        'pptx',
      );
      expect(
        uploadSourceType(name: 'clip.mp4'),
        'video',
        reason: 'an untyped .mp4 is video, as the server falls back',
      );
      expect(uploadSourceType(name: 'song.mp3'), 'audio');
      expect(uploadSourceType(name: 'mystery.bin'), 'plain');
    });
  });
}

/// Quick Add's *Going to your library* rows are in no frame (web's set has none
/// either; ADR-306 checked them by hand), so the row is pinned here: it leads
/// with the object the source will become, at a row's 30.
void _quickAddRows() {
  testWidgets("Quick Add's row leads with what it will become", (tester) async {
    for (final (type, state) in [
      ('docx', KitQaState.uploading),
      ('image_set', KitQaState.filed),
      ('youtube', KitQaState.error),
    ]) {
      await _pump(
        tester,
        SizedBox(
          width: 360,
          child: KitQaRow(
            id: 'qa-1',
            type: type,
            name: 'a source',
            line: 'uploading…',
            state: state,
          ),
        ),
      );
      final lead = tester.widget<KitCoverLead>(find.byType(KitCoverLead));
      expect(lead.type, type);
      expect(lead.size, KitCoverLeadSize.row);
      expect(tester.getSize(find.byType(KitCoverLead)).width, 30);
      expect(find.text('PDF'), findsNothing);
      expect(find.text('NOTE'), findsNothing);
    }
  });
}
