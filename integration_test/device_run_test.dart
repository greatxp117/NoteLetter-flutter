import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:flutter_app/pages/add_source_page.dart';
import 'package:flutter_app/pages/study/program_editor.dart' show studyStartedFrom;
import 'package:flutter_app/app.dart';
import 'package:flutter_app/app_providers.dart';
import 'package:flutter_app/firebase_options.dart';
import 'package:flutter_app/router.dart';
import 'package:flutter_app/pages/sources/browse_section.dart';
import 'package:flutter_app/pages/sources/folder_contents.dart';
import 'package:flutter_app/services/api.dart';
import 'package:flutter_app/shared/cloud_return.dart';
import 'package:flutter_app/services/api_service.dart';
import 'package:flutter_app/state/activity_notifier.dart';
import 'package:flutter_app/state/auth_notifier.dart';
import 'package:flutter_app/state/documents_notifier.dart';
import 'package:flutter_app/state/tags_notifier.dart';
import 'package:flutter_app/state/chat_notifier.dart';
import 'package:flutter_app/shared/local_flags.dart';
import 'package:flutter_app/pages/tags/shelf_sheet.dart'
    show ShelfBackfillReview, ShelfFormFields;
import 'package:flutter_app/pages/reader/reorganize_sheet.dart' show ReorganizeSheet;
import 'package:flutter_app/shared/relmap_graph.dart' show nodeKey;
import 'package:flutter_app/shared/shelf_field.dart' show layoutField;
import 'package:flutter_app/state/search_notifier.dart';
import 'package:flutter_app/pages/onboarding/wizard.dart';
import 'package:flutter_app/pages/reader/echoes_panel.dart';
import 'package:flutter_app/pages/reader/history_panel.dart';
import 'package:flutter_app/pages/reader/listen_panel.dart';
import 'package:flutter_app/pages/reader/manuscript_panel.dart';
import 'package:flutter_app/pages/reader/passage_mark.dart';
import 'package:flutter_app/pages/reader/source_priority.dart';
import 'package:flutter_app/pages/reader/speed_read_panel.dart';
import 'package:flutter_app/pages/reader/summary_panel.dart';
import 'package:flutter_app/pages/reader/update_from_source_bar.dart';
import 'package:flutter_app/pages/search/result_d.dart';
import 'package:flutter_app/widgets/app_layout.dart';
import 'package:flutter_app/widgets/app_toast.dart';
import 'package:flutter_app/theme/app_motion.dart';
import 'package:flutter_app/theme/app_shadows.dart';
import 'package:flutter_app/theme/tokens.dart';
import 'package:flutter_app/widgets/kit/kit.dart';
import 'package:flutter_app/widgets/support_shell.dart';
import 'package:flutter_app/site/signin_page.dart';
import 'package:flutter_app/site/landing_page.dart';
import 'package:flutter_app/site/auth_modal.dart';
import 'package:flutter_app/services/firestore_service.dart';
import 'package:flutter_app/services/now_playing.dart';
import 'package:flutter_app/pages/letters/letter_listen.dart';
import 'package:audio_service/audio_service.dart';
import 'package:flutter_app/models/newsletter_settings.dart';
import 'package:flutter_app/widgets/quick_add.dart';
import 'package:flutter_app/models/upload_file.dart';
import 'package:flutter_app/state/upload_notifier.dart';
import 'package:flutter_app/shared/share_content.dart';
import 'package:flutter_app/services/share_intake.dart';
import 'package:flutter_app/pages/share_page.dart';
import 'package:flutter_app/shared/upload_types.dart' show kScrollHint;
import 'package:file_picker/file_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_picker.dart';
import 'review_tasks.dart';
import '../test/support/kit_icon_finder.dart';

/// The device run (../TODO.md). Drives the real app on a real renderer against
/// the emulator suite, because a whole class of this client's work is invisible
/// to the Tier-1 harness by construction:
///
///  - **the passage mark measures itself against scroll position**, and only a
///    REAL GESTURE proves it tracks — a programmatic `jumpTo` moves even a pane
///    that cannot be dragged, so it would prove nothing;
///  - the token-built `ColorScheme` and the curvature sweep recoloured and
///    reshaped nearly every control, and no assertion can say whether the
///    result renders;
///  - a bundled font that fails to load falls back SILENTLY.
///
/// The scroll-length fixture (`device-run-long-doc`) and the shared-slide
/// carousel are in the canonical seed since 5.95.2 (F-209), so a suite booked
/// from `NoteLetter-contracts/emulator-seed` carries them; no client may write
/// them (INV-04).
///
/// Run (ports per /emu, beside another workspace's suite on the defaults):
/// ```
/// flutter test integration_test/device_run_test.dart \
///   -d <device-id> \
///   --dart-define=USE_EMULATOR=true \
///   --dart-define=EMULATOR_FIRESTORE_PORT=8580 \
///   --dart-define=EMULATOR_AUTH_PORT=9599 \
///   --dart-define=EMULATOR_FUNCTIONS_PORT=5599 \
///   --dart-define=EMULATOR_FUNCTIONS_SHIM=true
/// ```
const seedEmail = 'seed@noteletter.test';
const seedPassword = 'seed-password-1';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    // Refuse to run against prod. This client points at real noteletter-7a111
    // by default and writes real counters (INV-03a/03b) — a device run that
    // silently hit prod would inflate exactly the counters a backfill has
    // already corrected.
    if (!ApiService.useEmulator) {
      fail(
        'Refusing to run: pass --dart-define=USE_EMULATOR=true (umbrella law 1).',
      );
    }
    final host = ApiService.emulatorHost;
    FirebaseFirestore.instance.useFirestoreEmulator(
      host,
      ApiService.firestorePort,
    );
    await FirebaseAuth.instance.useAuthEmulator(host, ApiService.authPort);
    await FirebaseAuth.instance.signInWithEmailAndPassword(
      email: seedEmail,
      password: seedPassword,
    );
  });

  /// Bounded pumps, never `pumpAndSettle`.
  ///
  /// Two reasons, and the second is the one that bites. A screen listing live
  /// documents carries a looping indicator whenever one is processing, so a
  /// settle waits for a frame that never comes. And `pumpAndSettle`'s Duration
  /// is the **interval between pumps, not a timeout** — the default deadline is
  /// ten minutes, so the hang does not look like a hang, it looks like a slow
  /// test. Both cost this file a run each.
  Future<void> pumpFor(
    WidgetTester tester, {
    Duration total = const Duration(seconds: 4),
  }) async {
    final ticks = total.inMilliseconds ~/ 250;
    for (var i = 0; i < ticks; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
  }

  Future<GoRouter> pumpApp(WidgetTester tester) async {
    final auth = AuthNotifier();
    final router = createRouter(auth);
    await tester.pumpWidget(
      MultiProvider(
        // The app's own list (lib/app_providers.dart). A provider missing
        // HERE does not fail the app: it fails the run, with a
        // ProviderNotFoundError wall where the screen should be.
        providers: appProviders(auth),
        child: NoteLetterApp(router: router),
      ),
    );
    // Four seconds, not the two the settle here named: a settle's Duration is
    // the interval it advances the clock by on each pump, so `pumpAndSettle(2s)`
    // drained far more than two seconds of pending work. Startup loads still in
    // flight when a test ends resurface a test or two later as a notifier used
    // after disposal.
    await pumpFor(tester, total: const Duration(seconds: 4));
    return router;
  }

  testWidgets('signs in and reaches the library', (tester) async {
    await pumpApp(tester);
    expect(FirebaseAuth.instance.currentUser, isNotNull);
    // Landing must NOT be showing — the redirect sends a signed-in user to '/'.
    // By type: the old page's headline string outlived the page (F-68).
    expect(find.byType(LandingPage), findsNothing);
  });

  // F-44a — `/signin` against the Auth emulator: a REAL refusal renders the
  // reference's sentence in the §14.2 slot, and a real sign-in leaves the page
  // through the router's redirect, with nothing on the page navigating.
  testWidgets('signs in through /signin against the emulator', (tester) async {
    await FirebaseAuth.instance.signOut();
    try {
      final router = await pumpApp(tester);
      router.go('/signin');
      await pumpFor(tester, total: const Duration(seconds: 2));
      expect(find.byType(SignInPage), findsOneWidget);

      final fields = find.descendant(
          of: find.byType(SignInPage), matching: find.byType(TextField));
      await tester.enterText(fields.at(0), seedEmail);
      await tester.enterText(fields.at(1), 'not-the-password');
      FocusManager.instance.primaryFocus?.unfocus();
      await pumpFor(tester, total: const Duration(seconds: 1));
      await tester.tap(find.text('Sign in'));
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 250));
        if (find.byType(KitFailureInline).evaluate().isNotEmpty) break;
      }
      expect(find.byType(KitFailureInline), findsOneWidget,
          reason: 'the emulator refused and nothing was said');
      final said = tester.widget<KitFailureInline>(find.byType(KitFailureInline));
      expect(said.message,
          anyOf('Incorrect email or password.', 'Incorrect password.'));
      expect(FirebaseAuth.instance.currentUser, isNull);

      // Focus it first: the field lost its input connection with the unfocus
      // above, and a bare enterText then typed into nothing (seen 2026-09-26:
      // the second attempt sent the first password again).
      await tester.tap(fields.at(1));
      await pumpFor(tester, total: const Duration(milliseconds: 500));
      await tester.enterText(fields.at(1), seedPassword);
      FocusManager.instance.primaryFocus?.unfocus();
      await pumpFor(tester, total: const Duration(seconds: 1));
      expect(tester.widget<TextField>(fields.at(1)).controller?.text,
          seedPassword);
      await tester.tap(find.text('Sign in'));
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 250));
        if (find.byType(SignInPage).evaluate().isEmpty) break;
      }
      final left = find.byType(KitFailureInline).evaluate().map(
          (e) => (e.widget as KitFailureInline).message);
      expect(FirebaseAuth.instance.currentUser?.email, seedEmail,
          reason: 'not signed in; on screen: $left');
      expect(find.byType(SignInPage), findsNothing,
          reason: 'signed in, the redirect should have left /signin');
      expect(router.state.matchedLocation, '/');
    } finally {
      if (FirebaseAuth.instance.currentUser?.email != seedEmail) {
        await FirebaseAuth.instance.signOut();
        await FirebaseAuth.instance.signInWithEmailAndPassword(
            email: seedEmail, password: seedPassword);
      }
    }
  });

  // F-44a — the sign-up modal's letter opt-in, end to end: stashed before the
  // account exists, replayed by the signed-in app through fn_newsletter_settings
  // (the shim), and read back from the settings document. A throwaway account,
  // deleted afterwards, so the kept-up emulator does not grow.
  testWidgets('sign-up replays the letter opt-in', (tester) async {
    await FirebaseAuth.instance.signOut();
    final email = 'f44a-${DateTime.now().millisecondsSinceEpoch}@noteletter.test';
    try {
      final router = await pumpApp(tester);
      router.go('/signin');
      await pumpFor(tester, total: const Duration(seconds: 2));
      await tester.tap(find.text('Start your library'));
      await pumpFor(tester, total: const Duration(seconds: 1));
      expect(find.byType(AuthModal), findsOneWidget);
      expect(find.text('Begin your subscription.'), findsOneWidget);

      final fields = find.descendant(
          of: find.byType(AuthModal), matching: find.byType(TextField));
      await tester.enterText(fields.at(0), email);
      await tester.enterText(fields.at(1), 'f44a-password-1');
      FocusManager.instance.primaryFocus?.unfocus();
      await pumpFor(tester, total: const Duration(seconds: 1));
      // 7:00am, not the default, so the read-back proves the CHOICE travelled.
      await tester.tap(find.text('6:30am').last);
      await pumpFor(tester, total: const Duration(seconds: 1));
      await tester.tap(find.text('7:00am').last);
      await pumpFor(tester, total: const Duration(seconds: 1));
      final create = find.text('Create my library');
      await tester.ensureVisible(create);
      await tester.tap(create);
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 250));
        if (FirebaseAuth.instance.currentUser != null &&
            find.byType(AuthModal).evaluate().isEmpty) {
          break;
        }
      }
      expect(FirebaseAuth.instance.currentUser?.email, email);
      // Two writes land here, not one: the replay ({enabled, deliveryTime,
      // timezone, emailAddress}) and sign-up's own recipient seed
      // ({emailAddress}, AuthService._seedRecipient), in either order. The
      // poll waits for the END state — breaking on `enabled` alone read the
      // document between the two and saw no address (2026-10-07: the
      // emulator then held the right one).
      NewsletterSettings? s;
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 250));
        final read = await FirestoreService.instance.getNewsletterSettings();
        s = read;
        if (read.enabled && read.emailAddress.isNotEmpty) break;
      }
      expect(s?.enabled, isTrue, reason: 'the opt-in was never replayed');
      expect(s?.deliveryTime, '07:00');
      expect(s?.emailAddress, email);
    } finally {
      final u = FirebaseAuth.instance.currentUser;
      if (u != null && u.email == email) await u.delete();
      await FirebaseAuth.instance.signOut();
      await FirebaseAuth.instance.signInWithEmailAndPassword(
          email: seedEmail, password: seedPassword);
    }
  });

  testWidgets('the library home composes from the kit and really scrolls', (
    tester,
  ) async {
    // `/` is Home (screens/library.md §Composition, direction D since F-141).
    // Composition is what no other gate here looks at: tokens, data and
    // behaviour were all green while this screen was a different design
    // (ADR-041), so the assertions below are about PARTS BEING PRESENT, in the
    // roles the kit gives them. F-141's own run drives its sections.
    await pumpApp(tester);
    // Bounded pumps rather than a settle: Home lists live documents, and a
    // processing one carries a looping indicator.
    for (var i = 0; i < 16; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }

    // The D frame: the masthead (folio, the greeting with its accent clause,
    // the double rule) — never the pre-D chapter opening.
    expect(find.byType(KitDPage), findsOneWidget);
    expect(find.byType(KitMasthead), findsOneWidget);
    expect(find.byType(ChapterOpening), findsNothing);
    expect(
      find.textContaining(RegExp('Good (morning|afternoon|evening)'),
          findRichText: true),
      findsWidgets,
    );
    // Either the library has volumes — the letter, Recently added and the
    // shelves — or it is empty, and then Your first sources leads with its
    // drop zone. An empty state that is a centred apology is a failed
    // composition, not a state.
    if (find.text('Your first sources').evaluate().isEmpty) {
      expect(find.byType(KitSecPeek), findsOneWidget,
          reason: 'the sheet runs as the running head on a phone');
      final scrollableHome = find.byType(Scrollable);
      for (var i = 0; i < 8 && find.text('Recently added').evaluate().isEmpty; i++) {
        await tester.drag(scrollableHome.first, const Offset(0, -400));
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(find.text('Recently added'), findsOneWidget);
    } else {
      expect(find.byKey(const ValueKey('d-first-dz')), findsOneWidget,
          reason: 'the empty library leads with the drop zone, not a message');
    }

    // Only a REAL gesture proves a pane scrolls — a programmatic offset moves
    // even one the user cannot drag. Four web pages shipped unscrollable for
    // their whole lives that way (4.3.1).
    final scrollable = find.byType(Scrollable);
    expect(scrollable, findsWidgets);
    final before =
        tester.state<ScrollableState>(scrollable.first).position.pixels;
    await tester.drag(scrollable.first, const Offset(0, -400));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    final after = tester.state<ScrollableState>(scrollable.first).position;
    // A page shorter than the viewport cannot scroll and must not be failed
    // for it; what would be a defect is a page with overflow that does not
    // move under a drag.
    if (after.maxScrollExtent > before) {
      expect(
        after.pixels,
        greaterThan(before),
        reason: 'the library body did not move under a real drag',
      );
    }
  });

  testWidgets('the reader renders and the passage mark tracks a REAL drag', (
    tester,
  ) async {
    // A document that is LONG and UNCOUNTED, from the canonical seed (5.95.2).
    // Neither property is incidental:
    //  - the canonical seed's complete documents are 6-47 words, shorter than
    //    the viewport, so nothing scrolls and every fill pins at 1.0 from the
    //    first frame;
    //  - a COUNTED passage renders full regardless of scroll (by design), so a
    //    counted fixture can never show the bar rising either.
    const docId = 'device-run-long-doc';
    // The catch is the whole point: rules L65 reads `resource.data.user_id`,
    // and `resource` is NULL for a document that does not exist, so a missing
    // fixture comes back as permission-denied rather than as an absent
    // document — a suite booted from an older export than the seed's.
    DocumentSnapshot<Map<String, dynamic>>? doc;
    try {
      doc = await FirebaseFirestore.instance
          .collection('documents')
          .doc(docId)
          .get();
    } on FirebaseException catch (e) {
      if (e.code != 'permission-denied') rethrow;
    }
    expect(
      doc?.exists ?? false,
      isTrue,
      reason:
          'boot the suite from NoteLetter-contracts/emulator-seed (5.95.2 '
          'or later) — a denied read here means the document is absent, not '
          'that the rules changed',
    );
    final chunks = await FirebaseFirestore.instance
        .collection('chunks')
        .where('user_id', isEqualTo: FirebaseAuth.instance.currentUser!.uid)
        .where('document_id', isEqualTo: docId)
        .get();
    expect(chunks.docs, isNotEmpty);
    // Uncounted at the start of EVERY run: the run's own dwell counts them,
    // and tool/seed_long_doc.py — which rewrote the fixture on each boot — is
    // retired (F-209). Put back through the emulator's owner REST, as the
    // seed has them; no client writes a counter down (INV-03/04).
    const port =
        String.fromEnvironment('EMULATOR_FIRESTORE_PORT', defaultValue: '8080');
    final rest = Dio(BaseOptions(
      baseUrl: 'http://${ApiService.emulatorHost}:$port/v1/projects/'
          'noteletter-7a111/databases/(default)/documents',
      headers: {'Authorization': 'Bearer owner'},
      validateStatus: (_) => true,
    ));
    for (final c in chunks.docs) {
      if ((c.data()['view_count'] ?? 0) == 0) continue;
      final r = await rest.patch('/chunks/${c.id}',
          queryParameters: {
            'updateMask.fieldPaths': ['view_count', 'last_viewed_at'],
          },
          data: {
            'fields': {
              'view_count': {'integerValue': '0'},
              'last_viewed_at': {'nullValue': null},
            },
          },
          options: Options(listFormat: ListFormat.multiCompatible));
      expect(r.statusCode, 200, reason: 'uncount ${c.id}: ${r.data}');
    }

    final router = await pumpApp(tester);
    router.go('/reader/$docId');
    await _readerLoaded(tester);

    // Direction D (screens/reader.md §Composition): the D frame — a crumb
    // whose back control names the screen it was opened from, the masthead,
    // and the sheet's catalogue card (the running head on a phone). Asserted
    // on the REAL renderer because composition is what no contract test sees.
    expect(find.byType(KitDBackControl), findsOneWidget);
    expect(find.byType(KitMasthead), findsOneWidget);
    // The catalogue card must reflect the read it just logged: `doc_opened`
    // is written AFTER the document is fetched, so a client that renders the
    // snapshot unmodified shows "Views 0" all session (reader.md §Data).
    final ledger = tester.widget<KitFigures>(
        find.byType(KitFigures, skipOffstage: false));
    final views = ledger.ledger!.firstWhere((r) => r.term == 'Views');
    expect(int.parse(views.value), greaterThan(0),
        reason: 'Views must fold in what the doc_opened write committed');
    expect(ledger.ledger!.any((r) => r.term == 'Passages read'), isTrue,
        reason: 'coverage is rendered here and only here');

    // To the manuscript by a Contents jump (the running head on a phone).
    await _readerJump(tester, 'Manuscript');
    expect(find.byType(PassageMark), findsWidgets,
        reason: 'the manuscript must render the extent mark at rest');

    // The mark's fill is the heightFactor of the FractionallySizedBox inside
    // it — read from the live tree rather than from any test-only hook.
    List<double> fills() => tester
        .widgetList<FractionallySizedBox>(
          find.descendant(
            of: find.byType(PassageMark),
            matching: find.byType(FractionallySizedBox),
          ),
        )
        .map((w) => w.heightFactor ?? 0)
        .toList();

    final before = fills();
    expect(before, isNotEmpty);

    // A REAL gesture: `drag` synthesises a finger's pointer stream, so the
    // scroll position actually moves — unlike a programmatic jumpTo, which
    // moves even an unscrollable pane and would prove nothing.
    var prev = before;
    var everRose = false;
    for (var i = 0; i < 5; i++) {
      await tester.drag(_readerScrollable, const Offset(0, -320));
      await pumpFor(tester, total: const Duration(seconds: 1));
      final now = fills();
      // HIGH-WATER MARK: it may rise or hold, never retreat.
      for (var j = 0; j < now.length && j < prev.length; j++) {
        expect(now[j], greaterThanOrEqualTo(prev[j] - 0.001),
            reason: 'passage $j fill retreated: ${prev[j]} -> ${now[j]}');
        if (now[j] > prev[j] + 0.001) everRose = true;
      }
      prev = now;
    }
    expect(everRose, isTrue,
        reason: 'no passage fill rose across five real drags — the mark is '
            'not tracking scroll at all');

    // Scroll back UP: re-reading is still reading, so the mark must hold.
    final atBottom = fills();
    for (var i = 0; i < 5; i++) {
      await tester.drag(_readerScrollable, const Offset(0, 320));
      await pumpFor(tester, total: const Duration(seconds: 1));
    }
    final backAtTop = fills();
    for (var j = 0; j < backAtTop.length && j < atBottom.length; j++) {
      expect(backAtTop[j], greaterThanOrEqualTo(atBottom[j] - 0.001),
          reason: 'passage $j retreated on scrolling back up');
    }
  });

  // F-10's device obligation: every section BUILDS on a device. A panel that
  // throws on first build is indistinguishable from one nobody looked at.
  testWidgets('the reader opens every panel', (tester) async {
    final router = await pumpApp(tester);
    router.go('/reader/seed-doc-pdf-complete');
    await _readerLoaded(tester);

    // The labels exactly as `readerSections` spells them — 'Speed read', not
    // 'SpeedRead'. Each is a Contents jump (kit §29), which MOUNTS the
    // section on its way (screens/reader.md §Continuous scroll).
    for (final label in const [
      'Manuscript',
      'Echoes',
      'Speed read',
      'Listen',
      'Original',
      'History',
      'Summary',
    ]) {
      debugPrint('PANEL: jumping to $label');
      await _readerJump(tester, label);
      debugPrint('PANEL: $label built');
      expect(tester.takeException(), isNull,
          reason: 'the $label section threw while building');
      expect(find.byType(ErrorWidget), findsNothing,
          reason: 'the $label section built an ErrorWidget');
      expect(_readerSections(tester).current,
          label == 'Speed read' ? 'speedread' : label.toLowerCase(),
          reason: 'Contents marked a section the jump did not land on');
    }
  });

  // ── ADR-100 / ADR-051 ──────────────────────────────────────────────────────
  // The reader is one document on one scroll. Sections below the manuscript
  // MOUNT ON APPROACH (direction D, web `useSectionRail`) — never on a click —
  // so scrolling alone reaches every one; and the acceptance test is the DEEP
  // LINK: `?p=` scrolls into the manuscript, which is mounted on open.
  testWidgets("the reader scrolls from Summary to History without a tap, and "
      "the rail's current jump follows the scroll", (tester) async {
    const docId = 'device-run-long-doc';
    final router = await pumpApp(tester);
    router.go('/reader/$docId');
    await _readerLoaded(tester);

    String? current() => _readerSections(tester).current;
    // The two anchors' hosts are mounted on open, unconditionally.
    for (final panel in [SummaryPanel, ManuscriptPanel]) {
      expect(find.byType(panel, skipOffstage: false), findsOneWidget,
          reason: '$panel is not mounted on open');
    }
    expect(current(), 'summary',
        reason: 'the reader opens at the top of the document');

    // A REAL gesture, repeatedly: the long document is several viewports
    // tall. Contents REPORTS, and each section mounts as it nears.
    final seen = <String?>{current()};
    for (var i = 0; i < 80 && current() != 'history'; i++) {
      await tester.drag(_readerScrollable, const Offset(0, -520),
          warnIfMissed: false);
      await pumpFor(tester, total: const Duration(milliseconds: 750));
      seen.add(current());
    }
    final pos = tester.state<ScrollableState>(_readerScrollable).position;
    debugPrint('DEVICE-RUN reader scroll: reported ${seen.toList()} '
        'offset=${pos.pixels.round()}/${pos.maxScrollExtent.round()}');
    expect(current(), 'history',
        reason: 'scrolling did not reach the last section — either a section '
            'never mounted or Contents is not reporting position');
    expect(seen.length, greaterThan(2), reason: 'reported only $seen');
    for (final panel in [
      EchoesPanel, SpeedReadPanel, ListenPanel, HistoryPanel,
    ]) {
      expect(find.byType(panel, skipOffstage: false), findsOneWidget,
          reason: '$panel never mounted on the way down');
    }

    // A JUMP arrives, and Contents reports where it arrived: the section's
    // head 24 under the top of the page's scroller (kit §29).
    await _readerJump(tester, 'Listen');
    final top = tester.getTopLeft(_readerScrollable).dy;
    final head = tester
        .getTopLeft(find.byKey(_readerSections(tester).keyOf('listen')))
        .dy;
    debugPrint('DEVICE-RUN reader jump: current=${current()} '
        'head=${head.round()} top=${top.round()}');
    expect(current(), 'listen',
        reason: 'Contents marked a section the jump did not land on');
    expect(head - top, closeTo(24, 3),
        reason: 'the jump did not land the section 24 under the top');

    // Cold open on a passage link — no tap anywhere.
    final chunks = await FirebaseFirestore.instance
        .collection('chunks')
        .where('user_id', isEqualTo: FirebaseAuth.instance.currentUser!.uid)
        .where('document_id', isEqualTo: docId)
        .get();
    expect(chunks.docs.length, greaterThan(3),
        reason: 'the seed\'s device-run-long-doc is short — a short '
            'document cannot show a scroll that had to happen');
    final target = chunks.docs.last.id;
    router.go('/reader/$docId?p=$target');
    await _readerLoaded(tester);
    await pumpFor(tester, total: const Duration(seconds: 4));
    // The OFFSET is the assertion: a fresh route's scroller starts at 0, so
    // any offset is the anchor's doing.
    final after = tester.state<ScrollableState>(_readerScrollable).position;
    debugPrint('DEVICE-RUN reader deep link: current=${current()} '
        'offset=${after.pixels.round()}');
    expect(after.pixels, greaterThan(100),
        reason: 'a `?p=` cold open left the reader at the top of the document '
            '— the passage link has not been honoured (ADR-051)');
  });

  // ── 5.44.0 / ADR-199 (F-147) ───────────────────────────────────────────────
  // The History folds in the source's Activity, read by the doc-scoped query
  // (`user_id ==` + `metadata.doc_id ==`) through the emulator's REAL rules —
  // the seed gives this document two read events and one `doc_indexed`. The
  // emulator enforces no composite index, so the index is proven only in prod.
  testWidgets("the source's History folds in its Activity and the switch "
      'filters it', (tester) async {
    final router = await pumpApp(tester);
    router.go('/reader/seed-doc-article-complete');
    await _readerLoaded(tester);
    await _readerJump(tester, 'History');
    final indexed = find.text('Indexed into your library', skipOffstage: false);
    for (var i = 0; i < 40 && indexed.evaluate().isEmpty; i++) {
      await pumpFor(tester, total: const Duration(milliseconds: 250));
    }
    expect(find.byType(KitFailureBlock, skipOffstage: false), findsNothing,
        reason: 'a half of the History failed against the emulator');
    expect(indexed, findsOneWidget,
        reason: "the source's doc_indexed event is not in its History");
    expect(find.text('ACTIVITY', skipOffstage: false), findsOneWidget);
    final viewed = find.text('Viewed a passage (Passage 1)', skipOffstage: false);
    expect(viewed, findsOneWidget, reason: 'the reading half is missing');
    debugPrint('DEVICE-RUN F-147 History: ${find.byType(HistoryPanel).evaluate().length} panel, '
        'indexed + viewed rows drawn');

    final show = find.byType(KitSlideSwitch<String>, skipOffstage: false);
    Future<void> choose(String label) async {
      await tester.ensureVisible(show);
      await tester.tap(find.descendant(of: show, matching: find.text(label)));
      await pumpFor(tester, total: const Duration(milliseconds: 600));
    }

    await choose('Activity');
    expect(indexed, findsOneWidget);
    expect(viewed, findsNothing, reason: 'Activity still shows reading rows');
    await choose('Reading');
    expect(indexed, findsNothing, reason: 'Reading still shows Activity rows');
    expect(viewed, findsOneWidget);
    await choose('All');
    expect(indexed, findsOneWidget);
    expect(viewed, findsOneWidget);
  });

  testWidgets('the reader opens the source file', (tester) async {
    // §15.1 (ADR-075) and §6.4.2: the Original section reaches
    // `fn_get_raw_document_url` and a URL renders the §15.1 VIEW, not the
    // "no original file is stored" sentence.
    final router = await pumpApp(tester);
    router.go('/reader/seed-doc-pdf-complete');
    await _readerLoaded(tester);
    await _readerJump(tester, 'Original');
    await pumpFor(tester, total: const Duration(seconds: 3));

    expect(tester.takeException(), isNull);
    expect(
      find.byType(KitSourceFileView),
      findsOneWidget,
      reason: 'the Original panel drew no §15.1 view. If the sentence below it '
          'says no file is stored, the object is missing from the Storage '
          'emulator — run tool/seed_recipe_and_sources.py; that is a real '
          'state, and not this one',
    );
    // F-124: the PDF is DRAWN — its pages rendered by the platform (PDFKit
    // here) from the bytes the signed URL serves.
    final page1 = find.byKey(const ValueKey('kit-pdf-page-1'));
    for (var i = 0; i < 40; i++) {
      final drawn = find.descendant(of: page1, matching: find.byType(Image));
      if (drawn.evaluate().isNotEmpty) break;
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(find.textContaining('can’t be displayed here'), findsNothing,
        reason: 'the PDF fell back to rule 1 — the platform could not open it');
    expect(page1, findsOneWidget, reason: 'no first page on the stage');
    expect(find.descendant(of: page1, matching: find.byType(Image)),
        findsOneWidget,
        reason: 'the first page was never rendered');
    expect(findKitIcon(Icons.download_outlined), findsOneWidget);
    expect(findKitIcon(Icons.open_in_new), findsWidgets);
    expect(find.byTooltip('Share original'), findsOneWidget);
  });

  testWidgets("the reader sets a source's priority", (tester) async {
    // reader.md §Source priority (4.118.0, ADR-155). The WRITE: a real
    // fn_update_document through the shim, the stamp it leaves, and the reset
    // Default sends — leaving the seed as it found it (no stamp, 0.5). In
    // direction D the row is in Source details, the page's settings panel.
    const docId = 'seed-doc-pdf-complete';
    final ref = FirebaseFirestore.instance.collection('documents').doc(docId);
    final router = await pumpApp(tester);
    router.go('/reader/$docId');
    await _readerLoaded(tester);
    await _openSourceDetails(tester);

    final label = find.text('PRIORITY');
    expect(label, findsOneWidget,
        reason: 'Source details draws no Priority row under its Shelves row');
    final track = find.descendant(
        of: find.byType(SourcePriorityRow),
        matching: find.byType(KitSlideSwitch<String>));
    String lit() {
      final sw = tester.widget<KitSlideSwitch<String>>(track);
      return sw.options.firstWhere((o) => o.value == sw.value).label;
    }

    expect(lit(), 'Default', reason: 'the seed carries no stamp');
    expect((await ref.get()).data()?['source_priority_set_at'], isNull);

    await tester.tap(find.descendant(of: track, matching: find.text('High')));
    for (var i = 0; i < 40 && lit() != 'High'; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(lit(), 'High', reason: 'the write was not accepted, or never moved');
    expect(find.text('0.80'), findsOneWidget);
    final high = (await ref.get()).data()!;
    expect(high['source_priority'], 0.8);
    expect(high['source_priority_set_at'], isNotNull,
        reason: 'a number the reader sends is stamped (ADR-155)');

    await tester.tap(find.descendant(of: track, matching: find.text('Default')));
    for (var i = 0; i < 40 && lit() != 'Default'; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(lit(), 'Default');
    expect(find.text('0.50'), findsOneWidget);
    final reset = (await ref.get()).data()!;
    expect(reset['source_priority'], 0.5);
    expect(reset.containsKey('source_priority_set_at'), isFalse,
        reason: 'Default (null) deletes the stamp');
    expect(tester.takeException(), isNull);
  });

  // F-142 (direction D, screens/reader.md §Composition): the source page on
  // a phone — the seven sections under their §31 heads, the running head that
  // says where the reader is with its reading-progress rule, and Source
  // details dropping from the app header.
  testWidgets(
      "the seven sections, the running head '§ II · Manuscript · 2 of 7' and its "
      "progress rule, Source details in the panel", (tester) async {
    KitPageTools.instance.reset();
    final router = await pumpApp(tester);
    router.go('/reader/seed-doc-pdf-complete');
    await _readerLoaded(tester);

    // ── the masthead: crumb (back, then the folio under it), title ──
    final back = find.byType(KitDBackControl);
    expect(back, findsOneWidget, reason: 'the crumb draws the way back');
    final folio = find.textContaining(RegExp(r'^FINANCE · DOCUMENT · ADDED '));
    expect(folio, findsOneWidget, reason: 'the folio is {shelf} · {kind} · Added');
    expect(tester.getTopLeft(folio).dy,
        greaterThan(tester.getTopLeft(back).dy + 10),
        reason: 'on a phone the folio stands UNDER the back control');
    expect(find.text('Quarterly Tax Summary'), findsWidgets);
    // The page's one action at the tab bar's centre, by its short label.
    expect(
        find.descendant(
            of: find.byType(KitTabBar), matching: find.text('To letter')),
        findsOneWidget,
        reason: "the tab bar's centre is the page's action, *To letter*");

    // ── the running head: § I · Summary · 1 of 7 ──
    final peek = find.byKey(const ValueKey('d-peek'));
    expect(peek, findsOneWidget, reason: 'a phone runs the sheet as a head');
    String line() => [
          for (final w in tester.widgetList<Text>(find.descendant(
              of: peek, matching: find.byType(Text))))
            w.data ?? w.textSpan?.toPlainText() ?? '',
        ].join(' · ');
    debugPrint('DEVICE-RUN F-142 running head at rest: "${line()}"');
    expect(line(), contains('§ I'));
    expect(line(), contains('Summary'));
    expect(line(), contains('1 of 7'));
    double progress() => tester
        .widget<FractionallySizedBox>(find.byKey(const ValueKey('rx-progress')))
        .widthFactor!;
    expect(progress(), closeTo(0, 0.01), reason: 'nothing read at the top');

    // Dropped, Contents lists the seven sections in their normative order.
    await tester.tap(peek);
    await pumpFor(tester, total: const Duration(milliseconds: 750));
    final rows = [
      for (final s in const [
        'Summary', 'Manuscript', 'Echoes', 'Speed read', 'Listen', 'Original',
        'History',
      ])
        find.descendant(of: find.byType(KitContents), matching: find.text(s)),
    ];
    for (final r in rows) {
      expect(r, findsOneWidget, reason: 'Contents lacks a row: $r');
    }
    for (var i = 1; i < rows.length; i++) {
      expect(tester.getTopLeft(rows[i]).dy,
          greaterThan(tester.getTopLeft(rows[i - 1]).dy),
          reason: 'Contents is out of the normative order');
    }
    // The identity block is the sheet's on a desk; the running head drops it.
    expect(find.byKey(const ValueKey('rx-identity')), findsNothing);
    // Re-process is offered (the seed PDF has a stored original), Delete last.
    final also = tester
        .widgetList<KitAlsoButton>(find.byType(KitAlsoButton))
        .map((b) => b.label)
        .toList();
    debugPrint('DEVICE-RUN F-142 Also: $also');
    expect(also, contains('Re-process'));
    expect(also.last, 'Delete', reason: 'Delete is the last of Also');

    // A Contents row folds the head and lands Manuscript under it.
    await tester.tap(rows[1]);
    await pumpFor(tester, total: const Duration(seconds: 2));
    // Folded, the body stays mounted but inert: nothing in it takes a tap.
    expect(rows[1].hitTestable(), findsNothing,
        reason: 'choosing a row folds the head');
    debugPrint('DEVICE-RUN F-142 running head after the jump: "${line()}" '
        'progress=${progress().toStringAsFixed(3)}');
    expect(line(), contains('§ II'));
    expect(line(), contains('Manuscript'));
    expect(line(), contains('2 of 7'));
    expect(progress(), greaterThan(0),
        reason: 'the progress rule did not fill as the page scrolled');
    final p1 = progress();

    // ── the seven sections: a real scroll mounts and reaches each ──
    for (var i = 0; i < 40 && _readerSections(tester).current != 'history';
        i++) {
      await tester.drag(_readerScrollable, const Offset(0, -520),
          warnIfMissed: false);
      await pumpFor(tester, total: const Duration(milliseconds: 600));
    }
    for (final t in const [
      'Summary', 'Manuscript', 'Echoes', 'Speed read', 'Listen', 'Original',
      'History',
    ]) {
      expect(
          find.descendant(
              of: find.byType(KitSecHead, skipOffstage: false),
              matching: find.text(t, skipOffstage: false)),
          findsOneWidget,
          reason: 'no §31 head for $t');
    }
    for (final panel in [
      SummaryPanel, ManuscriptPanel, EchoesPanel, SpeedReadPanel, ListenPanel,
      HistoryPanel,
    ]) {
      expect(find.byType(panel, skipOffstage: false), findsOneWidget,
          reason: '$panel never mounted');
    }
    expect(tester.takeException(), isNull);
    expect(line(), contains('7 of 7'));
    expect(progress(), greaterThan(p1), reason: 'the rule did not keep filling');
    // On to the scroll's end (the footer): the rule is then whole.
    final pos = tester.state<ScrollableState>(_readerScrollable).position;
    for (var i = 0; i < 20 && pos.pixels < pos.maxScrollExtent - 1; i++) {
      await tester.drag(_readerScrollable, const Offset(0, -520),
          warnIfMissed: false);
      await pumpFor(tester, total: const Duration(milliseconds: 600));
    }
    debugPrint('DEVICE-RUN F-142 at the end: "${line()}" '
        'progress=${progress().toStringAsFixed(3)} '
        'offset=${pos.pixels.round()}/${pos.maxScrollExtent.round()}');
    expect(progress(), closeTo(1, 0.02), reason: 'the end is the whole rule');

    // ── Source details: the header's gear drops the page's panel ──
    await _openSourceDetails(tester);
    final headerBottom = tester.getBottomLeft(find.byType(KitAppHeader)).dy;
    expect(tester.getTopLeft(find.byKey(const ValueKey('d-panel'))).dy,
        closeTo(headerBottom, 1),
        reason: 'the panel drops from the app header');
    for (final t in const ['FILING', 'SHELVES', 'PRIORITY', 'SUMMARY STYLE']) {
      expect(find.text(t), findsOneWidget, reason: 'Source details lacks $t');
    }
    // The shelves as §35 tags: no chip, the shelf's name underlined.
    expect(find.descendant(
            of: find.byType(KitShelfChipEditor),
            matching: find.byType(KitShelfTag)),
        findsOneWidget,
        reason: 'Filing draws the document shelf as a §35 tag');
    // On a phone the panel runs to the page's foot, so it closes by its own
    // Close (Escape and the scrim are the other two, kit §28).
    await tester.tap(find.byKey(const ValueKey('d-panel-close')));
    await pumpFor(tester, total: const Duration(milliseconds: 600));
    expect(find.byKey(const ValueKey('d-panel')), findsNothing,
        reason: 'Close closes the panel');
    expect(tester.takeException(), isNull);
  });

  // F-132 (folded into F-142): moving a passage boundary on a phone
  // (screens/reader.md §Moving a passage boundary). The grip takes the
  // gesture, the drop line follows the finger to the nearest offered cut, the
  // page scrolls by itself at the scroller's edge, a release re-cuts both
  // passages locally (nothing written until Save — this Discards), and Up /
  // Down on the focused grip move one offered cut with focus kept.
  testWidgets(
      "drag a passage's grip on the phone: the line follows, the page scrolls "
      "at the edge, the release re-cuts; Up/Down on a hardware keyboard",
      (tester) async {
    final router = await pumpApp(tester);
    router.go('/reader/seed-doc-pdf-complete');
    await _readerLoaded(tester);
    await _readerJump(tester, 'Manuscript');
    await tester.tap(find.text('Edit text'));
    await pumpFor(tester, total: const Duration(seconds: 1));

    final grip = find.byKey(const ValueKey('ms-grip-2'));
    expect(grip, findsOneWidget, reason: 'no grip on passage 2');
    expect(find.byKey(const ValueKey('ms-grip-1')), findsNothing,
        reason: "the first passage's start is the document's start");
    expect(
        find.descendant(
            of: grip,
            matching: find.byWidgetPredicate((w) =>
                w is Semantics &&
                w.properties.label == 'Move where passage 2 begins')),
        findsOneWidget,
        reason: 'the grip is named for the passage it moves');
    final picture = find.descendant(
        of: find.byType(ManuscriptPanel), matching: find.byType(Image));
    expect(picture, findsWidgets, reason: "passage 1's picture is not drawn");
    await Scrollable.ensureVisible(tester.element(picture.first),
        alignment: 0.3, duration: Duration.zero);
    await pumpFor(tester, total: const Duration(milliseconds: 600));

    // ── the line follows, and the release re-cuts ──
    final unsaved = find.text('unsaved edits', skipOffstage: false);
    Future<void> discard() async {
      final d = find.text('Discard', skipOffstage: false);
      await tester.ensureVisible(d);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(d);
      await pumpFor(tester, total: const Duration(milliseconds: 800));
      expect(unsaved, findsNothing, reason: 'Discard left the edit');
    }

    // Discard also leaves editing: back in, for the next part.
    Future<void> editAgain() async {
      final e = find.text('Edit text', skipOffstage: false);
      await tester.ensureVisible(e);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(e);
      await pumpFor(tester, total: const Duration(seconds: 1));
    }

    final from = tester.getCenter(grip);
    final g = await tester.startGesture(from);
    await g.moveBy(const Offset(0, -24));
    await tester.pump(const Duration(milliseconds: 100));
    final line = find.byKey(const ValueKey('ms-dropline'));
    expect(line, findsOneWidget, reason: 'no drop line while dragging');
    final y0 = tester.getTopLeft(line).dy;
    final to = Offset(from.dx, tester.getTopLeft(picture.first).dy + 6);
    for (var i = 1; i <= 8; i++) {
      await g.moveTo(Offset.lerp(from, to, i / 8)!);
      await tester.pump(const Duration(milliseconds: 60));
    }
    await tester.pump(const Duration(milliseconds: 200));
    final y1 = tester.getTopLeft(line).dy;
    debugPrint('DEVICE-RUN F-132 drop line ${y0.round()} -> ${y1.round()} '
        '(picture top ${tester.getTopLeft(picture.first).dy.round()})');
    expect(y1, lessThan(y0 - 20), reason: 'the line did not follow the finger');
    expect(find.text('PASSAGE BEGINS HERE'), findsOneWidget);
    await g.up();
    await pumpFor(tester, total: const Duration(milliseconds: 800));
    expect(line, findsNothing, reason: 'the line outlived the release');
    expect(unsaved, findsOneWidget, reason: 'the release re-cut nothing');
    expect(tester.getTopLeft(picture.first).dy,
        greaterThan(tester.getTopLeft(grip).dy),
        reason: 'passage 2 does not begin at the picture');
    await discard();
    await editAgain();

    // ── the page scrolls at the edge; Escape then changes nothing ──
    await Scrollable.ensureVisible(
        tester.element(find.byKey(const ValueKey('ms-grip-2'), skipOffstage: false)),
        alignment: 0.6, duration: Duration.zero);
    await pumpFor(tester, total: const Duration(milliseconds: 600));
    final pos = tester.state<ScrollableState>(_readerScrollable).position;
    final before = pos.pixels;
    final top = tester.getTopLeft(_readerScrollable).dy;
    final from2 = tester.getCenter(grip);
    final g2 = await tester.startGesture(from2);
    await g2.moveBy(const Offset(0, -24));
    await tester.pump(const Duration(milliseconds: 100));
    await g2.moveTo(Offset(from2.dx, top + 20));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    debugPrint('DEVICE-RUN F-132 edge scroll ${before.round()} -> '
        '${pos.pixels.round()}');
    expect(pos.pixels, lessThan(before - 20),
        reason: 'the page did not scroll by itself at the top edge');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump(const Duration(milliseconds: 100));
    await g2.up();
    await pumpFor(tester, total: const Duration(milliseconds: 600));
    expect(line, findsNothing);
    expect(unsaved, findsNothing, reason: 'Escape re-cut the passages');

    // ── Up / Down on the focused grip ──
    await Scrollable.ensureVisible(
        tester.element(find.byKey(const ValueKey('ms-grip-2'), skipOffstage: false)),
        alignment: 0.5, duration: Duration.zero);
    await tester.pump(const Duration(milliseconds: 300));
    final node = tester
        .widget<Focus>(find
            .descendant(of: grip, matching: find.byType(Focus))
            .first)
        .focusNode!;
    node.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await pumpFor(tester, total: const Duration(milliseconds: 600));
    expect(unsaved, findsOneWidget, reason: 'Up moved no boundary');
    expect(node.hasFocus, isTrue, reason: 'focus left the grip');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await pumpFor(tester, total: const Duration(milliseconds: 600));
    expect(node.hasFocus, isTrue, reason: 'focus left the grip on Down');
    debugPrint('DEVICE-RUN F-132 Up re-cut, focus kept through Up and Down');
    await discard();
    expect(tester.takeException(), isNull);
  });

  testWidgets('sources composes from the kit, in the contract order', (
    tester,
  ) async {
    // Sources is the rail's *Library* (`/sources`; screens/sources.md
    // §Composition, direction D since F-141). Same reasoning as the library
    // test: PARTS BEING PRESENT in the roles the kit gives them, in order.
    final router = await pumpApp(tester);
    router.go('/sources');
    // Fixed pumps, not `pumpAndSettle`: this screen holds live subscriptions
    // (documents, cloud jobs, folders) and a settle waits for a quiet frame
    // that a screen with a spinner in it never has.
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 200));
      if (find.text('Correspondence').evaluate().isNotEmpty) break;
    }
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    // The D frame: the masthead with its folio, The Library, the running head.
    expect(find.byType(KitDPage), findsOneWidget);
    expect(find.byType(ChapterOpening), findsNothing);
    expect(find.text('The Library'), findsOneWidget);
    expect(find.textContaining(RegExp('VOLUMES?'), findRichText: true),
        findsWidgets,
        reason: 'the folio carries the volumes');

    // The column, in order: Correspondence, then Being catalogued while the
    // pipeline holds something (the seed's), then the catalogue.
    Future<double> yOf(String text) async {
      final f = find.text(text);
      final scrollable = find.byType(Scrollable).first;
      for (var i = 0; i < 12 && f.evaluate().isEmpty; i++) {
        await tester.drag(scrollable, const Offset(0, -400));
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(f, findsWidgets, reason: 'no "$text"');
      await tester.ensureVisible(f.first);
      await tester.pump(const Duration(milliseconds: 300));
      final y = tester.getTopLeft(f.first).dy;
      final pos = tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position
          .pixels;
      return y + pos;
    }

    final corr = await yOf('Correspondence');
    final being = await yOf('Being catalogued');
    final cat = await yOf('The catalogue');
    expect(corr < being && being < cat, isTrue,
        reason: 'Correspondence, Being catalogued, the catalogue — in order');

    // Every processing row offers the SOURCE — failed, queued or uploading —
    // because `error_message` is a claim about a source and nothing else on
    // this screen shows the source. The seed carries a failed docx (`file`)
    // and a queued article (`link`), so both §6.4.2 branches are on screen.
    await yOf('Being catalogued');
    final procRows = find.byType(ProcessingRow).evaluate().length;
    debugPrint('DEVICE-RUN sources: $procRows processing row(s), '
        'viewFile=${find.text('View file').evaluate().length}, '
        'openLink=${find.text('Open the link').evaluate().length}, '
        'retry=${find.text('Retry').evaluate().length}, '
        'indexAnyway=${find.text('Index it anyway').evaluate().length}');
    expect(procRows, greaterThan(0));
    expect(
      find.text('View file').evaluate().isNotEmpty ||
          find.text('Open the link').evaluate().isNotEmpty ||
          find.text('View images').evaluate().isNotEmpty,
      isTrue,
      reason: 'no processing row offers its source (§6.4.2)',
    );
    // **Retry is never on a skipped row** and the two branches are disjoint:
    // one primary per row, never two.
    expect(
      find.text('Retry').evaluate().length +
          find.text('Index it anyway').evaluate().length,
      lessThanOrEqualTo(procRows),
      reason: 'one primary per row, never two',
    );

    // The catalogue is the register in List — never a table.
    await LocalFlags.setSourceView('list');
    await yOf('The catalogue');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(KitLibRegister), findsOneWidget);
    expect(find.byType(DataTable), findsNothing,
        reason: 'the volume list is the register; there is no table pattern');
  });

  testWidgets(
      'a folder row in the import picker expands and reports its contents', (
    tester,
  ) async {
    // screens/sources.md §Folder contents (4.59.0, ADR-096; QUEUE F-23). The
    // seed carries a connected Google Drive and the shim's provider fake lists
    // folders, so this is the real picker, the real endpoint and the real
    // scan — never scanned on open, only on the disclosure.
    final router = await pumpApp(tester);
    router.go('/sources');
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 200));
      if (find.text('Browse files…').evaluate().isNotEmpty) break;
    }
    await tester.ensureVisible(find.text('Browse files…').first);
    await tester.tap(find.text('Browse files…').first);
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 200));
      if (find.byType(FolderContents).evaluate().isNotEmpty) break;
    }
    expect(find.byType(FolderContents), findsWidgets,
        reason: 'the picker listed no folder row to disclose');
    // Nothing was scanned by listing the rows.
    expect(find.textContaining(RegExp(r'^scanned \d')), findsNothing);

    final open = find.text('What’s in here?').first;
    await tester.ensureVisible(open);
    await tester.tap(open);
    for (var i = 0; i < 50; i++) {
      await tester.pump(const Duration(milliseconds: 200));
      if (find.textContaining(RegExp(r'^scanned \d')).evaluate().isNotEmpty ||
          find.byType(KitFailureInline).evaluate().isNotEmpty) {
        break;
      }
    }
    expect(find.byType(KitFailureInline), findsNothing,
        reason: 'the scan was refused — the answer is a hole, not contents');
    expect(find.textContaining(RegExp(r'^scanned \d')), findsOneWidget,
        reason: 'the row did not report what it scanned');
  });

  testWidgets('activity composes from the kit and is the MERGED feed', (
    tester,
  ) async {
    // Activity is screen 4/11 of the kit rebuild. Two things are under test and
    // only one of them is composition: this screen previously rendered the
    // DOCUMENTS half of the merge as a card grid, so an event with no document
    // behind it — a letter sent, a service connected, an organization move —
    // could not appear on the activity screen at all, while `subscribeActivity`
    // merged it correctly the whole time and every gate stayed green.
    //
    // First-run is NOT this test's subject, and it is a device-local flag: a
    // simulator that still carries `nl-onboarded: false` from an interrupted
    // run puts the wizard in front of the whole authenticated surface, and
    // every assertion below then fails describing a shell that is simply not
    // on screen. The wizard test sets the same flag the other way for the same
    // reason — its subject IS first-run.
    await LocalFlags.setOnboarded(true);
    final router = await pumpApp(tester);

    // ---- The rail, before the feed is opened (2.5.0, §Toasts and unread) ----
    //
    // On a phone the drawer IS the navigation, and it used to be a SECOND one:
    // its own labels, its own routes, no library card, no identity footer — and
    // it would have had no badge either, on the one viewport where the badge is
    // the only thing that says the feed has moved. It renders `RailContent`
    // now, so this asserts the rail through the drawer deliberately.
    // The Scaffold's own drawer button. By its ICON, not its tooltip: the
    // tooltip is a localization and this suite would then be asserting
    // MaterialLocalizations rather than the shell.
    // Wait for the SHELL, not a fixed number of frames. `OnboardingGate` wraps
    // the whole authenticated surface and decides on the first documents
    // snapshot, so for the first moments of a run there is no `AppLayout` in
    // the tree at all — no Scaffold, no app bar, no drawer button. A fixed
    // pump here read as "the compact shell has no navigation".
    for (var i = 0; i < 60; i++) {
      if (findKitIcon(Icons.menu).evaluate().isNotEmpty) break;
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(findKitIcon(Icons.menu), findsOneWidget,
        reason: 'no drawer button — the compact shell has no navigation at all');
    await tester.tap(findKitIcon(Icons.menu));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.byType(KitChromeRail), findsOneWidget,
        reason: 'the drawer is not the kit rail — the second nav is back');
    expect(find.byType(KitRailCard), findsOneWidget,
        reason: '§1.2s library card is missing from the compact rail');
    // Direction D: the pinned identity is the Reader's card (kit §1.2), and
    // its stub carries the unread count the old Activity row did.
    expect(find.byType(KitReaderCard), findsOneWidget,
        reason: '§1.2 requires the Reader\'s card in the pinned bottom region');
    expect(find.text('Daily Digest'), findsNothing,
        reason: 'a nav vocabulary that is in no spec and no reference');

    // The badge agrees with the RULE over the live feed and the live mark —
    // asserted as agreement rather than as a fixed number, because the mark is
    // client-local and a simulator carries the previous run's. Both branches
    // are real: an untouched device shows the seed's events as unread, a
    // second run shows none, and the badge must be right either way.
    final ctx = tester.element(find.byType(KitChromeRail));
    final activityState = Provider.of<ActivityNotifier>(ctx, listen: false);
    // The rail opens the feed subscription itself; give it its first snapshot
    // before asking what it counts, or the agreement below is 0 == 0.
    for (var i = 0; i < 40; i++) {
      if (activityState.items.isNotEmpty) break;
      await tester.pump(const Duration(milliseconds: 200));
    }
    final expected = activityState.unreadSince(LocalFlags.activityLastSeen.value);
    debugPrint('DEVICE-RUN activity: unread=$expected '
        'lastSeen=${LocalFlags.activityLastSeen.value} '
        'newestEvent=${activityState.newestEventAt}');
    if (expected > 0) {
      expect(find.text(kitBadgeLabel(expected)), findsWidgets,
          reason: 'the rail does not show the unread count it computes');
    }

    Navigator.of(ctx).pop();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    router.go('/activity');
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 200));
      if (find.byType(KitTimeline).evaluate().isNotEmpty ||
          find.text('No activity yet.').evaluate().isNotEmpty) {
        break;
      }
    }
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    // Direction D (F-145, activity.md §Composition): the masthead, its folio
    // the rows the feed read — `Activity · {N} events`.
    expect(find.byType(KitMasthead), findsOneWidget);
    expect(find.textContaining('ACTIVITY\u00a0· '), findsOneWidget);
    expect(find.text('Activity'), findsWidgets);

    final seeded = find.byType(KitTimeline).evaluate().isNotEmpty;
    if (!seeded) {
      // An answered feed with nothing in it says so in one line.
      expect(find.text('No activity yet.'), findsOneWidget);
      return;
    }

    // The sheet's Kind facet carries one row per family, and the empty ones
    // are HELD, not dropped — the set is a vocabulary. SIX: `All · Sources ·
    // Processing · Letters · Study · In the library` (activity.md §Filters),
    // plus `Other` only when a row falls into it.
    final facet = tester.widget<KitFacet>(find.byType(KitFacet));
    expect(facet.items.length, 6);

    // Each day is a small section head (§31) over its rows.
    expect(
      find.textContaining(RegExp(r'^(Today|Yesterday|This week|Earlier)$')),
      findsWidgets,
      reason: 'the feed is bucketed by day, each bucket opened by its head',
    );

    // The timeline, not a grid of cards. The spine and the 32px nodes are what
    // make it a record rather than a dashboard.
    expect(find.byType(KitTimelineRow), findsWidgets);
    expect(
      find.byType(GridView),
      findsNothing,
      reason: 'the feed is the §4.2 timeline; there is no card-grid pattern',
    );

    // Filtering narrows the feed rather than reordering it: pick a family
    // that is not held — in the dropped running head on a phone — and check
    // the row count does not grow.
    final before = find.byType(KitTimelineRow).evaluate().length;
    final pick = facet.items
        .where((i) => i.id != 'all' && !i.disabled)
        .firstOrNull;
    if (pick != null) {
      final head = find.byKey(const ValueKey('d-peek'));
      final docked = head.evaluate().isNotEmpty;
      if (docked) {
        await tester.tap(head);
        await pumpFor(tester, total: const Duration(seconds: 1));
      }
      await tester.tap(find.descendant(
          of: find.byType(KitFacet), matching: find.text(pick.label)));
      // Bounded pumps, never `pumpAndSettle`: a **live** node carries a pulsing
      // ring (§4.2) that loops forever, so a settle here waits for a frame that
      // never comes. It hangs rather than fails, and only when the feed happens
      // to hold a processing document — which is why this test read as green.
      for (var j = 0; j < 8; j++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(
        find.byType(KitTimelineRow).evaluate().length,
        lessThanOrEqualTo(before),
      );
      if (docked) {
        // A kind does not fold the head (web `foldOn: '.rx-nav-b'`); the
        // line does.
        await tester.tap(head);
        await pumpFor(tester, total: const Duration(seconds: 1));
      }
    }

    // ---- and the badge is CLEARED by having looked at the feed ----
    //
    // The mark is what the reader saw, not the clock: the newest event on the
    // screen. Written while the feed is open, so the count the rail shows next
    // is what arrived after this moment — not after some instant that may be
    // ahead of the snapshot.
    final ctx2 = tester.element(find.byType(KitTimeline));
    final act = Provider.of<ActivityNotifier>(ctx2, listen: false);
    if (act.newestEventAt > 0) {
      expect(LocalFlags.activityLastSeen.value, act.newestEventAt,
          reason: 'looking at the feed did not mark it seen');
      expect(act.unreadSince(LocalFlags.activityLastSeen.value), 0);
    }

    // The Scaffold's own drawer button. By its ICON, not its tooltip: the
    // tooltip is a localization and this suite would then be asserting
    // MaterialLocalizations rather than the shell.
    expect(findKitIcon(Icons.menu), findsOneWidget,
        reason: 'no drawer button — the compact shell has no navigation at all');
    await tester.tap(findKitIcon(Icons.menu));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    final rail = find.byType(KitChromeRail);
    expect(rail, findsOneWidget);
    expect(
      find.descendant(of: rail, matching: find.text('9+')),
      findsNothing,
      reason: 'the badge survived the screen that clears it',
    );
    Navigator.of(tester.element(rail)).pop();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  });

  testWidgets('search composes from the kit and opens a reading pane', (
    tester,
  ) async {
    // Search is screen 5/11, in direction D since F-143 (search.md
    // §Composition): the page's own field in the masthead, the Filters sheet
    // (the running head on a phone), and a result that opens IN PLACE among
    // its neighbours — the "reading pane" this test is named for is the
    // opened row now; the split pane retired with web's. None of it is
    // visible to Tier-1, which asserts request construction.
    final router = await pumpApp(tester);
    router.go('/search');
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }

    // Idle: the field stays in the masthead on a phone, and the column offers
    // what to search for rather than a blank page.
    expect(find.byType(KitDPage), findsOneWidget);
    expect(find.byKey(const ValueKey('search-field')), findsOneWidget);
    expect(find.text('Search'), findsWidgets);
    expect(find.text('Try searching for'), findsOneWidget);

    // The Filters sheet carries the kind vocabulary — All sources and every
    // LIVE kind (§6.4.1; nine since 4.13.0's video, which `doc_kind_check`
    // holds both ways). A facet that is short of a kind is a bucket nothing
    // can reach, and it looks exactly like a complete vocabulary.
    final facet = find.byType(KitFacet);
    expect(facet, findsOneWidget);
    final kinds = tester.widget<KitFacet>(facet).items.map((i) => i.label);
    expect(kinds.toList(), [
      'All sources', 'Books & PDFs', 'My notes', 'Web', 'YouTube',
      'Instagram', 'TikTok', 'Audio', 'Video',
    ]);
    // **No counts** (ADR-065 §4): a count over one page of results is a
    // statement about that page, not about the library.
    expect(tester.widget<KitFacet>(facet).items.every((i) => i.count == null),
        isTrue, reason: 'search kinds carry no count');

    // Submit a query the seed can answer.
    await tester.enterText(find.byKey(const ValueKey('search-field')), 'pasta');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    // Wait generously: this is an embedding call plus a vector query, and a
    // cold first request runs to several seconds. **Never `pumpAndSettle`
    // here**: the skeleton's shimmer animates forever.
    final rows = find.byType(SearchResultD);
    for (var i = 0; i < 160; i++) {
      await tester.pump(const Duration(milliseconds: 250));
      if (rows.evaluate().isNotEmpty ||
          find.byType(KitFailureBlock).evaluate().isNotEmpty ||
          find.textContaining('No passages found').evaluate().isNotEmpty) {
        break;
      }
    }
    await pumpFor(tester, total: const Duration(seconds: 2));

    // Say which branch this run took. Without it a green run is ambiguous —
    // the failure branch below returns early and passes too.
    final searchState = Provider.of<SearchNotifier>(
      tester.element(find.byType(KitDPage)),
      listen: false,
    );
    debugPrint(
      'DEVICE-RUN search: ${rows.evaluate().length} result rows, '
      'notifier=${searchState.results.length} results, '
      'error=${searchState.error}',
    );

    if (rows.evaluate().isEmpty) {
      // Either nothing matched — the column's own sentence — or the call
      // failed and the §14.1 block says so. What is NOT allowed is a blank
      // body: a search that answers with nothing at all.
      expect(
        find.byType(KitFailureBlock).evaluate().isNotEmpty ||
            find.textContaining('No passages found').evaluate().isNotEmpty,
        isTrue,
        reason: 'no results still renders a state, never an empty page',
      );
      return;
    }

    // §16 — the score meter is a CONTROL with an explainer behind it (4.44.0,
    // ADR-082), and the figures in it are measured.
    final meter = find.descendant(
        of: rows.first, matching: find.byType(KitAnchoredPopover));
    await tester.ensureVisible(meter);
    await pumpFor(tester, total: const Duration(milliseconds: 400));
    await tester.tap(meter);
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.text('RELEVANCE'), findsOneWidget,
        reason: 'the score element opens the §16 explainer');
    expect(find.text('Similarity'), findsOneWidget);
    expect(find.text('Source priority'), findsOneWidget,
        reason: 'both components come off a live response — a missing row here '
            'means the client is on the derive path ADR-082 forbids');
    await tester.tapAt(const Offset(8, 400));
    await pumpFor(tester, total: const Duration(milliseconds: 600));

    // Opened in place: the passage whole among its neighbours, *Fold it
    // away*; one row open at a time.
    final toggle = find.byKey(const ValueKey('search-toggle-1'));
    await tester.ensureVisible(toggle);
    await pumpFor(tester, total: const Duration(milliseconds: 400));
    await tester.tap(toggle);
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 250));
      if (find.text('Fold it away').evaluate().isNotEmpty) break;
    }
    expect(find.text('Fold it away'), findsOneWidget,
        reason: 'the row opens in place');
    if (rows.evaluate().length > 1) {
      final second = find.byKey(const ValueKey('search-toggle-2'));
      await tester.ensureVisible(second);
      await pumpFor(tester, total: const Duration(milliseconds: 400));
      await tester.tap(second);
      await pumpFor(tester, total: const Duration(seconds: 2));
      expect(find.text('Fold it away'), findsOneWidget,
          reason: 'exactly one result is open at a time');
    }
  });

  // ── Ask (4.53.0/4.54.0, ADR-090) ───────────────────────────────────────────
  testWidgets('ask composes from the kit', (tester) async {
    // Ask is screen 7/11, in direction D since F-143 (ask.md §Composition):
    // the conversation is the page, the conversations are the sheet — on a
    // phone its running head — and the composer docks at the column's foot.
    // Nothing here was visible to Tier-1: the sheet is composition, the route
    // rename is a table, and "restoring a conversation issues no request" is
    // the ABSENCE of one.
    final router = await pumpApp(tester);
    router.go('/ask');
    for (var i = 0; i < 16; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }

    // The D frame, its folio, the dock (§38).
    expect(find.byType(KitDPage), findsOneWidget);
    expect(find.textContaining('GROUNDED IN YOUR LIBRARY'), findsOneWidget);
    expect(find.byType(KitAskComposer), findsOneWidget);
    expect(find.text('Ask Your Library'), findsOneWidget);

    // The conversations are the running head: folded, its rows are not
    // reachable; dropped, *New conversation* heads the list.
    final newConvo = find.byKey(const ValueKey('ask-new'));
    expect(newConvo.hitTestable(), findsNothing,
        reason: 'folded, the running head is inert');
    await _dropHead(tester);
    expect(newConvo.hitTestable(), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('d-peek')));
    await pumpFor(tester, total: const Duration(milliseconds: 750));

    // The empty state (§37): the offers are the suggested prompts.
    expect(find.byType(KitEmptyState), findsOneWidget);
    expect(find.byType(KitSuggestion), findsWidgets);

    // A turn. Generous wait: this is an embedding call, a vector query and
    // the written answer, and a cold first request runs to several seconds —
    // a short wait takes the failure branch and is green for the wrong
    // reason.
    final field = find.byKey(const ValueKey('ask-field'));
    await tester.enterText(
        find.descendant(of: field, matching: find.byType(TextField)),
        'pasta cooking');
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    // The SEND CONTROL: a soft keyboard's return is a new line (§38).
    await tester.tap(find.byKey(const ValueKey('ask-send')));
    for (var i = 0; i < 200; i++) {
      await tester.pump(const Duration(milliseconds: 250));
      if (find.text('YOUR LIBRARY').evaluate().isNotEmpty &&
          find.text('Reading your notes…').evaluate().isEmpty) {
        break;
      }
      if (find.text('Try again').evaluate().isNotEmpty) break;
    }
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }

    final ask = Provider.of<ChatNotifier>(
      tester.element(find.byType(KitAskComposer)),
      listen: false,
    );
    // Say which branch this run took. Without it a green run is ambiguous —
    // the rejection branch renders a state too.
    debugPrint(
      'DEVICE-RUN ask: ${ask.messages.length} stored message(s), '
      'thread=${ask.activeId}, error=${ask.sentError}, '
      'answer=${find.byType(KitAskAnswer).evaluate().length}, '
      'citations=${find.byType(KitAskCitation).evaluate().length}',
    );

    if (ask.sentError != null) {
      // Since 4.61.0 (ADR-097) the QUESTION never disappears: the turn stays
      // on screen with the server's sentence and a retry, and it is never put
      // back in the composer as though it had never been asked.
      expect(find.byType(KitFailureInline), findsWidgets,
          reason: 'a refused turn says so (§14.2) — never an empty answer');
      expect(find.text('pasta cooking'), findsOneWidget,
          reason: 'the sent turn STAYS on screen (ADR-097)');
      expect(find.text('Try again'), findsOneWidget);
      expect(
        tester
            .widget<TextField>(
                find.descendant(of: field, matching: find.byType(TextField)))
            .controller
            ?.text,
        '',
        reason: 'a refused question is never returned to the composer',
      );
      return;
    }

    // The turn was RECORDED (ADR-090): both messages came back from the
    // subscription, not from local state.
    expect(ask.messages.length, greaterThanOrEqualTo(2));
    expect(ask.activeId, isNotNull);
    expect(find.text('YOU'), findsWidgets);
    expect(find.text('YOUR LIBRARY'), findsWidgets);
    expect(find.byType(KitAskCitation), findsWidgets,
        reason: 'the citations, as a ruled register');

    // F-134 (5.30.0, kit §25): the written answer above its citations, and a
    // marker that scrolls to its citation and marks it for a moment. The
    // shim's fake (NL_DEV_FAKES=1) writes a paragraph citing [1] over a
    // quotation, as web's frames show.
    final refs = find.byType(KitAskRef);
    debugPrint('DEVICE-RUN F-134 answer=${find.byType(KitAskAnswer).evaluate().length} '
        'refs=${refs.evaluate().length} '
        'quotes=${find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('ask-quote-')).evaluate().length} '
        'note=${find.byKey(const ValueKey('ask-answer-note')).evaluate().length}');
    expect(find.byType(KitAskAnswer), findsOneWidget,
        reason: 'the turn carries a written answer (5.30.0)');
    expect(refs, findsWidgets, reason: 'each [n] is a reference marker');
    expect(find.textContaining('[1]'), findsNothing,
        reason: 'never the bracketed text');
    final answerTop = tester.getTopLeft(find.byType(KitAskAnswer)).dy;
    final firstCite = find.byType(KitAskCitation).first;
    expect(answerTop, lessThan(tester.getTopLeft(firstCite).dy),
        reason: 'the answer sits above its citations');
    await tester.tap(refs.first);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final marked = tester
        .widgetList<KitAskCitation>(find.byType(KitAskCitation))
        .where((c) => c.marked)
        .map((c) => c.index)
        .toList();
    debugPrint('DEVICE-RUN F-134 marked after the chip: $marked, citation 1 '
        'at y=${tester.getTopLeft(firstCite).dy.toStringAsFixed(0)}');
    expect(marked, [tester.widget<KitAskRef>(refs.first).n],
        reason: 'the marker marks ITS citation');
    await pumpFor(tester, total: const Duration(seconds: 2));
    expect(
        tester
            .widgetList<KitAskCitation>(find.byType(KitAskCitation))
            .where((c) => c.marked),
        isEmpty,
        reason: 'the mark lasts a moment (1.6s), not for good');

    // The thread is now in the running head, with the title and the preview
    // the BACKEND wrote; *New* is the tab bar's centre while it is open.
    expect(
        find.descendant(
            of: find.byType(KitTabBar), matching: find.text('New')),
        findsOneWidget);
    await _dropHead(tester);
    final entries = find.byType(KitAskConvo);
    expect(entries.hitTestable(), findsWidgets);
    expect(find.text('TODAY').hitTestable(), findsOneWidget,
        reason: 'entries are grouped under mono caps labels (§9)');
    final entry = tester.widgetList<KitAskConvo>(entries).first;
    expect(entry.active, isTrue,
        reason: 'the open conversation is the marked one');
    expect(entry.preview, isNotEmpty,
        reason: 'ask_threads.preview (4.54.0) backs the entry\'s second line');

    // Reopening a stored conversation issues NO request and must not draw the
    // thinking state; choosing an entry folds the head.
    await tester.tap(entries.first);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(find.text('Reading your notes…'), findsNothing,
        reason: 'restoring a thread is not thinking (screens/ask.md §States)');
    expect(find.text('YOUR LIBRARY'), findsWidgets);
    expect(entries.hitTestable(), findsNothing,
        reason: 'choosing an entry folds the running head');

    // ── §9.1 entry actions (4.55.0, ADR-091) ────────────────────────────────
    // Both are driven, and the STORED title is read back out of the
    // subscription — a rename that only painted passes every other check.
    await _dropHead(tester);
    final threadId = ask.activeId!;
    await tester.tap(find
        .descendant(
            of: entries.first, matching: findKitIcon(Icons.edit_outlined))
        .first);
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    final renameField =
        find.descendant(of: entries.first, matching: find.byType(TextField));
    debugPrint('DEVICE-RUN ask §9.1 edit tapped: renaming=${ask.renamingId}, '
        'fields=${renameField.evaluate().length}');
    expect(renameField, findsOneWidget,
        reason: '§9.1 renames IN PLACE — the title becomes a field');
    await tester.enterText(renameField, 'Pasta, from the top');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 250));
      if (ask.renamingId == null) break;
    }
    debugPrint('DEVICE-RUN ask §9.1 rename: '
        'error=${ask.entryError(threadId)}, '
        'stored=${ask.threads.where((t) => t.id == threadId).firstOrNull?.title}');
    expect(ask.entryError(threadId), isNull,
        reason: 'the rename was refused — §14.2 would be in the entry');
    expect(
      ask.threads.where((t) => t.id == threadId).firstOrNull?.title,
      'Pasta, from the top',
      reason: 'write before move: the STORED title is what moved, not a repaint',
    );

    // Delete confirms first, and the confirmation names what is lost AND what
    // is not.
    final before = ask.threads.length;
    if (findKitIcon(Icons.delete_outline).hitTestable().evaluate().isEmpty) {
      await _dropHead(tester);
    }
    await tester.tap(find
        .descendant(
            of: entries.first, matching: findKitIcon(Icons.delete_outline))
        .first);
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(find.textContaining('Nothing leaves your library'), findsOneWidget,
        reason: 'a destructive action names what is NOT lost too (§9.1)');
    await tester.tap(find.text('Delete conversation'));
    for (var i = 0; i < 80; i++) {
      await tester.pump(const Duration(milliseconds: 250));
      if (ask.threads.length < before) break;
    }
    debugPrint('DEVICE-RUN ask §9.1 delete: ${ask.threads.length} thread(s) '
        'was $before, error=${ask.entryError(threadId)}');
    expect(ask.entryError(threadId), isNull,
        reason: 'the delete was refused — §14.2 would be in the entry');
    expect(ask.threads.length, before - 1);
    expect(ask.activeId, isNull,
        reason: 'deleting the OPEN conversation returns to new-conversation');
  });

  // ── ADR-097 / ADR-101 ──────────────────────────────────────────────────────
  // The two rules about a turn that did NOT come back, on the real renderer.
  // Neither is visible to Tier-1: one is what stays on SCREEN after a request
  // settles, the other is which ROUTE the screen is at afterwards.
  testWidgets('a refused turn stays on screen, with a retry', (tester) async {
    final router = await pumpApp(tester);
    // A shelf that does not exist. The queue wrote this as "with the network
    // off"; the endpoint's own 404 is better, because it is deterministic AND
    // it carries the SERVER's sentence, which is the half of §14.2 that a
    // connection failure cannot exercise (`api/ask.md` — a tagId that is not
    // the caller's is a 404).
    router.go('/ask/shelf/no-such-shelf');
    for (var i = 0; i < 16; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    // The scope is NAMED, all through the screen — that is ADR-098's rule and
    // it holds for a shelf whose title is not known yet: the turn is scoped
    // either way, and dropping the scope from the copy would be the screen
    // claiming it searched the library.
    expect(find.textContaining('GROUNDED IN ONE SHELF'), findsOneWidget);

    final field = find.descendant(
        of: find.byKey(const ValueKey('ask-field')),
        matching: find.byType(TextField));
    await tester.enterText(field, 'Which of these recipes can use steak?');
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    await tester.tap(find.byKey(const ValueKey('ask-send')));
    for (var i = 0; i < 120; i++) {
      await tester.pump(const Duration(milliseconds: 250));
      if (find.text('Try again').evaluate().isNotEmpty) break;
    }
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }

    final ask = Provider.of<ChatNotifier>(
      tester.element(find.byType(KitAskComposer)),
      listen: false,
    );
    debugPrint('DEVICE-RUN ask refusal: err=${ask.sentError}, '
        'sent=${ask.sentQuestion}, thread=${ask.activeId}');
    expect(ask.sentError, isNotNull,
        reason: 'the turn was not refused — every assertion below would be '
            'green about the wrong state');
    // The question STAYS, in the transcript, with the server's own words and a
    // retry beside it — and NOT in the composer, which is where a client that
    // treats a refused question as a draft puts it back (ADR-097).
    expect(find.text('Which of these recipes can use steak?'), findsOneWidget);
    expect(find.byType(KitFailureInline), findsWidgets);
    expect(find.text('Shelf not found.'), findsOneWidget,
        reason: "§14.2 quotes the server verbatim — never our own copy");
    expect(find.text('Try again'), findsOneWidget);
    expect(
      tester.widget<TextField>(field).controller?.text,
      '',
      reason: 'a refused question is never returned to the composer',
    );
    // And the screen stayed where it was: a refused turn records nothing, so
    // there is no thread to move to (ADR-101/ADR-022).
    expect(ask.activeId, isNull);
  });

  // ── INV-22 (4.18.0, ADR-054; placement 5.19.0, ADR-173) ─────────────────
  // The Tier-1 gate (`test/contract/support_footer_test.dart`) proves the route
  // TABLE nests every screen under the footer's shell, that every routed screen
  // scrolls through the kit, and the placement on the kit's own containers.
  // What it cannot do is mount every real screen — no Firebase in a plain
  // widget test. This closes that: the real app, on a real renderer, at routes
  // composed different ways, reached with REAL drags (only a real gesture
  // proves scrollability).
  testWidgets('the support footer ENDS every screen, reader included', (
    tester,
  ) async {
    final router = await pumpApp(tester);

    // '/' and '/settings' sit inside the rail-and-pane shell; '/reader/:docId'
    // deliberately does NOT, and is the route a footer composed in AppLayout
    // would have missed. '/support' and '/ask' end their scroll above a docked
    // composer. '/support' is included because a screen does not stop being a
    // screen by being the one the footer opens.
    for (final route in [
      '/',
      '/settings',
      '/activity',
      '/sources',
      '/letters',
      '/ask',
      '/support',
    ]) {
      router.go(route);
      await pumpFor(tester);
      expect(
        find.byType(KitSupportFooter),
        findsOneWidget,
        reason: '$route renders with no way to reach a human (INV-22)',
      );
      await _dragToFooter(tester, route);
      expect(
        find.text('Chat with support…').hitTestable(),
        findsOneWidget,
        reason: 'the normative copy, reachable at the end of $route',
      );
    }

    // The long screens keep it out of the way: below the fold until the end.
    router.go('/activity');
    await pumpFor(tester);
    expect(find.byType(KitSupportFooter).hitTestable(), findsNothing,
        reason: 'ADR-173: not a strip pinned over every screen');

    // The same fixture the reader test uses; any real document would do, since
    // what is under test here is the shell, not the reader.
    router.go('/reader/device-run-long-doc');
    await pumpFor(tester, total: const Duration(seconds: 6));
    expect(find.byType(KitSupportFooter).hitTestable(), findsNothing,
        reason: 'the reader keeps it for the end of the document');
    await _dragToFooter(tester, '/reader/device-run-long-doc',
        scrollable: _readerScrollable);
    expect(
      find.byType(KitSupportFooter),
      findsOneWidget,
      reason:
          'the reader is outside AppLayout — this is the route the '
          'obvious implementation of INV-22 would have dropped',
    );
  });

  testWidgets('the footer opens support, and a send is write-before-move', (
    tester,
  ) async {
    final router = await pumpApp(tester);
    router.go('/activity');
    await pumpFor(tester);

    // A REAL tap on the control, not a router.go: what the invariant promises
    // is a way OUT of the screen the user is on, and only the tap proves the
    // control is hittable where it is laid out — at the end of the scroll,
    // reached by real drags (ADR-173).
    await _dragToFooter(tester, '/activity');
    await tester.tap(find.text('Chat with support…'));
    await pumpFor(tester);

    // Composition (direction D since F-144, `screens/support.md`): the D
    // frame with §39's crumb back to Settings, the correspondence as a ruled
    // register, the §38 composer docked at the column's foot, and the §13
    // footer from the shell, still there.
    expect(find.byType(KitDPage), findsOneWidget);
    expect(find.byType(SubScreenHeader), findsNothing);
    expect(
        find.byWidgetPredicate(
            (w) => w is KitDBackControl && w.label == 'Settings'),
        findsOneWidget);
    final folio = tester.widget<KitMasthead>(find.byType(KitMasthead)).folio;
    debugPrint('DEVICE-RUN support folio "$folio"');
    expect(folio, matches(RegExp(r'^Support · \d+ messages?$')),
        reason: 'the folio counts the thread once it is read');
    final composer = find.byKey(const ValueKey('support-composer'));
    expect(composer, findsOneWidget);
    expect(find.byType(KitSupportFooter, skipOffstage: false), findsOneWidget,
        reason: "INV-22: the footer is the shell's and survives this screen");
    expect(tester.getTopLeft(composer).dy,
        greaterThan(tester.getTopLeft(find.byType(KitMasthead)).dy));

    // The route the user came from travels with the message — the shell
    // supplied it, which is the practical half of why the footer is the
    // shell's. It is in the URL the footer navigated to.
    expect(
      router.routerDelegate.currentConfiguration.uri.query,
      contains('activity'),
    );

    // A marker unique to this run. The probe STAYS in the thread — nothing a
    // client may do deletes it (INV-04) — so a fixed string would be
    // findsNWidgets(2) on a second run against the same import.
    final probe =
        'Device-run probe ${DateTime.now().millisecondsSinceEpoch}: ignore.';
    final field = find.descendant(
        of: find.byKey(const ValueKey('support-field')),
        matching: find.byType(TextField));
    await tester.enterText(field, probe);
    await pumpFor(tester, total: const Duration(seconds: 1));
    await tester.tap(find.byKey(const ValueKey('support-send')));
    // The send control is busy while the request is in flight — a settle
    // would wait on it forever if the call never resolved.
    await pumpFor(tester, total: const Duration(seconds: 8));

    // Write BEFORE you move (ADR-022): the box clears only once the endpoint
    // has accepted. A composer that clears optimistically loses the user's
    // bug report on the one path where they most need it kept.
    expect(find.text(probe), findsOneWidget,
        reason: 'the sent message is in the transcript');
    expect(tester.widget<TextField>(field).controller?.text, '',
        reason: 'the composer cleared only after the 201');
    // The thread now awaits an answer (derived from last_sender).
    expect(find.byType(KitMessageCard), findsWidgets);
    expect(find.byType(KitThreadNote), findsOneWidget,
        reason: 'last_sender == user ⇒ the awaiting line, exactly once');
    expect(find.bySubtype<SnackBar>(), findsNothing);
  });

  testWidgets('notifications composes from the kit', (tester) async {
    // Screen 5/11 (QUEUE F-02), in direction D since F-144
    // (`screens/notifications.md` §Composition): the required parts, in the
    // kit's roles and the spec's order.
    final router = await pumpApp(tester);
    router.go('/settings/notifications');
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 200));
      if (find.byType(KitSettingRow).evaluate().isNotEmpty) break;
    }
    await pumpFor(tester, total: const Duration(seconds: 1));

    // The D frame: §39's crumb back to Settings, the folio counting the
    // channels the read returned.
    expect(find.byType(KitDPage), findsOneWidget);
    expect(find.byType(SubScreenHeader), findsNothing);
    expect(
        find.byWidgetPredicate(
            (w) => w is KitDBackControl && w.label == 'Settings'),
        findsOneWidget);
    final folio = tester.widget<KitMasthead>(find.byType(KitMasthead)).folio;
    debugPrint('DEVICE-RUN notifications folio "$folio"');
    expect(folio, 'Settings · Notifications · 3 channels',
        reason: 'the seed holds three channels, one per type');

    // The channels as Settings' ruled rows: three, the push one PAUSED and
    // saying so, each with its switch and its levels as a multi-select.
    expect(find.byType(KitSettingRow), findsNWidgets(3));
    expect(find.textContaining('(paused)'), findsOneWidget);
    expect(find.byType(KitSwitch), findsNWidgets(3));
    expect(find.byType(KitSegmentedMulti), findsWidgets,
        reason: "a channel's levels stay a multi-select, not a Switch");
    expect(find.byType(FilterChip), findsNothing);

    // Add a channel — below the fold on a phone: Type is a §34 Switch.
    final add = find.byKey(const ValueKey('notif-add-channel'));
    await tester.scrollUntilVisible(add, 400, scrollable: _dPageScrollable);
    await pumpFor(tester, total: const Duration(seconds: 1));
    expect(find.byKey(const ValueKey('notif-type')), findsOneWidget);
    expect(find.text('Add channel'), findsOneWidget);
    expect(find.bySubtype<SnackBar>(), findsNothing,
        reason: 'a rejection is a §14.2 line beside the control, never a toast');
  });

  testWidgets('settings shows the Summaries section', (tester) async {
    final router = await pumpApp(tester);
    router.go('/settings');
    await pumpFor(tester, total: const Duration(seconds: 3));

    // The native list since 2026-12-21 (`screens/settings.md` §Phone
    // (native)): the account card, then rows that each open a page. The seed
    // has generative AI on, so Summaries has its row.
    expect(find.byType(KitDPage), findsOneWidget);
    expect(find.byType(ChapterOpening), findsNothing);
    expect(find.byKey(const ValueKey('set-account-card')), findsOneWidget);
    final row = find.byKey(const ValueKey('set-row-summaries'));
    await tester.scrollUntilVisible(row, 300, scrollable: _dPageScrollable);
    await tester.tap(row);
    await pumpFor(tester, total: const Duration(seconds: 2));
    expect(router.state.matchedLocation, '/settings/summaries');
    expect(find.byType(KitSettingRow), findsWidgets);

    // Scroll to the style — 4.3.1 was a settings page that could not scroll
    // to its own new section, and it is the one being checked here.
    final save = find.text('Save style');
    await tester.scrollUntilVisible(save, 400, scrollable: _dPageScrollable);
    await pumpFor(tester, total: const Duration(seconds: 1));
    expect(save, findsOneWidget);
    expect(find.byType(KitWrapSwitch<String>), findsWidgets,
        reason: 'summary style / length / tone are §34 Switches in D');
    expect(find.byType(Card), findsNothing);
    expect(find.byType(ListTile), findsNothing);
    expect(find.byType(SwitchListTile), findsNothing);
    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.bySubtype<SnackBar>(), findsNothing);

    // §Scripture (F-12, ADR-027 §7) — the control that writes the client-local
    // `nl-scripture` flag: without it the flag has a reader and no writer.
    router.go('/settings/scripture');
    await pumpFor(tester, total: const Duration(seconds: 2));
    final verse = find.text('Verse search');
    await tester.scrollUntilVisible(verse, 300, scrollable: _dPageScrollable);
    await pumpFor(tester, total: const Duration(seconds: 1));
    expect(verse, findsOneWidget);
    expect(find.byType(KitSwitch), findsWidgets,
        reason: 'the flag has a control, not just a reader');
    expect(LocalFlags.scripture.value, isFalse);
  });

  testWidgets('letters composes from the kit and opens a letter', (
    tester,
  ) async {
    // Screen 7/11 (QUEUE F-05), in direction D since F-144. Seed the letters
    // FIRST — the canonical seed's two records predate 2.0.0 and carry no
    // `html_body`, so without this there is no letter to open:
    //   FIRESTORE_EMULATOR_HOST=localhost:8080 \
    //     ../NoteLetter-Firebase-Functions/functions/venv/bin/python \
    //     tool/seed_letters.py
    final router = await pumpApp(tester);
    router.go('/letters');
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 200));
      if (find.byType(KitLetterArchiveRow).evaluate().isNotEmpty) break;
    }
    await pumpFor(tester, total: const Duration(seconds: 1));

    // §Composition (direction D) — the D frame: a masthead whose folio counts
    // the archive the read returned, the latest letter under its kicker, and
    // the archive by month in letter rows. No pre-D header, card or tile.
    expect(find.byType(KitDPage), findsOneWidget);
    expect(find.byType(ChapterOpening), findsNothing);
    expect(find.byType(ScreenHeader), findsNothing);
    final folio = tester.widget<KitMasthead>(find.byType(KitMasthead)).folio;
    debugPrint('DEVICE-RUN letters folio "$folio"');
    expect(folio, matches(RegExp(r'^Letters · \d+\+? letters?')),
        reason: 'the folio counts the archive the read returned');
    expect(find.byKey(const ValueKey('d-letters-latest')), findsOneWidget);
    expect(find.byType(KitLetterKicker), findsOneWidget);
    expect(find.byType(KitLetterMonthHead), findsWidgets,
        reason: 'the archive is filed by month');
    expect(find.byType(KitLetterArchiveRow), findsWidgets);
    expect(find.byType(Card), findsNothing);
    expect(find.byType(ListTile), findsNothing);

    // The two axes on the rows (INV-23): `delivered` is the ONLY state that
    // may read as "Delivered"; an `empty` row is informational, not a failure.
    expect(find.text('DELIVERED', skipOffstage: false), findsWidgets);
    expect(find.text('NOTHING NEW', skipOffstage: false), findsOneWidget);
    expect(find.text('FAILED', skipOffstage: false), findsNothing,
        reason: 'an empty result is not a failure (2.2.0, ADR-011)');

    // The readings letter — a SECOND letter beside the first, never a mode of
    // it, and with no send action of its own (its builder is OIDC-only).
    expect(find.text('The readings letter', skipOffstage: false), findsWidgets);
    expect(
        find.descendant(
            of: find.byType(KitTabBar), matching: find.text('Send now')),
        findsOneWidget,
        reason: "the page's one action is the daily letter's Send now");

    // Open the letter: the letterheaded body is hosted BARE (ADR-087).
    // *Read the letter* sits under ALL the latest letter's passages, below
    // the fold on a phone: a tap at an off-screen offset lands on nothing.
    final read = find.byKey(const ValueKey('d-letters-read'));
    await tester.scrollUntilVisible(read, 300, scrollable: _dPageScrollable);
    await pumpFor(tester, total: const Duration(milliseconds: 750));
    await tester.tap(read);
    await pumpFor(tester, total: const Duration(seconds: 3));
    final back = find.byWidgetPredicate(
        (w) => w is KitDBackControl && w.label == 'All letters');
    expect(back, findsOneWidget,
        reason: 'the letter did not open — this would be the list');
    expect(find.byType(KitLetterPaper), findsOneWidget);
    expect(find.byType(KitLetterSheet), findsNothing,
        reason: "a letterheaded body is not framed — that would draw the "
            "app's masthead above the letter's own");
    expect(
        find.descendant(
            of: find.byType(KitTabBar), matching: find.text('Email')),
        findsOneWidget,
        reason: "a letter's one action is Open in email");

    // …and the way back out of it works.
    await tester.tap(back);
    await pumpFor(tester, total: const Duration(seconds: 1));
    expect(find.byKey(const ValueKey('d-letters-latest')), findsOneWidget);
  });

  testWidgets('the readings day view opens from a letter and composes from '
      'the kit', (tester) async {
    // QUEUE F-33, in direction D since F-144. Needs `tool/seed_letters.py`
    // (the canonical seed holds no `kind: "scripture"` record).
    final router = await pumpApp(tester);
    router.go('/letters');
    final row = find.byWidgetPredicate(
        (w) => w is KitLetterRow && w.title.contains('Thursday of week 23'),
        skipOffstage: false);
    for (var i = 0; i < 40 && row.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    await pumpFor(tester, total: const Duration(seconds: 1));
    expect(row, findsOneWidget,
        reason: 'run tool/seed_letters.py first — no readings letter to open');
    // Its row under *Readings sent*, far down a phone: a tap at an off-screen
    // offset lands on whatever IS there, silently.
    await tester.scrollUntilVisible(row, 400, scrollable: _dPageScrollable);
    await pumpFor(tester, total: const Duration(seconds: 1));
    await tester.tap(row);
    await pumpFor(tester, total: const Duration(seconds: 2));
    Finder backTo(String label) => find.byWidgetPredicate(
        (w) => w is KitDBackControl && w.label == label);
    expect(backTo('All letters'), findsOneWidget,
        reason: 'the letter did not open — everything below would be the list');
    expect(tester.widget<KitMasthead>(find.byType(KitMasthead)).folio,
        startsWith('The readings letter'));

    // The live day (ADR-029 §5). The seed's letter found 6.
    final seeAll = find.textContaining('See all 6 passages for this day');
    await tester.scrollUntilVisible(seeAll, 300, scrollable: _dPageScrollable);
    await pumpFor(tester, total: const Duration(seconds: 1));
    await tester.tap(seeAll);
    // Three live searches, not a replay of the stored passages.
    await pumpFor(tester, total: const Duration(seconds: 6));

    // §Composition (direction D) — one column: the crumb naming where it
    // returns, the folio, the day as the title. No sheet, no action.
    expect(backTo('Back to the letter'), findsOneWidget);
    expect(find.byType(KitDPage), findsOneWidget);
    expect(tester.widget<KitMasthead>(find.byType(KitMasthead)).folio,
        startsWith('Readings · '));
    expect(find.byKey(const ValueKey('d-peek')), findsNothing,
        reason: 'the readings day has no sheet, so no running head');
    expect(find.textContaining('Thursday of week 23'), findsWidgets);
    expect(find.byType(Card), findsNothing);

    // The Live statement states a MEASURED count, and one section per
    // reading names its own citation.
    expect(find.text('LIVE'), findsOneWidget);
    expect(find.text('Col 3:12-17'), findsOneWidget);
    expect(find.text('Ps 150'), findsOneWidget);
    expect(find.text('Lk 6:27-38'), findsOneWidget);

    // …and the way back returns to the LETTER, not the index.
    await tester.tap(backTo('Back to the letter'));
    await pumpFor(tester, total: const Duration(seconds: 2));
    expect(backTo('All letters'), findsOneWidget);
  });

  testWidgets(
      "on the iPhone: Edit shelf saves a shelf's description and color in one "
      'write; scrolled, a source\'s title stands over its running line; a '
      'swipe from the middle goes back and one from the edge opens the menu',
      (tester) async {
    // QUEUE F-252, F-253 (Xavier, 2026-12-22). It asks nothing of the seed but
    // that Recipes holds a volume.
    final router = await pumpApp(tester);
    Future<void> reach(Finder f, String what) async {
      for (var i = 0; i < 60 && f.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(f, findsWidgets, reason: what);
      await pumpFor(tester, total: const Duration(milliseconds: 600));
    }

    router.go('/shelves/seed-tag-recipes');
    await reach(find.byType(KitRegisterRow), 'the shelf lists its volumes');

    // ── Edit shelf ───────────────────────────────────────────────────────
    const words = 'What to cook, and how.';
    final sheet = find.byType(KitOverlaySheet);
    try {
      await _openShelfEdit(tester);
      final plum = find.bySemanticsLabel('Deep plum');
      await tester.ensureVisible(plum);
      await pumpFor(tester, total: const Duration(milliseconds: 400));
      await tester.tap(plum);
      final about = find.descendant(
          of: find.byKey(const ValueKey('shelf-edit-description')),
          matching: find.byType(TextField));
      await tester.ensureVisible(about);
      await tester.enterText(about, words);
      await pumpFor(tester, total: const Duration(milliseconds: 400));
      await tester.tap(find.text('Save'));
      for (var i = 0; i < 60 && sheet.evaluate().isNotEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(sheet, findsNothing, reason: 'saved, the sheet closes');
      await reach(find.text(words), 'the stored description is the standfirst');
      await _openShelfEdit(tester);
      expect(
          tester
              .widgetList<KitSwatch>(find.byType(KitSwatch))
              .any((w) => w.label == 'Deep plum' && w.selected),
          isTrue,
          reason: 'the stored color came back on the subscription');
      await tester.tap(find.text('Cancel'));
      for (var i = 0; i < 20 && sheet.evaluate().isNotEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(sheet, findsNothing, reason: 'unchanged, it closes unasked');
    } finally {
      await Api.instance.updateTag('seed-tag-recipes',
          {'color': 'brick-400', 'description': _recipesDescription});
    }

    // ── a source: the bar's two rows, then the swipe back ────────────────
    router.push('/reader/seed-doc-pdf-complete');
    await reach(find.byType(KitMasthead), 'the source opened');
    await tester.dragFrom(const Offset(200, 600), const Offset(0, -500));
    await pumpFor(tester, total: const Duration(seconds: 1));
    final title = find.byKey(const ValueKey('d-bar-title'));
    final line = find.byKey(const ValueKey('d-peek'));
    expect(title, findsOneWidget, reason: 'the title is in the bar');
    expect(line, findsOneWidget, reason: 'the running line is under it');
    expect(tester.getRect(line).top,
        greaterThanOrEqualTo(tester.getRect(title).bottom),
        reason: 'on a row of its own');

    await tester.timedDragFrom(const Offset(120, 420), const Offset(260, 6),
        const Duration(milliseconds: 260));
    await pumpFor(tester, total: const Duration(milliseconds: 1200));
    expect(router.state.matchedLocation, '/shelves/seed-tag-recipes',
        reason: 'a swipe from the middle goes back');

    // The shelf was opened with nothing under it: up the tree, to Shelves.
    await tester.timedDragFrom(const Offset(120, 420), const Offset(260, 6),
        const Duration(milliseconds: 260));
    await pumpFor(tester, total: const Duration(milliseconds: 1200));
    expect(router.state.matchedLocation, '/shelves',
        reason: 'and with nothing beneath, up the tree');

    // ── the menu's edge ──────────────────────────────────────────────────
    router.push('/reader/seed-doc-pdf-complete');
    await reach(find.byType(KitMasthead), 'the source opened again');
    await tester.timedDragFrom(const Offset(4, 420), const Offset(300, 4),
        const Duration(milliseconds: 260));
    await pumpFor(tester, total: const Duration(milliseconds: 1200));
    expect(find.byType(Drawer), findsOneWidget,
        reason: 'the edge opens the menu');
    expect(router.state.matchedLocation, '/reader/seed-doc-pdf-complete',
        reason: 'and never goes back');
  });

  testWidgets('shelves composes from the kit', (tester) async {
    // Screen 9/11 (QUEUE F-08), in direction D since F-143 (library.md
    // §Composition — Shelves and a shelf). The seed holds four shelves —
    // Recipes (2 volumes, Baking inside it with none), Finance (1) and
    // Stories (1, carrying a LEGACY HEX colour, which is most of production
    // and must still paint).
    final router = await pumpApp(tester);
    // The old route is a redirect, not a 404: `/tags` was this client's route
    // for the whole life of the screen.
    router.go('/tags');
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 200));
      if (find.byType(KitShelfCatalogue).evaluate().isNotEmpty) break;
    }
    await pumpFor(tester, total: const Duration(seconds: 1));
    expect(router.state.matchedLocation, '/shelves');

    // §26 — folio, title; the counts are the two subscriptions'.
    expect(find.byType(KitDPage), findsOneWidget);
    expect(find.text('THE SHELVES · 4 SHELVES · 7 VOLUMES'),
        findsOneWidget);
    expect(find.text('Shelves'), findsOneWidget);
    // §42 — the catalogue over the top-level shelves; the sheet lists them.
    expect(find.byType(KitShelfCatalogue), findsOneWidget);
    for (final id in ['recipes', 'finance', 'stories']) {
      expect(find.byKey(ValueKey('shelves-sheet-seed-tag-$id')),
          findsOneWidget);
    }
    expect(find.byKey(const ValueKey('shelves-sheet-seed-tag-baking')),
        findsNothing, reason: 'the sheet lists top-level shelves only');
    // Nothing Material survived the recompose — this screen was a list of
    // `ListTile`-ish rows with a FAB until F-08.
    expect(find.byType(Card), findsNothing);
    expect(find.byType(ListTile), findsNothing);
    expect(find.byType(FloatingActionButton), findsNothing);

    // ── the shelf's own page ────────────────────────────────────────────
    router.go('/shelves/seed-tag-recipes');
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 200));
      if (find.text('ALL SHELVES').evaluate().isNotEmpty) break;
    }
    await pumpFor(tester, total: const Duration(seconds: 1));
    expect(find.text('ALL SHELVES'), findsOneWidget);
    expect(find.text('SHELF · 2 VOLUMES · 4 PASSAGES'),
        findsOneWidget);
    expect(find.byType(KitRegisterRow), findsNWidgets(2));

    // Edit shelf, from the bar's pencil (library.md §Editing a shelf).
    // 2.20.0 (ADR-025): the split control is ABSENT below five volumes, not
    // disabled: the endpoint 400s there, and a control that cannot work is
    // worse than no control. Delete ends the sheet.
    await _openShelfEdit(tester);
    final panel = find.byType(KitOverlaySheet);
    expect(find.descendant(of: panel, matching: find.text('Split this shelf')),
        findsNothing);
    expect(find.descendant(of: panel, matching: find.text('Delete shelf')),
        findsOneWidget);
    // Its sub-shelves are here as well (2026-12-23).
    expect(
        find.descendant(
            of: panel,
            matching: find.byKey(const ValueKey('sub-shelf-seed-tag-baking'))),
        findsOneWidget);

    // §6.2 — twenty swatches (5.41.0, ADR-196), each announced by its NAME,
    // not its token.
    expect(find.descendant(of: panel, matching: find.byType(KitSwatch)),
        findsNWidgets(20));
    expect(find.bySemanticsLabel('Deep plum'), findsOneWidget);
    expect(find.bySemanticsLabel('plum-600'), findsNothing);

    // One Save (2026-12-22): the swatch is a draft until then, and what the
    // sheet opens on afterwards is what the SUBSCRIPTION carried back. The web
    // swatch moved first until 2.15.0, so a 400 on every color change looked
    // like a success for months. The seed shelf is `brick-400`, whose NAME is
    // Vermilion.
    expect(
      tester
          .widgetList<KitSwatch>(find.byType(KitSwatch))
          .any((w) => w.label == 'Vermilion' && w.selected),
      isTrue,
    );
    try {
      final plum = find.bySemanticsLabel('Deep plum');
      await tester.ensureVisible(plum);
      await pumpFor(tester, total: const Duration(milliseconds: 400));
      await tester.tap(plum);
      await pumpFor(tester, total: const Duration(milliseconds: 400));
      const words = 'What to cook, and how.';
      final about = find.descendant(
          of: find.byKey(const ValueKey('shelf-edit-description')),
          matching: find.byType(TextField));
      await tester.ensureVisible(about);
      await tester.enterText(about, words);
      await pumpFor(tester, total: const Duration(milliseconds: 400));
      await tester.tap(find.text('Save'));
      for (var i = 0; i < 60 && panel.evaluate().isNotEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(panel, findsNothing, reason: 'saved, the sheet closes');
      for (var i = 0; i < 60 && find.text(words).evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(find.text(words), findsOneWidget,
          reason: 'the stored description is the standfirst');
      await _openShelfEdit(tester);
      expect(
        tester.widgetList<KitSwatch>(find.byType(KitSwatch)).any(
            (w) => w.label == 'Deep plum' && w.selected),
        isTrue,
        reason: 'the stored colour came back on the tags subscription',
      );
      expect(find.byType(KitFailureInline), findsNothing);
    } finally {
      // Put the seed back, so the next run starts where this one did.
      await Api.instance.updateTag('seed-tag-recipes',
          {'color': 'brick-400', 'description': _recipesDescription});
    }
  });

  testWidgets(
      'on the iPhone: a quick note\'s field in quick add and on a shelf\'s '
      'page is three lines tall while empty and Enter adds a line; dragging '
      'Letter length in the Letters panel and letting go shows Saving… with '
      'the turning mark beside the minutes until the write lands',
      (tester) async {
    // QUEUE F-226 (kit §46, §48 rule 4; UI-only at 5.110.0). Xavier
    // 2026-12-10, from his iPhone: "the quick notes should be multiple-line
    // input. The letter length should show some sort of animation or
    // something showing that it's saving."
    final router = await pumpApp(tester);
    router.go('/');
    final centre = find.byKey(const ValueKey('d-tab-action'));
    for (var i = 0; i < 40 && centre.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    await pumpFor(tester, total: const Duration(milliseconds: 600));

    // ── Quick add's note row: three lines empty, Enter a new line ─────────
    await tester.tap(centre);
    final sheet = find.byType(QuickAdd);
    for (var i = 0; i < 30 && sheet.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    await pumpFor(tester, total: const Duration(milliseconds: 800));
    final qa = find.descendant(
        of: find.byType(KitQaNoteRow), matching: find.byType(TextField));
    expect(qa, findsOneWidget, reason: 'quick add drew no note row');
    final qaField = tester.widget<TextField>(qa);
    expect(qaField.minLines, 3);
    expect(qaField.textInputAction, TextInputAction.newline);
    await tester.ensureVisible(qa);
    await pumpFor(tester, total: const Duration(milliseconds: 300));
    final qaEmpty = tester.getSize(qa).height;
    expect(qaEmpty, greaterThanOrEqualTo(3 * 20.0),
        reason: 'three 20-tall lines while empty');
    await tester.enterText(qa, 'first\nsecond\nthird\nfourth');
    await pumpFor(tester, total: const Duration(milliseconds: 400));
    final qaFour = tester.getSize(qa).height;
    expect(qaFour, greaterThan(qaEmpty), reason: 'a fourth line grows it');
    expect(qaField.controller!.text, 'first\nsecond\nthird\nfourth',
        reason: 'Enter is a new line, never a save');
    debugPrint('DEVICE-RUN F-226 quick add note: empty '
        '${qaEmpty.toStringAsFixed(0)}, four lines ${qaFour.toStringAsFixed(0)}');
    await tester.enterText(qa, '');
    await tester.tap(find.byTooltip('Close').last);
    await pumpFor(tester, total: const Duration(milliseconds: 800));

    // ── A shelf's page: §46's composer, three lines empty ──────────────────
    router.go('/shelves/seed-tag-recipes');
    final grow = find.descendant(
        of: find.byType(KitNoteComposer, skipOffstage: false),
        matching: find.byType(KitGrowField, skipOffstage: false));
    for (var i = 0; i < 60 && grow.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(grow, findsOneWidget, reason: 'no note composer on the shelf');
    expect(tester.widget<KitGrowField>(grow).minLines, 3);
    await tester.ensureVisible(grow);
    await pumpFor(tester, total: const Duration(milliseconds: 400));
    final shelfEmpty = tester.getSize(grow).height;
    expect(shelfEmpty, greaterThanOrEqualTo(3 * 24.0 + 14),
        reason: 'three 24-tall lines and 7 above and below');
    debugPrint('DEVICE-RUN F-226 shelf composer: empty '
        '${shelfEmpty.toStringAsFixed(0)}');

    // ── Letter length: Saving… while its own write is out ──────────────────
    router.go('/letters');
    final gear = find.descendant(
        of: find.byType(KitAppHeader),
        matching: find.byWidgetPredicate((w) =>
            w is KitSettingsButton && w.settings.label == 'Letter settings'));
    for (var i = 0; i < 60 && gear.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    await pumpFor(tester, total: const Duration(milliseconds: 800));
    await _openPageSettings(tester, 'Letter settings');
    final len = find.byKey(const ValueKey('d-lq-length'));
    for (var i = 0; i < 40 && len.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(len, findsOneWidget, reason: 'the panel drew no Letter length');
    await Scrollable.ensureVisible(tester.element(len),
        alignment: 0.3, duration: Duration.zero);
    await pumpFor(tester, total: const Duration(milliseconds: 400));
    final slider = find.descendant(of: len, matching: find.byType(Slider));
    expect(slider.hitTestable(), findsOneWidget,
        reason: 'the slider is under something: a press would miss it');
    final readout = find.descendant(
        of: len, matching: find.textContaining(RegExp(r'^About \d+ min$')));
    final before = int.parse(RegExp(r'\d+')
        .firstMatch(tester.widget<Text>(readout).data!)!
        .group(0)!);
    final saving = find.descendant(of: len, matching: find.text('Saving…'));
    expect(saving, findsNothing);
    final gate = _Gate('/fn_newsletter_settings');
    ApiService.instance.httpClientAdapter = gate;
    try {
      // A real drag from the thumb to another step, in steps, then let go.
      final track = tester.getRect(slider);
      final max = kitLengthMaxFor(before);
      final from = track.left + track.width * (before - 1) / (max - 1);
      final to = track.left + track.width * (before >= 5 ? 0.1 : 0.9);
      final g = await tester.startGesture(Offset(from, track.center.dy));
      await tester.pump(const Duration(milliseconds: 100));
      for (var i = 1; i <= 8; i++) {
        await g.moveTo(Offset(from + (to - from) * i / 8, track.center.dy));
        await tester.pump(const Duration(milliseconds: 40));
      }
      final dragged = tester.widget<Text>(readout).data;
      await g.up();
      await pumpFor(tester, total: const Duration(milliseconds: 500));
      debugPrint('DEVICE-RUN F-226 drag: track $track, About $before min → '
          '"$dragged" while held down, gate waiting ${gate.waiting}');
      expect(dragged, isNot('About $before min'),
          reason: 'the drag did not move the slider');
      expect(gate.waiting, isTrue, reason: 'letting go sent nothing');
      expect(saving, findsOneWidget,
          reason: 'the write is out and the readout does not say so');
      expect(find.descendant(of: len, matching: find.byType(KitBusyMark)),
          findsOneWidget);
      debugPrint('DEVICE-RUN F-226 Letter length: About $before min → '
          '"${tester.widget<Text>(readout).data}", Saving… shown');
      gate.release();
      for (var i = 0; i < 40 && saving.evaluate().isNotEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(saving, findsNothing, reason: 'Saving… stayed after it landed');
    } finally {
      gate.release();
      ApiService.instance.resetTestSeams();
    }
    // The length as it was.
    await Api.instance.updateNewsletterSettings({'itemsPerNewsletter': before});
    await pumpFor(tester, total: const Duration(milliseconds: 600));
  });

  testWidgets(
      'on the iPhone: Shelves → Map in the switch opens the map; a shelf is a '
      'disc with its volumes as dots and its sub-shelves inside; a tap on a '
      'shelf selects it and the inspector lists its volumes; a drag that '
      'starts on a dot pans; a pinch zooms and more labels appear; Grid on '
      'the map returns to the index in Grid', (tester) async {
    // QUEUE F-222 (kit §24 §32; 5.107.0 ADR-300 + addendum 1, 5.108.0
    // ADR-301). The seed holds four shelves — Baking inside Recipes (INV-33)
    // — and four shelved, complete volumes (Recipes 2, Finance 1, Stories 1).
    // Every gesture is a REAL pointer sequence: only a real gesture proves a
    // pan or a pinch. Where a disc or a dot lands on screen is computed from
    // the pure field both clients share (`layoutField` for this canvas's
    // room, then the fit), so a press there proves drawing, hit test and
    // geometry agree on the device.
    final router = await pumpApp(tester);
    router.go('/shelves');
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 200));
      if (find.byType(KitShelfCatalogue).evaluate().isNotEmpty) break;
    }
    await pumpFor(tester, total: const Duration(milliseconds: 600));
    if (LocalFlags.sourceView.value != 'list') {
      await LocalFlags.setSourceView('list');
      await pumpFor(tester, total: const Duration(milliseconds: 600));
    }

    // ── Shelves → Map: the switch's third option is a PAGE ────────────────
    final toggle = find.byType(KitShelvesViewToggle);
    expect(toggle, findsOneWidget);
    await tester.ensureVisible(toggle);
    await pumpFor(tester, total: const Duration(milliseconds: 400));
    await tester.tap(find.descendant(of: toggle, matching: find.text('Map')));
    final canvas = find.byKey(const Key('relmap-canvas'));
    for (var i = 0; i < 40 && canvas.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(router.state.matchedLocation, '/shelves/map');
    expect(LocalFlags.sourceView.value, 'list',
        reason: 'Map is never a value of nl-source-view');
    // By meaning (ADR-301): fn_shelf_map through the shim, then the drift
    // (800 ms) and the re-fit.
    for (var i = 0; i < 50; i++) {
      await tester.pump(const Duration(milliseconds: 200));
      if (find.text('Placed by meaning').evaluate().isNotEmpty ||
          find.byType(KitFailureBlock).evaluate().isNotEmpty) {
        break;
      }
    }
    expect(find.byType(KitFailureBlock), findsNothing,
        reason: "fn_shelf_map was refused — the map stayed by size");
    expect(find.text('Placed by meaning'), findsOneWidget);
    await pumpFor(tester, total: const Duration(milliseconds: 1500));

    // Composition: the D frame, the crumb, the §31 head with the switch on
    // Map, one §24 map.
    expect(find.byType(KitDPage), findsOneWidget);
    expect(find.text('The Shelf Map'), findsOneWidget);
    expect(_peekText(tester), contains('4 shelves'));
    expect(find.text('On the shelves'), findsOneWidget);
    expect(tester.widget<KitShelvesViewToggle>(toggle).map, isTrue);
    expect(find.byType(KitRelationshipMap), findsOneWidget);
    expect(find.text('Tap a shelf to see what is on it.'), findsOneWidget,
        reason: 'a phone has no hover; the hint names the tap');

    await Scrollable.ensureVisible(tester.element(canvas), alignment: 0.0);
    await pumpFor(tester, total: const Duration(milliseconds: 600));

    // ── a shelf is a disc, its volumes dots, its sub-shelves inside ───────
    final map = tester.widget<KitRelationshipMap>(find.byType(KitRelationshipMap));
    final box = tester.getRect(canvas);
    final field = layoutField(map.graph,
        meaning: map.meaning,
        room: (w: box.width, h: math.max(0.0, box.height - 64)));
    final z = math.max(0.2, math.min(1.0,
        math.min(box.width / field.width, (box.height - 64) / field.height)));
    final origin = box.topLeft +
        Offset((box.width - field.width * z) / 2,
            64 + (box.height - 64 - field.height * z) / 2);
    Offset at(double x, double y) => origin + Offset(x * z, y * z);
    final recipesKey = nodeKey('shelf', 'seed-tag-recipes');
    final bakingKey = nodeKey('shelf', 'seed-tag-baking');
    final recipes = field.discs[recipesKey]!, baking = field.discs[bakingKey]!;
    final apart = math.sqrt(math.pow(recipes.x - baking.x, 2) +
        math.pow(recipes.y - baking.y, 2));
    expect(apart + baking.r, lessThanOrEqualTo(recipes.r + 0.5),
        reason: 'Baking is a disc inside Recipes');
    final recipeDots = [
      for (final d in field.dots.entries)
        if (d.value.home == recipesKey) d,
    ];
    expect(recipeDots, hasLength(2), reason: "Recipes' two volumes are dots");
    debugPrint('DEVICE-RUN F-222 canvas $box zoom ${(z * 100).round()}% '
        'field ${field.width.round()}×${field.height.round()}');
    expect(find.text('${(z * 100).round()}%'), findsOneWidget,
        reason: 'the map opened fitted, as the shared geometry says');

    Finder labels() => find.byWidgetPredicate((w) =>
        w.key is ValueKey<String> &&
        (w.key! as ValueKey<String>).value.startsWith('relmap-label-'));
    final shown = labels().evaluate().length;

    // ── a tap inside the disc, off its dots and its sub-shelf, selects ─────
    Offset? inRecipes;
    for (var a = 0.0; a < 2 * math.pi && inRecipes == null; a += 0.3) {
      for (final f in const [0.75, 0.6, 0.45]) {
        final x = recipes.x + math.cos(a) * recipes.r * f;
        final y = recipes.y + math.sin(a) * recipes.r * f;
        final inBaking = math.sqrt(math.pow(x - baking.x, 2) +
                math.pow(y - baking.y, 2)) <
            baking.r + 6;
        final onDot = field.dots.values.any((d) =>
            math.sqrt(math.pow(x - d.x, 2) + math.pow(y - d.y, 2)) < 12);
        final p = at(x, y);
        final onLabel = labels().evaluate().any((e) => tester
            .getRect(find.byElementPredicate((x) => x == e))
            .inflate(6)
            .contains(p));
        if (!inBaking && !onDot && !onLabel && box.deflate(8).contains(p)) {
          inRecipes = p;
          break;
        }
      }
    }
    expect(inRecipes, isNotNull, reason: 'no open point inside Recipes');
    await tester.tapAt(inRecipes!);
    await pumpFor(tester, total: const Duration(milliseconds: 800));
    expect(find.text('SHELF'), findsOneWidget);
    expect(find.text('INSIDE · 0'), findsOneWidget);
    expect(find.text('SUB-SHELVES · 1'), findsOneWidget);
    expect(find.text('VOLUMES · 2'), findsOneWidget);
    expect(find.text('Pasta Fundamentals'), findsWidgets,
        reason: 'the inspector lists its volumes');
    expect(find.widgetWithText(KitButton, 'Open shelf'), findsOneWidget);
    // Again clears.
    await tester.tapAt(inRecipes);
    await pumpFor(tester, total: const Duration(milliseconds: 800));
    expect(find.text('Tap a shelf to see what is on it.'), findsOneWidget);
    // Its label selects it too.
    await tester.tap(find.byKey(Key('relmap-node-$bakingKey')));
    await pumpFor(tester, total: const Duration(milliseconds: 800));
    expect(find.text('INSIDE · 1'), findsOneWidget,
        reason: 'Baking sits inside Recipes');
    await tester.tap(find.byKey(Key('relmap-node-$bakingKey')));
    await pumpFor(tester, total: const Duration(milliseconds: 800));

    // ── a drag that starts on a dot pans, and never selects ───────────────
    final dot = at(recipeDots.first.value.x, recipeDots.first.value.y);
    final label = find.byKey(ValueKey('relmap-label-$recipesKey'));
    final labelAt = tester.getCenter(label);
    await tester.timedDragFrom(
        dot, const Offset(-70, -50), const Duration(milliseconds: 500));
    await pumpFor(tester, total: const Duration(milliseconds: 600));
    final moved = tester.getCenter(label) - labelAt;
    debugPrint('DEVICE-RUN F-222 pan moved $moved');
    expect(moved.distance, greaterThan(40),
        reason: 'a drag from a dot pans the field (it moved $moved)');
    expect(tester.getRect(canvas), box,
        reason: 'the page scrolled instead: the map must win the drag');
    expect(find.text('${(z * 100).round()}%'), findsOneWidget,
        reason: 'a pan never zooms');
    expect(find.text('Open shelf'), findsNothing,
        reason: 'a drag that moved is a pan, never a selection');
    expect(find.text('Open in reader'), findsNothing);

    // ── a pinch zooms, and more labels appear (never fewer) ───────────────
    final c = box.center;
    final f1 = await tester.startGesture(c - const Offset(30, 0), pointer: 41);
    final f2 = await tester.startGesture(c + const Offset(30, 0), pointer: 42);
    await tester.pump(const Duration(milliseconds: 16));
    for (var i = 0; i < 12; i++) {
      await f1.moveBy(const Offset(-6, 0));
      await f2.moveBy(const Offset(6, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await f1.up();
    await f2.up();
    await pumpFor(tester, total: const Duration(milliseconds: 600));
    final pct = tester
        .widgetList<Text>(find.descendant(
            of: find.byKey(const Key('relmap-zoom')),
            matching: find.byType(Text)))
        .map((t) => t.data ?? '')
        .firstWhere((s) => s.endsWith('%'));
    final pinched = int.parse(pct.replaceAll('%', ''));
    debugPrint('DEVICE-RUN F-222 pinch ${(z * 100).round()}% → $pinched%, '
        'labels $shown → ${labels().evaluate().length}');
    expect(pinched, greaterThan((z * 100 * 1.5).round()),
        reason: 'a pinch zooms');
    expect(labels().evaluate().length, greaterThanOrEqualTo(shown));
    expect(find.text('Open shelf'), findsNothing,
        reason: 'a pinch selects nothing');
    // The figure re-fits.
    await tester.tap(find.byKey(const Key('relmap-zoom')));
    await pumpFor(tester, total: const Duration(milliseconds: 600));
    expect(find.text('${(z * 100).round()}%'), findsOneWidget);
    expect((tester.getCenter(label) - labelAt).distance, lessThan(1.5),
        reason: 'the fit is where the map opened');

    // ── Open shelf, and See on map brings the focus back ──────────────────
    // The label's own press target: the Positioned's box is laid out before
    // its centring translation, so its centre is the label's corner.
    await tester.tap(find.byKey(Key('relmap-node-$recipesKey')));
    await pumpFor(tester, total: const Duration(milliseconds: 800));
    final openShelf = find.widgetWithText(KitButton, 'Open shelf');
    await tester.ensureVisible(openShelf);
    await pumpFor(tester, total: const Duration(milliseconds: 400));
    await tester.tap(openShelf);
    await pumpFor(tester, total: const Duration(seconds: 2));
    expect(router.state.matchedLocation, '/shelves/seed-tag-recipes');
    await _dropHead(tester);
    final seeOnMap = find.widgetWithText(KitAlsoButton, 'See on map');
    expect(seeOnMap, findsOneWidget);
    await tester.tap(seeOnMap);
    await pumpFor(tester, total: const Duration(seconds: 2));
    expect(router.state.matchedLocation, '/shelves/map');
    expect(router.routerDelegate.currentConfiguration.uri.toString(),
        '/shelves/map', reason: 'the focus rode navigation state (INV-25b)');
    expect(find.text('SHELF'), findsOneWidget);
    expect(find.text('VOLUMES · 2'), findsOneWidget);

    // ── Grid on the map: the choice written, then the index in Grid ───────
    final onMap = find.byType(KitShelvesViewToggle);
    await tester.ensureVisible(onMap);
    await pumpFor(tester, total: const Duration(milliseconds: 400));
    await tester.tap(find.descendant(of: onMap, matching: find.text('Grid')));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 200));
      if (find.byType(KitShelfCovers).evaluate().isNotEmpty) break;
    }
    expect(router.state.matchedLocation, '/shelves');
    expect(LocalFlags.sourceView.value, 'grid');
    expect(find.byType(KitShelfCovers), findsOneWidget);
    // Back as found.
    await LocalFlags.setSourceView('list');
    await pumpFor(tester, total: const Duration(milliseconds: 600));
  });

  testWidgets("shelves List/Grid, a shelf's sheet, Search's filters sheet, "
      "Ask's composer growing to seven lines", (tester) async {
    // F-143 (direction D: library.md §Composition — Shelves and a shelf,
    // search.md and ask.md §Composition; kit §30 §32 §38). Real taps on the
    // phone's chrome: the tab bar's centre, the running heads, the switches.
    final router = await pumpApp(tester);
    final view = tester.view.physicalSize / tester.view.devicePixelRatio;

    // ── Shelves: List / Grid, the running head ─────────────────────────────
    router.go('/shelves');
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 200));
      if (find.byType(KitShelfCatalogue).evaluate().isNotEmpty) break;
    }
    await pumpFor(tester, total: const Duration(milliseconds: 800));
    expect(
        find.descendant(
            of: find.byType(KitTabBar), matching: find.text('New shelf')),
        findsOneWidget,
        reason: "the page's action is the tab bar's centre");
    debugPrint('DEVICE-RUN F-143 shelves head "${_peekText(tester)}"');
    // The seed's tree order is Stories, Finance, Recipes (web's frame:
    // *Stories 1 of 4*), then Unshelved.
    expect(_peekText(tester), contains('Stories'),
        reason: 'the shelf in view, first');
    expect(_peekText(tester), contains('1 of 4'),
        reason: 'three shelves and Unshelved');

    // List → Grid → List: one app-wide choice, written before it moves.
    // The shelves' switch (kit §32, 5.107.0): List · Grid · Map.
    final toggle = find.byType(KitShelvesViewToggle);
    await tester.ensureVisible(toggle);
    await pumpFor(tester, total: const Duration(milliseconds: 400));
    await tester.tap(find.descendant(of: toggle, matching: find.text('Grid')));
    await pumpFor(tester, total: const Duration(seconds: 1));
    expect(find.byType(KitShelfCovers), findsOneWidget);
    expect(find.byType(KitShelfCatalogue), findsNothing);
    expect(LocalFlags.sourceView.value, 'grid');
    debugPrint('DEVICE-RUN F-143 shelves Grid: '
        '${find.byType(KitCover).evaluate().length} covers');
    await tester.tap(find.descendant(of: toggle, matching: find.text('List')));
    await pumpFor(tester, total: const Duration(seconds: 1));
    expect(find.byType(KitShelfCatalogue), findsOneWidget);
    expect(LocalFlags.sourceView.value, 'list');

    // The running head drops; choosing Recipes moves the page and folds it.
    await _dropHead(tester);
    final recipes =
        find.byKey(const ValueKey('shelves-sheet-seed-tag-recipes'));
    expect(recipes.hitTestable(), findsOneWidget,
        reason: 'the dropped sheet lists the shelves');
    await tester.tap(recipes);
    await pumpFor(tester, total: const Duration(seconds: 2));
    expect(recipes.hitTestable(), findsNothing,
        reason: 'choosing a shelf folds the running head');
    debugPrint('DEVICE-RUN F-143 shelves head after Recipes '
        '"${_peekText(tester)}"');
    expect(_peekText(tester), isNot(contains('1 of 4')),
        reason: 'the page moved on from Stories');

    // ── A shelf's sheet ────────────────────────────────────────────────────
    router.go('/shelves/seed-tag-recipes');
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 200));
      if (find.text('ALL SHELVES').evaluate().isNotEmpty) break;
    }
    await pumpFor(tester, total: const Duration(seconds: 1));
    expect(
        find.descendant(
            of: find.byType(KitTabBar), matching: find.text('Ask shelf')),
        findsOneWidget);
    debugPrint('DEVICE-RUN F-143 shelf head "${_peekText(tester)}"');
    expect(_peekText(tester), contains('Recipes'));
    expect(_peekText(tester), contains('RECENT'));
    await _dropHead(tester);
    // In the running head the mark is not drawn (the masthead says it);
    // Order, Sub-shelves, The shelf and Also are, in that order.
    expect(find.byKey(const ValueKey('shelf-identity')), findsNothing);
    final order = ['ORDER', 'SUB-SHELVES', 'THE SHELF', 'ALSO'];
    for (var i = 1; i < order.length; i++) {
      expect(tester.getTopLeft(find.text(order[i]).hitTestable()).dy,
          greaterThan(tester.getTopLeft(find.text(order[i - 1])).dy));
    }
    expect(find.byKey(const ValueKey('sub-shelf-seed-tag-baking')),
        findsOneWidget);
    // What changes the shelf is Edit shelf, all of it (2026-12-23); the
    // Also opens it.
    final also = tester
        .widgetList<KitAlsoButton>(find.byType(KitAlsoButton))
        .map((b) => b.label)
        .toList();
    debugPrint('DEVICE-RUN F-143 shelf Also: $also');
    expect(also, ['Edit shelf', 'See on map']);
    // Order: A–Z moves the volumes and the head's meta; the switch stays
    // where the reader is (it is not a row the page folds on).
    await tester.tap(find.text('A–Z').hitTestable());
    await pumpFor(tester, total: const Duration(seconds: 1));
    expect(_peekText(tester), contains('A–Z'));
    // New sub-shelf opens the create form ABOVE the running head (W3's
    // FOUND 1: a sheet under the head took no taps), with Inside set.
    await tester.tap(find.text('New sub-shelf').hitTestable());
    await pumpFor(tester, total: const Duration(seconds: 1));
    // The form's own fields: since F-220 the shelf page has a note
    // composer of its own, a TextField the form never owned.
    final nameField = find
        .descendant(
            of: find.byType(ShelfFormFields), matching: find.byType(TextField))
        .hitTestable();
    expect(nameField, findsWidgets,
        reason: "the create form's field is on top and takes a tap");
    expect(find.textContaining('Recipes').hitTestable(), findsWidgets,
        reason: 'Inside is this shelf');
    // The form's field raises the keyboard on a device, which covers the
    // form's foot: put it away, then bring Cancel on and press it.
    FocusManager.instance.primaryFocus?.unfocus();
    await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
    await pumpFor(tester, total: const Duration(milliseconds: 800));
    final cancel = find.widgetWithText(KitButton, 'Cancel').first;
    await tester.ensureVisible(cancel);
    await pumpFor(tester, total: const Duration(milliseconds: 400));
    await tester.tap(cancel);
    await pumpFor(tester, total: const Duration(seconds: 1));
    expect(nameField, findsNothing, reason: 'Cancel closed the form');

    // ── Nested shelves (F-131's device proof, folded into F-143) ───────────
    // A sub-shelf from the sheet's Sub-shelves; its crumb names the parent.
    await _dropHead(tester);
    await tester.tap(find
        .byKey(const ValueKey('sub-shelf-seed-tag-baking'))
        .hitTestable());
    await pumpFor(tester, total: const Duration(seconds: 2));
    expect(router.state.matchedLocation, '/shelves/seed-tag-baking');
    expect(find.text('RECIPES'), findsOneWidget,
        reason: 'the crumb: All shelves, then Recipes');
    debugPrint('DEVICE-RUN F-143 sub-shelf head "${_peekText(tester)}"');
    expect(_peekText(tester), contains('RECENT'),
        reason: 'a shelf opened in place starts on its own order — the A–Z '
            'chosen on Recipes must not carry over (the first run, 18:4xZ)');
    // Move into, write before you move: Finance into Recipes, and back.
    router.go('/shelves/seed-tag-finance');
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 200));
      if (find.text('ALL SHELVES').evaluate().isNotEmpty) break;
    }
    await pumpFor(tester, total: const Duration(seconds: 1));
    expect(find.text('RECIPES'), findsNothing, reason: 'Finance is top level');
    try {
      await _openShelfEdit(tester);
      final select = find.byType(KitShelfSelect);
      await tester.ensureVisible(select);
      await pumpFor(tester, total: const Duration(milliseconds: 400));
      await tester.tap(select);
      await pumpFor(tester, total: const Duration(milliseconds: 800));
      await tester.tap(find.text('Recipes').hitTestable().last);
      await pumpFor(tester, total: const Duration(milliseconds: 600));
      expect(find.text('RECIPES'), findsNothing,
          reason: 'nothing moves until Save');
      await tester.tap(find.text('Save'));
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 200));
        if (find.text('RECIPES').evaluate().isNotEmpty) break;
      }
      debugPrint('DEVICE-RUN F-143 move into: crumb '
          '${find.text('RECIPES').evaluate().length}, refusal '
          '${find.byType(KitFailureInline).evaluate().length}');
      expect(find.text('RECIPES'), findsOneWidget,
          reason: 'the stored parent came back on the subscription: the '
              'crumb names it');
      await _openShelfEdit(tester);
      await tester.ensureVisible(select);
      await pumpFor(tester, total: const Duration(milliseconds: 400));
      await tester.tap(select);
      await pumpFor(tester, total: const Duration(milliseconds: 800));
      await tester.tap(find.text('Top level').hitTestable().last);
      await pumpFor(tester, total: const Duration(milliseconds: 600));
      await tester.tap(find.text('Save'));
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 200));
        if (find.text('RECIPES').evaluate().isEmpty) break;
      }
      expect(find.text('RECIPES'), findsNothing,
          reason: 'back to the top level');
    } finally {
      // Put the seed back, whatever happened above.
      await Api.instance.updateTag('seed-tag-finance', {'parentTagId': null});
    }

    // ── Search's Filters sheet ─────────────────────────────────────────────
    router.go('/search');
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 200));
      if (find.byKey(const ValueKey('search-field')).evaluate().isNotEmpty) {
        break;
      }
    }
    await pumpFor(tester, total: const Duration(milliseconds: 600));
    // The field stays in the masthead on a phone, under the standfirst.
    final field = find.byKey(const ValueKey('search-field'));
    expect(field.hitTestable(), findsOneWidget);
    expect(tester.getTopLeft(field).dy, lessThan(view.height / 2));
    debugPrint('DEVICE-RUN F-143 search head "${_peekText(tester)}"');
    expect(_peekText(tester), contains('All sources'));
    await _dropHead(tester);
    final youtube = find
        .descendant(of: find.byType(KitFacet), matching: find.text('YouTube'))
        .hitTestable();
    expect(youtube, findsOneWidget, reason: 'the Kind facet, dropped');
    expect(find.text('READ AS').hitTestable(), findsOneWidget,
        reason: 'Read as, while generative AI is on');
    // Web's Search passes its sheet no `foldOn`: a kind is chosen in place,
    // the sheet stays dropped, and the line says the new kind.
    await tester.tap(youtube);
    await pumpFor(tester, total: const Duration(seconds: 1));
    debugPrint('DEVICE-RUN F-143 search head after YouTube '
        '"${_peekText(tester)}"');
    expect(_peekText(tester), contains('YouTube'));
    // Put the kind back for whoever searches next, then the line folds it.
    await tester.tap(find
        .descendant(
            of: find.byType(KitFacet), matching: find.text('All sources'))
        .hitTestable());
    await pumpFor(tester, total: const Duration(seconds: 1));
    expect(_peekText(tester), contains('All sources'));
    await tester.tap(find.byKey(const ValueKey('d-peek')));
    await pumpFor(tester, total: const Duration(milliseconds: 750));
    expect(youtube, findsNothing, reason: 'the line folds the running head');

    // ── Ask's composer: one line, then up to 172 and no further ────────────
    router.go('/ask');
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 200));
      if (find.byType(KitGrowField).evaluate().isNotEmpty) break;
    }
    await pumpFor(tester, total: const Duration(milliseconds: 600));
    final grow = find.byType(KitGrowField);
    expect(grow, findsOneWidget);
    final input = find.descendant(of: grow, matching: find.byType(TextField));
    double h() => tester.getSize(input).height;
    final one = h();
    final heights = <int, double>{};
    for (final n in [1, 3, 5, 7, 9]) {
      await tester.enterText(
          input, [for (var i = 1; i <= n; i++) 'Line $i of a question'].join('\n'));
      await pumpFor(tester, total: const Duration(milliseconds: 500));
      heights[n] = h();
    }
    debugPrint('DEVICE-RUN F-143 ask composer heights one=$one $heights');
    expect(one, lessThan(48), reason: 'one line tall while empty');
    expect(heights[3]!, greaterThan(heights[1]!));
    expect(heights[5]!, greaterThan(heights[3]!));
    expect(heights[7]!, lessThanOrEqualTo(172.5),
        reason: 'it grows to about seven lines, 172px');
    expect(heights[9]!, lessThanOrEqualTo(172.5),
        reason: 'then scrolls inside');
    // The composer docks above the tab bar.
    final bar = tester.getTopLeft(find.byType(KitTabBar)).dy;
    expect(tester.getBottomLeft(input).dy, lessThanOrEqualTo(bar),
        reason: 'the composer docks above the tab bar');
    await tester.enterText(input, '');
    await pumpFor(tester, total: const Duration(milliseconds: 400));
  });

  testWidgets('study composes from the kit', (tester) async {
    // Screen 8/11 (QUEUE F-06). The seed holds no study program, so `/study`
    // is the EMPTY state by construction — the same state the web reference
    // frame shows. The program card is reached by CREATING one through the
    // endpoint (INV-04: no client writes `study_programs` directly), and it is
    // deleted again at the end so the next run starts from the same place.
    final router = await pumpApp(tester);
    router.go('/study');
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 200));
      if (find.byType(KitEmptyState).evaluate().isNotEmpty) break;
    }
    await pumpFor(tester, total: const Duration(seconds: 1));

    // §7 — an offer, not an apology: mark, title, standfirst, the rows, and
    // the action that makes one.
    expect(find.byType(KitEmptyState), findsOneWidget);
    expect(find.text('Go deeper on one subject'), findsOneWidget);
    // The three moves, by what they say: in D a ruled list of each move's
    // CONTENT (kit_empty `_MoveGroup.row`), so the KitNumberedMove widgets
    // themselves are never in the tree.
    for (final title in ['One subject at a time',
        'It arrives as its own session', 'Recall first, then grade yourself']) {
      expect(find.text(title), findsOneWidget, reason: 'no "$title" move');
    }
    expect(find.text('New program'), findsWidgets);
    expect(find.byType(Card), findsNothing);
    expect(find.byType(ListTile), findsNothing);
    expect(find.byType(SwitchListTile), findsNothing);

    // ── a program, made the only way a client may make one ──────────────
    final created = await Api.instance.createStudyProgram({
      'title': 'Device run — braising',
      'documentIds': ['seed-doc-article-complete'],
      'deliveryTime': '07:00',
      // 2.29.0: a client that sends `deliveryTime` sends `timezone` with it.
      'timezone': 'America/Chicago',
      'frequency': 'daily',
    });
    // `{created: true, program: {...}}` — the id is the program's own, not a
    // `programId` at the top level (fixture `study-programs:create`).
    final programId = (created['program'] as Map?)?['id'] as String?;

    // The delete is in a finally that covers the id assertion too: a run that
    // creates a program and then fails before its teardown leaves the program
    // BEHIND, and the next run's empty state — which the seed guarantees — is
    // gone. That is not a flake in the next run, it is this one's litter.
    try {
      expect(programId, isNotNull,
          reason: 'the endpoint returns the new program');
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 200));
        if (find.text('Device run — braising').evaluate().isNotEmpty) break;
      }
      await pumpFor(tester, total: const Duration(seconds: 1));

      // §Composition in D (F-145) — the masthead with the `Deep study · N
      // programs · N on` folio, then the programs as a ruled register: no
      // card.
      expect(find.byType(KitMasthead), findsOneWidget);
      expect(find.textContaining('DEEP STUDY\u00a0· 1 PROGRAM'), findsOneWidget);
      expect(find.text('Study Programs'), findsOneWidget);
      expect(find.text('Device run — braising'), findsOneWidget);
      expect(find.byType(KitCard), findsNothing);

      // Every figure is a STORED field: progress is introduced_count of
      // unit_count, and the schedule is rendered from what was read — the
      // seed program was created with 07:00 America/Chicago above.
      expect(find.textContaining('passages introduced'), findsOneWidget);
      expect(find.textContaining('Daily at 07:00 · Chicago'), findsOneWidget);

      // A just-created program has NO `material_runway`, so it carries no
      // §12 notice. Absent is not zero: a client defaulting it would put "no
      // new material left" on the first thing this reader ever sees.
      expect(find.byType(KitNotice), findsNothing,
          reason: 'absent runway ⇒ no notice (4.7.0, ADR-043)');

      expect(find.text('Study now'), findsOneWidget);
      expect(find.byType(KitSwitch), findsOneWidget);
      // The card is web's `.st-prog` (68a3c0d): its status is `.st-chip`
      // (KitStudyChip), not the generic §6.2 pill.
      expect(find.byType(KitProgramCard), findsOneWidget);
      expect(find.byType(KitStudyChip), findsOneWidget);
      expect(find.byType(Card), findsNothing);
      expect(find.byType(ListTile), findsNothing);
      expect(find.bySubtype<SnackBar>(), findsNothing);
    } finally {
      if (programId != null) {
        await Api.instance.deleteStudyProgram(programId);
      }
    }

    // …and the empty state comes back, from the same subscription.
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 200));
      if (find.byType(KitEmptyState).evaluate().isNotEmpty) break;
    }
    expect(find.byType(KitEmptyState), findsOneWidget);
  });

  // F-148 (5.45.0): How Deep Study Works is reached from Study — the masthead's
  // standfirst link and the empty state's button — and its New program opens
  // the editor; a session on a phone (narrower than 1024) draws no key hint.
  // Writes one session through the emulator REST and deletes it again.
  testWidgets('How Deep Study Works opens from Study, its New program opens '
      'the editor, and a phone session draws no key hint', (tester) async {
    Future<void> waitFor(Finder f, String what, {int seconds = 20}) async {
      for (var i = 0; i < seconds * 4 && f.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(f, findsWidgets, reason: 'never drew $what');
    }

    KitPageTools.instance.reset();
    final router = await pumpApp(tester);
    router.go('/study');
    await waitFor(find.byType(KitEmptyState), 'the study empty state');
    await pumpFor(tester, total: const Duration(seconds: 1));
    expect(find.text('How deep study works'), findsNWidgets(2),
        reason: 'the standfirst link and the empty state\'s button');

    // The empty state's button.
    final button = find.widgetWithText(KitButton, 'How deep study works');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await waitFor(find.text('How Deep Study Works'), 'the page');
    await pumpFor(tester, total: const Duration(seconds: 1));
    expect(find.textContaining('Up to ten finished documents'), findsOneWidget);
    expect(find.textContaining('fifty'), findsNothing);
    expect(find.textContaining('DEEP STUDY · HOW IT WORKS'), findsOneWidget);

    // Its New program opens the editor on a new program.
    final make = find.widgetWithText(KitButton, 'New program');
    await tester.ensureVisible(make.last);
    await tester.tap(make.last);
    await waitFor(find.text('A New Program'), 'the program editor');

    // The masthead's link, then the crumb back.
    router.go('/study');
    await waitFor(find.byType(KitEmptyState), 'the study empty state again');
    await pumpFor(tester, total: const Duration(seconds: 1));
    await tester.tap(find.text('How deep study works').first);
    await waitFor(find.text('How Deep Study Works'), 'the page, from the link');
    await tester.tap(find.byType(KitDBackControl));
    await waitFor(find.byType(KitEmptyState), 'Study, from the crumb');

    // A phone session: no key hint, anywhere.
    const port = String.fromEnvironment('EMULATOR_FIRESTORE_PORT',
        defaultValue: '8080');
    final rest = Dio(BaseOptions(
      baseUrl: 'http://127.0.0.1:$port/v1/projects/noteletter-7a111'
          '/databases/(default)/documents',
      headers: {'Authorization': 'Bearer owner'},
      validateStatus: (_) => true,
    ));
    Map<String, dynamic> str(String v) => {'stringValue': v};
    final uid = FirebaseAuth.instance.currentUser!.uid;
    final sessionId = 'f148-${DateTime.now().millisecondsSinceEpoch}';
    Map<String, dynamic> q(String id, String question, String answer) => {
          'mapValue': {
            'fields': {'qid': str(id), 'question': str(question), 'answer': str(answer)},
          },
        };
    try {
      final wrote = await rest.patch('/study_sessions/$sessionId', data: {
        'fields': {
          'user_id': str(uid),
          'program_id': str('f148-program'),
          'program_title': str('F-148 — braising'),
          'status': str('sent'),
          'trigger': str('manual'),
          'generated_at': {'timestampValue': DateTime.now().toUtc().toIso8601String()},
          'new_count': {'integerValue': '1'},
          'review_count': {'integerValue': '0'},
          'responses': {'mapValue': {'fields': <String, dynamic>{}}},
          'items': {
            'arrayValue': {
              'values': [
                {
                  'mapValue': {
                    'fields': {
                      'item_id': str('f148-i1'),
                      'chunk_id': str(''),
                      'document_id': str('seed-doc-article-complete'),
                      'kind': str('new'),
                      'title': str('Pasta Fundamentals'),
                      'excerpt_html': str(''),
                      'questions': {
                        'arrayValue': {
                          'values': [q('f148-q1', 'When is the water salted?', 'Before the pasta goes in.')],
                        },
                      },
                    },
                  },
                },
              ],
            },
          },
        },
      });
      expect(wrote.statusCode, 200, reason: 'the session write: ${wrote.data}');
      router.go('/study/session/$sessionId');
      await waitFor(find.text('When is the water salted?'), 'the question');
      await pumpFor(tester, total: const Duration(seconds: 1));
      expect(MediaQuery.sizeOf(tester.element(find.byType(KitDPage))).width,
          lessThan(1024));
      expect(find.text('space'), findsNothing, reason: 'Show answer carries no key');
      expect(find.text('Space'), findsNothing, reason: 'the sheet has no Keys');
      await tester.tap(find.text('Show answer').first);
      await pumpFor(tester, total: const Duration(seconds: 1));
      expect(find.text('Before the pasta goes in.'), findsOneWidget);
      expect(find.text('Keys 1–4 grade, space reveals.'), findsNothing);
      expect(find.text('Again'), findsOneWidget);
    } finally {
      await rest.delete('/study_sessions/$sessionId');
    }
  });

  // F-153 / F-154 (5.49.0, spec/features/study-entry-points.md): Home's study
  // band opens THAT session, and the source page's *Study this* pushes the
  // new-program editor pre-filled — its crumb names the source and pops back
  // to it — with nothing written (the program count is read before and after).
  // Writes one session through the emulator REST and deletes it again.
  testWidgets('Home\'s study band opens its session, and Study this opens the '
      'pre-filled editor that writes nothing (F-153, F-154)', (tester) async {
    Future<void> waitFor(Finder f, String what, {int seconds = 20}) async {
      for (var i = 0; i < seconds * 4 && f.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(f, findsWidgets, reason: 'never drew $what');
    }

    const port = String.fromEnvironment('EMULATOR_FIRESTORE_PORT',
        defaultValue: '8080');
    final rest = Dio(BaseOptions(
      baseUrl: 'http://127.0.0.1:$port/v1/projects/noteletter-7a111'
          '/databases/(default)/documents',
      headers: {'Authorization': 'Bearer owner'},
      validateStatus: (_) => true,
    ));
    Map<String, dynamic> str(String v) => {'stringValue': v};
    Map<String, dynamic> q(String id, String question, String answer) => {
          'mapValue': {
            'fields': {'qid': str(id), 'question': str(question), 'answer': str(answer)},
          },
        };
    Map<String, dynamic> item(String id, String kind, List<Map<String, dynamic>> qs) => {
          'mapValue': {
            'fields': {
              'item_id': str(id),
              'chunk_id': str(''),
              'document_id': str('seed-doc-article-complete'),
              'kind': str(kind),
              'title': str('Pasta Fundamentals'),
              'excerpt_html': str(''),
              'questions': {'arrayValue': {'values': qs}},
            },
          },
        };
    Future<int> programs() async {
      final r = await rest.get('/study_programs', queryParameters: {'pageSize': 300});
      return ((r.data as Map)['documents'] as List?)?.length ?? 0;
    }

    KitPageTools.instance.reset();
    final router = await pumpApp(tester);
    final uid = FirebaseAuth.instance.currentUser!.uid;
    final sessionId = 'f153-${DateTime.now().millisecondsSinceEpoch}';
    try {
      final wrote = await rest.patch('/study_sessions/$sessionId', data: {
        'fields': {
          'user_id': str(uid),
          'program_id': str('f153-program'),
          'program_title': str('F-153 — knife skills'),
          'status': str('sent'),
          'trigger': str('scheduled'),
          'generated_at': {'timestampValue': DateTime.now().toUtc().toIso8601String()},
          'new_count': {'integerValue': '1'},
          'review_count': {'integerValue': '1'},
          'responses': {'mapValue': {'fields': <String, dynamic>{}}},
          'items': {
            'arrayValue': {
              'values': [
                item('f153-i1', 'new', [
                  q('f153-q1', 'How is a chef\'s knife held?', 'By the blade, in a pinch grip.'),
                  q('f153-q2', 'Which hand guides?', 'The other, in a claw.'),
                ]),
                item('f153-i2', 'review', [q('f153-q3', 'When is it honed?', 'Before each use.')]),
              ],
            },
          },
        },
      });
      expect(wrote.statusCode, 200, reason: 'the session write: ${wrote.data}');

      // F-153: the band under the letter, its words, and its button.
      router.go('/');
      final band = find.byKey(const ValueKey('hm-due'));
      await waitFor(band, 'the study band');
      await pumpFor(tester, total: const Duration(seconds: 1));
      expect(find.descendant(of: band, matching: find.text('F-153 — knife skills')), findsOneWidget);
      expect(
        find.descendant(
          of: band,
          matching: find.text('3 questions waiting — 2 new, 1 due for review', findRichText: true),
        ),
        findsOneWidget,
      );
      final start = find.descendant(of: band, matching: find.text('Start the session'));
      await tester.ensureVisible(start);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(start);
      await waitFor(find.text('How is a chef\'s knife held?'), 'the session itself');

      // F-154: Study this on the source page, pushed, pre-filled, writing nothing.
      final before = await programs();
      router.go('/reader/seed-doc-pdf-complete');
      await waitFor(find.byKey(const ValueKey('rx-page')), 'the source page');
      await pumpFor(tester, total: const Duration(seconds: 2));
      final peek = find.byKey(const ValueKey('d-peek'));
      if (peek.evaluate().isNotEmpty) {
        await tester.tap(peek);
        await pumpFor(tester, total: const Duration(milliseconds: 600));
      }
      final row = find.descendant(
          of: find.byType(KitAlsoButton), matching: find.text('Study this'));
      await waitFor(row, 'Study this in the Also');
      await tester.ensureVisible(row);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(row);
      await waitFor(find.text('A New Program'), 'the editor');
      await pumpFor(tester, total: const Duration(seconds: 1));
      expect(find.text(studyStartedFrom), findsOneWidget);
      expect(find.text('1 of 10 chosen'), findsOneWidget);
      final name = tester.widget<EditableText>(find.byType(EditableText).first);
      expect(name.controller.text, isNotEmpty, reason: 'named after the source');
      final crumb = find.byType(KitDBackControl);
      expect(crumb, findsOneWidget);
      expect(find.descendant(of: crumb, matching: find.text(name.controller.text.toUpperCase())),
          findsOneWidget, reason: 'the crumb names the source');
      await tester.tap(crumb);
      await waitFor(find.byKey(const ValueKey('rx-page')), 'the source page, popped back to');
      expect(await programs(), before, reason: 'nothing was written');
    } finally {
      await rest.delete('/study_sessions/$sessionId');
    }
  });

  // ── First-run onboarding (2.27.0; `screens/onboarding.md`) ─────────────────
  //
  // LAST in the file, and it signs a DIFFERENT user in — a throwaway account
  // created here, because the gate's whole subject is an account with nothing
  // in it and the seed user has a library. Driving it with the replay control
  // instead would prove the replay door and say nothing about the gate, which
  // is the half that can be wrong in both directions: shown to a returning
  // reader for a frame, or never shown at all.
  //
  // `nl-onboarded` is a DEVICE flag, not an account one, so a fresh account on
  // a device that has onboarded correctly sees no wizard. The flag is cleared
  // here to put the device in first-run condition — that is the gate's stated
  // precondition, not a nudge toward green.
  // F-72 (4.100.0, ADR-135, INV-30): For your review is reached from the
  // drawer — under Home, carrying §1.2's attention count — and a failed source
  // leaves it by DISMISS, which changes nothing but `review_dismissed_at`. The
  // row leaves when the subscription says so, never on the press (write before
  // you move). Mutates the seed: run it after the screenshot holds.
  testWidgets('signs in, opens For your review from the drawer, dismisses a failed source',
      (tester) async {
    final router = await pumpApp(tester);
    router.go('/');
    for (var i = 0; i < 60; i++) {
      if (findKitIcon(Icons.menu).evaluate().isNotEmpty) break;
      await tester.pump(const Duration(milliseconds: 200));
    }
    await tester.tap(findKitIcon(Icons.menu));
    await pumpFor(tester, total: const Duration(seconds: 2));
    final item = find.widgetWithText(KitNavItem, 'For your review');
    expect(item, findsOneWidget,
        reason: 'For your review is not in the rail under Home');
    // The rail's count is measured (the dash is INV-30's unmeasured state).
    final countBefore = tester.widget<KitNavItem>(item).badge;
    expect(countBefore, isNotNull,
        reason: 'the seed has sources that need the reader; the rail says none');
    await tester.tap(item);
    await pumpFor(tester, total: const Duration(seconds: 3));
    expect(router.state.matchedLocation, '/review');
    expect(find.textContaining(RegExp(r'^Sources that need you', caseSensitive: false)),
        findsOneWidget);

    final rows = find.byType(ProcessingRow);
    for (var i = 0; i < 40; i++) {
      if (rows.evaluate().isNotEmpty) break;
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(rows, findsWidgets, reason: 'no source needs the reader — check the seed');
    final first = tester.widget<ProcessingRow>(rows.first);
    final key = find.byKey(ValueKey('review-src-${first.doc.id}'));
    final dismiss = find.descendant(of: key, matching: find.text('Dismiss'));
    await tester.ensureVisible(dismiss);
    await pumpFor(tester, total: const Duration(seconds: 1));
    await tester.tap(dismiss);
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 250));
      if (key.evaluate().isEmpty) break;
    }
    expect(key, findsNothing,
        reason: 'the dismissed source is still on For your review');
    expect(find.byType(KitFailureInline), findsNothing,
        reason: 'the dismiss was refused');
    // Dismissing never deletes: the source is still in the Library.
    final stillThere = await FirebaseFirestore.instance
        .collection('documents')
        .doc(first.doc.id)
        .get();
    expect(stillThere.exists, isTrue);
    expect(stillThere.data()?['review_dismissed_at'], isNotNull);
  });

  // F-228 (features/proposal-open-source.md, UI-only at 5.110.0): every
  // source a proposal's review names opens from it, and the way back lands on
  // the same review as the reader left it. The Reader is PUSHED onto the stack
  // that holds the sheet, so Back pops to the sheet with nothing held — the
  // run proves the sheet is on that stack below the Reader, not closed by the
  // push, and not ABOVE it (on the root navigator the Reader opened under it).
  // The stored proposals are web's review-* shots' (integration_test/
  // review_tasks.dart), written through the owner REST and deleted after.
  testWidgets(
      "in For your review, open a shelf backfill's review, uncheck one source "
      'and press Open source on another: its source page opens; Back returns '
      'to the same review with that source still unchecked. A syllabus '
      "plan's sheet ends its sub-line with Open source on the syllabus; a "
      "reorganization's sheet names its document with Open source beside it",
      (tester) async {
    const pasta = 'seed-doc-article-complete';
    const rye = 'seed-doc-youtube-complete';
    Future<void> waitFor(Finder f, String why, {int ticks = 60}) async {
      for (var i = 0; i < ticks && f.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(f, findsWidgets, reason: why);
    }

    Future<void> openReview(String id) async {
      final row = find.byKey(ValueKey('task-$id'));
      await waitFor(row, 'For your review never listed $id');
      final review = find.descendant(of: row, matching: find.text('Review'));
      await tester.ensureVisible(review);
      await pumpFor(tester, total: const Duration(seconds: 1));
      await tester.tap(review);
      await pumpFor(tester, total: const Duration(seconds: 2));
    }

    bool checked(String id) => tester
        .widget<KitCheckRow>(find.byKey(ValueKey('backfill-row-$id'),
            skipOffstage: false))
        .value;
    KitSourceLink link(String key) => tester.widget<KitSourceLink>(
        find.descendant(
            of: find.byKey(ValueKey(key)),
            matching: find.byType(KitSourceLink)));

    try {
      final backfill = await putReviewTask('review-backfill');
      final router = await pumpApp(tester);
      router.go('/review');
      await pumpFor(tester, total: const Duration(seconds: 3));

      // ── the backfill review: uncheck Pasta, open Rye ──
      await openReview(backfill);
      await waitFor(find.byKey(const ValueKey('backfill-row-$pasta')),
          'the backfill review did not open');
      expect(link('backfill-open-$pasta').docId, pasta);
      expect(link('backfill-open-$rye').docId, rye);
      await tester.tap(find.byKey(const ValueKey('backfill-row-$pasta')));
      await pumpFor(tester, total: const Duration(seconds: 1));
      expect(checked(pasta), isFalse, reason: 'the reader unchecked Pasta');
      expect(find.text('File 1 source'), findsOneWidget);

      final open = find.byKey(const ValueKey('backfill-open-$rye'));
      await tester.ensureVisible(open);
      await pumpFor(tester, total: const Duration(seconds: 1));
      await tester.tap(open);
      final back = find.byWidgetPredicate(
          (w) => w is KitDBackControl && w.label == 'For your review');
      await waitFor(back, "the source page's way back does not name For your "
          'review', ticks: 80);
      expect(router.state.matchedLocation, '/reader/$rye',
          reason: 'its source page opened');
      expect(find.byType(ShelfBackfillReview), findsNothing,
          reason: 'the Reader is on top of the sheet, not under it');
      expect(find.byType(ShelfBackfillReview, skipOffstage: false),
          findsOneWidget,
          reason: 'the sheet is on the stack below the Reader, not closed');
      debugPrint('DEVICE-RUN F-228 Reader over the review: '
          '${router.state.matchedLocation}, back "For your review", sheet '
          'below it');
      await pumpFor(tester, total: const Duration(seconds: 2));

      await tester.tap(back);
      await waitFor(find.byType(ShelfBackfillReview),
          'Back did not return to the review', ticks: 40);
      await pumpFor(tester, total: const Duration(seconds: 1));
      expect(router.state.matchedLocation, '/review');
      expect(checked(pasta), isFalse,
          reason: 'the unchecked source is still unchecked');
      expect(checked(rye), isTrue);
      expect(find.text('File 1 source'), findsOneWidget);
      debugPrint('DEVICE-RUN F-228 back on /review: Pasta unchecked, Rye '
          'checked, "File 1 source"');
      await tester.tap(find.descendant(
          of: find.byType(ShelfBackfillReview), matching: find.text('Not now')));
      await pumpFor(tester, total: const Duration(seconds: 2));
      expect(find.byType(ShelfBackfillReview), findsNothing);

      // ── the syllabus plan: Open source ends the sub-line ──
      final syllabus = await putReviewTask('review-syllabus');
      await openReview(syllabus);
      final syl = find.byKey(const ValueKey('syllabus-open-source'));
      await waitFor(syl, 'the syllabus sheet has no Open source');
      expect(link('syllabus-open-source').docId, 'seed-doc-pdf-complete');
      final sub = find.ancestor(
          of: syl,
          matching: find.byWidgetPredicate((w) =>
              w is Text &&
              (w.textSpan?.toPlainText() ?? '').startsWith(
                  'Read from Course syllabus. Nothing changes until you '
                  'apply it.')));
      expect(sub, findsOneWidget,
          reason: 'Open source is at the end of the sub-line');
      await tester.tap(find.byTooltip('Close').last);
      await pumpFor(tester, total: const Duration(seconds: 2));
      expect(syl, findsNothing);

      // ── the reorganization: its document named, Open source beside it ──
      final reorg = await putReviewTask('review-reorg');
      await openReview(reorg);
      final ro = find.byKey(const ValueKey('reorg-open-source'));
      await waitFor(ro, 'the reorganize sheet has no Open source');
      expect(link('reorg-open-source').docId, pasta);
      final title = find.descendant(
          of: find.byType(ReorganizeSheet),
          matching: find.text('Pasta Fundamentals'));
      expect(title, findsOneWidget, reason: 'the sheet names its document');
      expect((tester.getCenter(ro).dy - tester.getCenter(title).dy).abs(),
          lessThan(12),
          reason: 'Open source stands beside the title');
      expect(tester.getTopLeft(ro).dx, greaterThan(tester.getTopRight(title).dx));
      debugPrint('DEVICE-RUN F-228 reorg names "Pasta Fundamentals" with Open '
          'source beside it; syllabus sub-line ends with Open source');
      await tester.tap(find.descendant(
          of: find.byType(ReorganizeSheet), matching: find.text('Cancel')));
      await pumpFor(tester, total: const Duration(seconds: 2));
    } finally {
      for (final shot in ['review-backfill', 'review-syllabus', 'review-reorg']) {
        await deleteReviewTask(shot);
      }
    }
  });

  testWidgets('a first-run account sees the wizard', (tester) async {
    final seed = FirebaseAuth.instance.currentUser;
    final email = 'firstrun-${DateTime.now().microsecondsSinceEpoch}@noteletter.test';
    await FirebaseAuth.instance
        .createUserWithEmailAndPassword(email: email, password: 'first-run-1');
    await LocalFlags.setOnboarded(false);
    try {
      await pumpApp(tester);
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 250));
        if (find.byType(OnboardingWizard).evaluate().isNotEmpty) break;
      }

      expect(find.byType(OnboardingWizard), findsOneWidget,
          reason: 'an account with an empty first snapshot gets first-run');
      // Its OWN frame: the app shell is not under it, and neither is the
      // INV-22 footer — the wizard is composed around the shell, not inside
      // it (`router.dart`).
      expect(find.byType(KitSupportFooter), findsNothing);

      // The rail's required parts (§Composition): the brand lockup, and the
      // step list. Below the compact width the rail is a header carrying the
      // brand and a progress line, which is the reference's own <900px form.
      expect(find.byType(KitBrand), findsOneWidget);
      expect(find.textContaining('Step 1 of 6'), findsOneWidget);

      // The welcome step: mark, folio, the accent-claused title, standfirst,
      // onboarding's own `.ob-rule` (not §2.1's two bars, F-80 (4)), and the
      // three moves.
      expect(find.byType(ChapterOpening), findsOneWidget);
      expect(find.byType(ChapterRule), findsNothing);
      expect(find.textContaining('SETTING UP · A FEW MINUTES'), findsOneWidget);
      expect(find.textContaining('Welcome to'), findsWidgets);
      expect(find.byType(KitNumberedMove), findsNWidgets(3));

      // The footer: an escape and an advance, both required parts.
      expect(find.text('Skip setup'), findsOneWidget);
      expect(find.widgetWithText(KitButton, 'Begin'), findsOneWidget);

      // Advancing reaches step 01, and its real drop zone — the wizard adds
      // sources through the ingest path, not a simulated one.
      await tester.tap(find.widgetWithText(KitButton, 'Begin'));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(find.byType(KitDropZone), findsOneWidget);
      expect(find.textContaining('№ 01 · OF 04'), findsOneWidget);

      // Skipping is a decision: it sets the same flag finishing does, and the
      // app is behind it immediately. Nothing was written to the account.
      await tester.tap(find.text('Skip setup'));
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 250));
        if (find.byType(OnboardingWizard).evaluate().isEmpty) break;
      }
      expect(find.byType(OnboardingWizard), findsNothing);
      expect(LocalFlags.onboarded.value, isTrue);
    } finally {
      // Put the device and the session back: this file's other tests are the
      // seed user's, and a left-over throwaway session would make whichever
      // ran next a test of an empty account.
      await FirebaseAuth.instance.currentUser?.delete();
      await LocalFlags.setOnboarded(false);
      if (seed != null) {
        await FirebaseAuth.instance.signInWithEmailAndPassword(
            email: seedEmail, password: seedPassword);
      }
    }
  });

  // F-36 · settings.md §Plan row (4.79.0, ADR-113, INV-28). The Tier-1 suite
  // proves the WORDS over the captured fixtures; this proves the row is on the
  // screen, drawing what the endpoint measured, and that the §12 notice's one
  // action goes where it says.
  //
  // The cap is driven by writing `config/plans` — a document no client may read
  // or write (INV-28), so it goes in through the emulator's REST API with the
  // `owner` bearer, the same bypass the harness and theme-shots.mjs use.
  //
  // `_plan_limits()` caches that document for 60s PER BACKEND INSTANCE, so a
  // write is not visible to the next request: the poll below is that TTL, not
  // slack. Racing it would make this test pass or fail on where in the minute
  // it happened to start.
  testWidgets(
      "Settings shows the Plan row with the endpoint's figures; a free account "
      'at a cap of 1 shows the §12 notice and its one action opens support',
      (tester) async {
    const port = String.fromEnvironment('EMULATOR_FIRESTORE_PORT',
        defaultValue: '8080');
    final rest = Dio(BaseOptions(
      baseUrl: 'http://127.0.0.1:$port/v1/projects/noteletter-7a111'
          '/databases/(default)/documents',
      headers: {'Authorization': 'Bearer owner'},
      validateStatus: (_) => true,
    ));
    Future<void> writeCap(int maxDocuments) => rest.patch('/config/plans', data: {
          'fields': {
            'free': {
              'mapValue': {
                'fields': {
                  'max_documents': {'integerValue': '$maxDocuments'},
                  'max_ingests_per_month': {'integerValue': '40'},
                  'audio_narration': {'booleanValue': false},
                },
              },
            },
          },
        });

    try {
      final router = await pumpApp(tester);
      router.go('/settings/account');
      await tester.pump(const Duration(milliseconds: 400));

      // The row, with figures the endpoint measured. `\d+ of \d+ sources` is
      // the assertion that matters: the unanswered state draws the title
      // `Plan` and NO figures (ADR-109), so a row that never got an answer
      // cannot satisfy this.
      final figures = find.textContaining(RegExp(r'\d+ of \d+ sources'));
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 250));
        if (figures.evaluate().isNotEmpty) break;
      }
      expect(figures, findsOneWidget,
          reason: 'the Plan row drew no measured figure — fn_plan_status did '
              'not answer, or the row counted nothing of its own');
      expect(find.text('Free plan'), findsOneWidget);
      await tester.ensureVisible(figures);
      await tester.pump(const Duration(milliseconds: 200));

      // Now the cap. One source is below the seed library, so the condition is
      // real rather than simulated.
      await writeCap(1);
      final notice = find.textContaining("Your library is at the free plan's");
      // Up to ~75s: the 60s limits cache plus a margin. Each pass remounts the
      // row by leaving the screen and coming back, which re-issues the request
      // — the row does not poll, and nothing else would make it ask again.
      for (var i = 0; i < 15 && notice.evaluate().isEmpty; i++) {
        router.go('/');
        await tester.pump(const Duration(milliseconds: 600));
        router.go('/settings/account');
        for (var j = 0; j < 18; j++) {
          await tester.pump(const Duration(milliseconds: 250));
          if (notice.evaluate().isNotEmpty) break;
        }
      }
      expect(notice, findsOneWidget,
          reason: 'at the cap the §12 notice is the surface that says why — '
              'the row alone states a figure and no consequence');
      expect(find.byType(KitNotice), findsWidgets);

      // Its ONE action, and where it goes. There is no checkout, so support is
      // the honest destination (§13) — and a notice whose action went nowhere
      // would look identical on a screenshot.
      final action = find.widgetWithText(KitButton, 'Ask about upgrading');
      expect(action, findsOneWidget);
      await tester.ensureVisible(action);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(action);
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 250));
        if (router.routerDelegate.currentConfiguration.uri.path == '/support') {
          break;
        }
      }
      expect(router.routerDelegate.currentConfiguration.uri.path, '/support');
    } finally {
      // Put the plan back. A left-over cap of 1 would refuse every ingest in
      // whichever test ran next, and the emulator suite outlives this file.
      await rest.delete('/config/plans');
    }
  });
  // F-140 (5.42.0, direction D; kit §1.2, §26–§30): the D shell on a phone.
  // The first half drives the REAL app: the app header (menu, Search pill, no
  // wordmark), the tab bar and its default middle action, and the drawer's
  // compact rail with the Reader's card. The second half mounts a D page inside
  // the real shell widgets (SupportShell → AppLayout) with the app's own
  // providers, because no screen is ported to D yet (F-141..F-145): the page's
  // registered action reaches the tab bar's centre, its settings panel drops
  // from the header, and the running head opens and folds by real taps.
  testWidgets(
      "the app header, the tab bar's middle action, the running head opening "
      "and folding, the drawer's compact rail and Reader's card",
      (tester) async {
    await LocalFlags.setOnboarded(true);
    KitPageTools.instance.reset();
    final router = await pumpApp(tester);
    router.go('/');
    for (var i = 0; i < 60; i++) {
      if (find.byType(KitAppHeader).evaluate().isNotEmpty) break;
      await tester.pump(const Duration(milliseconds: 200));
    }
    await pumpFor(tester, total: const Duration(seconds: 1));

    // ── the app header (§30): menu · Search pill · (the page's settings) ──
    expect(find.byType(KitAppHeader), findsOneWidget,
        reason: 'the D app header replaces the pre-D phone app bar');
    expect(tester.getSize(find.byType(KitAppHeader)).height,
        greaterThanOrEqualTo(54));
    expect(find.byType(KitBrand), findsNothing,
        reason: 'the D app header draws no wordmark');
    final pill = find.byKey(const ValueKey('d-header-search'));
    expect(pill, findsOneWidget);
    expect(find.text('Search your library…'), findsOneWidget);

    // ── the tab bar (§30): Home, Library, the action, Letters, Ask ──
    final bar = find.byType(KitTabBar);
    expect(bar, findsOneWidget);
    for (final l in ['Home', 'Library', 'Add', 'Letters', 'Ask']) {
      expect(find.descendant(of: bar, matching: find.text(l)), findsOneWidget,
          reason: 'the tab bar has no "$l"');
    }
    final barRect = tester.getRect(bar);
    final view = tester.view.physicalSize / tester.view.devicePixelRatio;
    expect(barRect.bottom, closeTo(view.height, 1),
        reason: 'the tab bar is fixed at the foot');
    debugPrint('DEVICE-RUN F-140 header ${tester.getSize(find.byType(KitAppHeader))} '
        'tabbar $barRect view $view');

    // The Search pill opens Search (this client has no quick-search overlay),
    // its field focused so the keyboard is up, as web's overlay input is.
    await tester.tap(pill);
    await pumpFor(tester, total: const Duration(seconds: 2));
    expect(router.state.matchedLocation, '/search');
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'search-query',
        reason: 'the pill opened Search with its field unfocused');
    FocusManager.instance.primaryFocus?.unfocus();

    // A destination tab, and the active tab's colour.
    await tester.tap(find.byKey(const ValueKey('d-tab-Letters')));
    await pumpFor(tester, total: const Duration(seconds: 2));
    expect(router.state.matchedLocation, '/letters');

    // The middle action: no page registers one yet, so it is Add — named
    // "Add a source" — and it opens Add a source (the Library's uploader).
    final centre = find.byKey(const ValueKey('d-tab-action'));
    expect(find.descendant(of: centre, matching: find.text('Add')),
        findsOneWidget);
    await tester.tap(centre);
    await pumpFor(tester, total: const Duration(seconds: 2));
    expect(router.state.matchedLocation, '/sources',
        reason: "the tab bar's default action is Add a source");

    // ── the drawer: the compact rail and the Reader's card (§1.2) ──
    Future<void> openDrawer() async {
      await tester.tap(findKitIcon(Icons.menu));
      await pumpFor(tester, total: const Duration(seconds: 2));
      expect(find.byType(KitChromeRail), findsOneWidget);
    }

    await openDrawer();
    final rail = find.byType(KitChromeRail);
    Finder inRail(String t) =>
        find.descendant(of: rail, matching: find.text(t));
    for (final l in [
      'Home',
      'For your review',
      'KNOWLEDGE',
      'Library',
      'Ask',
      'Shelves',
      'PRACTICE',
      'Letters',
      'Study',
    ]) {
      expect(inRail(l), findsWidgets, reason: 'the compact rail has no "$l"');
    }
    for (final gone in ['Search', 'All shelves', 'Settings', 'Letter settings']) {
      expect(inRail(gone), findsNothing,
          reason: 'the compact rail draws no "$gone" row');
    }
    // The compact rail draws no shelf tree: its row (`KitRailShelfRow`) was
    // deleted with its last caller (F-183), so nothing can draw one.
    expect(find.bySemanticsLabel('New shelf'), findsOneWidget,
        reason: "the Shelves row's + is drawn whatever the library holds");
    final card = find.byType(KitReaderCard);
    expect(card, findsOneWidget);
    expect(find.descendant(of: card, matching: find.text('READER’S CARD')),
        findsOneWidget);
    // Its stub: the count from the ONE activity subscription — measured once
    // the feed has answered (a number), the dash before it and when refused.
    final ctx = tester.element(rail);
    final activity = Provider.of<ActivityNotifier>(ctx, listen: false);
    for (var i = 0; i < 40 && !activity.answered; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    await pumpFor(tester, total: const Duration(milliseconds: 600));
    final count = tester.widget<Text>(find.descendant(
        of: find.byKey(const ValueKey('reader-card-count')),
        matching: find.byType(Text)));
    final expected = activity.error != null || !activity.answered
        ? '—'
        : (() {
            final n = activity.unreadSince(LocalFlags.activityLastSeen.value);
            return n > 999 ? '999+' : '$n';
          })();
    debugPrint('DEVICE-RUN F-140 reader card count="${count.data}" '
        'expected="$expected" answered=${activity.answered} '
        'latest="${activity.latestEvent?.title}"');
    expect(count.data, expected,
        reason: 'the stub shows the count the feed computes (the dash, never 0, '
            'when it cannot)');

    // The main part opens Settings; the stub opens Activity.
    await tester.tap(find.byKey(const ValueKey('reader-card-settings')));
    await pumpFor(tester, total: const Duration(seconds: 2));
    expect(router.state.matchedLocation, '/settings');
    await openDrawer();
    await tester.tap(find.byKey(const ValueKey('reader-card-activity')));
    await pumpFor(tester, total: const Duration(seconds: 2));
    expect(router.state.matchedLocation, '/activity');

    // ── a D page in the real shell: the action, the panel, the running head ──
    final sec = KitSections(['first', 'second']);
    const items = [
      KitContentsItem('first', 'First section', count: '12'),
      KitContentsItem('second', 'Second section'),
    ];
    var acted = 0;
    final auth = AuthNotifier();
    final dRouter = GoRouter(routes: [
      ShellRoute(
        builder: (context, state, child) =>
            SupportShell(route: state.matchedLocation, child: child),
        routes: [
          ShellRoute(
            builder: (context, state, child) => AppLayout(child: child),
            routes: [
              GoRoute(
                path: '/',
                builder: (context, state) => KitDPage(
                  folio: '§ Device run · two sections',
                  title: 'The *running* head',
                  stand: 'A D page inside the real shell.',
                  action: KitPageAction(
                      label: 'Write a letter',
                      short: 'Write',
                      icon: Icons.edit_outlined,
                      onPressed: () => acted++),
                  settings: KitPageSettings(
                    label: 'Page settings',
                    body: (context, close) => const Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        KitDLabel('Show sources as', top: 18),
                        KitViewToggle(),
                      ],
                    ),
                  ),
                  sections: sec,
                  sheet: KitDSheet(
                    label: 'On this page',
                    foldOnPick: true,
                    peek: KitSecPeek(items: items, sections: sec),
                    body: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const KitDLabel('Contents', first: true),
                        KitContents(items: items, sections: sec),
                        const KitFigures(
                            rows: [('Sources', '41'), ('Unread', '—')]),
                      ],
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      KitSecHead(
                          key: sec.keyOf('first'), n: 0, title: 'First section'),
                      const SizedBox(height: 1400),
                      KitSecHead(
                          key: sec.keyOf('second'),
                          n: 1,
                          title: 'Second section'),
                      const SizedBox(height: 1400),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    ]);
    await tester.pumpWidget(MultiProvider(
      providers: appProviders(auth),
      child: NoteLetterApp(router: dRouter),
    ));
    await pumpFor(tester, total: const Duration(seconds: 3));
    expect(find.byType(KitDPage), findsOneWidget);
    expect(find.byType(KitSearchField), findsNothing,
        reason: 'at 1024 and under the masthead rail keeps only its folio');
    expect(find.text('§ DEVICE RUN · TWO SECTIONS'), findsOneWidget);

    // The page's action at the tab bar's centre, by its short label.
    expect(find.descendant(of: centre, matching: find.text('Write')),
        findsOneWidget,
        reason: "the tab bar's centre is the page's registered action");
    await tester.tap(centre);
    await tester.pump();
    expect(acted, 1, reason: "the centre called the page's handler");

    // Its settings: the gear in the header opens the panel; the scrim closes.
    final gear = find.descendant(
        of: find.byType(KitAppHeader),
        matching: find.bySemanticsLabel('Page settings'));
    expect(gear, findsOneWidget,
        reason: "the header draws the page's settings it registered");
    await tester.tap(gear);
    await pumpFor(tester, total: const Duration(milliseconds: 600));
    expect(find.byKey(const ValueKey('d-panel')), findsOneWidget);
    expect(find.byType(KitViewToggle), findsOneWidget);
    final panelTop = tester.getTopLeft(find.byKey(const ValueKey('d-panel'))).dy;
    final headerBottom = tester.getBottomLeft(find.byType(KitAppHeader)).dy;
    expect(panelTop, closeTo(headerBottom, 1),
        reason: 'the panel drops from the app header, full width');
    await tester.tapAt(Offset(view.width / 2, view.height - 140));
    await pumpFor(tester, total: const Duration(milliseconds: 600));
    expect(find.byKey(const ValueKey('d-panel')), findsNothing,
        reason: 'the scrim closes the panel');

    // The running head: one line under the header, `§ I · … · 1 of 2`.
    final peek = find.byKey(const ValueKey('d-peek'));
    expect(peek, findsOneWidget);
    expect(tester.getTopLeft(peek).dy, closeTo(headerBottom, 1),
        reason: 'the running head is fixed under the app header');
    expect(tester.getSize(peek).height, greaterThanOrEqualTo(46));
    expect(find.textContaining('1 of 2', findRichText: true), findsOneWidget);
    final row2 = find.bySemanticsLabel('II Second section');
    expect(row2, findsNothing, reason: 'folded, its body is inert');

    Future<void> drop() async {
      await tester.tap(peek);
      await pumpFor(tester, total: const Duration(milliseconds: 750));
      expect(row2, findsOneWidget, reason: 'tapping the line drops the sheet');
    }

    // The line folds it.
    await drop();
    await tester.tap(peek);
    await pumpFor(tester, total: const Duration(milliseconds: 750));
    expect(row2, findsNothing, reason: 'the line folds it');

    // The scrim folds it.
    await drop();
    await tester.tapAt(Offset(view.width / 2, view.height - 140));
    await pumpFor(tester, total: const Duration(milliseconds: 750));
    expect(row2, findsNothing, reason: 'the scrim folds it');

    // A Contents row folds it AND moves the page to its section.
    await drop();
    await tester.tap(row2);
    await pumpFor(tester, total: const Duration(seconds: 1));
    expect(row2, findsNothing, reason: 'choosing a row the page names folds it');
    expect(sec.current, 'second');
    expect(find.textContaining('2 of 2', findRichText: true), findsOneWidget,
        reason: 'the line says where the reader is now');
    expect(tester.takeException(), isNull);
  });

  // F-141 (5.42.0, direction D; screens/library.md and sources.md
  // §Composition): Home, the Library and their states on the REAL app, by
  // real taps. Home: the edition's masthead, the running head's Contents
  // moving the page, the desk ledger, the sections in order. The Library: a
  // Kind facet narrowing the catalogue and the peek saying so, the A–Z order,
  // List ↔ Grid following across Home and the Library. Then a fresh account:
  // the empty state on both pages, and — one document arriving — the
  // first-reading state on both, with nothing claimed that was not measured.
  testWidgets(
      "Home's sections, the Library's facets and List/Grid, empty and "
      'first-reading states', (tester) async {
    await LocalFlags.setOnboarded(true);
    await LocalFlags.setSourceView('list');
    KitPageTools.instance.reset();
    final router = await pumpApp(tester);
    final view = tester.view.physicalSize / tester.view.devicePixelRatio;
    final peek = find.byKey(const ValueKey('d-peek'));
    // Home's section head, never its Contents row of the same name.
    final recentHead = find.descendant(
        of: find.byType(KitSectionHead), matching: find.text('Recently added'));
    Finder byType(String name) =>
        find.byWidgetPredicate((w) => w.runtimeType.toString() == name);
    Future<void> waitFor(Finder f, String what, {int seconds = 20}) async {
      for (var i = 0; i < seconds * 4 && f.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(f, findsWidgets, reason: 'never drew $what');
    }

    // A route change keeps the page it leaves mounted until its transition
    // ends — two running heads, two scrims — so every step waits for one.
    Future<void> oneHead() async {
      for (var i = 0; i < 40 && peek.evaluate().length != 1; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(peek, findsOneWidget, reason: 'the page change never finished');
    }

    // The running head's body stays mounted folded (inert, kit §30): its
    // state is the scrim's — live only while the head is dropped.
    bool dropped() => !tester
        .widget<IgnorePointer>(find
            .ancestor(
                of: find.byKey(const ValueKey('d-dock-scrim')),
                matching: find.byType(IgnorePointer))
            .first)
        .ignoring;
    Future<void> drop() async {
      if (!dropped()) await tester.tap(peek);
      await pumpFor(tester, total: const Duration(milliseconds: 750));
      expect(dropped(), isTrue, reason: 'tapping the line drops the sheet');
    }

    Future<void> fold() async {
      if (dropped()) {
        await tester.tapAt(Offset(view.width / 2, view.height - 140));
        await pumpFor(tester, total: const Duration(milliseconds: 750));
      }
      expect(dropped(), isFalse, reason: 'the scrim folds the sheet');
    }

    // ── Home ──
    router.go('/');
    await waitFor(find.byType(KitDPage), 'the D page on Home');
    await waitFor(find.textContaining(kitGreeting(), findRichText: true),
        'the greeting');
    await oneHead();
    // The masthead sets each ` · ` with a no-break space before the dot
    // (kitFolioText, since F-143): a plain-space finder matched nothing.
    final folio = find.textContaining('SOURCES\u00a0·', findRichText: true);
    await waitFor(folio, "the folio's figures");
    final folioText = tester.widget<KitMasthead>(find.byType(KitMasthead)).folio;
    debugPrint('DEVICE-RUN F-141 home folio "$folioText"');
    expect(folioText, matches(RegExp(r' · [\d,]+ sources? · [\d,]+ passages?$')),
        reason: 'the documents read answered: the folio is measured');
    // The running head: § I · The letter, and its Contents.
    expect(peek, findsOneWidget);
    expect(tester.getTopLeft(peek).dy,
        closeTo(tester.getBottomLeft(find.byType(KitAppHeader)).dy, 1));
    expect(find.descendant(of: peek, matching: find.textContaining('The letter')),
        findsWidgets, reason: 'Home opens at § I, the letter');
    await drop();
    for (final l in ['The letter', 'Recently added', 'The shelves']) {
      expect(find.descendant(of: find.byType(KitContents), matching: find.text(l)),
          findsOneWidget, reason: 'Contents lacks "$l"');
    }
    expect(find.text('ON YOUR DESK'), findsOneWidget,
        reason: 'the desk ledger is the sheet’s figures');
    debugPrint('DEVICE-RUN F-141 ledger: review '
        '${find.text('set aside for your review').evaluate().isNotEmpty ? 'drawn' : 'absent'}'
        ', being read '
        '${find.textContaining('being read').evaluate().isNotEmpty ? 'drawn' : 'absent'}');
    // Choosing The shelves folds the head and moves the page there.
    await tester.tap(find.descendant(
        of: find.byType(KitContents), matching: find.text('The shelves')));
    await pumpFor(tester, total: const Duration(seconds: 1));
    expect(dropped(), isFalse,
        reason: 'choosing a Contents row folds the running head');
    expect(find.descendant(of: peek, matching: find.textContaining('The shelves')),
        findsWidgets, reason: 'the line says the page is at The shelves');
    expect(find.text('Suggest shelves'), findsOneWidget);
    expect(find.text('All shelves →'), findsOneWidget);
    // Home's action is Add a source, at the tab bar's centre: quick add over
    // Home (F-152), whose More options → is the Add a source page.
    final centre = find.byKey(const ValueKey('d-tab-action'));
    expect(find.descendant(of: centre, matching: find.text('Add')), findsOneWidget);
    await tester.tap(centre);
    await pumpFor(tester, total: const Duration(seconds: 2));
    expect(find.byType(QuickAdd), findsOneWidget);
    expect(router.state.matchedLocation, '/');
    await tester.tap(find.text('More options →'));
    await pumpFor(tester, total: const Duration(seconds: 2));
    expect(router.state.matchedLocation, '/sources/add');
    await oneHead();
    expect(find.text('Add to Your Library'), findsOneWidget);

    // ── the Library: a facet, an order, List ↔ Grid ──
    router.go('/sources');
    await waitFor(find.text('The Library'), 'the Library');
    await waitFor(find.textContaining('VOLUMES\u00a0·', findRichText: true),
        "the Library's folio");
    await waitFor(find.text('The catalogue'), 'the catalogue');
    await oneHead();
    expect(find.text('Correspondence'), findsOneWidget);
    expect(find.descendant(of: peek, matching: find.text('All volumes')),
        findsOneWidget, reason: 'the peek names what is showing');
    await drop();
    final youtube = find.descendant(
        of: find.byType(KitFacet), matching: find.textContaining('YouTube'));
    expect(youtube, findsWidgets, reason: 'the Kind facet lacks YouTube');
    await tester.tap(youtube.first);
    await pumpFor(tester, total: const Duration(seconds: 1));
    await fold();
    expect(find.descendant(of: peek, matching: find.text('YouTube')),
        findsOneWidget, reason: 'the peek names the facet chosen');
    await tester.ensureVisible(find.text('The catalogue'));
    await pumpFor(tester, total: const Duration(milliseconds: 500));
    expect(find.text('Dragon Story Readthrough'), findsWidgets);
    expect(find.text('Quarterly Tax Summary'), findsNothing,
        reason: 'the facet narrows the catalogue');
    // Back to every kind, then A–Z: the jump letters.
    await drop();
    await tester.tap(find
        .descendant(of: find.byType(KitFacet), matching: find.textContaining('All'))
        .first);
    await pumpFor(tester, total: const Duration(milliseconds: 750));
    await drop();
    await tester.tap(find.text('A–Z').first);
    await pumpFor(tester, total: const Duration(seconds: 1));
    await fold();
    expect(find.bySemanticsLabel('Jump to a letter'), findsWidgets,
        reason: 'ordered A–Z, the register files under initials');
    // Grid: the wall, and the choice follows to Home.
    await tester.ensureVisible(find.text('The catalogue'));
    await pumpFor(tester, total: const Duration(milliseconds: 500));
    await tester.tap(find.descendant(
        of: find.byType(KitViewToggle), matching: find.bySemanticsLabel('Grid')).first);
    await pumpFor(tester, total: const Duration(seconds: 1));
    expect(LocalFlags.sourceView.value, 'grid');
    expect(byType('KitLibWall'), findsOneWidget, reason: 'Grid is the wall');
    router.go('/');
    await waitFor(recentHead, 'Recently added');
    await oneHead();
    await tester.ensureVisible(recentHead);
    await pumpFor(tester, total: const Duration(milliseconds: 500));
    expect(find.byType(KitCoverStrip), findsOneWidget,
        reason: 'List / Grid is one choice: Home follows the Library');
    await LocalFlags.setSourceView('list');
    await pumpFor(tester, total: const Duration(milliseconds: 500));

    // ── a fresh account: empty, then first reading ──
    final email =
        'f141-${DateTime.now().microsecondsSinceEpoch}@noteletter.test';
    await FirebaseAuth.instance
        .createUserWithEmailAndPassword(email: email, password: 'f141-run-1');
    final uid = FirebaseAuth.instance.currentUser!.uid;
    try {
      KitPageTools.instance.reset();
      // Firestore takes the new user's credential a beat after the switch: a
      // listener opened in that beat is refused as the OLD user. A reader
      // signs in through a screen, never in the same instant as a read.
      await FirebaseAuth.instance.currentUser!.getIdToken(true);
      await pumpFor(tester, total: const Duration(seconds: 2));
      final fresh = await pumpApp(tester);
      fresh.go('/sources');
      await waitFor(find.textContaining('Nothing here yet.'), 'the empty standfirst');
      await oneHead();
      expect(find.descendant(of: peek, matching: find.text('What you can add')),
          findsOneWidget, reason: 'an empty library offers what it can take');
      expect(find.textContaining('0 VOLUMES', findRichText: true), findsWidgets,
          reason: 'a measured 0 is drawn');
      await waitFor(find.text('Drop files to begin'), 'the drop zone');
      expect(byType('KitLibRegister'), findsNothing);
      fresh.go('/');
      KitMasthead? mast() {
        final m = find.byType(KitMasthead).evaluate();
        return m.length == 1 ? m.single.widget as KitMasthead : null;
      }

      for (var i = 0; i < 80; i++) {
        await tester.pump(const Duration(milliseconds: 250));
        final m = mast();
        if (m != null && (m.stand ?? '').startsWith('Your library is empty')) {
          break;
        }
      }
      final ctx = tester.element(find.byType(KitMasthead).first);
      final d = Provider.of<DocumentsNotifier>(ctx, listen: false);
      final tg = Provider.of<TagsNotifier>(ctx, listen: false);
      debugPrint('DEVICE-RUN F-141 fresh Home folio "${mast()?.folio}" '
          'stand "${mast()?.stand}" docs loading=${d.loading} '
          'error=${d.error} n=${d.documents.length} tags loading=${tg.loading} '
          'error=${tg.error} uid=${FirebaseAuth.instance.currentUser?.uid}');
      expect(mast()?.stand,
          startsWith('Your library is empty for now. Bring in what you’ve read'),
          reason: "Home's empty standfirst");
      await oneHead();
      expect(
          find.descendant(
              of: find.byType(KitSectionHead),
              matching: find.text('Your first sources')),
          findsOneWidget);
      expect(find.text('Your first letter is waiting on your library'),
          findsOneWidget);
      expect(recentHead, findsNothing,
          reason: 'an empty library draws no Recently added');

      // One document arrives (the rules let its owner create it): the
      // library is reading, and nothing has finished.
      final ref = FirebaseFirestore.instance.collection('documents').doc();
      await ref.set({
        'user_id': uid,
        'title': 'F-141 Arrival',
        'type': 'pdf',
        'status': 'processing',
        'processing_stage': 'embedding',
        'created_at': FieldValue.serverTimestamp(),
        'view_count': 0,
        'tag_ids': <String>[],
      });
      await waitFor(recentHead, 'Recently added while reading');
      await tester.ensureVisible(recentHead);
      await pumpFor(tester, total: const Duration(milliseconds: 500));
      expect(find.text('F-141 Arrival'), findsWidgets,
          reason: 'before anything finished, Recently added lists arrivals');
      expect(find.text('ONE BEING READ'), findsOneWidget,
          reason: "Recently added's meta counts what is being read");
      expect(find.byKey(const ValueKey('d-first-dz')), findsNothing,
          reason: 'a reading library offers no first sources');
      fresh.go('/sources');
      await waitFor(find.textContaining('Nothing has finished reading yet.'),
          'the reading catalogue');
      await oneHead();
      expect(find.textContaining('One volume is being read now.'), findsOneWidget);
      expect(find.text('Being catalogued'), findsOneWidget);
      expect(find.text('Drop files to begin'), findsNothing,
          reason: 'a reading library is not empty');
      debugPrint('DEVICE-RUN F-141 fresh account $uid: empty → reading');
    } finally {
      await FirebaseAuth.instance.currentUser?.delete();
      await FirebaseAuth.instance
          .signInWithEmailAndPassword(email: seedEmail, password: seedPassword);
    }
    expect(tester.takeException(), isNull);
  });

  // F-145 (5.42.0, ADR-197; screens/study.md, activity.md, review.md
  // §Composition): the three pages in direction D on a phone, by real taps —
  // Study programs (a program made through the endpoint, a session of it
  // written as the build writes one), the session's sheet in the running head
  // (Answered, the questions with the NEXT one marked, the keys; a question
  // row jumping the column), Activity's When rows jumping to a day while a
  // Kind keeps the head open, and For your review's empty state in a fresh
  // account.
  testWidgets(
      "study programs and a session's sheet, Activity's When filter, the "
      'review empty state', (tester) async {
    final head = find.byKey(const ValueKey('d-peek'));
    Future<void> waitFor(Finder f, String what, {int seconds = 20}) async {
      for (var i = 0; i < seconds * 4 && f.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(f, findsWidgets, reason: 'never drew $what');
    }

    Future<void> toggleHead() async {
      await tester.tap(head);
      await pumpFor(tester, total: const Duration(milliseconds: 1200));
    }

    // Open is the scrim taking pointers (folded, its IgnorePointer ignores
    // them). Not a hit test at its centre: a dropped sheet covers that.
    bool headOpen() => !tester
        .widget<IgnorePointer>(find
            .ancestor(
                of: find.byKey(const ValueKey('d-dock-scrim')),
                matching: find.byType(IgnorePointer))
            .first)
        .ignoring;

    /// The top of [f] below the top of the primary scroller it sits in.
    double underTop(Finder f) {
      // The nearest scroller: the page's primary one.
      final sc = find.ancestor(of: f, matching: find.byType(Scrollable)).first;
      return tester.getTopLeft(f).dy - tester.getTopLeft(sc).dy;
    }

    const port = String.fromEnvironment('EMULATOR_FIRESTORE_PORT',
        defaultValue: '8080');
    final rest = Dio(BaseOptions(
      baseUrl: 'http://127.0.0.1:$port/v1/projects/noteletter-7a111'
          '/databases/(default)/documents',
      headers: {'Authorization': 'Bearer owner'},
      validateStatus: (_) => true,
    ));
    Map<String, dynamic> fs(Object? v) => switch (v) {
          null => {'nullValue': null},
          bool b => {'booleanValue': b},
          int n => {'integerValue': '$n'},
          DateTime d => {'timestampValue': d.toUtc().toIso8601String()},
          String t => {'stringValue': t},
          List l => {
              'arrayValue': {
                'values': [for (final e in l) fs(e)],
              },
            },
          Map m => {
              'mapValue': {
                'fields': {for (final e in m.entries) '${e.key}': fs(e.value)},
              },
            },
          _ => {'stringValue': '$v'},
        };

    KitPageTools.instance.reset();
    final router = await pumpApp(tester);
    final uid = FirebaseAuth.instance.currentUser!.uid;

    // ── Study programs ──
    router.go('/study');
    await waitFor(find.textContaining('DEEP STUDY'), 'the study masthead');
    await pumpFor(tester, total: const Duration(seconds: 1));
    expect(KitPageTools.instance.action?.short, 'New program',
        reason: "New program is the tab bar's centre");
    final created = await Api.instance.createStudyProgram({
      'title': 'F-145 — braising',
      'documentIds': ['seed-doc-article-complete'],
      'deliveryTime': '07:00',
      'timezone': 'America/Chicago',
      'frequency': 'daily',
    });
    final programId = (created['program'] as Map?)?['id'] as String?;
    final sessionId = 'f145-${DateTime.now().millisecondsSinceEpoch}';
    try {
      expect(programId, isNotNull);
      await waitFor(find.text('F-145 — braising'), 'the program');
      expect(find.byType(KitCard), findsNothing,
          reason: 'the programs are a ruled register in D');
      // A session as the build writes one: sent, three questions, one graded.
      final wrote = await rest.patch('/study_sessions/$sessionId', data: {
        'fields': {
          'user_id': fs(uid),
          'program_id': fs(programId),
          'program_title': fs('F-145 — braising'),
          'status': fs('sent'),
          'trigger': fs('manual'),
          'generated_at': fs(DateTime.now()),
          'new_count': fs(2),
          'review_count': fs(1),
          'responses': fs({
            'f145-q1': {'grade': 'good'},
          }),
          'items': fs([
            {
              'item_id': 'f145-i1',
              'chunk_id': '',
              'document_id': 'seed-doc-article-complete',
              'kind': 'new',
              'title': 'Pasta Fundamentals',
              'excerpt_html': '',
              'questions': [
                {'qid': 'f145-q1', 'question': 'When is the water salted?', 'answer': 'Before the pasta goes in.'},
                {'qid': 'f145-q2', 'question': 'How salty?', 'answer': 'Like the sea.'},
              ],
            },
            {
              'item_id': 'f145-i2',
              'chunk_id': '',
              'document_id': 'seed-doc-article-complete',
              'kind': 'review',
              'title': 'Household budget 2026',
              'excerpt_html': '',
              'questions': [
                {'qid': 'f145-q3', 'question': 'How far ahead?', 'answer': 'A month.'},
              ],
            },
          ]),
        },
      });
      expect(wrote.statusCode, 200, reason: 'the session was not written');

      // Today: the newest session's ungraded questions, from the sheet.
      await waitFor(find.text('questions waiting'), "Today's row");
      final peek = tester.widget<KitSecPeek>(find.byType(KitSecPeek));
      expect([for (final i in peek.items) i.label], ['Programs', 'Sessions']);
      await toggleHead();
      expect(headOpen(), isTrue);
      expect(find.text('TODAY'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(KitDeskLedger),
          matching: find.text('2'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('questions waiting'));
      await waitFor(find.byType(KitStudyQuestionCard), 'the session');
      expect(router.state.matchedLocation, '/study/session/$sessionId');
      await pumpFor(tester, total: const Duration(seconds: 1));

      // ── a session's sheet ──
      var line = tester.widget<KitLibPeek>(find.byType(KitLibPeek));
      expect((line.mark as KitPeekMark?)?.text, '№ 2');
      expect((line.title, line.count, line.tail),
          ('Pasta Fundamentals', '1', ' of 3'));
      final bar = tester.widget<KitPeekBar>(find.byType(KitPeekBar));
      expect(bar.fraction, closeTo(1 / 3, 1e-9),
          reason: "the head's rule is the answered fraction");
      final barBox = tester.getSize(
          find.byKey(const ValueKey('d-peek-bar')));
      debugPrint('DEVICE-RUN F-145 session head: "№ 2 · ${line.title} · '
          '${line.count}${line.tail}" rule=${barBox.width.toStringAsFixed(1)}');
      await toggleHead();
      expect(find.text('THIS SESSION'), findsOneWidget);
      expect(find.text('QUESTIONS'), findsOneWidget);
      expect(find.text('KEYS'), findsOneWidget);
      final qs = tester.widget<KitStudyQuestions>(
          find.byType(KitStudyQuestions));
      expect(qs.marked, 1, reason: 'the marked row is the question to answer '
          'NEXT, not the one in view');
      expect(qs.items.first.grade, 'Good');
      await tester.tap(find.byKey(const ValueKey('d-q-2')));
      await pumpFor(tester, total: const Duration(seconds: 2));
      expect(headOpen(), isFalse, reason: 'a question row folds the head');
      final third = find.byType(KitStudyQuestionCard).at(2);
      final top = underTop(third);
      final pos = tester
          .state<ScrollableState>(find
              .ancestor(of: third, matching: find.byType(Scrollable))
              .first)
          .position;
      debugPrint('DEVICE-RUN F-145 question 3 lands ${top.toStringAsFixed(1)} '
          'under the scroller top; scrolled ${pos.pixels.toStringAsFixed(0)} '
          'of ${pos.maxScrollExtent.toStringAsFixed(0)}');
      // 24 under the top — or, the last question, as far as the page goes.
      expect(pos.pixels, greaterThan(0), reason: 'the row moved the column');
      expect(
          (top - 24).abs() <= 6 || (pos.maxScrollExtent - pos.pixels).abs() < 1,
          isTrue,
          reason: 'a question row jumps its question 24 under the top');
    } finally {
      await rest.delete('/study_sessions/$sessionId');
      if (programId != null) await Api.instance.deleteStudyProgram(programId);
    }

    // ── Activity's When filter ──
    router.go('/activity');
    await waitFor(find.byType(KitTimelineRow), 'the feed');
    await pumpFor(tester, total: const Duration(seconds: 1));
    var line = tester.widget<KitLibPeek>(find.byType(KitLibPeek));
    expect(line.title, 'All activity');
    final all = line.count;
    await toggleHead();
    expect(find.text('KIND'), findsOneWidget);
    expect(find.text('WHEN'), findsOneWidget);
    final when = tester
        .widgetList<KitContents>(find.byType(KitContents))
        .single
        .items;
    expect(when, isNotEmpty);
    final day = when.last;
    await tester.tap(find.descendant(
        of: find.byType(KitContents), matching: find.text(day.label)));
    await pumpFor(tester, total: const Duration(seconds: 2));
    expect(headOpen(), isFalse, reason: 'a day row folds the head');
    final dayHead = find.ancestor(
        of: find.text(day.label).hitTestable(),
        matching: find.byType(KitSectionHead));
    final dayTop = underTop(dayHead.first);
    debugPrint('DEVICE-RUN F-145 When "${day.label}" (${day.count}) lands '
        '${dayTop.toStringAsFixed(1)} under the scroller top; all=$all');
    expect(dayTop, lessThan(80), reason: 'the day came to the top of the page');
    // A kind narrows the feed and keeps the head open: the days under it
    // change with it.
    await toggleHead();
    final facet = tester.widget<KitFacet>(find.byType(KitFacet));
    final kind = facet.items
        .firstWhere((i) => i.id != 'all' && !i.disabled);
    await tester.tap(find.descendant(
        of: find.byType(KitFacet), matching: find.text(kind.label)));
    await pumpFor(tester, total: const Duration(seconds: 1));
    expect(headOpen(), isTrue, reason: 'a kind keeps the head open');
    line = tester.widget<KitLibPeek>(find.byType(KitLibPeek));
    debugPrint('DEVICE-RUN F-145 Kind "${kind.label}": head '
        '"${line.title} · ${line.count}${line.tail ?? ''}"');
    expect((line.title, line.count, line.tail),
        (kind.label, kind.count, ' of $all'));
    await toggleHead();

    // ── For your review's empty state, in a fresh account ──
    final email =
        'f145-${DateTime.now().microsecondsSinceEpoch}@noteletter.test';
    await FirebaseAuth.instance
        .createUserWithEmailAndPassword(email: email, password: 'f145-run-1');
    try {
      KitPageTools.instance.reset();
      // Onboarded, as the hold's empty account is: the first-run wizard is
      // a DEVICE flag's gate, and this test is about For your review.
      await LocalFlags.setOnboarded(true);
      await FirebaseAuth.instance.currentUser!.getIdToken(true);
      await pumpFor(tester, total: const Duration(seconds: 2));
      final fresh = await pumpApp(tester);
      fresh.go('/review');
      for (var i = 0; i < 80; i++) {
        if (find.text('Nothing waiting for you').evaluate().isNotEmpty) break;
        await tester.pump(const Duration(milliseconds: 250));
      }
      final m = find.byType(KitMasthead).evaluate();
      debugPrint('DEVICE-RUN F-145 fresh account at '
          '${fresh.state.matchedLocation}: '
          '${m.isEmpty ? 'no masthead' : (m.first.widget as KitMasthead).folio}');
      final refused = tester
          .widgetList<KitFailureBlock>(find.byType(KitFailureBlock))
          .toList();
      for (final b in refused) {
        debugPrint('DEVICE-RUN F-145 fresh account refused: "${b.sentence}" '
            '— ${b.detail}');
      }
      if (refused.isNotEmpty) {
        // The in-process switch's credential beat (F-141): the reads opened
        // as the OLD user. Never the empty state while refused (INV-24) —
        // asserted here — and the page's own Retry re-subscribes all four.
        expect(find.text('Nothing waiting for you'), findsNothing);
        expect(find.textContaining('— WAITING'), findsOneWidget);
        await tester.tap(find.descendant(
            of: find.byType(KitFailureBlock).first,
            matching: find.text('Try again')));
        await pumpFor(tester, total: const Duration(seconds: 3));
      }
      await waitFor(find.text('Nothing waiting for you'), 'the empty state');
      expect(find.text('FOR YOUR REVIEW\u00a0· NOTHING WAITING'),
          findsOneWidget);
      for (final offer in ['Add to your library',
          'Ask before importing large files']) {
        expect(find.text(offer), findsOneWidget);
      }
      line = tester.widget<KitLibPeek>(find.byType(KitLibPeek));
      expect((line.title, line.meta), ('For your review', 'Nothing waiting'));
      await toggleHead();
      expect(find.text('Nothing is waiting on you.'), findsOneWidget);
      debugPrint('DEVICE-RUN F-145 review empty: "${line.title} '
          '${line.meta}"; sheet says "Nothing is waiting on you."');
      await tester.tap(find.descendant(
          of: find.byType(KitSheetAlso),
          matching: find.text('See what happened recently')));
      await pumpFor(tester, total: const Duration(seconds: 2));
      expect(fresh.state.matchedLocation, '/activity');
    } finally {
      await FirebaseAuth.instance.currentUser?.delete();
      await FirebaseAuth.instance
          .signInWithEmailAndPassword(email: seedEmail, password: seedPassword);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      "Letters' Contents jump to each section, Send now is held while it "
      "sends, Support's composer grows; generative AI off and back on",
      (tester) async {
    final router = await pumpApp(tester);

    // ── Letters: every Contents row moves the page to its section ──────────
    // Run tool/seed_letters.py first (the letters with bodies and numbers).
    router.go('/letters');
    final latestRow = find.descendant(
        of: find.byType(KitContents), matching: find.text('The latest letter'),
        skipOffstage: false);
    for (var i = 0; i < 60 && latestRow.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    await pumpFor(tester, total: const Duration(seconds: 2));
    final peek = find.byKey(const ValueKey('d-peek'));
    expect(peek, findsOneWidget, reason: 'a phone runs the sheet as a head');
    await _dropHead(tester);
    // The rows, by their section ids (`d-contents-<id>`): the latest letter,
    // the readings letter, one per month, Readings sent.
    final rows = [
      for (final w in tester.widgetList<KitDTap>(find.descendant(
          of: find.byType(KitContents), matching: find.byType(KitDTap))))
        if (w.key case ValueKey<String>(:final value)
            when value.startsWith('d-contents-'))
          (value.substring('d-contents-'.length), w.label ?? ''),
    ];
    debugPrint('DEVICE-RUN F-144 letters contents $rows');
    expect(rows.first.$1, 'latest');
    expect(rows.any((r) => r.$1.startsWith('m')), isTrue,
        reason: 'no month row — the archive by month is the Contents');
    String name(String label) => label.substring(label.indexOf(' ') + 1);
    final pos = tester
        .state<ScrollableState>(_dPageScrollable)
        .position;
    for (var i = 0; i < rows.length; i++) {
      final (id, label) = rows[i];
      final row = find.byKey(ValueKey('d-contents-$id'));
      if (row.hitTestable().evaluate().isEmpty) await _dropHead(tester);
      await tester.tap(row);
      await pumpFor(tester, total: const Duration(milliseconds: 1500));
      final line = _peekText(tester);
      final atEnd = pos.pixels >= pos.maxScrollExtent - 1;
      debugPrint('DEVICE-RUN F-144 jump ${i + 1}/${rows.length} $id: '
          '"$line"${atEnd ? ' (scroll end)' : ''}');
      // A section too near the end to reach the top reports the last one
      // there (kit §29's rule, as web's useSections; W4 NOT PROVEN 3).
      expect(
          line.contains(name(label)) ||
              (atEnd && line.contains(name(rows.last.$2))),
          isTrue,
          reason: 'the running head does not report the section jumped to');
    }

    // ── Send now: held while the request is out, then the send line ───────
    final gate = _Gate('/fn_request_newsletter');
    ApiService.instance.httpClientAdapter = gate;
    final centre = find.byKey(const ValueKey('d-tab-action'));
    expect(
        find.descendant(of: find.byType(KitTabBar), matching: find.text('Send now')),
        findsOneWidget,
        reason: "the tab bar's centre is Letters' action, Send now");
    await tester.tap(centre);
    await pumpFor(tester, total: const Duration(milliseconds: 750));
    expect(gate.waiting, isTrue, reason: 'Send now sent nothing');
    expect(
        find.descendant(of: find.byType(KitTabBar), matching: find.text('Sending')),
        findsOneWidget,
        reason: 'the action does not say it is sending');
    expect(tester.widget<KitDTap>(centre).onTap, isNull,
        reason: 'Send now is not held while its request is out');
    debugPrint('DEVICE-RUN F-144 send held: "Sending", centre onTap=null');
    gate.release();
    await pumpFor(tester, total: const Duration(seconds: 3));
    ApiService.instance.resetTestSeams();
    // What Send now answered stands UNDER the masthead (the send line), not
    // at the foot of the latest letter a screen below the button.
    final sendLine = find.byKey(const ValueKey('d-letters-send-line'));
    expect(sendLine, findsOneWidget,
        reason: 'Send now answered, and nothing said what happened');
    final said = [
      for (final t in tester.widgetList<Text>(
          find.descendant(of: sendLine, matching: find.byType(Text))))
        t.data ?? t.textSpan?.toPlainText() ?? '',
    ].join(' ');
    expect(tester.getTopLeft(sendLine).dy,
        lessThan(tester.getTopLeft(find.byKey(const ValueKey('d-letters-latest'))).dy),
        reason: 'the send line is not under the masthead');
    debugPrint('DEVICE-RUN F-144 send line: "$said"');

    // ── Support: the composer starts one line tall and grows to 172 ──────
    router.go('/support');
    await pumpFor(tester, total: const Duration(seconds: 3));
    final grow = find.byKey(const ValueKey('support-field'));
    final field = find.descendant(of: grow, matching: find.byType(TextField));
    expect(field, findsOneWidget, reason: 'Support has no §38 composer');
    double h() => tester.getSize(grow).height;
    final rest = h();
    await tester.enterText(field, 'One line.');
    await pumpFor(tester, total: const Duration(milliseconds: 500));
    expect(h(), closeTo(rest, 1), reason: 'one line grew the field');
    await tester.enterText(field, List.filled(4, 'A line of the report.').join('\n'));
    await pumpFor(tester, total: const Duration(milliseconds: 500));
    final grown = h();
    expect(grown, greaterThan(rest + 40), reason: 'four lines did not grow it');
    await tester.enterText(field, List.filled(20, 'A line of the report.').join('\n'));
    await pumpFor(tester, total: const Duration(milliseconds: 500));
    final capped = h();
    debugPrint('DEVICE-RUN F-144 composer rest=$rest four=$grown twenty=$capped');
    expect(capped, lessThanOrEqualTo(172 + 1),
        reason: 'the composer grew past 172 instead of scrolling');
    await tester.enterText(field, '');
    await pumpFor(tester, total: const Duration(milliseconds: 500));

    // ── Generative AI off: Ask leaves, Shelves takes its slot, /ask says why
    router.go('/settings/ai');
    await pumpFor(tester, total: const Duration(seconds: 3));
    final aiSwitch = find.byKey(const ValueKey('set-ai-switch'));
    await tester.scrollUntilVisible(aiSwitch, 300, scrollable: _dPageScrollable);
    await pumpFor(tester, total: const Duration(milliseconds: 500));
    Future<void> flip() async {
      await tester.tap(aiSwitch);
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    final tabAsk = find.descendant(
        of: find.byType(KitTabBar), matching: find.text('Ask'));
    final tabShelves = find.descendant(
        of: find.byType(KitTabBar), matching: find.text('Shelves'));
    expect(tabAsk, findsOneWidget, reason: 'the seed has generative AI on');
    await flip();
    expect(tabAsk, findsNothing, reason: 'Ask stayed in the tab bar while off');
    expect(tabShelves, findsOneWidget, reason: "Shelves did not take Ask's slot");
    expect(find.textContaining('NoteLetter still uses AI to read'), findsOneWidget,
        reason: "the off caption is the switch's honest half");
    router.go('/ask');
    await pumpFor(tester, total: const Duration(seconds: 2));
    expect(find.textContaining('Ask is off.'), findsOneWidget);
    router.go('/reader/seed-doc-pdf-complete');
    await pumpFor(tester, total: const Duration(seconds: 4));
    await _dropHead(tester);
    expect(
        find.descendant(of: find.byType(KitContents), matching: find.text('Summary')),
        findsNothing,
        reason: 'the reader drew its Summary while generative AI is off');
    debugPrint('DEVICE-RUN F-144 ai off: tab=Shelves, /ask notice, reader without Summary');

    router.go('/settings/ai');
    await pumpFor(tester, total: const Duration(seconds: 3));
    await tester.scrollUntilVisible(aiSwitch, 300, scrollable: _dPageScrollable);
    await flip();
    expect(tabAsk, findsOneWidget, reason: 'Ask did not come back');
    debugPrint('DEVICE-RUN F-144 ai back on: tab=Ask');
    expect(tester.takeException(), isNull);
  });

  // F-151 (5.46.0, ADR-201): the OAuth return on a phone. The consent at the
  // provider is the one external edge, so the in-app auth session is stood in
  // for (`CloudReturn.session`) and hands back exactly what the callback sends
  // an app — `noteletter://cloud-connect?cloud_connect=claim&…` — for a claim
  // parked in the emulator in the callback's own shape. Everything after it is
  // real: Connect through the shim, the claim (the shim fakes only the
  // provider's code exchange), the return page, the listing (the shim's Drive
  // fake), and the import. Since 5.52.0 (ADR-203, F-156) the return opens its
  // own route over Sources, and nothing offers File under.
  // Round 3 (web's `subscribeNewsletters` and optimistic row, 4.76.0, ADR-110).
  // Until then the archive was read once, so a letter being built kept showing
  // what it showed until the page was opened again. Widget tests feed a stream;
  // only here does the record come from the real backend through the real SDK.
  testWidgets(
      "Send now: the build lands in the archive on its own, then becomes the "
      "letter, with no re-read", (tester) async {
    const port = String.fromEnvironment('EMULATOR_FIRESTORE_PORT',
        defaultValue: '8080');
    final rest = Dio(BaseOptions(
      baseUrl: 'http://127.0.0.1:$port/v1/projects/noteletter-7a111'
          '/databases/(default)/documents',
      headers: {'Authorization': 'Bearer owner'},
      validateStatus: (_) => true,
    ));
    final router = await pumpApp(tester);
    router.go('/letters');
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 200));
      if (find.byType(KitLetterArchiveRow).evaluate().isNotEmpty) break;
    }
    await pumpFor(tester, total: const Duration(seconds: 1));
    final uid = FirebaseAuth.instance.currentUser!.uid;

    Future<List<String>> building() async {
      final r = await rest.post(':runQuery', data: {
        'structuredQuery': {
          'from': [
            {'collectionId': 'newsletters'}
          ],
          'where': {
            'compositeFilter': {
              'op': 'AND',
              'filters': [
                {
                  'fieldFilter': {
                    'field': {'fieldPath': 'user_id'},
                    'op': 'EQUAL',
                    'value': {'stringValue': uid},
                  }
                },
                {
                  'fieldFilter': {
                    'field': {'fieldPath': 'status'},
                    'op': 'EQUAL',
                    'value': {'stringValue': 'generating'},
                  }
                },
              ],
            }
          },
        }
      });
      return [
        for (final row in r.data as List)
          if (row['document'] != null)
            (row['document']['name'] as String).split('/').last,
      ];
    }

    final before = await building();
    // Another test's send may hold the 60s cooldown; the button says so.
    final send = find.descendant(
        of: find.byType(KitTabBar), matching: find.text('Send now'));
    for (var i = 0; i < 70 && send.evaluate().isEmpty; i++) {
      await pumpFor(tester, total: const Duration(seconds: 1));
    }
    expect(send, findsOneWidget, reason: 'Send now never came free');

    await tester.tap(find.byKey(const ValueKey('d-tab-action')));
    await pumpFor(tester, total: const Duration(seconds: 3));

    // The record is written before the 202, so by now the live archive has it:
    // one row for it, and no optimistic row beside it.
    final made = (await building()).where((id) => !before.contains(id)).toList();
    expect(made, hasLength(1), reason: 'Send now wrote no generating record');
    final row = find.byKey(ValueKey('d-lrow-${made.single}'), skipOffstage: false);
    expect(row, findsOneWidget,
        reason: 'the build did not land on its own; the archive was not live');
    final pending = find.byWidgetPredicate(
        (w) =>
            w is KitLetterArchiveRow &&
            (w.key as ValueKey<String>?)?.value.startsWith('d-lrow-pending-') == true,
        skipOffstage: false);
    expect(pending, findsNothing,
        reason: 'a Sending row stood beside the record it was waiting for');
    expect(
        find.text('Gathering the best passages from your library…',
            skipOffstage: false),
        findsOneWidget,
        reason: 'a building letter says it is being built');
    debugPrint('DEVICE-RUN round 3: ${made.single} landed live, generating');

    // The worker finishes (no Cloud Tasks emulator, so it is written here), and
    // the row becomes the letter with nothing asked of the page.
    final patched = await rest.patch('/newsletters/${made.single}',
        queryParameters: {
          'updateMask.fieldPaths': ['status', 'html_body', 'text_body']
        },
        data: {
          'fields': {
            'status': {'stringValue': 'sent'},
            'html_body': {'stringValue': '<p>A letter that landed.</p>'},
            'text_body': {'stringValue': 'A letter that landed.'},
          }
        });
    expect(patched.statusCode, 200);
    await pumpFor(tester, total: const Duration(seconds: 3));
    expect(
        find.text('Gathering the best passages from your library…',
            skipOffstage: false),
        findsNothing,
        reason: 'the row kept saying it was building after the letter landed');
    expect(row, findsOneWidget);
    debugPrint('DEVICE-RUN round 3: ${made.single} became the letter, no re-read');
  });

  testWidgets(
      'the OAuth return: an app session comes back, is claimed, and the page '
      'brings in the import (F-151)', (tester) async {
    const port = String.fromEnvironment('EMULATOR_FIRESTORE_PORT',
        defaultValue: '8080');
    final rest = Dio(BaseOptions(
      baseUrl: 'http://127.0.0.1:$port/v1/projects/noteletter-7a111'
          '/databases/(default)/documents',
      headers: {'Authorization': 'Bearer owner'},
      validateStatus: (_) => true,
    ));
    final uid = FirebaseAuth.instance.currentUser!.uid;
    Future<void> park(String token, String provider) async {
      final id = sha256.convert(utf8.encode(token)).toString();
      final now = DateTime.now().toUtc();
      final r = await rest.post('/oauth_claims',
          queryParameters: {'documentId': id},
          data: {
            'fields': {
              'uid': {'stringValue': uid},
              'provider': {'stringValue': provider},
              'purpose': {'stringValue': 'connect'},
              'write': {'booleanValue': false},
              'code': {'stringValue': 'device-code-$provider'},
              'created_at': {'timestampValue': now.toIso8601String()},
              'expires_at': {
                'timestampValue':
                    now.add(const Duration(minutes: 10)).toIso8601String()
              },
            },
          });
      expect(r.statusCode, 200, reason: 'park $provider: ${r.data}');
    }

    final stamp = DateTime.now().millisecondsSinceEpoch;
    final notionToken = 'device-notion-$stamp';
    // A re-run starts from a Notion the seed does not have.
    await rest.delete('/users/$uid/integrations/notion');
    await park(notionToken, 'notion');
    String? sessionUrl;
    CloudReturn.session = (url) async {
      sessionUrl = url;
      return 'noteletter://cloud-connect?cloud_connect=claim'
          '&claim=$notionToken&provider=notion';
    };
    try {
      final router = await pumpApp(tester);
      router.go('/sources');
      await pumpFor(tester, total: const Duration(seconds: 5));

      // (1) Notion: Connect → the session → a NEW connection whose (fake,
      // empty) workspace lists nothing.
      final notionRow = find.ancestor(
          of: find.text('Notion'), matching: find.byType(KitServiceRow));
      final connect =
          find.descendant(of: notionRow, matching: find.text('Connect'));
      await tester.ensureVisible(connect.first);
      await tester.tap(connect.first);
      await pumpFor(tester, total: const Duration(seconds: 8));
      expect(sessionUrl, isNotNull, reason: 'Connect opened no auth session');
      expect(Uri.parse(sessionUrl!).host, 'api.notion.com');
      expect(router.state.uri.path, '/connect/notion');
      expect(find.text('Nothing to Bring In'), findsOneWidget);
      await tester.tap(find.text('Back to library').first);
      await pumpFor(tester, total: const Duration(seconds: 4));
      expect(router.state.uri.path, '/sources');
      // The connect card carries the account the claim stored (kit §5.1).
      expect(find.text('scn-notion@provider.example'), findsOneWidget);

      // (2) Google Drive is in the seed: a returned claim answers
      // `reconnected` → Already Connected → the manifest over the Drive fake.
      final driveToken = 'device-drive-$stamp';
      await park(driveToken, 'google_drive');
      CloudReturn.hold(
          CloudReturn('claim', claim: driveToken, provider: 'google_drive'));
      await pumpFor(tester, total: const Duration(seconds: 6));
      expect(find.text('Already Connected'), findsOneWidget);
      await tester.tap(find.text('Choose what comes across'));
      await pumpFor(tester, total: const Duration(seconds: 6));
      expect(find.text('Google Drive, Connected'), findsOneWidget);
      // The shim's Drive fake: one folder, Docs, at the root.
      final docs = find.bySemanticsLabel('Bring in Docs');
      await tester.ensureVisible(docs.first);
      await tester.tap(docs.first);
      await pumpFor(tester, total: const Duration(seconds: 1));
      // No File under (5.52.0, ADR-203).
      expect(find.text('NoteLetter chooses'), findsNothing);
      // On a phone the manifest is the running head's sheet (KitDSheet), as
      // on web's phone frame: drop it to reach Bring in. Folded, it sits
      // under an IgnorePointer (the first device run, 2026-11-02).
      final head = find.byKey(const ValueKey('d-peek'));
      if (head.evaluate().isNotEmpty) {
        await tester.tap(head);
        await pumpFor(tester, total: const Duration(milliseconds: 1200));
      }
      final bring = find.text('Bring in 1 item');
      await tester.ensureVisible(bring);
      await tester.tap(bring);
      await pumpFor(tester, total: const Duration(seconds: 6));
      expect(router.state.uri.path, '/sources');
      expect(find.text('Queued 1 folder and 0 files from Google Drive.'),
          findsOneWidget);
      final integ = await rest.get('/users/$uid/integrations/google_drive');
      final cfg = integ.data['fields']['sync_config']['mapValue']['fields'];
      final folders =
          (cfg['folder_ids']['arrayValue']['values'] as List?) ?? const [];
      expect(folders.length, 1, reason: 'the sync folder was not stored');
      expect(integ.data['fields']['auto_sync_enabled']['booleanValue'], true,
          reason: 'Keep in sync did not turn auto-sync on');
    } finally {
      CloudReturn.session = null;
    }
  });

  // F-156 (5.52.0, ADR-203): the connect page is its own route, Notion's offer
  // arrives ticked, and nothing offers File under. The consent is stood in for
  // (`CloudReturn.session`, as F-151's run does) and so is Notion's listing —
  // the provider is the external edge, and the shim's Notion workspace lists
  // nothing — with two pages and a database. Everything else is real: Connect
  // through the shim, the claim, the route, and the import.
  testWidgets(
      'the connect page: an app return for Notion opens /connect/notion, every '
      'page arrives ticked, no File under, and Bring in lands on Sources with '
      'its notice (F-156)', (tester) async {
    const port = String.fromEnvironment('EMULATOR_FIRESTORE_PORT',
        defaultValue: '8080');
    final rest = Dio(BaseOptions(
      baseUrl: 'http://127.0.0.1:$port/v1/projects/noteletter-7a111'
          '/databases/(default)/documents',
      headers: {'Authorization': 'Bearer owner'},
      validateStatus: (_) => true,
    ));
    final uid = FirebaseAuth.instance.currentUser!.uid;
    final token = 'device-f156-${DateTime.now().millisecondsSinceEpoch}';
    // A re-run starts from a Notion the seed does not have: a NEW connection.
    await rest.delete('/users/$uid/integrations/notion');
    final now = DateTime.now().toUtc();
    final parked = await rest.post('/oauth_claims',
        queryParameters: {
          'documentId': sha256.convert(utf8.encode(token)).toString()
        },
        data: {
          'fields': {
            'uid': {'stringValue': uid},
            'provider': {'stringValue': 'notion'},
            'purpose': {'stringValue': 'connect'},
            'write': {'booleanValue': false},
            'code': {'stringValue': 'device-code-f156'},
            'created_at': {'timestampValue': now.toIso8601String()},
            'expires_at': {
              'timestampValue':
                  now.add(const Duration(minutes: 10)).toIso8601String()
            },
          },
        });
    expect(parked.statusCode, 200, reason: 'park: ${parked.data}');
    CloudReturn.session = (url) async =>
        'noteletter://cloud-connect?cloud_connect=claim'
        '&claim=$token&provider=notion';
    ApiService.instance.httpClientAdapter = _NotionWorkspace();
    try {
      final router = await pumpApp(tester);
      router.go('/sources');
      await pumpFor(tester, total: const Duration(seconds: 5));
      final notionRow = find.ancestor(
          of: find.text('Notion'), matching: find.byType(KitServiceRow));
      final connect =
          find.descendant(of: notionRow, matching: find.text('Connect'));
      await tester.ensureVisible(connect.first);
      await tester.tap(connect.first);
      await pumpFor(tester, total: const Duration(seconds: 8));

      // Its own route, pushed over Sources.
      expect(router.state.uri.path, '/connect/notion');
      expect(find.text('Notion, Connected'), findsOneWidget);
      // Every page and the database arrive ticked.
      for (final name in _NotionWorkspace.names) {
        final box = tester.widget<KitCheckbox>(find.byWidgetPredicate(
            (w) => w is KitCheckbox && w.semanticsLabel == 'Bring in $name'));
        expect(box.value, isTrue, reason: '$name did not arrive ticked');
      }
      // No File under, anywhere on the page (the sheet included).
      final head = find.byKey(const ValueKey('d-peek'));
      if (head.evaluate().isNotEmpty) {
        await tester.tap(head);
        await pumpFor(tester, total: const Duration(milliseconds: 1200));
      }
      expect(find.text('File under'), findsNothing);
      expect(find.text('NoteLetter chooses'), findsNothing);
      debugPrint('DEVICE-RUN F-156 /connect/notion: 3 of 3 ticked, no File under');

      final bring = find.text('Bring in 3 items');
      await tester.ensureVisible(bring);
      await tester.tap(bring);
      await pumpFor(tester, total: const Duration(seconds: 6));
      expect(router.state.uri.path, '/sources');
      expect(find.text('Queued 1 folder and 2 files from Notion.'),
          findsOneWidget,
          reason: 'the Library did not say what Bring in queued');
      debugPrint('DEVICE-RUN F-156 Bring in → /sources with its notice');
      expect(tester.takeException(), isNull);
    } finally {
      CloudReturn.session = null;
      ApiService.instance.resetTestSeams();
    }
  });

  // F-152: quick add, from every button web opens it with — Home's action
  // (the tab bar's centre on a phone), Home's checklist *Add your first
  // source*, an empty Home's *Paste a link* and drop zone (which picks first
  // and opens it already filing), the Library's action, and the tab bar's
  // default *Add* — then, in it: choosing files (the one-source question for
  // three screenshots; a refusal at the door as a row), adding a link (a real
  // fn_ingest_url through the shim, into a throwaway account), and *More
  // options →* to Add a source. The system picker is stood in for.
  testWidgets(
      'quick add opens from every entry point, files a link, asks the '
      'one-source question, and More options → is Add a source (F-152)',
      (tester) async {
    final prefs = await SharedPreferences.getInstance();
    final hadDismissed = prefs.getBool(LocalFlags.onboardDismissedKey);
    final hadExpanded = prefs.getBool(LocalFlags.onboardExpandedKey);
    final realPicker = FilePicker.platform;
    final email = 'f152-${DateTime.now().microsecondsSinceEpoch}@noteletter.test';
    await FirebaseAuth.instance
        .createUserWithEmailAndPassword(email: email, password: 'f152-run-1');
    final centre = find.byKey(const ValueKey('d-tab-action'));
    final sheet = find.byType(QuickAdd);
    Future<void> waitFor(Finder f, String what, {int seconds = 20}) async {
      for (var i = 0; i < seconds * 4 && f.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(f, findsWidgets, reason: 'never drew $what');
    }

    Future<void> opened(String from) async {
      await waitFor(sheet, 'quick add from $from');
      expect(find.text(QuickAdd.title), findsOneWidget, reason: from);
      expect(find.byType(BottomSheet), findsOneWidget,
          reason: '$from: on a phone it rises from the foot');
      debugPrint('DEVICE-RUN F-152 opened from $from');
    }

    Future<void> close() async {
      await tester.tap(find.byTooltip('Close').last);
      await pumpFor(tester, total: const Duration(seconds: 1));
      expect(sheet, findsNothing, reason: '× closes quick add');
    }

    try {
      // Past the first-run wizard, as F-141's fresh account is.
      await LocalFlags.setOnboarded(true);
      LocalFlags.onboardDismissed.value = false;
      await LocalFlags.setOnboardExpanded(true);
      KitPageTools.instance.reset();
      await FirebaseAuth.instance.currentUser!.getIdToken(true);
      await pumpFor(tester, total: const Duration(seconds: 2));
      final router = await pumpApp(tester);

      // ── an empty Home ──
      router.go('/');
      await waitFor(find.text('Your first sources'), 'Your first sources');
      await pumpFor(tester, total: const Duration(seconds: 1));
      // (1) Home's action, at the tab bar's centre.
      expect(find.descendant(of: centre, matching: find.text('Add')),
          findsOneWidget);
      await tester.tap(centre);
      await opened("Home's action (the tab bar's centre)");
      await close();
      // (2) the checklist's Add your first source.
      final step = find.text('Add your first source');
      await waitFor(step, 'the checklist step');
      await tester.ensureVisible(step.first);
      await pumpFor(tester, total: const Duration(milliseconds: 500));
      await tester.tap(step.first);
      await opened("the checklist's Add your first source");
      await close();
      // (3) Paste a link.
      final paste = find.text('Paste a link');
      await tester.ensureVisible(paste.first);
      await pumpFor(tester, total: const Duration(milliseconds: 500));
      await tester.tap(paste.first);
      await opened('Paste a link');
      await close();
      // (4) the drop zone: the picker first, then quick add already filing —
      // three screenshots, so the question is open. Closing abandons them.
      FakePicker.install(FakePicker.screenshots(3));
      final zone = find.text('Drop files to begin');
      await tester.ensureVisible(zone.first);
      await pumpFor(tester, total: const Duration(milliseconds: 500));
      await tester.tap(zone.first);
      await opened('the empty drop zone');
      await waitFor(find.text('Add these 3 images as one source?'),
          'the one-source question for a seeded pick');
      expect(find.text('GOING TO YOUR LIBRARY'), findsNothing,
          reason: 'nothing is sent before the answer');
      await close();

      // ── the Library ──
      router.go('/sources');
      await waitFor(find.text('The Library'), 'the Library');
      await pumpFor(tester, total: const Duration(seconds: 1));
      // (5) the Library's action.
      await tester.tap(centre);
      await opened("the Library's action (the tab bar's centre)");
      // Choose files: three screenshots → the question; then a file the
      // allowlist refuses → a row with its reason and no request.
      FakePicker.install(FakePicker.screenshots(3));
      await tester.tap(find.text('Drop files, or tap to add one'));
      await waitFor(find.text('Add these 3 images as one source?'),
          'the one-source question');
      expect(find.text(kScrollHint), findsWidgets);
      expect(find.text('One source'), findsOneWidget);
      expect(find.text('Separate sources'), findsOneWidget);
      FakePicker.install([
        PlatformFile(name: 'notes.py', size: 4, bytes: Uint8List(4)),
      ]);
      await tester.tap(find.text('Drop files, or tap to add one'));
      await waitFor(find.text('Source code files aren’t supported (.py).'),
          'the refused file’s reason');
      expect(find.text('GOING TO YOUR LIBRARY'), findsOneWidget);
      // Add a link: one real fn_ingest_url, into this throwaway account.
      final link = 'https://example.com/f152-${DateTime.now().millisecondsSinceEpoch}';
      final linkRow = find.byType(KitQaLinkRow);
      await tester.enterText(
          find.descendant(of: linkRow, matching: find.byType(TextField)), link);
      await pumpFor(tester, total: const Duration(milliseconds: 500));
      await tester.tap(find.descendant(of: linkRow, matching: find.text('Add')));
      // The row names the link less its scheme (web: cut at 44; this is 30).
      await waitFor(find.text(link.substring('https://'.length)), 'the link row');
      final upload = Provider.of<UploadNotifier>(
          tester.element(sheet), listen: false);
      for (var i = 0; i < 120; i++) {
        final row = upload.files.where((f) => f.linkType != null).lastOrNull;
        if (row != null && row.status.name != 'uploading' &&
            row.status.name != 'pending') {
          break;
        }
        await tester.pump(const Duration(milliseconds: 250));
      }
      final row = upload.files.where((f) => f.linkType != null).last;
      debugPrint('DEVICE-RUN F-152 link row: ${row.status.name} '
          'doc=${row.docId} error=${row.errorMessage}');
      expect(row.status.name, 'completed',
          reason: 'fn_ingest_url answered: ${row.errorMessage}');
      await waitFor(find.text('FILED'), 'the filed link row');
      expect(find.text('1 of 2 filed'), findsOneWidget);
      // (6) More options → Add a source.
      await tester.tap(find.text('More options →'));
      await pumpFor(tester, total: const Duration(seconds: 2));
      expect(router.state.matchedLocation, '/sources/add');
      expect(sheet, findsNothing);
      await waitFor(find.text('Add to Your Library'), 'Add a source');

      // (7) the tab bar's default Add, on a page that names no action.
      router.go('/activity');
      await pumpFor(tester, total: const Duration(seconds: 3));
      expect(find.descendant(of: centre, matching: find.text('Add')),
          findsOneWidget, reason: "Activity names no action: the bar's own Add");
      await tester.tap(centre);
      await opened("the tab bar's default Add");
      await close();
    } finally {
      FilePicker.platform = realPicker;
      if (hadDismissed == null) {
        await prefs.remove(LocalFlags.onboardDismissedKey);
      }
      LocalFlags.onboardDismissed.value = hadDismissed ?? false;
      if (hadExpanded == null) {
        await prefs.remove(LocalFlags.onboardExpandedKey);
      } else {
        await prefs.setBool(LocalFlags.onboardExpandedKey, hadExpanded);
      }
      LocalFlags.onboardExpanded.value = hadExpanded;
      await FirebaseAuth.instance.currentUser?.delete();
      await FirebaseAuth.instance
          .signInWithEmailAndPassword(email: seedEmail, password: seedPassword);
    }
    expect(tester.takeException(), isNull);
  });

  // F-217 (5.101.0, ADR-294): kit §20.4 in quick add. One opening with High
  // and the pin ticked files a link through the real fn_ingest_url (the
  // shim), and its row is read back: 0.8, the stamp, the pin. A second
  // opening starts at Default and off, and the link it files carries neither:
  // the default row — no stamp, no pin. A throwaway account.
  testWidgets(
      'quick add with High and the pin ticked files a link whose row carries '
      'source_priority 0.8, its stamp and next_letter_requested_at; left at '
      'Default and off it carries neither key (F-217)', (tester) async {
    final email = 'f217-${DateTime.now().microsecondsSinceEpoch}@noteletter.test';
    await FirebaseAuth.instance
        .createUserWithEmailAndPassword(email: email, password: 'f217-run-1');
    final centre = find.byKey(const ValueKey('d-tab-action'));
    final sheet = find.byType(QuickAdd);
    Future<void> waitFor(Finder f, String what, {int seconds = 20}) async {
      for (var i = 0; i < seconds * 4 && f.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(f, findsWidgets, reason: 'never drew $what');
    }

    KitSlideSwitch<String> priority() => tester.widget<KitSlideSwitch<String>>(
        find.descendant(of: sheet, matching: find.byType(KitSlideSwitch<String>)));
    KitCheckRow pinRow() => tester.widget<KitCheckRow>(
        find.descendant(of: sheet, matching: find.byType(KitCheckRow)));

    /// Adds [link] from the open sheet and waits for its row to answer;
    /// returns the document it made.
    Future<String> add(String link) async {
      final linkRow = find.byType(KitQaLinkRow);
      final upload =
          Provider.of<UploadNotifier>(tester.element(sheet), listen: false);
      // The row this add makes: the one that was not there before it.
      final before = {for (final f in upload.files) f.id};
      await tester.enterText(
          find.descendant(of: linkRow, matching: find.byType(TextField)), link);
      await pumpFor(tester, total: const Duration(milliseconds: 500));
      await tester.tap(find.descendant(of: linkRow, matching: find.text('Add')));
      UploadFile? mine() => upload.files
          .where((f) => f.linkType != null && !before.contains(f.id))
          .lastOrNull;
      for (var i = 0; i < 120; i++) {
        final row = mine();
        if (row != null &&
            row.status.name != 'uploading' &&
            row.status.name != 'pending') {
          break;
        }
        await tester.pump(const Duration(milliseconds: 250));
      }
      final row = mine();
      expect(row, isNotNull, reason: 'no row for $link');
      debugPrint('DEVICE-RUN F-217 $link: ${row!.status.name} '
          'doc=${row.docId} error=${row.errorMessage}');
      expect(row.status.name, 'completed',
          reason: 'fn_ingest_url answered: ${row.errorMessage}');
      return row.docId!;
    }

    Future<Map<String, dynamic>> stored(String docId) async =>
        (await FirebaseFirestore.instance
                .collection('documents')
                .doc(docId)
                .get())
            .data()!;

    Future<void> close() async {
      await tester.tap(find.byTooltip('Close').last);
      await pumpFor(tester, total: const Duration(seconds: 1));
      expect(sheet, findsNothing, reason: '× closes quick add');
    }

    try {
      await LocalFlags.setOnboarded(true);
      KitPageTools.instance.reset();
      await FirebaseAuth.instance.currentUser!.getIdToken(true);
      await pumpFor(tester, total: const Duration(seconds: 2));
      final router = await pumpApp(tester);
      router.go('/sources');
      await waitFor(find.text('The Library'), 'the Library');
      await pumpFor(tester, total: const Duration(seconds: 1));
      final stamp = DateTime.now().millisecondsSinceEpoch;

      // ── one opening: High, and the pin ticked ──
      await tester.tap(centre);
      await waitFor(sheet, 'quick add');
      await pumpFor(tester, total: const Duration(seconds: 1));
      expect(priority().value, 'default', reason: 'Default lit on open');
      expect(pinRow().value, isFalse, reason: 'the pin off on open');
      await tester.tap(find.descendant(of: sheet, matching: find.text('High')));
      await pumpFor(tester, total: const Duration(milliseconds: 500));
      final pin = find.descendant(
          of: sheet, matching: find.text(KitAddPriority.pinTitle));
      await tester.ensureVisible(pin);
      await pumpFor(tester, total: const Duration(milliseconds: 500));
      await tester.tap(pin);
      await pumpFor(tester, total: const Duration(milliseconds: 500));
      expect(priority().value, 'high');
      expect(pinRow().value, isTrue);
      final weighed = await add('https://example.com/?nl=f217-high-$stamp');
      final w = await stored(weighed);
      debugPrint('DEVICE-RUN F-217 weighed row: '
          'source_priority=${w['source_priority']} '
          'set_at=${w['source_priority_set_at']} '
          'pin=${w['next_letter_requested_at']}');
      expect(w['source_priority'], 0.8);
      expect(w['source_priority_set_at'], isNotNull,
          reason: 'a chosen number is stamped (ADR-155)');
      expect(w['next_letter_requested_at'], isNotNull,
          reason: 'the pin stamps next_letter_requested_at (INV-16)');
      await close();

      // ── a second opening: Default and off, so neither key ──
      await tester.tap(centre);
      await waitFor(sheet, 'quick add, again');
      await pumpFor(tester, total: const Duration(seconds: 1));
      expect(priority().value, 'default',
          reason: 'a new opening starts at Default');
      expect(pinRow().value, isFalse, reason: 'and unpinned');
      final plain = await add('https://example.com/?nl=f217-default-$stamp');
      final d = await stored(plain);
      debugPrint('DEVICE-RUN F-217 default row: '
          'source_priority=${d['source_priority']} '
          'set_at=${d['source_priority_set_at']} '
          'pin=${d['next_letter_requested_at']}');
      expect(d['source_priority_set_at'], isNull,
          reason: 'Default sent no sourcePriority: no stamp');
      expect(d['next_letter_requested_at'], isNull,
          reason: 'off sent no includeInNextLetter: no pin');
      await close();
    } finally {
      await FirebaseAuth.instance.currentUser?.delete();
      await FirebaseAuth.instance
          .signInWithEmailAndPassword(email: seedEmail, password: seedPassword);
    }
    expect(tester.takeException(), isNull);
  });

  // F-149 (5.48.0, screens/letters.md §Your librarian): the mission, edited
  // in Letter settings, goes through the real fn_newsletter_settings (the
  // shim), is stored trimmed, and a fresh visit reads it back into the field.
  testWidgets(
      'Your librarian: a mission typed in Letter settings is stored trimmed '
      'and read back on the next visit (F-149)', (tester) async {
    const port = String.fromEnvironment('EMULATOR_FIRESTORE_PORT',
        defaultValue: '8080');
    final rest = Dio(BaseOptions(
      baseUrl: 'http://127.0.0.1:$port/v1/projects/noteletter-7a111'
          '/databases/(default)/documents',
      headers: {'Authorization': 'Bearer owner'},
      validateStatus: (_) => true,
    ));
    final uid = FirebaseAuth.instance.currentUser!.uid;
    final mission = 'Read toward the Confessions, device run '
        '${DateTime.now().millisecondsSinceEpoch}.';
    final field = find.byKey(const ValueKey('lset-purpose'));
    final save = find.byKey(const ValueKey('lset-save'));

    final router = await pumpApp(tester);
    router.go('/letters/settings');
    await pumpFor(tester, total: const Duration(seconds: 5));
    await tester.ensureVisible(field);
    await tester.enterText(
        find.descendant(of: field, matching: find.byType(TextField)),
        '  $mission  ');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await pumpFor(tester, total: const Duration(seconds: 6));
    expect(find.text('Saved'), findsOneWidget,
        reason: 'the Save carrying the mission was not accepted');
    final doc = await rest.get('/users/$uid/settings/newsletter');
    expect(doc.data['fields']['purposeText']['stringValue'], mission,
        reason: 'the mission was not stored trimmed');

    router.go('/letters');
    await pumpFor(tester, total: const Duration(seconds: 2));
    router.go('/letters/settings');
    await pumpFor(tester, total: const Duration(seconds: 5));
    await tester.ensureVisible(field);
    expect(tester.widget<KitTextField>(field).controller.text, mission,
        reason: 'a fresh visit did not read the stored mission back');
  });

  // F-162 (5.60.1): *Letters sent* is the daily letters whose status is
  // `sent`, measured against the emulator's own records; and a refused Ask
  // turn offers Try again at text weight. The refusal is stood in at the
  // transport (the shim answers Ask), every other request goes for real.
  testWidgets(
      'Letters sent counts sent letters; a refused Ask turn offers Try again '
      'at text weight (F-162)', (tester) async {
    final uid = FirebaseAuth.instance.currentUser!.uid;
    final rows = await FirebaseFirestore.instance
        .collection('newsletters')
        .where('user_id', isEqualTo: uid)
        .get();
    final daily = rows.docs.where((d) => d.data()['kind'] != 'scripture');
    final sent = daily.where((d) => d.data()['status'] == 'sent').length;

    final router = await pumpApp(tester);
    router.go('/letters');
    await pumpFor(tester, total: const Duration(seconds: 6));
    final delivery = tester.widget<KitFigures>(find.byWidgetPredicate(
        (w) => w is KitFigures && w.label == 'Delivery'));
    final figure =
        delivery.rows.firstWhere((r) => r.$1 == 'Letters sent').$2;
    expect(figure.replaceAll('+', ''), '$sent',
        reason: 'the figure is the sent letters, not every row '
            '(${daily.length} daily rows)');

    ApiService.instance.httpClientAdapter = _Refuse('/fn_ask_turn');
    try {
      router.go('/ask');
      await pumpFor(tester, total: const Duration(seconds: 4));
      await tester.enterText(
          find.byKey(const ValueKey('ask-field')), 'What about bread?');
      await pumpFor(tester, total: const Duration(milliseconds: 500));
      await tester.tap(find.byKey(const ValueKey('ask-send')));
      await pumpFor(tester, total: const Duration(seconds: 3));
      expect(find.widgetWithText(KitHxLink, 'Try again'), findsOneWidget);
      expect(find.widgetWithText(KitButton, 'Try again'), findsNothing,
          reason: 'never a second filled brick over the send');
    } finally {
      ApiService.instance.resetTestSeams();
    }
  });

  // F-161 (5.60.0, ADR-214): past the crumb, the sheet carries the way back.
  // A device is a phone, so the sheet is the running head and the row heads
  // its dropped sheet. Reads the seed's device-run-long-doc (a page long
  // enough to scroll the crumb away).
  testWidgets(
      'scrolled past the crumb, the sheet opens on the way back and a tap goes '
      "where the crumb goes; the Library's sheet leads with Order (F-161)",
      (tester) async {
    final router = await pumpApp(tester);
    router.go('/reader/device-run-long-doc?from=%2Fsources');
    await pumpFor(tester, total: const Duration(seconds: 6));
    final row = find.byKey(const ValueKey('d-sheet-back'));
    expect(row, findsNothing, reason: 'a page at its top has one way back');
    // A real drag, twice: the crumb leaves the screen.
    for (var i = 0; i < 2; i++) {
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -500));
      await pumpFor(tester, total: const Duration(milliseconds: 750));
    }
    final peek = find.byKey(const ValueKey('d-peek'));
    expect(peek, findsOneWidget, reason: 'a phone runs the sheet as its head');
    await tester.tap(peek);
    await pumpFor(tester, total: const Duration(milliseconds: 1200));
    expect(row, findsOneWidget, reason: 'the dropped sheet leads with the way back');
    final back = find.descendant(of: row, matching: find.text('LIBRARY'));
    expect(back, findsOneWidget);
    await tester.tap(back);
    await pumpFor(tester, total: const Duration(seconds: 4));
    expect(router.state.uri.path, '/sources');

    // The Library's sheet: Order first, then Kind, then Shelf.
    await tester.tap(find.byKey(const ValueKey('d-peek')));
    await pumpFor(tester, total: const Duration(milliseconds: 1200));
    double y(String t) => tester.getTopLeft(find.text(t).first).dy;
    expect(y('ORDER'), lessThan(y('KIND')));
  });

  // F-157 (5.56.0, ADR-208): an import is not one request. The provider is the
  // external edge, and so is the import itself here: the point is what the
  // client SENDS, 50 files to a request with the folders in the first. The
  // connect, the claim and the route are real, as in F-156.
  testWidgets(
      'the import picker ticks past 50 files and Bring in on the connect page '
      "sends 50 to a request, the folders in the first; Notion's offer lists "
      'to its end with Bring in held (F-157)', (tester) async {
    const port = String.fromEnvironment('EMULATOR_FIRESTORE_PORT',
        defaultValue: '8080');
    final rest = Dio(BaseOptions(
      baseUrl: 'http://127.0.0.1:$port/v1/projects/noteletter-7a111'
          '/databases/(default)/documents',
      headers: {'Authorization': 'Bearer owner'},
      validateStatus: (_) => true,
    ));
    final uid = FirebaseAuth.instance.currentUser!.uid;
    final token = 'device-f157-${DateTime.now().millisecondsSinceEpoch}';
    await rest.delete('/users/$uid/integrations/notion');
    final now = DateTime.now().toUtc();
    final parked = await rest.post('/oauth_claims',
        queryParameters: {
          'documentId': sha256.convert(utf8.encode(token)).toString()
        },
        data: {
          'fields': {
            'uid': {'stringValue': uid},
            'provider': {'stringValue': 'notion'},
            'purpose': {'stringValue': 'connect'},
            'write': {'booleanValue': false},
            'code': {'stringValue': 'device-code-f157'},
            'created_at': {'timestampValue': now.toIso8601String()},
            'expires_at': {
              'timestampValue':
                  now.add(const Duration(minutes: 10)).toIso8601String()
            },
          },
        });
    expect(parked.statusCode, 200, reason: 'park: ${parked.data}');
    CloudReturn.session = (url) async =>
        'noteletter://cloud-connect?cloud_connect=claim'
        '&claim=$token&provider=notion';
    final workspace = _BatchedWorkspace();
    ApiService.instance.httpClientAdapter = workspace;
    try {
      final router = await pumpApp(tester);

      // The picker: Drive's page, past the old cap of 50, nothing refused.
      router.go('/sources/google_drive');
      await pumpFor(tester, total: const Duration(seconds: 5));
      await tester.tap(find.text('Browse files…'));
      await pumpFor(tester, total: const Duration(seconds: 4));
      for (final name in _BatchedWorkspace.driveNames) {
        final row = find.text(name);
        await tester.ensureVisible(row);
        await tester.pump(const Duration(milliseconds: 60));
        await tester.tap(row);
        await tester.pump(const Duration(milliseconds: 60));
      }
      expect(find.text('0/20 folders · 51 files'), findsOneWidget);
      expect(find.textContaining('limit reached'), findsNothing);
      final send = find.text('Import 51 items');
      await tester.ensureVisible(send);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(send);
      await pumpFor(tester, total: const Duration(seconds: 4));
      expect([for (final r in workspace.imports) (r['file_ids'] as List).length],
          [50, 1]);
      debugPrint('DEVICE-RUN F-157 picker: 51 files went as 50 + 1');
      workspace.imports.clear();

      // Notion's offer: its second page is held, and so is Bring in.
      router.go('/sources');
      await pumpFor(tester, total: const Duration(seconds: 5));
      final notionRow = find.ancestor(
          of: find.text('Notion'), matching: find.byType(KitServiceRow));
      final connect =
          find.descendant(of: notionRow, matching: find.text('Connect'));
      await tester.ensureVisible(connect.first);
      await tester.tap(connect.first);
      await pumpFor(tester, total: const Duration(seconds: 8));
      expect(router.state.uri.path, '/connect/notion');
      // A phone folds the sheet that holds the button, so read it where it is.
      final held = find.byWidgetPredicate((w) =>
          w is KitButton && w.label == 'Listing what Notion shared…',
          skipOffstage: false);
      expect(held, findsOneWidget,
          reason: 'Bring in says it is still listing');
      expect(tester.widget<KitButton>(held).onPressed, isNull,
          reason: 'Bring in is held until the listing ends');

      workspace.secondPage.complete();
      await pumpFor(tester, total: const Duration(seconds: 5));
      // Bring in lives in the page's sheet, which a phone folds (F-156).
      final sheetHead = find.byKey(const ValueKey('d-peek'));
      if (sheetHead.evaluate().isNotEmpty) {
        await tester.tap(sheetHead);
        await pumpFor(tester, total: const Duration(milliseconds: 1200));
      }
      final bring = find.widgetWithText(KitButton, 'Bring in 67 items');
      expect(bring, findsOneWidget, reason: 'the whole offer arrives ticked');
      await tester.ensureVisible(bring);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(bring);
      await pumpFor(tester, total: const Duration(seconds: 6));

      expect(router.state.uri.path, '/sources');
      final sent = workspace.imports;
      expect(sent, hasLength(2), reason: '65 files are two requests');
      expect(sent[0]['file_ids'], hasLength(50));
      expect(sent[0]['folder_ids'], hasLength(2),
          reason: 'the folders go in the first');
      expect(sent[1]['file_ids'], hasLength(15));
      expect(sent[1].containsKey('folder_ids'), isFalse,
          reason: 'a later batch carries files alone');
      expect(
          {
            for (final r in sent) ...(r['file_ids'] as List).cast<String>(),
          }.length,
          65,
          reason: 'every file exactly once');
      debugPrint('DEVICE-RUN F-157 connect: 2 folders + 65 files as 50 + 15');
    } finally {
      CloudReturn.session = null;
      ApiService.instance.resetTestSeams();
      await rest.delete('/users/$uid/integrations/notion');
    }
  });

  // F-158 (5.57.0, ADR-209 + ADR-210): a re-ticked page is a skipped row that
  // says why, and Notion's page says what a page keeps. The row comes from the
  // emulator, read through the real jobs subscription.
  testWidgets(
      'a duplicate import row shows its sentence; the Notion picker shows the '
      'note (F-158)', (tester) async {
    const port = String.fromEnvironment('EMULATOR_FIRESTORE_PORT',
        defaultValue: '8080');
    final rest = Dio(BaseOptions(
      baseUrl: 'http://127.0.0.1:$port/v1/projects/noteletter-7a111'
          '/databases/(default)/documents',
      headers: {'Authorization': 'Bearer owner'},
      validateStatus: (_) => true,
    ));
    Map<String, dynamic> str(String v) => {'stringValue': v};
    final uid = FirebaseAuth.instance.currentUser!.uid;
    final now = DateTime.now().toUtc().toIso8601String();
    const sentence = 'This page is already in your library as “Commonplace '
        'book”, so it was not read again.';
    final wrote = await rest.patch('/users/$uid/integrations/notion', data: {
      'fields': {
        'provider': str('notion'),
        'token_valid': {'booleanValue': true},
        'provider_email': str('device@example.test'),
      },
    });
    expect(wrote.statusCode, 200, reason: 'integration: ${wrote.data}');
    final job = await rest.patch('/cloud_import_jobs/device-f158-dup', data: {
      'fields': {
        'user_id': str(uid),
        'provider': str('notion'),
        'provider_file_id': str('device-f158-page'),
        'provider_file_name': str('Commonplace book'),
        'provider_path': str(''),
        'mime_type': str('application/x-notion-page'),
        'status': str('skipped'),
        'skip_reason': str('duplicate'),
        'error_message': str(sentence),
        'created_at': {'timestampValue': now},
        'completed_at': {'timestampValue': now},
      },
    });
    expect(job.statusCode, 200, reason: 'job: ${job.data}');
    try {
      final router = await pumpApp(tester);
      router.go('/sources/notion');
      await pumpFor(tester, total: const Duration(seconds: 6));
      expect(router.state.uri.path, '/sources/notion');
      expect(find.textContaining('Notion pages keep their headings'),
          findsOneWidget,
          reason: "Bring in's line on Notion says what a page keeps");
      final said = find.text(sentence);
      await tester.scrollUntilVisible(said.first, 300,
          scrollable: find.byType(Scrollable).first);
      await tester.pump(const Duration(milliseconds: 300));
      expect(said, findsWidgets, reason: 'the row says why it was skipped');
      expect(find.text('ALREADY IMPORTED'), findsWidgets);
      debugPrint('DEVICE-RUN F-158 the row and the note both drew');
    } finally {
      await rest.delete('/cloud_import_jobs/device-f158-dup');
      await rest.delete('/users/$uid/integrations/notion');
    }
  });

  // F-159 (5.58.0, ADR-211 + ADR-212): a full window says it is a window, and a
  // link to a Notion page in the library opens that source. 2,000 real rows,
  // because the failure was printing a window as the library.
  testWidgets(
      'the Library and Home folios over a full documents window read 2,000+; a '
      'Notion sub-page link in a page opens the sub-page in the Reader, and '
      'Back names the parent (F-159)', (tester) async {
    const port = String.fromEnvironment('EMULATOR_FIRESTORE_PORT',
        defaultValue: '8080');
    const root = 'projects/noteletter-7a111/databases/(default)/documents';
    final rest = Dio(BaseOptions(
      baseUrl: 'http://127.0.0.1:$port/v1/$root',
      headers: {'Authorization': 'Bearer owner'},
      validateStatus: (_) => true,
    ));
    final commit = 'http://127.0.0.1:$port/v1/$root:commit';
    Map<String, dynamic> str(String v) => {'stringValue': v};
    Map<String, dynamic> intv(int v) => {'integerValue': '$v'};
    final uid = FirebaseAuth.instance.currentUser!.uid;
    final now = DateTime.now().toUtc();
    final stamp = {'timestampValue': now.toIso8601String()};
    final page = 'a' * 32;
    final dashed = '${page.substring(0, 8)}-${page.substring(8, 12)}-'
        '${page.substring(12, 16)}-${page.substring(16, 20)}-'
        '${page.substring(20)}';
    Map<String, dynamic> docFields(String title) => {
          'user_id': str(uid),
          'title': str(title),
          'type': str('plain'),
          'mime_type': str('text/plain'),
          'status': str('complete'),
          'created_at': stamp,
          'processed_at': stamp,
          'chunk_count': intv(1),
          'word_count': intv(10),
        };
    Map<String, dynamic> chunkFields(String doc, String html, String text) => {
          'user_id': str(uid),
          'document_id': str(doc),
          'chunk_index': intv(0),
          'html': str(html),
          'text': str(text),
          'source_type': str('plain'),
          'created_at': stamp,
        };
    final ids = [for (var i = 0; i < 2000; i++) 'dv-f159-$i'];
    for (var i = 0; i < ids.length; i += 500) {
      final r = await rest.post(commit, data: {
        'writes': [
          for (final id in ids.skip(i).take(500))
            {
              'update': {
                'name': '$root/documents/$id',
                'fields': docFields('Window row $id'),
              },
            },
        ],
      });
      expect(r.statusCode, 200, reason: 'seed at $i: ${r.data}');
    }
    const parent = 'dv-f159-parent';
    const child = 'dv-f159-child';
    for (final (path, fields) in [
      ('/documents/$parent', docFields('The parent page')),
      ('/documents/$child', docFields('The sub-page')),
      (
        '/chunks/$parent-0',
        chunkFields(
            parent,
            '<p>See <a href="https://www.notion.so/$page">The sub-page</a>.</p>',
            'See The sub-page.'),
      ),
      (
        '/chunks/$child-0',
        chunkFields(child, '<p>The sub-page itself.</p>', 'The sub-page itself.'),
      ),
      (
        '/cloud_import_jobs/dv-f159-job',
        {
          'user_id': str(uid),
          'provider': str('notion'),
          'provider_file_id': str(dashed),
          'provider_file_name': str('The sub-page'),
          'document_id': str(child),
          'status': str('complete'),
          'created_at': stamp,
        },
      ),
    ]) {
      final r = await rest.patch(path, data: {'fields': fields});
      expect(r.statusCode, 200, reason: '$path: ${r.data}');
    }
    try {
      final router = await pumpApp(tester);
      router.go('/sources');
      await pumpFor(tester, total: const Duration(seconds: 8));
      // A folio is drawn in caps, so ask for the words in any case.
      Finder saysAnyCase(String words) => find.byWidgetPredicate((w) =>
          w is Text &&
          (w.data ?? w.textSpan?.toPlainText() ?? '')
              .toLowerCase()
              .contains(words));
      expect(saysAnyCase('2,000+ volumes'), findsWidgets,
          reason: 'the Library names a full window as a floor');
      router.go('/');
      await pumpFor(tester, total: const Duration(seconds: 6));
      expect(saysAnyCase('2,000+ sources'), findsWidgets,
          reason: 'Home names it too');
      expect(saysAnyCase('+ passages'), findsWidgets);
      debugPrint('DEVICE-RUN F-159 both folios read a floor');

      router.go('/reader/$parent?from=/sources');
      await pumpFor(tester, total: const Duration(seconds: 8));
      TapGestureRecognizer? hit;
      for (final rt in tester.widgetList<RichText>(find.byType(RichText))) {
        rt.text.visitChildren((span) {
          if (span is TextSpan &&
              span.text == 'The sub-page' &&
              span.recognizer is TapGestureRecognizer) {
            hit = span.recognizer! as TapGestureRecognizer;
            return false;
          }
          return true;
        });
        if (hit != null) break;
      }
      expect(hit, isNotNull, reason: 'the link is drawn as a link');
      hit!.onTap!();
      await pumpFor(tester, total: const Duration(seconds: 6));
      // A passage is drawn as rich text.
      expect(find.textContaining('The sub-page itself', findRichText: true),
          findsWidgets,
          reason: "the sub-page's own passage, in the Reader");
      expect(
          find.byWidgetPredicate(
              (w) => w is KitDBackControl && w.label == 'The parent page'),
          findsOneWidget,
          reason: 'Back names the parent');
      debugPrint('DEVICE-RUN F-159 the link opened the sub-page, Back named it');
    } finally {
      for (var i = 0; i < ids.length; i += 500) {
        await rest.post(commit, data: {
          'writes': [
            for (final id in ids.skip(i).take(500))
              {'delete': '$root/documents/$id'},
          ],
        });
      }
      for (final path in [
        '/documents/$parent',
        '/documents/$child',
        '/chunks/$parent-0',
        '/chunks/$child-0',
        '/cloud_import_jobs/dv-f159-job',
      ]) {
        await rest.delete(path);
      }
    }
  });

  // F-160 (5.59.0, ADR-213): a connected service's own page. Google Drive is
  // in the seed, with `seed-import-job-1` complete → seed-doc-pdf-complete.
  // Disconnect is last: it removes the seed's integration for the rest of
  // this boot.
  testWidgets(
      "Manage opens a service's page; a row shows its shelves and opens its "
      'source; Disconnect confirms there and returns to the Library (F-160)',
      (tester) async {
    final router = await pumpApp(tester);
    router.go('/sources');
    await pumpFor(tester, total: const Duration(seconds: 5));

    // The Library's row says Manage, never Disconnect.
    final driveRow = find.ancestor(
        of: find.text('Google Drive'), matching: find.byType(KitServiceRow));
    final manage = find.descendant(
        of: driveRow.first, matching: find.widgetWithText(KitLibAct, 'Manage'));
    expect(manage, findsOneWidget);
    expect(find.widgetWithText(KitLibAct, 'Disconnect'), findsNothing);
    await tester.ensureVisible(manage);
    await tester.tap(manage);
    await pumpFor(tester, total: const Duration(seconds: 5));
    expect(router.state.uri.path, '/sources/google_drive');
    expect(
        [
          for (final e in find.byType(KitSecHead).evaluate())
            (e.widget as KitSecHead).title
        ],
        ['Bring in', 'Sync settings', 'Filing', 'Import history', 'Connection']);

    // Import history: the complete row says its shelves and opens its source.
    final link =
        find.byKey(const ValueKey('import-row-link-seed-import-job-1'));
    await tester.scrollUntilVisible(link, 300,
        scrollable: find.byType(Scrollable).first);
    expect(
        find.descendant(of: link, matching: find.byType(KitImportShelves)),
        findsOneWidget,
        reason: 'a complete row says where it landed');
    await tester.tap(link);
    await pumpFor(tester, total: const Duration(seconds: 5));
    expect(router.state.uri.path, '/reader/seed-doc-pdf-complete');
    expect(router.state.uri.queryParameters['from'], '/sources/google_drive');
    // The Reader names the service as its way back. The control draws its
    // label in mono caps, so ask the widget, never the drawn text.
    expect(
        find.byWidgetPredicate(
            (w) => w is KitDBackControl && w.label == 'Google Drive'),
        findsOneWidget);
    router.go('/sources/google_drive');
    await pumpFor(tester, total: const Duration(seconds: 5));

    // Connection: Disconnect behind its §18 confirm, then the Library.
    final disconnect = find.widgetWithText(KitLibAct, 'Disconnect');
    await tester.scrollUntilVisible(disconnect, 300,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(disconnect);
    await pumpFor(tester, total: const Duration(seconds: 2));
    expect(find.text('Disconnect Google Drive?'), findsOneWidget);
    await tester.tap(find.widgetWithText(KitButton, 'Disconnect').last);
    await pumpFor(tester, total: const Duration(seconds: 6));
    expect(router.state.uri.path, '/sources');
    expect(find.byType(KitLibNote), findsOneWidget,
        reason: 'the Library says what the provider answered');
  });

  // F-210 — component-kit §44, the on-screen keyboard (5.98.0 UI-only). Only a
  // device has a software keyboard: Tier-1 proves focus, this proves the
  // keyboard itself, read as the view's bottom inset. Boot the simulator
  // headless (or with I/O → Keyboard → Connect Hardware Keyboard off), or the
  // inset stays 0 and the run says so.
  testWidgets(
      "the on-screen keyboard goes down on a tap on the page, Return in "
      "Search, a drag of Search's results and Ask's send; a prompt and Send "
      "act on the first tap; the shelf picker's list scrolls with it up (F-210)",
      (tester) async {
    double kb() => tester.view.viewInsets.bottom / tester.view.devicePixelRatio;
    bool editing() => KitKeyboard.editing() != null;
    Future<void> settle() =>
        pumpFor(tester, total: const Duration(milliseconds: 1500));
    Future<void> up(Finder field, String where) async {
      await tester.tap(field);
      await settle();
      expect(editing(), isTrue, reason: '$where: the field took focus');
      expect(kb(), greaterThan(150),
          reason: '$where: no software keyboard — is a hardware keyboard '
              'connected to the simulator?');
    }

    void down(String why) {
      expect(editing(), isFalse, reason: '$why: editing did not end');
      expect(kb(), lessThan(1), reason: '$why: the keyboard stayed up');
    }

    final router = await pumpApp(tester);
    final made = <String>[];
    // A tap that lands on something else is the whole question here: the
    // keyboard covers the lower half of a phone, so a target must be brought
    // above it first, as a reader would.
    WidgetController.hitTestWarningShouldBeFatal = true;
    try {
      // ── Search ──
      router.go('/search');
      await pumpFor(tester, total: const Duration(seconds: 3));
      final field = find.byKey(const ValueKey('search-field'));
      expect(field, findsOneWidget);

      // Rule 1: a tap on the page's stand — a heading, no control.
      await up(field, 'Search');
      await tester.tap(find.text('Try searching for'));
      await settle();
      down('a tap on the heading');

      // Rule 2: a prompt acts on the tap that lands while the keyboard is up.
      await up(field, 'Search, again');
      const prompt = 'Notes on habit formation';
      await tester.ensureVisible(find.text(prompt));
      await tester.pump();
      expect(editing(), isTrue, reason: 'bringing the prompt up is no drag');
      await tester.tap(find.text(prompt));
      await tester.pump();
      expect(
          tester
              .widget<EditableText>(find.descendant(
                  of: field, matching: find.byType(EditableText)))
              .controller
              .text,
          prompt,
          reason: 'the prompt did not run on its first tap');
      await settle();

      // Rule 4: Return searches, then ends editing.
      await up(field, 'Search, for Return');
      await tester.enterText(field, 'pasta');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await settle();
      down('Return in Search');
      final rows = find.byType(SearchResultD);
      for (var i = 0; i < 120 && rows.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(rows, findsWidgets, reason: 'Return did not search');

      // Rule 3: a drag of the results ends editing as the list moves.
      await up(field, 'Search, for the drag');
      final row = rows.hitTestable().first;
      expect(row, findsOneWidget, reason: 'no result above the keyboard');
      final page = find
          .ancestor(of: row, matching: find.byType(Scrollable))
          .first;
      final pos = tester.state<ScrollableState>(page).position;
      final before = pos.pixels;
      await tester.dragFrom(tester.getCenter(row), const Offset(0, -160));
      await settle();
      expect(pos.pixels, isNot(before), reason: 'the drag did not scroll');
      down("a drag of Search's results");

      // ── Ask: Send acts on the first tap, and ends editing (rule 5) ──
      router.go('/ask');
      await pumpFor(tester, total: const Duration(seconds: 4));
      final ask = find.byKey(const ValueKey('ask-field'));
      await up(ask, 'Ask');
      const question = 'What have I saved about pasta? (F-210)';
      await tester.enterText(ask, question);
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('ask-send')));
      await tester.pump();
      expect(find.text(question), findsOneWidget,
          reason: 'Send did not send on its first tap');
      await settle();
      down("Ask's send");
      final chat = Provider.of<ChatNotifier>(
          tester.element(find.byType(KitAskComposer)),
          listen: false);
      for (var i = 0; i < 80 && chat.sending; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      final thread = chat.activeId;
      if (thread != null) await Api.instance.deleteAskThread(thread);

      // ── The shelf picker: one region with its field (rule 6) ──
      // The seed holds four shelves; the list scrolls past six.
      for (var i = 1; i <= 8; i++) {
        final r = await Api.instance.createTag('F-210 shelf $i');
        made.add(r['tagId'] as String);
      }
      router.go('/reader/seed-doc-pdf-complete');
      await _readerLoaded(tester);
      await _openSourceDetails(tester);
      final add = find.descendant(
          of: find.byKey(const ValueKey('d-panel')),
          matching: find.text('Shelf'));
      await tester.ensureVisible(add);
      await tester.pump();
      await tester.tap(add);
      await settle();
      expect(find.byKey(const ValueKey('shelf-pick-search')), findsOneWidget,
          reason: 'the picker did not open');
      expect(editing(), isTrue, reason: 'the picker opens on its field');
      expect(kb(), greaterThan(150), reason: 'no keyboard under the picker');
      final list = find.descendant(
          of: find.byType(KitKeyboardRegion), matching: find.byType(ListView));
      final listPos = tester
          .state<ScrollableState>(
              find.descendant(of: list, matching: find.byType(Scrollable)))
          .position;
      expect(listPos.maxScrollExtent, greaterThan(0),
          reason: 'the list is too short to scroll');
      final grab = tester.getTopLeft(list) + const Offset(60, 30);
      final above = tester.view.physicalSize.height /
              tester.view.devicePixelRatio -
          kb();
      expect(grab.dy, lessThan(above),
          reason: "the picker's list sits behind the keyboard");
      await tester.dragFrom(grab, const Offset(0, -80));
      await settle();
      expect(listPos.pixels, greaterThan(0), reason: 'the list did not scroll');
      expect(editing(), isTrue, reason: "scrolling the picker's list ended editing");
      expect(kb(), greaterThan(150), reason: "the picker's list put the keyboard down");
      expect(find.byKey(const ValueKey('shelf-pick-search')), findsOneWidget,
          reason: "scrolling the picker's list closed it");
      debugPrint('DEVICE-RUN F-210 keyboard ${kb().round()}pt; picker list '
          '${listPos.pixels.round()}/${listPos.maxScrollExtent.round()}');
    } finally {
      WidgetController.hitTestWarningShouldBeFatal = false;
      // The shelves this run made, straight out of the emulator.
      const port = String.fromEnvironment('EMULATOR_FIRESTORE_PORT',
          defaultValue: '8080');
      final rest = Dio(BaseOptions(
        baseUrl: 'http://127.0.0.1:$port/v1/projects/noteletter-7a111'
            '/databases/(default)/documents',
        headers: {'Authorization': 'Bearer owner'},
        validateStatus: (_) => true,
      ));
      for (final id in made) {
        await rest.delete('/tags/$id');
      }
    }
  });

  // F-184 (reader.md §Listen; ADR-046): an uploaded recording's
  // source_audio_url is null BY DESIGN, its URL minted per request by
  // fn_get_raw_document_url. Listen said *No narration yet.* and offered to
  // synthesize a voice reading the transcript of the reader's own recording.
  // Here a real WAV sits in the storage emulator, the shim signs it, and the
  // panel loads it, plays it, and offers nothing else. Since 5.102.0 (F-219)
  // nothing is signed until Play: the card before it reads the stored
  // `duration_seconds` (reader.md §The app's player).
  testWidgets('an uploaded recording plays itself in Listen and is never '
      'offered narration', (tester) async {
    const port =
        String.fromEnvironment('EMULATOR_FIRESTORE_PORT', defaultValue: '8080');
    const storagePort =
        String.fromEnvironment('EMULATOR_STORAGE_PORT', defaultValue: '9199');
    const root = 'projects/noteletter-7a111/databases/(default)/documents';
    const bucket = 'noteletter-7a111.firebasestorage.app';
    final host = ApiService.emulatorHost;
    final rest = Dio(BaseOptions(
      baseUrl: 'http://$host:$port/v1/$root',
      headers: {'Authorization': 'Bearer owner'},
      validateStatus: (_) => true,
    ));
    Map<String, dynamic> str(String v) => {'stringValue': v};
    Map<String, dynamic> intv(int v) => {'integerValue': '$v'};
    final uid = FirebaseAuth.instance.currentUser!.uid;
    final n = DateTime.now().millisecondsSinceEpoch;
    final docId = 'dv-f184-$n';
    final path = 'uploads/$uid/f184-$n.wav';
    final stamp = {
      'timestampValue': DateTime.now().toUtc().toIso8601String(),
    };

    // Three seconds of a quiet 440 Hz tone, 8 kHz 16-bit mono.
    Uint8List wav(int seconds) {
      const rate = 8000;
      final samples = rate * seconds;
      final b = ByteData(44 + samples * 2);
      void tag(int at, String t) {
        for (var i = 0; i < 4; i++) {
          b.setUint8(at + i, t.codeUnitAt(i));
        }
      }
      tag(0, 'RIFF');
      b.setUint32(4, 36 + samples * 2, Endian.little);
      tag(8, 'WAVE');
      tag(12, 'fmt ');
      b.setUint32(16, 16, Endian.little);
      b.setUint16(20, 1, Endian.little);
      b.setUint16(22, 1, Endian.little);
      b.setUint32(24, rate, Endian.little);
      b.setUint32(28, rate * 2, Endian.little);
      b.setUint16(32, 2, Endian.little);
      b.setUint16(34, 16, Endian.little);
      tag(36, 'data');
      b.setUint32(40, samples * 2, Endian.little);
      for (var i = 0; i < samples; i++) {
        b.setInt16(44 + i * 2,
            (800 * math.sin(2 * math.pi * 440 * i / rate)).round(), Endian.little);
      }
      return b.buffer.asUint8List();
    }

    final up = await Dio(BaseOptions(validateStatus: (_) => true)).post(
      'http://$host:$storagePort/upload/storage/v1/b/$bucket/o',
      queryParameters: {'uploadType': 'media', 'name': path},
      data: Stream.fromIterable([wav(3)]),
      options: Options(headers: {
        'Authorization': 'Bearer owner',
        Headers.contentTypeHeader: 'audio/wav',
        Headers.contentLengthHeader: 44 + 8000 * 3 * 2,
      }),
    );
    expect(up.statusCode, 200, reason: 'storage seed: ${up.data}');
    for (final (p, fields) in [
      (
        '/documents/$docId',
        {
          'user_id': str(uid),
          'title': str('F-184 recording'),
          'type': str('audio'),
          'mime_type': str('audio/wav'),
          'status': str('complete'),
          'gcs_path': str(path),
          'created_at': stamp,
          'processed_at': stamp,
          'chunk_count': intv(1),
          'word_count': intv(6),
          'duration_seconds': intv(3),
        }
      ),
      (
        '/chunks/$docId-0',
        {
          'user_id': str(uid),
          'document_id': str(docId),
          'chunk_index': intv(0),
          'html': str('<p>The recording, transcribed for the test.</p>'),
          'text': str('The recording, transcribed for the test.'),
          'source_type': str('audio'),
          'created_at': stamp,
        }
      ),
    ]) {
      final r = await rest.patch(p, data: {'fields': fields});
      expect(r.statusCode, 200, reason: 'seed $p: ${r.data}');
    }

    try {
      final router = await pumpApp(tester);
      router.go('/reader/$docId');
      await pumpFor(tester, total: const Duration(seconds: 4));
      await _readerJump(tester, 'Listen');
      expect(find.text('Generate audio'), findsNothing);
      expect(find.text('No narration yet.'), findsNothing);

      // Waiting on Play: the transport's Play, and the recording's own
      // length left to play, read from the stored length — nothing signed.
      // (A phone's reader is in sections, where the panel draws no eyebrow —
      // the `Listen · m:ss` head is the wide layout's.)
      final listen = find.byType(ListenPanel);
      final play = find.descendant(of: listen, matching: find.byTooltip('Play'));
      for (var i = 0; i < 40 && play.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(play, findsOneWidget, reason: 'no Play on the recording\'s card');
      final left = find.descendant(of: listen, matching: find.text('-0:03'));
      expect(left, findsOneWidget,
          reason: 'the recording\'s stored three seconds are not on its card');
      expect(
          find.textContaining('The recording itself, at your pace.'),
          findsOneWidget);
      expect(find.textContaining('Hear the source read aloud'), findsNothing);
      const said = '-0:03 left, Play';

      // It plays: Play signs it, loads it, and the clock moves.
      await tester.tap(play);
      var moved = false;
      for (var i = 0; i < 60 && !moved; i++) {
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.text('Generate audio'), findsNothing,
            reason: 'offered narration while the recording loaded');
        moved = find.text('0:01').evaluate().isNotEmpty ||
            find.text('0:02').evaluate().isNotEmpty;
      }
      final failed = find.descendant(
          of: listen, matching: find.byType(KitFailureInline));
      expect(moved, isTrue,
          reason: 'the recording did not play: '
              '${failed.evaluate().map((e) => (e.widget as KitFailureInline).message).toList()}');
      expect(NowPlaying.instance.item?.key, 'doc:$docId',
          reason: 'it plays in the app\'s player');
      debugPrint('DEVICE-RUN F-184 "$said" played; no narration offered');
      await NowPlaying.instance.stop();
      await pumpFor(tester, total: const Duration(milliseconds: 500));
    } finally {
      await rest.delete('/chunks/$docId-0');
      await rest.delete('/documents/$docId');
      await Dio(BaseOptions(validateStatus: (_) => true)).delete(
          'http://$host:$storagePort/storage/v1/b/$bucket/o/'
          '${Uri.encodeComponent(path)}',
          options: Options(headers: {'Authorization': 'Bearer owner'}));
    }
  });

  // F-219 (component-kit §45, 5.102.0, ADR-295): Listen is the APP's — one
  // player above the router that outlives the page, the bar at the foot of
  // the pane, and the system's Now Playing. A simulator has no lock screen to
  // press: what the lock screen draws, and what its buttons send, is
  // audio_service's handler, so this reads what the handler told the
  // platform and drives it as the lock screen does. The lock screen itself,
  // on the iPhone, is the human half. Needs, in the emulator:
  //   tool/seed_listen_audio.py --seconds 90       (the PDF's narration)
  //   tool/seed_letters.py, tool/seed_read_aloud.py (a letter that plays)
  testWidgets("on the iPhone: start a source's Listen, leave the reader, lock "
      'the phone; Now Playing shows its title, source and artwork, and '
      'play/pause/skip work from the lock screen; then the letter read aloud, '
      'the same', (tester) async {
    await NowPlaying.connectSystem();
    final np = NowPlaying.instance;
    expect(np.system, isA<NowPlayingHandler>(),
        reason: 'the system player did not connect');
    final handler = np.system! as NowPlayingHandler;
    final bar = find.byKey(const ValueKey('np-bar'));

    // Always at least one frame: the engine's state can land before any
    // pump, and the bar is read from what was last built.
    Future<void> until(bool Function() done, String why) async {
      await tester.pump(const Duration(milliseconds: 100));
      for (var i = 0; i < 80 && !done(); i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      await tester.pump();
      expect(done(), isTrue, reason: why);
    }

    Future<void> plays(String what) => until(
        () => np.playing && np.time > const Duration(milliseconds: 300),
        '$what did not play: ${np.error}');

    /// What the lock screen shows and what its buttons do.
    Future<void> lockScreen(String what, {required String title}) async {
      final m = handler.mediaItem.value;
      expect(m, isNotNull, reason: '$what: no Now Playing entry');
      expect(m!.title, title, reason: '$what: its title');
      expect(m.album, 'NoteLetter');
      expect(m.artUri, isNotNull, reason: '$what: no artwork');
      expect(['file', 'https', 'http'], contains(m.artUri!.scheme));
      expect(m.duration, np.duration);
      var s = handler.playbackState.value;
      expect(s.playing, isTrue);
      expect(s.controls.map((c) => c.action), [
        MediaAction.rewind,
        MediaAction.pause,
        MediaAction.fastForward,
        MediaAction.stop,
      ]);
      expect(s.systemActions, contains(MediaAction.seek));

      final len = np.duration;
      Duration clamp(Duration d) =>
          d < Duration.zero ? Duration.zero : (d > len ? len : d);
      await handler.pause();
      await until(() => !np.playing, '$what: Pause from the lock screen');
      expect(handler.playbackState.value.playing, isFalse);
      expect(find.descendant(of: bar, matching: find.byTooltip('Play')),
          findsOneWidget, reason: "$what: the bar did not follow the lock "
              "screen's Pause");
      await handler.seek(const Duration(seconds: 5));
      expect(np.time, const Duration(seconds: 5), reason: '$what: seek');
      await handler.fastForward();
      final ahead = clamp(const Duration(seconds: 20));
      expect(np.time, ahead, reason: '$what: +15 s');
      await handler.rewind();
      expect(np.time, clamp(ahead - const Duration(seconds: 15)),
          reason: '$what: −15 s');
      expect(handler.playbackState.value.updatePosition, np.time);
      final from = np.time;
      await handler.play();
      await until(() => np.playing && np.time > from,
          '$what: Play from the lock screen: ${np.error}');
      s = handler.playbackState.value;
      expect(s.playing, isTrue);
      debugPrint('DEVICE-RUN F-219 $what: "${m.title}" · ${m.artist} · '
          '${m.album} · ${m.artUri!.scheme} art · ${len.inSeconds}s; '
          'pause, seek 5, +15 → ${ahead.inSeconds}, −15, play');
    }

    try {
      final router = await pumpApp(tester);

      // ── A source: Listen, Play, leave the reader ──
      router.go('/reader/seed-doc-pdf-complete');
      await _readerLoaded(tester);
      await _readerJump(tester, 'Listen');
      final play = find.descendant(
          of: find.byType(ListenPanel), matching: find.byTooltip('Play'));
      for (var i = 0; i < 40 && play.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(play, findsOneWidget,
          reason: 'run tool/seed_listen_audio.py --seconds 90 first — the '
              'PDF has no narration to play');
      await tester.tap(play);
      await plays('the source');
      expect(np.item?.key, 'doc:seed-doc-pdf-complete');
      final source = np.item!.title;
      expect(bar, findsNothing,
          reason: "the bar stands down while the item's own card shows");

      router.go('/sources');
      await pumpFor(tester, total: const Duration(seconds: 2));
      expect(np.playing, isTrue, reason: 'leaving the reader stopped it');
      expect(bar, findsOneWidget, reason: 'no bar once the reader was left');
      expect(find.descendant(of: bar, matching: find.text(source)),
          findsOneWidget);
      expect(find.descendant(of: bar, matching: find.text('NOW READING')),
          findsOneWidget);
      await lockScreen('the source', title: source);

      // The bar's title opens it: the reader, at Listen, its card showing
      // the player where it is — and the bar stands down again.
      await tester.tap(find.byKey(const ValueKey('np-open')));
      await pumpFor(tester, total: const Duration(seconds: 3));
      expect(router.state.uri.path, '/reader/seed-doc-pdf-complete');
      expect(find.byType(ListenPanel), findsOneWidget);
      expect(np.item?.key, 'doc:seed-doc-pdf-complete',
          reason: 'opening it started something else');
      await until(() => bar.evaluate().isEmpty,
          'the bar stayed up over its own card');

      // ── The letter read aloud ──
      router.go('/letters');
      final read = find.byKey(const ValueKey('d-letters-read'));
      for (var i = 0; i < 60 && read.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(read, findsOneWidget,
          reason: 'run tool/seed_letters.py first — no letter to open');
      await tester.ensureVisible(read);
      await tester.pump();
      await tester.tap(read);
      await pumpFor(tester, total: const Duration(seconds: 2));
      final listen = find.byKey(const ValueKey('letter-listen'));
      for (var i = 0; i < 20 && listen.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(listen, findsOneWidget,
          reason: 'run tool/seed_read_aloud.py first — Read aloud is off');
      expect(np.item?.key, 'doc:seed-doc-pdf-complete',
          reason: "the letter's card interrupted the source before its "
              'Listen was pressed');
      await tester.ensureVisible(listen);
      await tester.pump();
      await tester.tap(listen);
      await until(() => np.item?.key.startsWith('letter:') ?? false,
          "the letter's Listen did not take the player");
      await plays('the letter');
      final letter = np.item!.title;
      final letterKey = np.item!.key;

      router.go('/sources');
      await pumpFor(tester, total: const Duration(seconds: 2));
      expect(bar, findsOneWidget);
      expect(find.descendant(of: bar, matching: find.text(letter)),
          findsOneWidget);
      expect(
          find.descendant(
              of: bar, matching: find.text('THE LETTER, READ ALOUD')),
          findsOneWidget);
      expect(handler.mediaItem.value?.artist, 'The letter, read aloud');
      await lockScreen('the letter', title: letter);

      await tester.tap(find.byKey(const ValueKey('np-open')));
      await pumpFor(tester, total: const Duration(seconds: 3));
      expect(router.state.uri.path, '/letters');
      expect(find.byType(LetterListen), findsOneWidget,
          reason: "the bar's title did not open the letter");
      expect(np.item?.key, letterKey);

      // Close: the bar and the system's entry go.
      router.go('/sources');
      await pumpFor(tester, total: const Duration(seconds: 1));
      await tester.tap(find.descendant(of: bar, matching: find.byTooltip('Close')));
      await pumpFor(tester, total: const Duration(seconds: 1));
      expect(bar, findsNothing);
      expect(np.item, isNull);
      expect(handler.mediaItem.value, isNull,
          reason: 'Close left a Now Playing entry');
      expect(handler.playbackState.value.processingState,
          AudioProcessingState.idle);
    } finally {
      await np.stop();
    }
  });

  // F-194 (kit §14; web useIntoView / UpdateFromSourceBar errRef): on a phone
  // a refusal can arrive below the page scroller's edge, under the tab bar —
  // Add's rejection row (its Shelves block pushes it below the fold) and the
  // Original panel's Update from {provider} line (a bar at the scroller's
  // foot). Each comes into view when it arrives (KitIntoView). The widget test
  // proves the wiring at 390; this proves it on a device, under the real
  // shell, keyboard and tab bar.
  testWidgets('a phone: a refused link on Add a source, and a refused Update '
      'from Google Drive on a reader scrolled so the bar sits at the foot, '
      'each draw their sentence on screen above the tab bar', (tester) async {
    bool inView(Finder f) {
      final scroller =
          find.ancestor(of: f, matching: find.byType(Scrollable)).first;
      final view = tester.getRect(scroller);
      final r = tester.getRect(f);
      return r.top >= view.top - 0.5 && r.bottom <= view.bottom + 0.5;
    }

    double offset(Finder inside) => tester
        .state<ScrollableState>(
            find.ancestor(of: inside, matching: find.byType(Scrollable)).first)
        .position
        .pixels;

    Future<void> toFoot(Finder f) async {
      await Scrollable.ensureVisible(tester.element(f), alignment: 1.0);
      await pumpFor(tester, total: const Duration(milliseconds: 600));
    }

    // 1 · Add a source: a link nothing can read, its row under the fold.
    final router = await pumpApp(tester);
    router.go('/sources/add');
    await pumpFor(tester, total: const Duration(seconds: 3));
    final add = find.widgetWithText(KitButton, 'Add link');
    expect(add, findsOneWidget);
    await toFoot(add);
    // The page's own link field — the shell's header can hold a search field.
    await tester.enterText(
        find.descendant(
            of: find.byType(AddSourcePage), matching: find.byType(TextField))
            .first,
        'not a link');
    await pumpFor(tester, total: const Duration(milliseconds: 600));
    FocusManager.instance.primaryFocus?.unfocus();
    await pumpFor(tester, total: const Duration(milliseconds: 800));
    await toFoot(add);
    expect(inView(add), isTrue);
    final before = offset(add);
    await tester.tap(add);
    await pumpFor(tester, total: const Duration(seconds: 1));
    final row = find.byType(KitRefusedNotices);
    expect(row, findsOneWidget, reason: 'the refusal drew no row');
    expect(inView(row), isTrue,
        reason: 'the row stayed below the scroller edge, under the tab bar');
    debugPrint('DEVICE-RUN F-194 Add: scrolled ${before.round()} -> '
        '${offset(row).round()}; row ${tester.getRect(row)}');

    // 2 · The reader: Update from Google Drive refused, its bar at the foot.
    const port =
        String.fromEnvironment('EMULATOR_FIRESTORE_PORT', defaultValue: '8080');
    const root = 'projects/noteletter-7a111/databases/(default)/documents';
    final rest = Dio(BaseOptions(
      baseUrl: 'http://${ApiService.emulatorHost}:$port/v1/$root',
      headers: {'Authorization': 'Bearer owner'},
      validateStatus: (_) => true,
    ));
    Map<String, dynamic> str(String v) => {'stringValue': v};
    Map<String, dynamic> intv(int v) => {'integerValue': '$v'};
    final uid = FirebaseAuth.instance.currentUser!.uid;
    final n = DateTime.now().millisecondsSinceEpoch;
    final docId = 'dv-f194-$n';
    final jobId = 'dv-f194-job-$n';
    final stamp = {'timestampValue': DateTime.now().toUtc().toIso8601String()};
    final para = List.filled(6, 'A paragraph long enough to give the reader '
            'a page to scroll before and after the original panel.')
        .join(' ');
    for (final (p, fields) in [
      (
        '/documents/$docId',
        {
          'user_id': str(uid),
          'title': str('F-194 deck'),
          'type': str('plain'),
          'mime_type': str('text/plain'),
          'status': str('complete'),
          'created_at': stamp,
          'processed_at': stamp,
          'chunk_count': intv(1),
          'word_count': intv(120),
          'source_integration': {
            'mapValue': {
              'fields': {'provider': str('google_drive'), 'job_id': str(jobId)},
            },
          },
        }
      ),
      (
        '/chunks/$docId-0',
        {
          'user_id': str(uid),
          'document_id': str(docId),
          'chunk_index': intv(0),
          'html': str('<p>$para</p><p>$para</p>'),
          'text': str('$para\n\n$para'),
          'source_type': str('plain'),
          'created_at': stamp,
        }
      ),
      (
        // An import already running: the update is refused (409), or, with
        // no Drive connected on this account, refused before (404).
        '/cloud_import_jobs/$jobId',
        {
          'user_id': str(uid),
          'provider': str('google_drive'),
          'provider_file_id': str('f194-file'),
          'document_id': str(docId),
          'status': str('processing'),
          'created_at': stamp,
        }
      ),
    ]) {
      final r = await rest.patch(p, data: {'fields': fields});
      expect(r.statusCode, 200, reason: 'seed $p: ${r.data}');
    }
    try {
      router.go('/reader/$docId');
      await _readerLoaded(tester);
      await _readerJump(tester, 'Original');
      final update = find.widgetWithText(KitButton, 'Update from Google Drive');
      expect(update, findsOneWidget, reason: 'no Update from Google Drive bar');
      await toFoot(update);
      expect(inView(update), isTrue, reason: 'the bar is at the foot');
      final at = offset(update);
      await tester.tap(update);
      final line = find.descendant(
          of: find.byType(UpdateFromSourceBar),
          matching: find.byType(KitFailureInline));
      for (var i = 0; i < 40 && line.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(line, findsOneWidget, reason: 'the refusal drew no line');
      await pumpFor(tester, total: const Duration(seconds: 1));
      expect(inView(line), isTrue,
          reason: 'the line under the bar stayed below the scroller edge');
      final said = tester.widget<KitFailureInline>(line).message;
      debugPrint('DEVICE-RUN F-194 reader: "$said"; scrolled ${at.round()} -> '
          '${offset(line).round()}');
    } finally {
      await rest.delete('/chunks/$docId-0');
      await rest.delete('/documents/$docId');
      await rest.delete('/cloud_import_jobs/$jobId');
    }
  });

  // F-209 (5.95.2; ADR-095, reader.md §Deep link): a shared slide is where the
  // document OPENS. The seed carries a carousel whose one marked slide
  // (`data-shared`) is far enough down that landing on it means the page
  // scrolled — the device half of TODO A13, which no widget test can see.
  testWidgets('the reader opens a cold /reader/seed-doc-carousel-shared with '
      'the marked slide on screen and the scroll moved (F-209)', (tester) async {
    const docId = 'seed-doc-carousel-shared';
    final router = await pumpApp(tester);
    final chunks = await FirebaseFirestore.instance
        .collection('chunks')
        .where('user_id', isEqualTo: FirebaseAuth.instance.currentUser!.uid)
        .where('document_id', isEqualTo: docId)
        .get();
    final marked = [
      for (final d in chunks.docs)
        if (((d.data()['html'] as String?) ?? '').contains('data-shared')) d,
    ];
    expect(marked, hasLength(1),
        reason: 'the seed\'s carousel carries one marked slide (5.95.2); '
            'boot the suite from NoteLetter-contracts/emulator-seed');
    // The marked slide OPENS its passage (the seed's chunk 2 begins with
    // it), so the passage's top on screen is the slide on screen. A passage
    // holds two slides and their text — taller than the phone — so its middle
    // says nothing about where the reader landed.
    final html = marked.single.data()['html'] as String;
    expect(html.indexOf('data-shared'), lessThan(html.indexOf('</figure>')),
        reason: 'the marked slide no longer opens its passage');
    router.go('/reader/$docId');
    await _readerLoaded(tester);
    final mark = find.byKey(Key('dwell-${marked.single.id}'));
    for (var i = 0; i < 40 && mark.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(mark, findsOneWidget, reason: 'the marked slide was never laid out');
    await pumpFor(tester, total: const Duration(milliseconds: 800));
    // The slide itself, as web's frame measures `[data-shared]`: its middle
    // inside the page scroller's box. Sampled over 4 s — the landing is held
    // while the page above it settles (manuscript_panel `_holdAnchor`), and
    // must still be on screen after the hold lets go.
    final imageId = RegExp(r'data-nl-image-id="([^"]+)"')
        .firstMatch(html.substring(html.indexOf('data-shared')))!
        .group(1)!;
    final slide = find.descendant(
        of: mark,
        matching: find.byWidgetPredicate((w) =>
            w is Image &&
            w.image is NetworkImage &&
            (w.image as NetworkImage).url.contains(imageId)));
    expect(slide, findsOneWidget, reason: 'no image $imageId in the passage');
    final scroller =
        find.ancestor(of: mark, matching: find.byType(Scrollable)).first;
    final position = tester.state<ScrollableState>(scroller).position;
    final samples = <String>[];
    var mid = 0.0;
    final view = tester.getRect(scroller);
    for (var k = 0; k < 8; k++) {
      final r = tester.getRect(slide);
      mid = (r.top + r.bottom) / 2;
      samples.add('${mid.round()}@${position.pixels.round()}');
      await pumpFor(tester, total: const Duration(milliseconds: 500));
    }
    debugPrint('DEVICE-RUN F-209 cold open: the slide\'s middle@scroll over 4 s '
        '${samples.join(' ')}; scroller ${view.top.round()}..${view.bottom.round()}');
    expect(position.pixels, greaterThan(0), reason: 'a cold open did not scroll');
    expect(mid >= view.top && mid <= view.bottom, isTrue,
        reason: 'the marked slide is not on screen once the page has settled');
  });

  // F-203 (ADR-275, INV-44): Google Drive reads only the files you pick. A
  // picked Drive's page (the emulator's config/drive set to picked, so the
  // connection's `access` is the backend's own answer) holds three sections
  // and offers Add files…; Add files… is the connect flow — the consent is
  // stood in for (`CloudReturn.session`, as F-156's run does) and so is
  // Google's picker's answer to the claim (the external edge). The claim
  // itself, the route and the page run for real.
  testWidgets(
      'a picked Google Drive: three sections and Add files…; Add files… runs '
      'the connect flow, and a claim that queued nothing lands on Not Brought '
      'In with the server\'s sentence, or Nothing Picked (F-203)',
      (tester) async {
    const port = String.fromEnvironment('EMULATOR_FIRESTORE_PORT',
        defaultValue: '8080');
    final rest = Dio(BaseOptions(
      baseUrl: 'http://${ApiService.emulatorHost}:$port/v1/projects/'
          'noteletter-7a111/databases/(default)/documents',
      headers: {'Authorization': 'Bearer owner'},
      validateStatus: (_) => true,
    ));
    final uid = FirebaseAuth.instance.currentUser!.uid;
    final set = await rest.patch('/config/drive', data: {
      'fields': {'access': {'stringValue': 'picked'}},
    });
    expect(set.statusCode, 200, reason: 'config/drive: ${set.data}');

    Future<String> park(String tag) async {
      final token = 'device-f203-$tag-${DateTime.now().millisecondsSinceEpoch}';
      final now = DateTime.now().toUtc();
      final r = await rest.post('/oauth_claims',
          queryParameters: {
            'documentId': sha256.convert(utf8.encode(token)).toString()
          },
          data: {
            'fields': {
              'uid': {'stringValue': uid},
              'provider': {'stringValue': 'google_drive'},
              'purpose': {'stringValue': 'connect'},
              'write': {'booleanValue': false},
              'code': {'stringValue': 'device-code-f203'},
              'created_at': {'timestampValue': now.toIso8601String()},
              'expires_at': {
                'timestampValue':
                    now.add(const Duration(minutes: 10)).toIso8601String()
              },
            },
          });
      expect(r.statusCode, 200, reason: 'park: ${r.data}');
      CloudReturn.session = (url) async =>
          'noteletter://cloud-connect?cloud_connect=claim'
          '&claim=$token&provider=google_drive';
      return token;
    }

    const full = 'Your library holds 100 of the Free plan’s 100 sources, '
        'so 2 more will not fit. Remove some to add others, or ask about '
        'upgrading.';
    final picker = _PickerAnswer();
    ApiService.instance.httpClientAdapter = picker;
    try {
      final router = await pumpApp(tester);
      router.go('/sources/google_drive');
      final addFiles = find.text('Add files…');
      for (var i = 0; i < 60 && addFiles.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(addFiles, findsWidgets, reason: 'a picked Drive offers Add files…');
      for (final s in ['Bring in', 'Import history', 'Connection']) {
        expect(find.text(s, skipOffstage: false), findsWidgets,
            reason: 'no $s section');
      }
      expect(find.text('Sync settings', skipOffstage: false), findsNothing);
      expect(find.text('Filing', skipOffstage: false), findsNothing);
      expect(find.text('Files you pick', skipOffstage: false), findsWidgets);
      expect(find.text('Auto-sync', skipOffstage: false), findsNothing);

      // Add files… → the connect flow → a claim the plan refused in full.
      await park('full');
      picker.answer = {
        'cloud_connect': 'success', 'provider': 'google_drive',
        'connection': 'reconnected', 'picked_files': 2, 'queued_files': 0,
        'import_error': full,
      };
      await tester.ensureVisible(addFiles.first);
      await tester.tap(addFiles.first);
      final refused = find.text('Not Brought In');
      for (var i = 0; i < 60 && refused.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(router.state.uri.path, '/connect/google_drive');
      expect(refused, findsOneWidget);
      expect(find.text(full), findsOneWidget,
          reason: 'the server\'s sentence, verbatim');
      expect(picker.claims, 1, reason: 'the claim was not sent');

      // Its Add files, again → a picker that came back empty.
      await park('empty');
      picker.answer = {
        'cloud_connect': 'success', 'provider': 'google_drive',
        'connection': 'reconnected', 'picked_files': 0, 'queued_files': 0,
        'import_error': null,
      };
      final again = find.text('Add files');
      await tester.ensureVisible(again.first);
      await tester.tap(again.first);
      final empty = find.text('Nothing Picked');
      for (var i = 0; i < 60 && empty.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(empty, findsOneWidget);
      expect(picker.claims, 2);
      debugPrint('DEVICE-RUN F-203 picked page: 3 sections, Add files…; '
          'Not Brought In with the sentence; Nothing Picked');
    } finally {
      CloudReturn.session = null;
      ApiService.instance.resetTestSeams();
      await rest.delete('/config/drive');
    }
  });

  // F-212 (5.99.0, ADR-292, INV-45; 5.99.1): the sheet's link is a CAPTURE —
  // one create on captures/{id}, the line said when it lands — and the shim
  // files it as Eventarc would (8503a60), into documents/{id}. A link on a
  // shelf the backend no longer has is refused there, after the sheet said
  // Added: the reader hears it as a capture_refused event, "Not added" in
  // Activity. (Web also toasts it; this client has no on-screen channel yet.)
  testWidgets(
      'a link shared into the sheet says Added at once and is filed as '
      'documents/{captureId}; one on a shelf deleted since is refused as a '
      'capture_refused event, Not added in Activity (F-212)', (tester) async {
    const port =
        String.fromEnvironment('EMULATOR_FIRESTORE_PORT', defaultValue: '8080');
    final rest = Dio(BaseOptions(
      baseUrl: 'http://${ApiService.emulatorHost}:$port/v1/projects/'
          'noteletter-7a111/databases/(default)/documents',
      headers: {'Authorization': 'Bearer owner'},
      validateStatus: (_) => true,
    ));
    final uid = FirebaseAuth.instance.currentUser!.uid;
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final made = <String>[];

    // Owner reads, polled: the trigger's work lands in its own time.
    Future<Map<String, dynamic>?> fields(String path,
        {bool Function(Map<String, dynamic> f)? until,
        Duration within = const Duration(seconds: 45)}) async {
      final end = DateTime.now().add(within);
      Map<String, dynamic>? last;
      while (DateTime.now().isBefore(end)) {
        final r = await rest.get(path);
        if (r.statusCode == 200) {
          last = Map<String, dynamic>.from(
              (r.data as Map)['fields'] as Map? ?? const {});
          if (until == null || until(last)) return last;
        }
        await tester.pump(const Duration(milliseconds: 500));
      }
      return last;
    }

    String str(Map<String, dynamic>? f, String k) =>
        ((f?[k] as Map?)?['stringValue'] as String?) ?? '';

    // The capture the sheet just wrote: this run's url, this reader's.
    Future<String> captureFor(String url) async {
      final r = await rest.post(':runQuery', data: {
        'structuredQuery': {
          'from': [
            {'collectionId': 'captures'}
          ],
          'where': {
            'fieldFilter': {
              'field': {'fieldPath': 'url'},
              'op': 'EQUAL',
              'value': {'stringValue': url},
            }
          },
        }
      });
      final rows = (r.data as List)
          .where((e) => (e as Map)['document'] != null)
          .map((e) => (e as Map)['document'] as Map)
          .toList();
      expect(rows, hasLength(1), reason: 'one capture for $url: $rows');
      final f = Map<String, dynamic>.from(rows.single['fields'] as Map);
      expect(str(f, 'user_id'), uid);
      expect(str(f, 'kind'), 'link');
      return (rows.single['name'] as String).split('/').last;
    }

    Future<void> share(String url) async {
      final router = await pumpApp(tester);
      router.go('/');
      await pumpFor(tester, total: const Duration(seconds: 1));
      // main.dart's start(router) is not run here, so show() only sets the
      // content; the route is the harness's to take.
      ShareIntake.instance.show(SharedLink(url, 'article'));
      router.go(shareRoute);
      await pumpFor(tester, total: const Duration(seconds: 2));
      expect(find.byType(SharePage), findsOneWidget);
    }

    try {
      // 1 · Added, at once, and filed as documents/{captureId}.
      final url = 'https://example.com/f212-$stamp';
      await share(url);
      final watch = Stopwatch()..start();
      await tester.tap(find.text('Add to NoteLetter'));
      for (var i = 0;
          i < 100 && find.text(SharePage.linkAdded).evaluate().isEmpty;
          i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      watch.stop();
      expect(find.text(SharePage.linkAdded), findsOneWidget);
      final id = await captureFor(url);
      made.add(id);
      final doc = await fields('/documents/$id');
      expect(doc, isNotNull, reason: 'documents/$id was never filed');
      expect(str(doc, 'user_id'), uid);
      final cap = await fields('/captures/$id',
          until: (f) => str(f, 'status') != 'pending');
      expect(str(cap, 'status'), 'filed', reason: '$cap');
      debugPrint('DEVICE-RUN F-212 Added in ${watch.elapsedMilliseconds} ms; '
          'captures/$id filed as documents/$id');
      await pumpFor(tester, total: const Duration(seconds: 1));

      // 2 · A shelf the backend no longer has: Added here, refused there.
      final gone = 'f212-gone-$stamp';
      final url2 = 'https://example.com/f212-shelf-$stamp';
      await share(url2);
      final uploads = Provider.of<UploadNotifier>(
          tester.element(find.byType(SharePage)),
          listen: false);
      final write = Stopwatch()..start();
      final r = await uploads.shareUrl(url2, tagIds: [gone]);
      write.stop();
      expect(r.rejection, isNull, reason: 'the write landed; nothing refused it yet');
      final id2 = await captureFor(url2);
      made.add(id2);
      final cap2 = await fields('/captures/$id2',
          until: (f) => str(f, 'status') != 'pending');
      expect(str(cap2, 'status'), 'refused', reason: '$cap2');
      final said = str(cap2, 'error_message');
      expect(said, isNotEmpty);

      // The event, then the row the reader reads it in.
      final router = await pumpApp(tester);
      router.go('/activity');
      // The kit draws a chip in capitals; the row's line is the server's.
      final chip = find.textContaining(RegExp(r'^not added$', caseSensitive: false));
      var found = false;
      for (var i = 0; i < 60 && !found; i++) {
        await tester.pump(const Duration(milliseconds: 500));
        found = chip.evaluate().isNotEmpty;
      }
      expect(found, isTrue, reason: 'no capture_refused row in Activity');
      expect(find.text(said), findsWidgets,
          reason: 'the row does not say the refusal: "$said"');
      debugPrint('DEVICE-RUN F-212 captures/$id2 written in '
          '${write.elapsedMilliseconds} ms, refused: "$said"; Activity says '
          'Not added');
    } finally {
      for (final id in made) {
        await rest.delete('/captures/$id');
        await rest.delete('/documents/$id');
      }
    }
  });

  // F-213 (2.5.0, ADR-014; spec/screens/activity.md §Toasts and unread): the
  // on-screen channel. The seed's onscreen channel subscribes to all four
  // levels; the run narrows it to `error` through the emulator REST and puts
  // it back after, so one event at `error` and one at `info` tell routing
  // from no routing. Every event the seed holds is present at launch and
  // must raise nothing — the backlog is primed, never a burst.
  testWidgets('an event arriving at a level an onscreen channel subscribes to '
      'raises one toast with the feed row\'s sentence; one at another level, '
      'and every event present at launch, raise none (F-213)', (tester) async {
    Future<void> waitFor(Finder f, String what, {int seconds = 20}) async {
      for (var i = 0; i < seconds * 4 && f.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(f, findsWidgets, reason: 'never drew $what');
    }

    const port = String.fromEnvironment('EMULATOR_FIRESTORE_PORT',
        defaultValue: '8080');
    final rest = Dio(BaseOptions(
      baseUrl: 'http://127.0.0.1:$port/v1/projects/noteletter-7a111'
          '/databases/(default)/documents',
      headers: {'Authorization': 'Bearer owner'},
      validateStatus: (_) => true,
    ));
    Map<String, dynamic> str(String v) => {'stringValue': v};
    Map<String, dynamic> levels(List<String> ls) => {
          'fields': {
            'levels': {
              'arrayValue': {'values': [for (final l in ls) str(l)]},
            },
          },
        };
    final uid = FirebaseAuth.instance.currentUser!.uid;
    final channel = '/users/$uid/notification_channels/seed-channel-onscreen';
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final infoId = 'f213-info-$stamp';
    final errorId = 'f213-error-$stamp';
    Future<void> event(String id, String level, String title,
        Map<String, dynamic> meta) async {
      final r = await rest.patch('/activity_events/$id', data: {
        'fields': {
          'user_id': str(uid),
          'type': str(level == 'error' ? 'doc_processing_failed' : 'doc_processed'),
          'status': str(level == 'error' ? 'error' : 'complete'),
          'level': str(level),
          'title': str(title),
          'created_at': {
            'timestampValue': DateTime.now().toUtc().toIso8601String(),
          },
          'metadata': {
            'mapValue': {
              'fields': {for (final e in meta.entries) e.key: str(e.value as String)},
            },
          },
        },
      });
      expect(r.statusCode, 200, reason: 'the $level event: ${r.data}');
    }

    final narrowed = await rest.patch(channel,
        queryParameters: {'updateMask.fieldPaths': 'levels'},
        data: levels(['error']));
    expect(narrowed.statusCode, 200,
        reason: 'the onscreen channel is the seed\'s: ${narrowed.data}');
    try {
      await pumpApp(tester);
      // The whole seeded feed is present at launch: none of it toasts.
      await pumpFor(tester, total: const Duration(seconds: 3));
      expect(find.byType(ActivityToastCard), findsNothing,
          reason: 'the backlog raised a toast');

      // At a level the channel does not subscribe to: nothing.
      await event(infoId, 'info', 'F-213 — finished reading', {
        'note': 'This one is not routed to the screen.',
      });
      await pumpFor(tester, total: const Duration(seconds: 3));
      expect(find.byType(ActivityToastCard), findsNothing,
          reason: 'an info event raised a toast on an error-only channel');

      // At `error`: one toast, the feed row's title and sentence.
      await event(errorId, 'error', 'F-213 — could not read scan.pdf', {
        'error': 'The page could not be read.',
      });
      await waitFor(find.byType(ActivityToastCard), 'the error toast');
      final toast = find.byType(ActivityToastCard);
      expect(toast, findsOneWidget);
      expect(
          find.descendant(
              of: toast, matching: find.text('F-213 — could not read scan.pdf')),
          findsOneWidget);
      expect(
          find.descendant(
              of: toast, matching: find.text('The page could not be read.')),
          findsOneWidget);

      // Its × takes it away.
      await tester.tap(
          find.descendant(of: toast, matching: findKitIcon(Icons.close)));
      await pumpFor(tester, total: const Duration(seconds: 1));
      expect(find.byType(ActivityToastCard), findsNothing);
    } finally {
      await rest.patch(channel,
          queryParameters: {'updateMask.fieldPaths': 'levels'},
          data: levels(['error', 'warning', 'success', 'info']));
      await rest.delete('/activity_events/$infoId');
      await rest.delete('/activity_events/$errorId');
    }
  });

  testWidgets(
      'on the iPhone: a finger held on a cover in Sources Grid, on a button, '
      'on a Library shelf row and on a rail item each raises and tilts it with '
      'its face\'s shadow; a finger held on a List · Grid option raises and '
      'tilts the WHOLE switch, the option only tinting inside it, and a quick '
      'tap opens or presses without a flicker; with Reduce Motion on, only '
      'the shadow comes', (tester) async {
    // QUEUE F-225 (component-kit §49; UI-only at 5.110.0). Xavier 2026-12-10:
    // "I love the hover effect of the notebooks with the grid view … I want
    // to use that design language throughout the app" — then, of the first
    // step, "perhaps even all of it". A phone has no hover: a finger held past
    // the press delay is what lifts.
    Future<void> waitFor(Finder f, String what) async {
      for (var i = 0; i < 60 && f.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(f, findsWidgets, reason: 'never drew $what');
    }

    /// What the KitLift nearest [target] draws: its rise and turn (read off
    /// every Transform under it, the largest rise) and its painter's lift.
    ({double rise, double turn, List<KitLiftShadowPainter> paint}) read(
        Finder target) {
      final lifts = [
        ...find
            .ancestor(
                of: target, matching: find.byType(KitLift), matchRoot: true)
            .evaluate(),
        ...find
            .descendant(
                of: target, matching: find.byType(KitLift), matchRoot: true)
            .evaluate(),
      ];
      var rise = 0.0, turn = 0.0;
      final paint = <KitLiftShadowPainter>[];
      for (final e in lifts) {
        final under = find.descendant(
            of: find.byWidget(e.widget), matching: find.byType(Transform));
        for (final t in under.evaluate()) {
          final m = (t.widget as Transform).transform;
          if (-m.getTranslation().y > rise) {
            rise = -m.getTranslation().y;
            turn = math.atan2(m.entry(1, 0), m.entry(0, 0)) * 180 / math.pi;
          }
        }
        for (final c in find
            .descendant(
                of: find.byWidget(e.widget),
                matching: find.byType(CustomPaint))
            .evaluate()) {
          final p = (c.widget as CustomPaint).painter;
          if (p is KitLiftShadowPainter) paint.add(p);
        }
      }
      return (rise: rise, turn: turn, paint: paint);
    }

    Future<TestGesture> hold(Finder target, String what) async {
      await waitFor(target, what);
      await tester.ensureVisible(target.first);
      await pumpFor(tester, total: const Duration(milliseconds: 400));
      final g = await tester.startGesture(tester.getCenter(target.first));
      await pumpFor(tester, total: const Duration(milliseconds: 500));
      return g;
    }

    void up(Finder target, String what, {bool chrome = false}) {
      final r = read(target.first);
      expect(r.rise, closeTo(AppMotion.liftRise, 0.05),
          reason: '$what rises 5 under a held finger');
      expect(r.turn, closeTo(AppMotion.liftTurn, 0.05),
          reason: '$what turns −0.5°');
      debugPrint('DEVICE-RUN F-225 $what: rise ${r.rise.toStringAsFixed(2)}, '
          'turn ${r.turn.toStringAsFixed(2)}°'
          '${r.paint.isEmpty ? '' : ', shadow ${r.paint.first.lift.toStringAsFixed(2)}'}');
      if (chrome && r.paint.isNotEmpty) {
        expect(r.paint.first.shadows, AppShadows.liftChrome,
            reason: '$what casts the chrome pair');
      }
    }

    final router = await pumpApp(tester);
    await LocalFlags.setSourceView('grid');
    try {
      // ── A cover in Sources Grid ──────────────────────────────────────────
      router.go('/sources');
      final cover = find.byType(KitCoverItem);
      var g = await hold(cover, 'a cover');
      up(cover, 'a cover');
      await g.cancel();
      await pumpFor(tester, total: const Duration(milliseconds: 500));
      expect(read(cover.first).rise, closeTo(0, 0.05),
          reason: 'it settles when the finger leaves');

      // ── A quick tap opens without a flicker ─────────────────────────────
      // Down and up inside the press delay, as a finger taps: on a live
      // binding a pump is real time, so frames BETWEEN them would outlast the
      // delay and the press would no longer be quick.
      final tapAt = tester.getCenter(cover.first);
      final watch = Stopwatch()..start();
      g = await tester.startGesture(tapAt);
      await g.up();
      watch.stop();
      expect(watch.elapsed, lessThan(kPressTimeout),
          reason: 'the tap was quick');
      for (var i = 0; i < 6 && cover.evaluate().isNotEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 40));
        if (cover.evaluate().isEmpty) break;
        expect(read(cover.first).rise, 0, reason: 'a quick tap never lifts');
      }
      await waitFor(find.byKey(const ValueKey('rx-page')), 'the reader');
      router.go('/sources');
      await pumpFor(tester, total: const Duration(seconds: 1));

      // ── The List · Grid switch lifts WHOLE ──────────────────────────────
      final option = find.descendant(
          of: find.byType(KitViewToggle), matching: find.text('List'));
      g = await hold(option, 'the List option');
      expect(
          find.ancestor(
              of: option.first,
              matching: find.byWidgetPredicate((w) => w is KitLift && w.whole)),
          findsOneWidget,
          reason: 'the switch is one KitLift, whole');
      up(option, 'the List · Grid switch');
      final optionTap = find
          .ancestor(of: option.first, matching: find.byType(KitDTap))
          .first;
      for (final e in find
          .descendant(of: optionTap, matching: find.byType(Transform))
          .evaluate()) {
        expect((e.widget as Transform).transform.getTranslation().y, 0,
            reason: 'the option never lifts out of its track on its own');
      }
      final tint = find
          .ancestor(of: option.first, matching: find.byType(AnimatedContainer))
          .first;
      final tokens = Tokens.of(tester.element(option.first));
      expect(
          (tester.widget<AnimatedContainer>(tint).decoration as BoxDecoration?)
              ?.color,
          tokens.hover,
          reason: 'the option under the finger only tints');
      await g.cancel();
      await pumpFor(tester, total: const Duration(milliseconds: 500));

      // ── A button: the Add, the phone's Add a source ─────────────────────
      final add = find.byKey(const ValueKey('d-tab-action'));
      g = await hold(add, 'the Add');
      up(add, 'the Add button');
      await g.cancel();
      await pumpFor(tester, total: const Duration(milliseconds: 500));

      // ── With Reduce Motion on, only the shadow comes ────────────────────
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      await pumpFor(tester, total: const Duration(milliseconds: 400));
      g = await hold(add, 'the Add, reduced motion');
      final still = read(add.first);
      expect(still.rise, 0, reason: 'nothing moves under reduced motion');
      expect(still.paint.any((p) => p.lift == 1), isTrue,
          reason: 'the shadow still comes');
      debugPrint('DEVICE-RUN F-225 reduced motion: rise ${still.rise}, '
          'shadow ${still.paint.map((p) => p.lift).join(',')}');
      await g.cancel();
      tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
      await pumpFor(tester, total: const Duration(milliseconds: 400));

      // ── A Library shelf row (row face: the surface while it is up) ──────
      // `.lx-shelf`: the Library's Shelf facet, in its running head's sheet.
      await _dropHead(tester);
      final shelf = find
          .byWidgetPredicate((w) => w is KitShelfRow && !w.on)
          .hitTestable();
      g = await hold(shelf, 'a shelf row');
      up(shelf, 'a shelf row');
      expect(read(shelf.first).paint.any((p) => p.fill != null && p.lift == 1),
          isTrue,
          reason: 'the row takes the surface while it is up');
      await g.cancel();
      await pumpFor(tester, total: const Duration(milliseconds: 500));
      await tester.tap(find.byKey(const ValueKey('d-peek')));
      await pumpFor(tester, total: const Duration(milliseconds: 750));

      // ── A rail item, on the chrome ──────────────────────────────────────
      router.go('/sources');
      await pumpFor(tester, total: const Duration(seconds: 1));
      await tester.tap(findKitIcon(Icons.menu));
      await pumpFor(tester, total: const Duration(seconds: 1));
      final item = find.byWidgetPredicate((w) => w is KitNavItem && !w.active);
      g = await hold(item, 'a rail item');
      up(item, 'a rail item', chrome: true);
      await g.cancel();
      await pumpFor(tester, total: const Duration(milliseconds: 500));
    } finally {
      tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
      await LocalFlags.setSourceView('list');
    }
  });

  testWidgets(
      'on the iPhone: a finger held on a ghost button (Letter settings) and on '
      'the reader\'s Favorite each shows a faint tinted box with a hairline '
      'edge under the lift shadow while it rises, and nothing at rest moves; '
      'a finger held on a line of Kind in Sources and on a line of In this '
      'volume in the reader shows a surface card with the same edge, wider '
      'than its words, its divider gone while it is up', (tester) async {
    // QUEUE F-227 (component-kit §49's ghost face; UI-only at 5.110.0).
    // Xavier 2026-12-10: "when I hover over the buttons on the side menu,
    // they go from having no border to having some border and a slight
    // difference. I want you to add that style to all of the other buttons
    // that … have no border but still have a hitbox." Then rows too.
    Future<void> waitFor(Finder f, String what) async {
      for (var i = 0; i < 60 && f.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(f, findsWidgets, reason: 'never drew $what');
    }

    /// The KitLift under or around [target].
    Finder liftOf(Finder target) {
      final under = find.descendant(
          of: target, matching: find.byType(KitLift), matchRoot: true);
      return under.evaluate().isNotEmpty
          ? under.first
          : find
              .ancestor(
                  of: target, matching: find.byType(KitLift), matchRoot: true)
              .first;
    }

    /// Where [target] sits in the line or row that holds its lift — not on
    /// the screen: the page may scroll between two reads (a jump released by
    /// the finger, a section mounting above), and that is not the control
    /// moving.
    Offset inItsLine(Finder target) {
      final line = find
          .ancestor(
              of: liftOf(target),
              matching: find.byWidgetPredicate((w) => w is Flex || w is Wrap))
          .first;
      return tester.getTopLeft(target) - tester.getTopLeft(line);
    }

    /// The lift box nearest [target]: its painter, its painted rect, and the
    /// largest rise any Transform under its KitLift draws.
    ({KitLiftShadowPainter paint, Rect box, double rise}) read(
        Finder target) {
      final lift = liftOf(target);
      final custom = find
          .descendant(
              of: lift,
              matching: find.byWidgetPredicate((w) =>
                  w is CustomPaint && w.painter is KitLiftShadowPainter))
          .first;
      var rise = 0.0;
      for (final e in find
          .descendant(of: lift, matching: find.byType(Transform))
          .evaluate()) {
        final y = -(e.widget as Transform).transform.getTranslation().y;
        if (y > rise) rise = y;
      }
      return (
        paint: (tester.widget<CustomPaint>(custom)).painter!
            as KitLiftShadowPainter,
        box: tester.getRect(custom),
        rise: rise,
      );
    }

    Future<TestGesture> hold(Finder target, String what) async {
      await waitFor(target, what);
      await tester.ensureVisible(target.first);
      await pumpFor(tester, total: const Duration(milliseconds: 400));
      final g = await tester.startGesture(tester.getCenter(target.first));
      await pumpFor(tester, total: const Duration(milliseconds: 500));
      return g;
    }

    Future<void> ghost(Finder target, String what) async {
      await waitFor(target, what);
      await tester.ensureVisible(target.first);
      await pumpFor(tester, total: const Duration(milliseconds: 400));
      final t = Tokens.of(tester.element(target.first));
      final rest = read(target.first);
      final words = inItsLine(target.first);
      expect(rest.paint.lift, 0, reason: '$what draws nothing at rest');
      expect(rest.rise, closeTo(0, 0.05));
      final g = await hold(target, what);
      final up = read(target.first);
      expect(up.rise, closeTo(AppMotion.liftRise, 0.05),
          reason: '$what rises under a held finger');
      expect(up.paint.lift, closeTo(1, 0.001));
      expect(up.paint.fill, t.hover, reason: '$what: the faint --hover box');
      expect(up.paint.edge, t.border,
          reason: '$what: the --lift-edge hairline');
      expect(up.paint.shadows, t.shadowLift,
          reason: '$what: under the lift shadow');
      debugPrint('DEVICE-RUN F-227 $what: rise ${up.rise.toStringAsFixed(2)}, '
          'fill ${up.paint.fill}, edge ${up.paint.edge}, '
          'box ${up.box.width.toStringAsFixed(1)}×'
          '${up.box.height.toStringAsFixed(1)}');
      await g.cancel();
      await pumpFor(tester, total: const Duration(milliseconds: 600));
      expect(read(target.first).paint.lift, 0, reason: '$what settles');
      expect(inItsLine(target.first), words,
          reason: 'nothing at rest moved: $what');
    }

    Future<void> row(Finder words, String what) async {
      await waitFor(words, what);
      // On screen first: the hold's own ensureVisible would otherwise scroll
      // the sheet between the two reads, which is not the row moving.
      await tester.ensureVisible(words.first);
      await pumpFor(tester, total: const Duration(milliseconds: 400));
      final t = Tokens.of(tester.element(words.first));
      final rest = inItsLine(words.first);
      final g = await hold(words, what);
      final up = read(words.first);
      expect(up.rise, closeTo(AppMotion.liftRise, 0.05),
          reason: '$what rises under a held finger');
      expect(up.paint.lift, closeTo(1, 0.001));
      expect(up.paint.fill, t.surface, reason: '$what: a surface card');
      expect(up.paint.edge, t.border, reason: '$what: the same hairline edge');
      final w = tester.getRect(words.first);
      expect(up.box.left, lessThan(w.left - 4),
          reason: '$what: the card reaches past its words');
      expect(up.box.width, greaterThan(w.width),
          reason: '$what: wider than its words');
      // The divider is drawn at (1 − lift): none while it is up.
      expect(up.paint.rule == null || up.paint.lift >= 1, isTrue,
          reason: '$what: its divider gives way while it is up');
      debugPrint('DEVICE-RUN F-227 $what: rise ${up.rise.toStringAsFixed(2)}, '
          'card ${up.box.left.toStringAsFixed(1)}..'
          '${up.box.right.toStringAsFixed(1)} over words '
          '${w.left.toStringAsFixed(1)}..${w.right.toStringAsFixed(1)}, '
          'rule ${up.paint.rule}');
      await g.cancel();
      await pumpFor(tester, total: const Duration(milliseconds: 600));
      expect(inItsLine(words.first), rest,
          reason: 'nothing at rest moved: $what');
      expect(read(words.first).paint.lift, 0);
    }

    final router = await pumpApp(tester);

    // ── A ghost button: Letter settings ──────────────────────────────────
    router.go('/letters');
    await pumpFor(tester, total: const Duration(seconds: 2));
    await ghost(find.byKey(const ValueKey('d-letters-settings')),
        'Letter settings');

    // ── A line of Kind in Sources (the running head's sheet) ─────────────
    router.go('/sources');
    await pumpFor(tester, total: const Duration(seconds: 2));
    await _dropHead(tester);
    await row(
        find
            .descendant(
                of: find.byType(KitFacet), matching: find.text('Documents'))
            .hitTestable(),
        'a line of Kind');
    await tester.tap(find.byKey(const ValueKey('d-peek')));
    await pumpFor(tester, total: const Duration(milliseconds: 750));

    // ── A line of In this volume in the reader ───────────────────────────
    router.go('/reader/seed-doc-pdf-complete');
    await pumpFor(tester, total: const Duration(seconds: 3));
    await _dropHead(tester);
    await row(
        find
            .descendant(
                of: find.byType(KitContents), matching: find.text('Manuscript'))
            .hitTestable(),
        'a line of In this volume');
    await tester.tap(find.byKey(const ValueKey('d-peek')));
    await pumpFor(tester, total: const Duration(milliseconds: 750));

    // ── The reader's Favorite ────────────────────────────────────────────
    await _readerJump(tester, 'Manuscript');
    final fav = find.byWidgetPredicate((w) =>
        w is KitReadFootAction &&
        w.key is ValueKey<String> &&
        (w.key! as ValueKey<String>).value.startsWith('ms-fav-'));
    await waitFor(fav, "the reader's Favorite");
    await ghost(
        find.descendant(of: fav.first, matching: find.byType(Text)).first,
        "the reader's Favorite");
  });

  // F-240 (ADR-308; kit §26, §29, §30) — every screen fits the device it is
  // on. It reads which device it is on from the window, and the form a tablet
  // takes from the window's WIDTH, as the kit decides it: at 1024 or less the
  // running head (an iPad Air in portrait, 820), wider the sheet beside the
  // text (an iPad on its side, or an iPad Pro 13" in portrait, 1032). Run it
  // on both (NL_SIM_NAME), and on the iPhone simulator, which it turns on its
  // side itself (SystemChrome). It cannot turn an iPad: iPadOS ignores an
  // app's orientation request while the app supports multitasking (this one
  // does, no UIRequiresFullScreen), so the 12-13 test's turn never happened
  // (found on its first run, 2026-12-14); and this Mac's Xcode 27 has no
  // Simulator.app to turn one from outside.
  testWidgets('on an iPad simulator in portrait (820×1180) and on its side '
      '(1180×820), and an iPhone simulator on its side (844×390): the reader, '
      'Settings and the Library open on their page — in portrait the running '
      'head under the app header and the text first; on its side the sheet '
      'beside the text; the phone on its side shows the masthead\'s rule and '
      'the page above a 52pt tab bar whose labels sit beside their glyphs', (
    tester,
  ) async {
    final router = await pumpApp(tester);
    addTearDown(() => SystemChrome.setPreferredOrientations(const []));
    Size window() =>
        tester.view.physicalSize / tester.view.devicePixelRatio;
    final tablet = window().shortestSide >= 600;
    final peek = find.byKey(const ValueKey('d-peek'));
    final rule = find.byKey(const ValueKey('d-mast-rule'));
    final bar = find.byKey(const ValueKey('d-tabbar'));
    const routes = {
      '/reader/seed-doc-pdf-complete': 'the reader',
      // Settings' root is a short list with no sheet since 2026-12-21
      // (settings.md §Phone (native)); its Notifications page keeps one.
      '/settings/notifications': 'Notifications',
      '/sources': 'the Library',
    };

    Future<void> turn(bool side) async {
      await SystemChrome.setPreferredOrientations(side
          ? const [DeviceOrientation.landscapeLeft]
          : const [DeviceOrientation.portraitUp]);
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 250));
        final w = window();
        if (side ? w.width > w.height : w.height > w.width) break;
      }
      await pumpFor(tester, total: const Duration(seconds: 1));
    }

    Future<void> open(String route) async {
      router.go(route);
      if (route.startsWith('/reader/')) {
        await _readerLoaded(tester);
      } else {
        await pumpFor(tester, total: const Duration(seconds: 3));
      }
      expect(find.byType(KitDPage), findsOneWidget, reason: route);
      expect(tester.takeException(), isNull, reason: '$route threw');
    }

    // The running head's form: the line fixed under the app header, no sheet
    // in (or above) the page, and the page's rule — its text after it — on
    // the first screen, above the tab bar.
    Future<void> runningHead(String route, String at) async {
      final w = window();
      expect(w.width, lessThanOrEqualTo(KitD.chromeMax), reason: at);
      expect(peek, findsOneWidget, reason: '$route at $at: the running head');
      expect(find.byType(KitSheetCard), findsNothing,
          reason: '$route at $at: a sheet stands in the page');
      final header = tester.getRect(find.byType(KitAppHeader));
      expect(tester.getRect(peek).top, closeTo(header.bottom, 1),
          reason: '$route at $at: the line is under the app header');
      // Web gate:devices' rule: from the scroll's top, the rule ends at least
      // 24 above the tab bar, so the page is seen on the first screen.
      final scroll = tester.state<ScrollableState>(
          find.ancestor(of: rule, matching: find.byType(Scrollable)).first);
      final fromTop = tester.getRect(rule).bottom + scroll.position.pixels;
      expect(fromTop, lessThanOrEqualTo(tester.getRect(bar).top - 24),
          reason: '$route at $at: the masthead fills the first screen');
      debugPrint('DEVICE-RUN F-240 $route at $at: window ${w.width.round()}×'
          '${w.height.round()} line ${tester.getRect(peek).top.round()} rule '
          '${fromTop.round()} bar '
          '${tester.getRect(bar).top.round()}..${tester.getRect(bar).bottom.round()}');
    }

    final at = 'iPad ${window().width.round()}×${window().height.round()}';
    if (tablet && window().width <= KitD.chromeMax) {
      // 1024 or narrower (an iPad in portrait): the running head.
      for (final r in routes.entries) {
        await open(r.key);
        await runningHead(r.value, at);
        expect(KitD.short(tester.element(bar)), isFalse);
      }
    } else if (tablet) {
      // Wider than 1024: no app chrome, the sheet beside the text.
      for (final r in routes.entries) {
        await open(r.key);
        expect(peek, findsNothing, reason: '${r.value}: no running head');
        final card = find.byType(KitSheetCard);
        expect(card, findsOneWidget, reason: '${r.value}: the sheet');
        final c = tester.getRect(card);
        final m = tester.getRect(find.byType(KitMasthead));
        expect(c.width, inInclusiveRange(239.5, 340.5),
            reason: '${r.value}: the sheet keeps its track, beside');
        expect(c.right, lessThan(m.right - 300),
            reason: '${r.value}: the column stands beside the sheet');
        expect(c.top, greaterThan(m.bottom),
            reason: '${r.value}: under the masthead');
        expect(c.top, lessThan(window().height),
            reason: '${r.value}: on the first screen');
        debugPrint('DEVICE-RUN F-240 ${r.key} $at: sheet '
            '${c.left.round()}..${c.right.round()} under ${m.bottom.round()}');
      }
    } else {
      // A phone on its side: a short screen.
      await turn(true);
      final w = window();
      expect(w.height, lessThanOrEqualTo(KitD.shortMax),
          reason: 'a phone on its side is a short screen');
      final inset = MediaQuery.paddingOf(tester.element(bar));
      for (final r in routes.entries) {
        await open(r.key);
        expect(KitD.short(tester.element(bar)), isTrue);
        await runningHead(r.value, 'iPhone on its side');
        expect(tester.getSize(bar).height, closeTo(53 + inset.bottom, 0.5),
            reason: '${r.value}: 4 + 44 + 4 under the bar\'s 1px rule');
        for (final label in ['Home', 'Library', 'Letters']) {
          final tab = find.byKey(ValueKey('d-tab-$label'));
          final text = find.descendant(of: tab, matching: find.text(label));
          final glyph =
              find.descendant(of: tab, matching: find.byType(KitGlyph));
          expect(tester.getRect(text).left,
              greaterThan(tester.getRect(glyph).right),
              reason: '${r.value}: $label beside its glyph');
          expect(tester.getCenter(text).dy,
              closeTo(tester.getCenter(glyph).dy, 2));
        }
      }
    }
  });
}

/// Drive's and Notion's listings and the import, stood in (F-157). Notion's
/// second page waits on [secondPage], so a test can read the page while the
/// offer is still being followed. Every import body is kept, and is answered
/// with the server's own count of what it was sent.
class _BatchedWorkspace implements HttpClientAdapter {
  final HttpClientAdapter _real = IOHttpClientAdapter();
  final Completer<void> secondPage = Completer<void>();
  final List<Map<String, dynamic>> imports = [];

  static final List<String> driveNames = [
    for (var i = 0; i < 51; i++) 'drive-file-$i.pdf'
  ];

  ResponseBody _json(Object body, int status) =>
      ResponseBody.fromString(jsonEncode(body), status, headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType]
      });

  Map<String, Object> _item(String id, String name, String type, String mime) =>
      {'id': id, 'name': name, 'type': type, 'mime_type': mime, 'size': 0, 'modified_at': ''};

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    final path = options.uri.path;
    if (path.endsWith('/fn_import_from_cloud')) {
      final data = options.data;
      final body = Map<String, dynamic>.from(
          data is String ? jsonDecode(data) as Map : data as Map);
      imports.add(body);
      return _json({
        'queued_folders': (body['folder_ids'] as List?)?.length ?? 0,
        'queued_files': (body['file_ids'] as List?)?.length ?? 0,
      }, 202);
    }
    if (path.endsWith('/fn_list_cloud_files')) {
      final q = options.uri.queryParameters;
      if (q['provider'] == 'google_drive') {
        return _json({
          'items': [
            for (final n in driveNames)
              _item('id-$n', n, 'file', 'application/pdf'),
          ],
          'nextPageToken': null,
        }, 200);
      }
      if (q['provider'] == 'notion') {
        if ((q['pageToken'] ?? q['page_token'] ?? '').isEmpty) {
          return _json({
            'items': [
              for (var i = 0; i < 2; i++)
                _item('dv-db-$i', 'Database $i', 'folder',
                    'application/x-notion-database'),
              for (var i = 0; i < 50; i++)
                _item('dv-pg-$i', 'Page $i', 'file', 'application/x-notion-page'),
            ],
            'nextPageToken': 'second',
          }, 200);
        }
        await secondPage.future;
        return _json({
          'items': [
            for (var i = 50; i < 65; i++)
              _item('dv-pg-$i', 'Page $i', 'file', 'application/x-notion-page'),
          ],
          'nextPageToken': null,
        }, 200);
      }
    }
    return _real.fetch(options, requestStream, cancelFuture);
  }

  @override
  void close({bool force = false}) => _real.close(force: force);
}

/// Forwards every request but the claim's ANSWER: the claim is sent for real
/// (the parked row is spent), and what it says is Google's picker's, set by
/// the test (F-203).
class _PickerAnswer implements HttpClientAdapter {
  final _inner = IOHttpClientAdapter();
  Map<String, Object?>? answer;
  int claims = 0;

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    if (answer == null || !options.path.endsWith('/fn_claim_cloud_connection')) {
      return _inner.fetch(options, requestStream, cancelFuture);
    }
    claims++;
    await _inner.fetch(options, requestStream, cancelFuture);
    return ResponseBody.fromString(jsonEncode(answer), 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType]
    });
  }

  @override
  void close({bool force = false}) => _inner.close(force: force);
}

/// Notion's root listing, stood in (F-156): the provider is the external edge,
/// and the shim's Notion workspace lists nothing. Every other request — the
/// connect, the claim, the import — goes to the shim for real.
class _NotionWorkspace implements HttpClientAdapter {
  final HttpClientAdapter _real = IOHttpClientAdapter();

  static const names = ['Reading notes', 'Commonplace book', 'Research memos'];
  static const _items = [
    {'id': 'dv-db-1', 'name': 'Reading notes', 'type': 'folder',
     'mime_type': 'application/x-notion-database', 'size': 0, 'modified_at': ''},
    {'id': 'dv-pg-1', 'name': 'Commonplace book', 'type': 'file',
     'mime_type': 'application/x-notion-page', 'size': 0, 'modified_at': ''},
    {'id': 'dv-pg-2', 'name': 'Research memos', 'type': 'file',
     'mime_type': 'application/x-notion-page', 'size': 0, 'modified_at': ''},
  ];

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    if (!options.uri.path.endsWith('/fn_list_cloud_files') ||
        options.queryParameters['provider'] != 'notion') {
      return _real.fetch(options, requestStream, cancelFuture);
    }
    return ResponseBody.fromString(
        jsonEncode({'items': _items, 'nextPageToken': null}), 200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType]
        });
  }

  @override
  void close({bool force = false}) => _real.close(force: force);
}

/// Refuses every request to [path] with the backend's 500 envelope and sends
/// the rest for real (F-162: a refused Ask turn on a device).
class _Refuse implements HttpClientAdapter {
  final String path;
  final HttpClientAdapter _real = IOHttpClientAdapter();
  _Refuse(this.path);

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    if (!options.uri.path.endsWith(path)) {
      return _real.fetch(options, requestStream, cancelFuture);
    }
    return ResponseBody.fromString(
        jsonEncode({
          'error': 'Ask failed. Contact support with your request ID.',
          'error_code': 'INTERNAL',
          'request_id': 'device-run',
        }),
        500,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType]
        });
  }

  @override
  void close({bool force = false}) => _real.close(force: force);
}

/// An adapter that holds every request to [path] until [release], then sends
/// it for real — a request in flight for as long as a test needs to look at
/// what the screen draws meanwhile.
class _Gate implements HttpClientAdapter {
  final String path;
  final HttpClientAdapter _real = IOHttpClientAdapter();
  final Completer<void> _open = Completer<void>();
  bool waiting = false;
  _Gate(this.path);

  void release() {
    if (!_open.isCompleted) _open.complete();
  }

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    if (options.uri.path.endsWith(path)) {
      waiting = true;
      await _open.future;
    }
    return _real.fetch(options, requestStream, cancelFuture);
  }

  @override
  void close({bool force = false}) => _real.close(force: force);
}

/// A D page's primary scroller: the first Scrollable under its [KitDPage]
/// (the running head's dropped body comes after it in the page's stack).
final Finder _dPageScrollable = find
    .descendant(of: find.byType(KitDPage), matching: find.byType(Scrollable))
    .first;

/// The source page's primary scroller — the first Scrollable under its D page
/// (the running head's dropped body comes after it in the page's stack).
final Finder _readerScrollable = find
    .descendant(
        of: find.byKey(const ValueKey('rx-page')),
        matching: find.byType(Scrollable))
    .first;

/// Wait for the source page to have read its document (the loading page is
/// `rx-loading`).
Future<void> _readerLoaded(WidgetTester tester) async {
  final page = find.byKey(const ValueKey('rx-page'));
  for (var i = 0; i < 80 && page.evaluate().isEmpty; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
  expect(page, findsOneWidget, reason: 'the source page never loaded');
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

/// The source page's sections (kit §29) — read off the running head's line.
KitSections _readerSections(WidgetTester tester) => tester
    .widget<KitSecPeek>(find.byType(KitSecPeek, skipOffstage: false))
    .sections;

/// A Contents jump (kit §29/§30): on a phone, drop the running head and tap
/// the section's row, which folds it and scrolls there.
Future<void> _readerJump(WidgetTester tester, String label) async {
  final peek = find.byKey(const ValueKey('d-peek'));
  if (peek.evaluate().isNotEmpty) {
    await tester.tap(peek);
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }
  }
  final row = find.descendant(
      of: find.byType(KitContents), matching: find.text(label));
  expect(row, findsWidgets, reason: 'no Contents row for $label');
  await tester.tap(row.last);
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

/// The page's settings panel, from the app header's gear (kit §28, §30).
Future<void> _openSourceDetails(WidgetTester tester) async {
  final gear = find.descendant(
      of: find.byType(KitAppHeader),
      matching: find.byWidgetPredicate((w) =>
          w is KitSettingsButton && w.settings.label == 'Source details'));
  expect(gear, findsOneWidget, reason: 'the header draws Source details');
  await tester.tap(gear);
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
  expect(find.byKey(const ValueKey('d-panel')), findsOneWidget,
      reason: 'Source details did not open');
}

/// The seed's own (`harness/seed.py`), put back after the shelf is described.
const _recipesDescription = 'Cooking, recipes and kitchen technique';

/// *Edit shelf*, from the bar's pencil (library.md §Editing a shelf).
Future<void> _openShelfEdit(WidgetTester tester) async {
  await tester.tap(find.byWidgetPredicate(
      (w) => w is KitSettingsButton && w.settings.label == 'Edit shelf'));
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
  expect(find.byType(KitOverlaySheet), findsOneWidget,
      reason: 'Edit shelf did not open');
}

/// A D page's settings panel, from the app header's gear named [label]
/// (kit §28, §30) — the same press a reader makes on a phone.
Future<void> _openPageSettings(WidgetTester tester, String label) async {
  final gear = find.descendant(
      of: find.byType(KitAppHeader),
      matching: find.byWidgetPredicate(
          (w) => w is KitSettingsButton && w.settings.label == label));
  expect(gear, findsOneWidget, reason: 'the header draws $label');
  await tester.tap(gear);
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
  expect(find.byKey(const ValueKey('d-panel')), findsOneWidget,
      reason: '$label did not open');
}

/// A D page's running head (kit §30), dropped by a tap on its line.
Future<void> _dropHead(WidgetTester tester) async {
  final peek = find.byKey(const ValueKey('d-peek'));
  expect(peek, findsOneWidget, reason: 'no running head on this page');
  await tester.tap(peek);
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
}

/// The running head's line as text (its peek, folded or dropped).
String _peekText(WidgetTester tester) => find
    .descendant(
        of: find.byKey(const ValueKey('d-peek')),
        matching: find.byType(RichText))
    .evaluate()
    .map((e) => (e.widget as RichText).text.toPlainText())
    .where((t) => t.trim().isNotEmpty)
    .join(' · ');

/// Drags the screen with REAL gestures until its primary scroll is at the end
/// (INV-22, ADR-173), lets the bounce settle, and asserts the support footer is
/// the LAST thing in that scroll: on screen, its bottom on the scroll
/// viewport's bottom, and above any docked composer. The drag starts
/// mid-screen, which is the primary column on every screen this is used on.
///
/// [scrollable] names the primary scroll when the footer is not built until
/// the end is near — the reader's is a sliver, laid out lazily.
Future<void> _dragToFooter(WidgetTester tester, String route,
    {Finder? scrollable}) async {
  final view = tester.view.physicalSize / tester.view.devicePixelRatio;
  final footer = find.byType(KitSupportFooter);
  final scroller = scrollable ??
      find.ancestor(of: footer, matching: find.byType(Scrollable)).first;
  ScrollPosition pos() => tester.state<ScrollableState>(scroller).position;
  // A lazily drawn page can grow AFTER the drags reach its end — a section
  // mounting on approach, a read answering late (the reader's long document
  // grew 522px past the end on a loaded machine, F-144). So drag, let the
  // bounce settle, and drag again while the end has moved: still only real
  // gestures, and the footer must still be the last thing once it holds.
  for (var round = 0; round < 4; round++) {
    for (var i = 0; i < 40; i++) {
      await tester.dragFrom(Offset(view.width / 2, view.height * 0.45),
          const Offset(0, -500));
      await tester.pump(const Duration(milliseconds: 300));
      if (pos().pixels >= pos().maxScrollExtent - 1) break;
    }
    // Let an iOS overscroll bounce come back to rest before measuring.
    double? last;
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      final p = pos().pixels;
      if (last != null && (p - last).abs() < 0.01) break;
      last = p;
    }
    if (pos().pixels >= pos().maxScrollExtent - 1) break;
  }
  expect(pos().pixels, closeTo(pos().maxScrollExtent, 1.0),
      reason: '$route: the primary scroll reached its end by real drags');
  expect(footer.hitTestable(), findsOneWidget,
      reason: '$route: the footer is reached at the end of the scroll');
  final r = tester.getRect(footer);
  final viewport = tester.getRect(scroller);
  final dock = find.byType(KitComposerDock);
  if (dock.evaluate().isNotEmpty) {
    expect(r.bottom, lessThanOrEqualTo(tester.getRect(dock).top + 0.5),
        reason: '$route: above the docked composer, which stays docked');
  } else {
    expect(r.bottom, closeTo(viewport.bottom, 1.0),
        reason: '$route: the last thing in the screen\'s scroll');
  }
}
