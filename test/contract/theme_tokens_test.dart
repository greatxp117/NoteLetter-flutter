import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_app/theme/app_colors.dart';
import 'package:flutter_app/theme/app_radius.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/theme/tokens.dart';

/// Design-token fidelity (design-tokens.md: "UI colors/type/spacing come from
/// tokens, never hardcoded values").
///
/// This exists because the app shipped for months with its live `ColorScheme`
/// built by `ColorScheme.fromSeed(seedColor: brick-500)`. A generated tonal
/// palette is always internally consistent, so **nothing looked broken and no
/// test could fail** — the token file was simply not what most widgets drew.
/// These assertions make that class of regression visible: reseed the scheme
/// and the role/token equalities below break immediately.
void main() {
  // The full ThemeData is constructible in a plain unit test because all three
  // token fonts are bundled assets referenced by family name. While the serif
  // resolved through google_fonts this test could not build the theme at all —
  // it reached the network.
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ColorScheme is built from the semantic tokens', () {
    test('light roles carry their tokens', () {
      const cs = AppTheme.lightScheme;
      expect(cs.brightness, Brightness.light);
      // A filled control is ink, never a part's color (ADR-319).
      expect(cs.primary, Tokens.light.solid); // --solid
      expect(cs.onPrimary, Tokens.light.solidFg); // --solid-fg
      expect(cs.primaryContainer, AppColors.hoverStrongLight); // --hover-strong
      expect(cs.secondary, Tokens.light.secondary); // --secondary
      expect(cs.surface, AppColors.cardLight); // --surface
      expect(cs.onSurface, AppColors.foregroundLight); // --fg
      expect(cs.onSurfaceVariant, AppColors.mutedForeground); // --fg-muted
      expect(cs.outline, AppColors.borderStrongLight); // --border-strong
      expect(cs.outlineVariant, AppColors.borderLight); // --border
      expect(cs.error, AppColors.criticalLight); // --critical
    });

    test('dark roles carry their tokens', () {
      const cs = AppTheme.darkScheme;
      expect(cs.brightness, Brightness.dark);
      expect(cs.primary, Tokens.dark.solid);
      expect(cs.onPrimary, Tokens.dark.solidFg);
      expect(cs.primaryContainer, AppColors.hoverStrongDark);
      expect(cs.secondary, Tokens.dark.secondary);
      expect(cs.surface, AppColors.cardDark);
      expect(cs.onSurface, AppColors.foregroundDark);
      expect(cs.onSurfaceVariant, AppColors.mutedForegroundDark);
      expect(cs.outline, AppColors.borderStrongDark);
      expect(cs.outlineVariant, AppColors.borderDark);
    });

    test('status tokens DO flip between themes', () {
      // They did not until 4.21.0 (ADR-057), and this test asserted that they
      // must not — theme.css had left --positive and --critical at sage-500 /
      // brick-500 in dark, so an error node drew #9D352D on #14171F, about
      // 2:1. Both steps have been in app_colors.dart ever since; the scheme
      // kept handing out the light ones, and this assertion kept saying that
      // was correct.
      expect(AppTheme.lightScheme.tertiary, AppColors.positiveLight);
      expect(AppTheme.darkScheme.tertiary, AppColors.positiveDark);
      expect(AppTheme.lightScheme.error, AppColors.criticalLight);
      expect(AppTheme.darkScheme.error, AppColors.criticalDark);
    });

    test('surfaces and text DO flip between themes', () {
      // The counterpart assertion: a token that must flip and does not is the
      // white-on-white failure, where every element is individually correct.
      const l = AppTheme.lightScheme, d = AppTheme.darkScheme;
      expect(l.surface, isNot(d.surface));
      expect(l.onSurface, isNot(d.onSurface));
      expect(l.primary, isNot(d.primary));
      expect(l.outlineVariant, isNot(d.outlineVariant));
    });

    test('no elevation tint', () {
      // M3 tints elevated surfaces with `surfaceTint` (primary by default),
      // which reintroduces a generated hue over pinned card colours.
      expect(AppTheme.lightScheme.surfaceTint, Colors.transparent);
      expect(AppTheme.darkScheme.surfaceTint, Colors.transparent);
    });

    test('the page and the sheet are different surfaces', () {
      // --bg is the page, --surface is the card laid on it. Collapsing them
      // loses the contrast that makes a card read as lifted.
      //
      expect(AppTheme.light.scaffoldBackgroundColor, AppColors.backgroundLight);
      expect(AppTheme.light.scaffoldBackgroundColor,
          isNot(AppTheme.lightScheme.surface));
      expect(AppTheme.dark.scaffoldBackgroundColor, AppColors.backgroundDark);
      expect(AppTheme.dark.scaffoldBackgroundColor,
          isNot(AppTheme.darkScheme.surface));
    });

    test('a link is the words\' own ink and flips; its underline is the part\'s '
        'color', () {
      // The ink is why the support footer's control must carry an underline
      // (component-kit.md §13): a link told only by this color is invisible as
      // a control. A raw palette step in its place would not flip, and the
      // footer would be paper on paper in one theme.
      for (final p in [null, ...AppPart.values]) {
        final l = Tokens.forPart(p, dark: false), d = Tokens.forPart(p, dark: true);
        expect(l.link, l.fg);
        expect(d.link, d.fg);
        expect(l.link, isNot(d.link));
        expect(l.linkDecor, l.part);
        expect(d.linkDecor, d.part);
      }
    });

    test('nothing in lib/ paints with a Material palette hue', () {
      // `Colors.green.shade400` is a palette step in no token file, identical
      // in both themes. The toast drew its success and error levels that way
      // until 2026-10-05, and no colour gate could see it: 5l's LITERAL reads
      // hex constructors, and this is a NAME. The neutral and transparent
      // members (`Colors.transparent`, `black`/`white` under an alpha for a
      // scrim or a shadow) are not hues and are 5l's subject, not this test's.
      final hue = RegExp(
          r'\bColors\.(red|pink|purple|deepPurple|indigo|blue|lightBlue|cyan|'
          r'teal|green|lightGreen|lime|yellow|amber|orange|deepOrange|brown|'
          r'grey|blueGrey)(Accent)?\b');
      final offenders = <String>[];
      for (final f in Directory('lib').listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        final lines = f.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          final code = lines[i].split('//').first;
          if (hue.hasMatch(code)) offenders.add('${f.path}:${i + 1}');
        }
      }
      expect(offenders, isEmpty);
    });
  });

  group('one bright color to a page (§1.6, ADR-319)', () {
    test('a page of a part has that part\'s color, and no other token moves', () {
      for (final dark in [false, true]) {
        final ink = Tokens.forPart(null, dark: dark);
        for (final p in AppPart.values) {
          final t = Tokens.forPart(p, dark: dark);
          expect(t.partName, p);
          expect(t.accent, t.part);
          expect(t.accentText, t.part);
          expect(t.part, isNot(ink.part), reason: p.name);
          // The words, the lines, the surfaces and the buttons are ink on every
          // page: a filled button in the page's color would be a second one.
          for (final (name, of) in <(String, Color Function(Tokens))>[
            ('fg', (t) => t.fg), ('fgMuted', (t) => t.fgMuted),
            ('fgSubtle', (t) => t.fgSubtle), ('bg', (t) => t.bg),
            ('surface', (t) => t.surface), ('border', (t) => t.border),
            ('solid', (t) => t.solid), ('solidFg', (t) => t.solidFg),
            ('solidHover', (t) => t.solidHover), ('hover', (t) => t.hover),
            ('secondary', (t) => t.secondary), ('critical', (t) => t.critical),
            ('chrome', (t) => t.chrome),
          ]) {
            expect(of(t), of(ink), reason: '$name on ${p.name}');
          }
        }
        // Six parts, six colors.
        expect({for (final p in AppPart.values) Tokens.forPart(p, dark: dark).part},
            hasLength(AppPart.values.length));
      }
    });

    test('a page of no part is ink from top to bottom', () {
      for (final t in [Tokens.light, Tokens.dark]) {
        expect(t.partName, isNull);
        for (final c in [t.accent, t.accentText, t.partLine, t.linkDecor, t.seal]) {
          expect(c, t.fg);
        }
        expect(t.partLit, t.chromeFg);
      }
    });

    test('only gold\'s line is livelier than its words can be', () {
      for (final p in AppPart.values) {
        final l = Tokens.forPart(p, dark: false), d = Tokens.forPart(p, dark: true);
        expect(l.partLine == l.part, p != AppPart.shelves, reason: p.name);
        expect(d.partLine, d.part, reason: p.name);
        // The chrome is dark in both themes, so it takes the lit step in both.
        expect(l.partLit, d.part);
        expect(d.partLit, d.part);
      }
    });

    test('on a sheet of solid color the words, lines and button are the sheet\'s',
        () {
      for (final dark in [false, true]) {
        for (final g in AppGround.values) {
          final t = Tokens.forGround(g, dark: dark);
          expect(t.partName, g.part);
          expect(t.ground, isNot(t.bg));
          expect(t.fg, isNot(Tokens.forPart(g.part, dark: dark).fg));
          expect(t.accent, t.fg, reason: 'nothing on it is a second color');
          expect(t.solid, t.fg);
          expect(t.solidFg, t.ground);
          expect(t.border.withValues(alpha: 1), t.fg);
        }
      }
    });

    test('chrome is one plum in both themes', () {
      for (final of in <Color Function(Tokens)>[
        (t) => t.chrome, (t) => t.chromeFg, (t) => t.chromeMuted,
        (t) => t.chromeSubtle, (t) => t.chromeHover, (t) => t.chromeHoverStrong,
        (t) => t.chromeLine, (t) => t.chromeFill,
        (t) => t.scrim, (t) => t.scrimSoft, (t) => t.scrimDeep,
      ]) {
        expect(of(Tokens.light), of(Tokens.dark));
      }
    });
  });

  group('type tokens', () {
    // design-tokens.md §Type: serif Source Serif 4, sans Geist, mono Geist Mono.
    // The serif used to come from google_fonts, which fetches at runtime and
    // falls back to the platform serif when that fails — silently, on every
    // heading. The mono was RobotoMono, which is not the token font at all.
    test('the three families are the token families', () {
      expect(AppTheme.fontSerif, 'Source Serif 4');
      expect(AppTheme.fontSans, 'Geist');
      expect(AppTheme.fontMono, 'Geist Mono');
      expect(AppTheme.serif(SerifRole.reading, Tokens.light).fontFamily,
          'Source Serif 4');
      expect(AppTheme.mono(fontSize: 11).fontFamily, 'Geist Mono');
    });

    test('every bundled family is declared in pubspec', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      for (final family in [AppTheme.fontSans, AppTheme.fontMono, AppTheme.fontSerif]) {
        expect(pubspec, contains('family: $family'),
            reason: '$family must be a bundled asset, not a runtime fetch');
      }
      // The italic cut is a separate asset; without it `fontStyle: italic`
      // synthesises a slant instead of using the real italic design.
      expect(pubspec, contains('SourceSerif4-Italic-Variable.ttf'));
    });

    test('nothing in lib/ reaches google_fonts', () {
      // The regression that matters: one reintroduced call puts a network fetch
      // back on a heading, and a silent fallback looks fine in review.
      // Matched on the IMPORT, not the bare word — app_theme.dart's own doc
      // comment names GoogleFonts in order to say "never use it", and a check
      // that flags its own warning is a check people delete.
      final offenders = <String>[];
      for (final f in Directory('lib').listSync(recursive: true)) {
        if (f is File && f.path.endsWith('.dart')) {
          if (f.readAsStringSync().contains("import 'package:google_fonts")) {
            offenders.add(f.path);
          }
        }
      }
      expect(offenders, isEmpty);
    });
  });

  group('curvature tokens', () {
    test('control radius follows the authored --r-c-* table', () {
      // NOT a pure round(0.25 x h): 34 and 46 round the half UP, 58 rounds it
      // DOWN. Computing instead of looking up disagrees with web by a pixel.
      const expected = {
        20: 5.0, 24: 6.0, 28: 7.0, 32: 8.0, 34: 9.0, 36: 9.0, 40: 10.0,
        44: 11.0, 46: 12.0, 48: 12.0, 52: 13.0, 56: 14.0, 58: 14.0,
      };
      expected.forEach((h, r) {
        expect(AppRadius.control(h.toDouble()), r, reason: '--r-c-$h');
      });
    });

    test('containers are concentric and capped', () {
      // outer = inner + inset, capped at --r-2xl (28) — an editorial cap, past
      // which the page stops reading as paper.
      expect(AppRadius.nest(12, 8), 20); // --r-nest-8
      expect(AppRadius.nest(12, 14), 26); // --r-nest-14
      expect(AppRadius.nest(12, 16), 28); // --r-nest-16, at the cap
      expect(AppRadius.nest(12, 40), AppRadius.xxl); // capped, not 52
    });

    test('pill is the one deliberate exception', () {
      expect(AppRadius.pill(32), 16);
      expect(AppRadius.pill(4), 2);
    });
  });
}
