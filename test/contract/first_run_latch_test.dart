// First-run setup stays until the reader leaves it (web
// `tests/contract/first-run-latch.test.js`).
//
// Its second step adds a source, and a library with one source is no longer
// empty: the setup closed itself on the first thing a new reader brought in,
// with the mission, the shelves and the letter never asked.
//
// It latches at Begin, not as it is drawn: a first answer can be empty before
// the connection is up, and a reader with a library falls through to it.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_app/models/document.dart';
import 'package:flutter_app/pages/onboarding/wizard.dart';
import 'package:flutter_app/services/firestore_service.dart';
import 'package:flutter_app/shared/local_flags.dart';
import 'package:flutter_app/state/documents_notifier.dart';
import 'package:flutter_app/state/scripture_letter_notifier.dart';
import 'package:flutter_app/state/settings_notifier.dart';
import 'package:flutter_app/state/upload_notifier.dart';
import 'package:flutter_app/theme/app_theme.dart';

import 'home_harness.dart' show HomeSettings, pumpFrames;
import 'sources_harness.dart';

Document _doc(String status) => Document.fromJson('d1', {
      'user_id': 'u1',
      'title': 'A source',
      'type': 'article',
      'status': status,
    });

Future<void> _loadFonts() async {
  for (final (family, files) in [('Geist', ['Geist-Variable.ttf']), ('Source Serif 4', ['SourceSerif4-Variable.ttf', 'SourceSerif4-Italic-Variable.ttf'])]) {
    final loader = FontLoader(family);
    for (final f in files) {
      loader.addFont(rootBundle.load('assets/fonts/$f'));
    }
    await loader.load();
  }
}

void main() {
  setUpAll(_loadFonts); // the test's own face is a full em wide
  late StreamController<List<Document>> docs;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    LocalFlags.resetForTest();
    docs = StreamController<List<Document>>.broadcast();
    FirestoreService.instance = SourcesStubService(documents: docs.stream);
  });
  tearDown(() {
    LocalFlags.onboardingReplay.value = false;
    FirestoreService.resetInstance();
  });

  final wizard = find.byType(OnboardingWizard);

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => DocumentsNotifier()),
        ChangeNotifierProvider<SettingsNotifier>(
            create: (_) => HomeSettings(null)),
        ChangeNotifierProvider(create: (_) => ScriptureLetterNotifier()),
        ChangeNotifierProvider(create: (_) => UploadNotifier()),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        home: const OnboardingGate(child: Scaffold(body: Text('The app'))),
      ),
    ));
    await pumpFrames(tester);
  }

  Future<void> answer(WidgetTester tester, List<Document> rows) async {
    docs.add(rows);
    await pumpFrames(tester);
  }

  testWidgets('it stays when a source arrives once it is begun, until '
      'the reader leaves it', (tester) async {
    await open(tester);
    await answer(tester, const []);
    expect(wizard, findsOneWidget);
    await tester.tap(find.text('Continue'));
    await pumpFrames(tester);
    expect(find.text('Focus & attention'), findsOneWidget);

    await answer(tester, [_doc('queued')]);
    expect(wizard, findsOneWidget);
    expect(find.text('Focus & attention'), findsOneWidget);

    await tester.tap(find.text('Skip setup'));
    await pumpFrames(tester);
    expect(wizard, findsNothing);
    expect(find.text('The app'), findsOneWidget);
    expect(LocalFlags.onboarded.value, isTrue);
  });

  testWidgets('it goes when a library arrives after an empty first answer, '
      'before it is begun', (tester) async {
    await open(tester);
    await answer(tester, const []);
    expect(wizard, findsOneWidget);
    await answer(tester, [_doc('complete')]);
    expect(wizard, findsNothing);
  });

  testWidgets('a replay from Settings, begun and left, is over', (tester) async {
    await LocalFlags.setOnboarded(true);
    await open(tester);
    await answer(tester, [_doc('complete')]);
    expect(wizard, findsNothing);
    LocalFlags.onboardingReplay.value = true;
    await pumpFrames(tester);
    await tester.tap(find.text('Continue'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1)); // the next step has come up over it
    await tester.pump();
    await tester.tap(find.text('Skip setup'));
    await pumpFrames(tester);
    expect(wizard, findsNothing);
  });
}
