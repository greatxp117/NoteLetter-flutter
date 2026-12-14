// component-kit §44 The on-screen keyboard (5.98.0 UI-only, F-210). Editing
// ends as the platform's own apps end it: a tap on nothing (rule 1), never at
// the cost of a tap on a control (rule 2), a drag (rule 3), Return on a
// single-line field (rule 4), a composer's send (rule 5); a field and the list
// it drives are one region (rule 6). Web's twin is
// `tests/contract/keyboard-dismissal.test.js`.
//
// "Editing ends" is asserted as the field losing focus, which is what puts the
// keyboard down on a device; the device half is F-210's SIM test.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_app/app.dart';
import 'package:flutter_app/models/tag.dart';
import 'package:flutter_app/state/theme_notifier.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit.dart';
import '../support/kit_icon_finder.dart';

/// Whether a text field is being edited.
bool get _editing => KitKeyboard.editing() != null;

/// A host with the root handler, as `app.dart`'s builder installs it.
Widget _host(Widget body) => MaterialApp(
  theme: AppTheme.light,
  builder: (context, child) => KitKeyboardDismissal(child: child!),
  home: Scaffold(body: body),
);

String _lines(int n) => [for (var i = 0; i < n; i++) 'line $i'].join('\n');

Tag _s(int i) => Tag(
  id: 't$i',
  userId: 'u',
  title: 'Shelf $i',
  color: 'sage-500',
  documentCount: 1,
  documentCountStored: true,
);

void main() {
  group('rules 1 and 2, from the app root', () {
    late int pressed;

    Future<void> app(WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      pressed = 0;
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, _) => Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(40),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const TextField(key: ValueKey('a')),
                    const TextField(key: ValueKey('b')),
                    TextButton(
                      onPressed: () => pressed++,
                      child: const Text('Act'),
                    ),
                    const SizedBox(height: 300, child: Text('ground')),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
      await tester.pumpWidget(
        ChangeNotifierProvider(
          create: (_) => ThemeNotifier(),
          child: NoteLetterApp(router: router),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('a')));
      await tester.pump();
      expect(_editing, isTrue);
    }

    testWidgets('a tap on nothing ends editing', (tester) async {
      await app(tester);
      await tester.tap(find.text('ground'));
      await tester.pump();
      expect(_editing, isFalse);
    });

    testWidgets('a tap on a button acts on that tap', (tester) async {
      await app(tester);
      await tester.tap(find.text('Act'));
      await tester.pump();
      expect(pressed, 1);
      // A Flutter button takes no focus (§44 rule 2): the field keeps it.
      expect(_editing, isTrue);
    });

    testWidgets('a tap on another field moves editing into it', (tester) async {
      await app(tester);
      await tester.tap(find.byKey(const ValueKey('b')));
      await tester.pump();
      final b = tester.widget<EditableText>(
        find.descendant(
          of: find.byKey(const ValueKey('b')),
          matching: find.byType(EditableText),
        ),
      );
      expect(b.focusNode.hasPrimaryFocus, isTrue);
    });
  });

  group('rule 3, a drag', () {
    testWidgets('a drag of a list ends editing', (tester) async {
      await tester.pumpWidget(
        _host(
          ListView(
            children: [
              const TextField(key: ValueKey('f')),
              for (var i = 0; i < 40; i++) Text('row $i'),
            ],
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('f')));
      await tester.pump();
      expect(_editing, isTrue);
      await tester.drag(find.text('row 8'), const Offset(0, -200));
      await tester.pump();
      expect(_editing, isFalse);
    });

    testWidgets('a horizontal row and a sheet are scrollables too', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          Column(
            children: [
              const TextField(key: ValueKey('f')),
              SizedBox(
                height: 40,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [for (var i = 0; i < 40; i++) Text('chip $i  ')],
                ),
              ),
            ],
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('f')));
      await tester.pump();
      await tester.drag(find.text('chip 2  '), const Offset(-200, 0));
      await tester.pump();
      expect(_editing, isFalse);
    });

    testWidgets('a flick that only taps does not', (tester) async {
      await tester.pumpWidget(
        _host(
          ListView(
            children: [
              const TextField(key: ValueKey('f')),
              for (var i = 0; i < 40; i++) Text('row $i'),
            ],
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('f')));
      await tester.pump();
      // Under the drag slop: not a drag, and a tap on a row's text is a tap
      // on nothing — which rule 1 owns, so this asserts the slop only.
      final g = await tester.startGesture(tester.getCenter(find.text('row 8')));
      await g.moveBy(const Offset(0, -4));
      await tester.pump();
      expect(_editing, isTrue);
      await g.cancel();
    });

    testWidgets('the focused field scrolling its own lines keeps editing', (
      tester,
    ) async {
      final c = TextEditingController(text: _lines(30));
      addTearDown(c.dispose);
      await tester.pumpWidget(
        _host(
          ListView(
            children: [
              TextField(key: const ValueKey('f'), controller: c, maxLines: 4),
              for (var i = 0; i < 40; i++) Text('row $i'),
            ],
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('f')));
      await tester.pump();
      final inner = find.descendant(
        of: find.byKey(const ValueKey('f')),
        matching: find.byType(Scrollable),
      );
      final before = tester.state<ScrollableState>(inner).position.pixels;
      await tester.drag(find.byKey(const ValueKey('f')), const Offset(0, 60));
      await tester.drag(find.byKey(const ValueKey('f')), const Offset(0, -60));
      await tester.pump();
      // The field took the drag (its own lines moved), and kept editing.
      expect(
        tester.state<ScrollableState>(inner).position.pixels,
        isNot(before),
      );
      expect(_editing, isTrue);
    });
  });

  group('rule 4, Return on a single-line field', () {
    testWidgets('takes the field\'s action, then ends editing', (tester) async {
      final submitted = <String>[];
      await tester.pumpWidget(
        _host(
          TextField(
            key: const ValueKey('f'),
            textInputAction: TextInputAction.search,
            onSubmitted: submitted.add,
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('f')));
      await tester.enterText(find.byKey(const ValueKey('f')), 'saints');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();
      expect(submitted, ['saints']);
      expect(_editing, isFalse);
    });

    test('no field in lib/ takes Return or a tap outside for itself', () {
      // `onEditingComplete` replaces EditableText's unfocus on Return, and a
      // field's `onTapOutside` fires on the pointer DOWN of a scroll and of
      // Send (§44's Flutter paragraph). A field that needs either is declared
      // in §44 first, then listed here.
      final offenders = <String>[];
      final open = RegExp(r'\b(TextField|TextFormField|EditableText)\(');
      for (final f in Directory('lib').listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        final s = f.readAsStringSync();
        for (final m in open.allMatches(s)) {
          var depth = 1, i = m.end;
          while (depth > 0 && i < s.length) {
            final ch = s[i++];
            if (ch == '(') depth++;
            if (ch == ')') depth--;
          }
          final body = s.substring(m.start, i);
          for (final k in ['onEditingComplete:', 'onTapOutside:']) {
            if (body.contains(k)) {
              final line = '\n'.allMatches(s.substring(0, m.start)).length + 1;
              offenders.add('${f.path}:$line $k');
            }
          }
        }
      }
      expect(offenders, isEmpty);
    });
  });

  group('rule 5, a composer\'s send', () {
    testWidgets('Ask: the send control sends and ends editing', (tester) async {
      final c = TextEditingController();
      addTearDown(c.dispose);
      var sent = 0;
      await tester.pumpWidget(
        _host(
          Align(
            alignment: Alignment.bottomCenter,
            child: KitAskComposer(
              controller: c,
              label: 'Ask your library',
              placeholder: 'Ask your library anything…',
              onSubmit: () => sent++,
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('ask-field')));
      await tester.enterText(find.byKey(const ValueKey('ask-field')), 'Why?');
      await tester.pump();
      expect(_editing, isTrue);
      await tester.tap(find.byKey(const ValueKey('ask-send')));
      await tester.pump();
      expect(sent, 1);
      expect(_editing, isFalse);
    });

    testWidgets('Ask: Return sends and ends editing too', (tester) async {
      final c = TextEditingController();
      addTearDown(c.dispose);
      var sent = 0;
      await tester.pumpWidget(
        _host(
          Align(
            alignment: Alignment.bottomCenter,
            child: KitAskComposer(
              controller: c,
              label: 'Ask your library',
              placeholder: 'Ask your library anything…',
              onSubmit: () => sent++,
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('ask-field')));
      await tester.enterText(find.byKey(const ValueKey('ask-field')), 'Why?');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(sent, 1);
      expect(_editing, isFalse);
    });

    testWidgets('Support: the send control sends and ends editing', (
      tester,
    ) async {
      final c = TextEditingController();
      addTearDown(c.dispose);
      var sent = 0;
      await tester.pumpWidget(
        _host(
          Align(
            alignment: Alignment.bottomCenter,
            child: StatefulBuilder(
              builder: (context, setState) => KitDComposer(
                fieldKey: const ValueKey('support-field'),
                sendKey: const ValueKey('support-send'),
                controller: c,
                placeholder: 'What happened?',
                label: 'Send to support',
                onSend: () => sent++,
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('support-field')));
      await tester.enterText(
        find.byKey(const ValueKey('support-field')),
        'It broke',
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('support-send')));
      await tester.pump();
      expect(sent, 1);
      expect(_editing, isFalse);
    });
  });

  group('rule 6, the shelf picker is the field\'s region', () {
    Future<void> openPicker(WidgetTester tester) async {
      tester.view.physicalSize = const Size(900, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _host(
          SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(40),
              child: Column(
                children: [
                  KitShelfChipEditor(
                    label: 'Shelves',
                    chips: const [],
                    addable: [for (var i = 0; i < 30; i++) _s(i)],
                    onAdd: (_) {},
                    onRemove: (_) {},
                    onCreate: (_) {},
                    removeLabel: (s) => 'Take this source off ${s.title}',
                  ),
                  const SizedBox(height: 2000),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Shelf'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(_editing, isTrue, reason: 'the picker opens on its field');
    }

    Finder list() => find.descendant(
      of: find.byType(KitKeyboardRegion),
      matching: find.byType(ListView),
    );

    testWidgets('scrolling its list keeps editing and the picker open', (
      tester,
    ) async {
      await openPicker(tester);
      final pos = tester
          .state<ScrollableState>(
            find.descendant(of: list(), matching: find.byType(Scrollable)),
          )
          .position;
      await tester.drag(list(), const Offset(0, -120));
      await tester.pump();
      expect(pos.pixels, greaterThan(0), reason: 'the list scrolled');
      expect(_editing, isTrue);
      expect(find.byKey(const ValueKey('shelf-pick-search')), findsOneWidget);
    });

    testWidgets('a tap on its own ground keeps editing', (tester) async {
      await openPicker(tester);
      // The search glyph: part of the panel, and no control.
      await tester.tap(
        find.descendant(
          of: find.byType(KitKeyboardRegion),
          matching: findKitIcon(Icons.search),
        ),
      );
      await tester.pump();
      expect(_editing, isTrue);
    });

    testWidgets('a drag of the page around it still ends editing', (
      tester,
    ) async {
      await openPicker(tester);
      await tester.dragFrom(const Offset(450, 850), const Offset(0, -200));
      await tester.pump();
      expect(_editing, isFalse);
    });
  });

  // Found by F-210's device run: with the keyboard up, Ask's Send sat under
  // it and no tap could reach it. The dock's sticky shift read the viewport's
  // height at BUILD, which is the last frame's layout; once the keyboard
  // settled nothing rebuilt it, so it stayed placed for a taller viewport.
  group('the dock stands above the keyboard', () {
    testWidgets('Ask\'s Send is above the keyboard once it settles', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(402, 874);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final c = TextEditingController();
      addTearDown(c.dispose);
      await tester.pumpWidget(
        _host(
          KitDPage(
            folio: '§ Ask',
            title: 'Ask',
            dock: KitAskComposer(
              controller: c,
              label: 'Ask your library',
              placeholder: 'Ask your library anything…',
              onSubmit: () {},
            ),
            // Longer than the viewport, so the dock is pinned at its foot.
            child: const SizedBox(height: 1600, child: Text('transcript')),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      final send = find.byKey(const ValueKey('ask-send'));
      expect(send.hitTestable(), findsOneWidget);
      expect(
        tester.getRect(send).bottom,
        greaterThan(874 - 120),
        reason: 'the dock is pinned at the foot before the keyboard',
      );

      // The keyboard rises over two frames, as an animation delivers it.
      for (final inset in [180.0, 336.0]) {
        tester.view.viewInsets = FakeViewPadding(bottom: inset);
        await tester.pump();
      }
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(
        tester.getRect(send).bottom,
        lessThanOrEqualTo(874 - 336),
        reason: 'Send is under the keyboard',
      );
      expect(send.hitTestable(), findsOneWidget);
    });
  });

  // Why rule 3 is one root listener and not `onDrag` on each scrollable, as
  // §44 first said: `onDrag`'s listener hears every scroll BELOW it. Each case
  // puts `onDrag` on the PAGE's scroll view only, as that design would, and
  // leaves the inner scrollable at its default. If a future SDK stops either,
  // the reason is gone — say so in §44.
  group('why not ScrollViewKeyboardDismissBehavior.onDrag', () {
    Widget stock(Widget child) => MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(body: child),
    );
    const onDrag = ScrollViewKeyboardDismissBehavior.onDrag;

    testWidgets('it ends editing when the field scrolls its own lines', (
      tester,
    ) async {
      final c = TextEditingController(text: _lines(30));
      addTearDown(c.dispose);
      await tester.pumpWidget(
        stock(
          ListView(
            keyboardDismissBehavior: onDrag,
            children: [
              TextField(key: const ValueKey('f'), controller: c, maxLines: 4),
              for (var i = 0; i < 40; i++) Text('row $i'),
            ],
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('f')));
      await tester.pump();
      final inner = find.descendant(
        of: find.byKey(const ValueKey('f')),
        matching: find.byType(Scrollable),
      );
      final before = tester.state<ScrollableState>(inner).position.pixels;
      // Both ways, so one of them moves the lines wherever the caret left
      // them; the first that does ends editing.
      await tester.drag(find.byKey(const ValueKey('f')), const Offset(0, 60));
      await tester.drag(find.byKey(const ValueKey('f')), const Offset(0, -60));
      await tester.pump();
      expect(
        tester.state<ScrollableState>(inner).position.pixels,
        isNot(before),
      );
      expect(_editing, isFalse);
    });

    testWidgets('it ends editing when the shelf picker\'s list scrolls', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(900, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        stock(
          SingleChildScrollView(
            keyboardDismissBehavior: onDrag,
            child: Padding(
              padding: const EdgeInsets.all(40),
              child: Column(
                children: [
                  KitShelfChipEditor(
                    label: 'Shelves',
                    chips: const [],
                    addable: [for (var i = 0; i < 30; i++) _s(i)],
                    onAdd: (_) {},
                    onRemove: (_) {},
                    onCreate: (_) {},
                    removeLabel: (s) => 'Take this source off ${s.title}',
                  ),
                  const SizedBox(height: 2000),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Shelf'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(_editing, isTrue);
      await tester.drag(
        find.descendant(
          of: find.byType(KitKeyboardRegion),
          matching: find.byType(ListView),
        ),
        const Offset(0, -120),
      );
      await tester.pump();
      expect(_editing, isFalse);
    });
  });
}
