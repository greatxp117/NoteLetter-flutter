// F-235 (UI-only): the proposal reviews' BODIES draw web's. The syllabus
// editor (web `SyllabusPlanEditor.jsx`) is one `.st-card` whose topics are
// `.rl-input` fields — sunken, the UI sans — with the date in a field of its
// own; it drew KitTextField's mono data face on `--surface`, no card, and the
// date as a text button. The reorganize sheet (web `ReorganizeSheet.jsx`)
// opens over §15's scrim, tinted AND blurred, in web's panel, and lists each
// section as a `.proc-row` — the serif title over the MONO summary, the
// destination select and §34's Split · Copy beneath; it was a bare dialog over
// the black barrier, its summary in the sans and its options led by emoji.
import 'dart:convert';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/pages/reader/reorganize_sheet.dart';
import 'package:flutter_app/pages/study/syllabus_plan_editor.dart';
import 'package:flutter_app/services/firestore_service.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/theme/tokens.dart';
import 'package:flutter_app/widgets/kit/kit.dart';

import '../contract/sources_harness.dart' show SourcesStubService;

const _proposal = {
  'units': [
    {'topic': 'Espresso extraction basics', 'startsOn': '2026-01-05'},
    {'topic': 'Novel structure', 'startsOn': null},
  ],
  'assessments': [
    {'title': 'Midterm', 'on': '2026-02-01', 'assessmentKind': 'exam', 'cumulative': false},
  ],
  'skipped': [
    {'label': 'Reading week', 'on': '2026-01-19', 'reason': 'no_class'},
  ],
  'notes': '',
};

const _plan = {
  'plan_id': 'p1',
  'document_id': 'd1',
  'status': 'draft',
  'sections': [
    {
      'section_id': 's1',
      'title': 'Fresh dough',
      'summary': 'Flour, eggs and resting time.',
      'chunk_ids': ['a', 'b'],
      'destinations': [
        {'kind': 'document', 'document_id': 'd2', 'title': 'Quarterly budget', 'confidence': 0.42},
        {'kind': 'folder', 'folder_id': 'f1', 'path': '/Kitchen', 'confidence': 0.3},
      ],
    },
  ],
};

void phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  group('the syllabus editor is web\'s card of sunken fields', () {
    Future<void> mount(WidgetTester tester) async {
      phone(tester);
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: SingleChildScrollView(
            child: SyllabusPlanEditor(
              proposal: _proposal,
              onApply: (_, _) {},
              onDiscard: () {},
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('one card; every name a sunken UI-sans field', (tester) async {
      await mount(tester);
      expect(
          find.ancestor(
              of: find.text('Apply this plan'), matching: find.byType(KitCard)),
          findsOneWidget,
          reason: '`.st-card` holds the whole editor');
      final fields = tester.widgetList<KitTextField>(find.byType(KitTextField));
      expect(fields, hasLength(3), reason: 'two topics and an assessment');
      for (final f in fields) {
        expect(f.sunken, isTrue, reason: '`.rl-input`: cut into the card');
        expect(f.face, KitFieldFace.ui,
            reason: 'sans 13.5, not the mono data face that cut '
                '"Espresso ext:" short');
      }
      expect(find.text('✳︎'), findsOneWidget,
          reason: 'an assessment\'s mark asks for the text glyph: a bare ✳ '
              'is a green emoji tile on iOS');
    });

    testWidgets('on a phone the date sits under the topic, the remove beside '
        'it', (tester) async {
      await mount(tester);
      final topic = find.widgetWithText(KitTextField, 'Espresso extraction basics');
      final date = find.widgetWithText(KitDateField, '01/05/2026');
      expect(date, findsOneWidget, reason: 'the date as the field writes it');
      expect(find.widgetWithText(KitDateField, 'mm/dd/yyyy'), findsOneWidget,
          reason: 'no date: the field says so');
      expect(tester.getTopLeft(date).dy,
          greaterThan(tester.getBottomLeft(topic).dy),
          reason: 'web\'s phone grid puts every other field under the name');
      expect(tester.getTopLeft(date).dx, tester.getTopLeft(topic).dx,
          reason: 'under the NAME, not under the number');
      final remove = find.byWidgetPredicate(
          (w) => w is KitRowIconButton && w.label == 'Remove topic');
      expect(tester.getCenter(remove.first).dy,
          moreOrLessEquals(tester.getCenter(topic).dy, epsilon: 1),
          reason: 'the remove keeps the name\'s line');
    });

    testWidgets('what was left out leads with its name in bold', (tester) async {
      await mount(tester);
      final entry = tester.widget<KitFineEntry>(find.byType(KitFineEntry));
      expect(entry.lead, 'Reading week');
      expect(entry.text, ' · 2026-01-19 — left out');
    });
  });

  group('the reorganize sheet is web\'s', () {
    Future<void> open(WidgetTester tester) async {
      FirestoreService.instance = SourcesStubService();
      addTearDown(FirestoreService.resetInstance);
      phone(tester);
      late BuildContext host;
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Builder(builder: (c) {
          host = c;
          return const Scaffold();
        }),
      ));
      ReorganizeSheet.show(host, 'd1', () {},
          stored: StoredReorg(
            result: (jsonDecode(jsonEncode(_plan)) as Map).cast<String, dynamic>(),
            apply: (ops) async => {'plan': {'plan_id': 'p1', 'status': 'executing'}},
            rerun: () async {},
            title: 'Pasta Fundamentals',
          ));
      await tester.pumpAndSettle();
    }

    testWidgets('over §15\'s scrim: the tint, blurred 3px', (tester) async {
      await open(tester);
      final barrier = tester
          .widgetList<ModalBarrier>(find.byType(ModalBarrier))
          .last;
      expect(barrier.color, Tokens.light.scrim,
          reason: '`.qs-backdrop`: rgba(11,13,19,.42), not the black barrier');
      final blur = tester.widget<BackdropFilter>(find.byType(BackdropFilter));
      expect(blur.filter, ImageFilter.blur(sigmaX: 3, sigmaY: 3));
      expect(find.byType(KitScrimPanel), findsOneWidget);
    });

    testWidgets('a section is a proc card: serif title, sans summary, the '
        'select and the switch beneath', (tester) async {
      await open(tester);
      final row = find.byType(KitProcChoiceRow);
      expect(row, findsOneWidget);
      final summary = tester.widget<Text>(
          find.text('Flour, eggs and resting time. · 2 passages'));
      expect(summary.style?.fontFamily, AppTheme.fontSans);
      expect(summary.style?.fontSize, 12, reason: '`.proc-sub` is sans 12');
      final title = tester.widget<Text>(find.text('Fresh dough'));
      expect(title.style?.fontFamily, AppTheme.fontSerif);
      expect(find.descendant(of: row, matching: find.byType(KitSlideSwitch<String>)),
          findsOneWidget, reason: 'Split · Copy is §34\'s switch');
      final select = find.descendant(
          of: row, matching: find.byType(KitInlineSelect<String>));
      expect(select, findsOneWidget);
      expect(
          tester.getTopLeft(select).dy,
          greaterThan(tester.getBottomLeft(find.text('Fresh dough')).dy),
          reason: 'the controls sit beneath the title');
      expect(find.textContaining('📁'), findsNothing);
      expect(find.textContaining('📄'), findsNothing,
          reason: 'a destination\'s kind is said by its group');
      expect(
          tester
              .widget<KitInlineSelect<String>>(select)
              .groups
              .map((g) => g.$1),
          ['Folders', 'Documents']);
    });

    testWidgets('the split confirm is §18\'s arming variant: muted on the '
        'raised ground, the danger control its only red (F-236)', (tester) async {
      await open(tester);
      await tester.tap(find.text('Reorganize 1 section'));
      await tester.pumpAndSettle();
      final consequence = find.textContaining('Splitting removes those sections');
      expect(consequence, findsOneWidget);
      final style = tester.widget<Text>(consequence).style!;
      expect(style.color, Tokens.light.fgMuted,
          reason: '`.confirm-body`: a consequence is not a failure');
      expect(style.fontSize, 14);
      expect(style.height, 1.55);
      final box = tester
          .widgetList<Container>(find.ancestor(
              of: consequence, matching: find.byType(Container)))
          .map((c) => c.decoration)
          .whereType<BoxDecoration>()
          .first;
      expect(box.color, Tokens.light.surfaceRaised);
      expect((box.border as Border).top.color, Tokens.light.borderStrong,
          reason: 'the edge is --border-strong, not an accent tint');
      final reds = tester
          .widgetList<Text>(find.descendant(
              of: find.byType(KitScrimPanel), matching: find.byType(Text)))
          .where((t) => t.style?.color == Tokens.light.criticalText);
      expect(reds, isEmpty, reason: 'no sentence on the sheet is painted critical');
      expect(find.widgetWithText(KitButton, 'Yes, reorganize'), findsOneWidget);
    });
  });
}
