// The capture harness for the fidelity ritual's screenshot pair (ADR-041 §5):
// holds one screen on the simulator in each theme, long enough for
// `xcrun simctl io booted screenshot` to catch it. **Not a gate** — it asserts
// nothing, and a run of it proves only that a screen rendered.
//
// `takeScreenshot` is not available here (iOS cannot convert the Flutter
// surface under `flutter test`), so the pair is caught from outside the
// process; the `HOLD:<theme>` markers on stdout are what a capture script
// waits for.
//
//   flutter test integration_test/hold_screen_test.dart -d <device-id> \
//     --timeout none --dart-define=HOLD_ROUTE=/activity \
//     --dart-define=USE_EMULATOR=true  (+ the EMULATOR_* ports, per /emu)
//
// then, once `HOLD:LIGHT` appears:
//   xcrun simctl io booted screenshot screenshots/<screen>.flutter.light.png
// and again on `HOLD:DARK` for the dark frame.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart'
    show DeviceOrientation, SystemChannels, SystemChrome;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:flutter_app/app.dart';
import 'package:flutter_app/app_providers.dart';
import 'package:flutter_app/firebase_options.dart';
import 'package:flutter_app/router.dart';
import 'package:flutter_app/shared/local_flags.dart';
import 'package:flutter_app/pages/letters/pinned_sources.dart' show pinFailedNote;
import 'package:flutter_app/pages/sources/sync_folder_picker.dart';
import 'package:flutter_app/pages/letter_settings_page.dart' show LetterDrawFrom;
import 'package:flutter_app/widgets/kit/kit.dart';
import 'package:flutter_app/widgets/kit/kit_letter_doc.dart' show KitLetterNative;
import 'package:flutter_app/services/api.dart';
import 'package:flutter_app/services/api_service.dart';
import 'package:flutter_app/services/now_playing.dart';
import 'package:flutter_app/shared/cloud_return.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_app/models/ask_thread.dart' show AskRole;
import 'package:flutter_app/pages/chat_page.dart';
import 'package:flutter_app/pages/tags/shelf_sheet.dart';
import 'package:flutter_app/state/auth_notifier.dart';
import 'package:flutter_app/state/chat_notifier.dart';
import 'package:flutter_app/state/newsletter_notifier.dart';
import 'package:flutter_app/pages/onboarding/wizard.dart';
import 'package:flutter_app/pages/reader/history_panel.dart';
import 'package:flutter_app/pages/reader/listen_panel.dart';
import 'package:flutter_app/pages/reader/manuscript_panel.dart';
import 'package:flutter_app/pages/reader/source_priority.dart';
import 'package:flutter_app/pages/reader/speed_read_panel.dart';
import 'package:flutter_app/pages/search/result_d.dart';
import 'package:flutter_app/state/theme_notifier.dart';
import 'package:flutter_app/state/camera_sweep_host.dart';
import 'package:flutter_app/services/camera_sweep_bridge.dart';
import 'package:flutter_app/services/sweep_ledger.dart';
import 'package:flutter_app/pages/sources/camera_roll.dart';
import 'package:flutter_app/pages/sources_page.dart';
import 'package:flutter_app/widgets/quick_add.dart';
import 'package:flutter_app/site/day_score.dart';
import 'package:flutter_app/site/landing_copy.dart';
import 'package:flutter_app/site/landing_day.dart';
import 'package:flutter_app/site/landing_year.dart';

import 'fake_picker.dart';
import 'review_tasks.dart';

const seedEmail = 'seed@noteletter.test';
const seedPassword = 'seed-password-1';

/// The empty account web's theme-shots signs up for its empty frames.
const emptyEmail = 'empty@noteletter.test';
const emptyPassword = 'empty-password-1';
const route = String.fromEnvironment('HOLD_ROUTE', defaultValue: '/activity');

/// A STATE no route reaches — an opened letter, a typed query, a picker.
/// `tool/shots.sh <screen> <route> [HOLD_STATE]` passes it; [reachState] below
/// is the one place that knows how each is reached.
const holdState = String.fromEnvironment('HOLD_STATE');

/// A BATCH of holds in one build and one app process —
/// `screen|route|state;screen|route|state;…` (`tool/shots_batch.sh` passes
/// it). Every hold is its own testWidgets over a fresh app tree, exactly as
/// the device run's tests are, so a state reached in one cannot leak into the
/// next. Exists because each `tool/shots.sh` call rebuilds the app for its
/// compile-time route — minutes a pair, and a full re-shoot is forty pairs.
/// Markers are `HOLD:LIGHT[<screen>]` / `HOLD:DARK[<screen>]`, and a hold
/// that cannot reach its state says `HOLD:FAIL[<screen>]` before it fails.
const holdList = String.fromEnvironment('HOLD_LIST');

/// How long a BATCH hold keeps each theme after its marker, in seconds
/// (`HOLD_SECONDS=30 tool/shots_batch.sh …`). Twelve is enough on a quiet
/// machine. At load 200–340 (2026-10-17) the driver's screenshot-and-settle
/// loop outran it: 8 of 40 holds kept a LATER state under their name (the next
/// theme, the next hold, the home screen), settled, and 7 of them said OK.
const batchHoldSeconds = int.fromEnvironment('HOLD_SECONDS', defaultValue: 12);

typedef _Hold = ({String screen, String route, String state});

List<_Hold> _holds() {
  if (holdList.isEmpty) return [(screen: '', route: route, state: holdState)];
  final out = <_Hold>[];
  for (final entry in holdList.split(';')) {
    if (entry.trim().isEmpty) continue;
    final f = entry.split('|');
    out.add((
      screen: f[0].trim(),
      route: f.length > 1 ? f[1].trim() : '/',
      state: f.length > 2 ? f[2].trim() : '',
    ));
  }
  return out;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform);
    if (!ApiService.useEmulator) {
      fail('Refusing to run: pass --dart-define=USE_EMULATOR=true.');
    }
    final host = ApiService.emulatorHost;
    FirebaseFirestore.instance
        .useFirestoreEmulator(host, ApiService.firestorePort);
    await FirebaseAuth.instance.useAuthEmulator(host, ApiService.authPort);
  });

  for (final h in _holds()) {
    testWidgets('holds [${h.screen}] ${h.route} ${h.state} in both themes',
        (tester) async {
      try {
        await _holdOne(tester, h);
      } catch (e) {
        debugPrint('HOLD:FAIL[${h.screen}] $e');
        rethrow;
      }
    });
  }
}

Future<void> _holdOne(WidgetTester tester, _Hold h) async {
  final route = h.route;
  final mark = h.screen.isEmpty ? '' : '[${h.screen}]';
  // Process-level state a hold can set and a fresh tree does not reset. The
  // `onboarding` hold presses Run setup again, which raises a static ValueNotifier
  // (by design it outlives no LAUNCH — but a batch is one launch), and the
  // first batch drew the wizard under every later screen's name.
  LocalFlags.onboardingReplay.value = false;
  // A signed-out route (F-44a) is held SIGNED OUT: signed in, the router's
  // redirect would send the frame to `/` under the sign-in page's name.
  if (signedOutRoutes.contains(route)) {
    await FirebaseAuth.instance.signOut();
  } else if (h.state == 'empty-account' || h.state == 'empty-review') {
    // `sources-empty` (F-141) and `review-empty` (F-145): an account with NO
    // documents — the Library's empty catalogue, For your review's §37 —
    // the same empty@noteletter.test web's `inEmptyAccount` signs up, created
    // here when this emulator boot has not seen it. Onboarded, as web's
    // `nl-onboarded`, so the first-run wizard does not wrap the frame.
    await LocalFlags.setOnboarded(true);
    try {
      await FirebaseAuth.instance
          .signInWithEmailAndPassword(email: emptyEmail, password: emptyPassword);
    } on FirebaseAuthException {
      await FirebaseAuth.instance.createUserWithEmailAndPassword(
          email: emptyEmail, password: emptyPassword);
    }
  } else {
    // Every signed-in hold signs in itself: a batch can arrive here signed out
    // (after a signed-out hold), and a session persisted on the simulator
    // from another emulator boot is not evidence of this one.
    await FirebaseAuth.instance
        .signInWithEmailAndPassword(email: seedEmail, password: seedPassword);
  }
  final auth = AuthNotifier();
  final theme = ThemeNotifier();
  final router = createRouter(auth);
  await tester.pumpWidget(MultiProvider(
    // The app's own list (lib/app_providers.dart) — a copy here is how
    // F-72's ReviewInbox reached the app and not the hold.
    providers: appProviders(auth, theme: theme),
    child: NoteLetterApp(router: router),
  ));
  // The landing never settles — its ticker runs and its caret blinks — and a
  // settle does not fail on a live animation, it hangs until the load window
  // kills the run (2026-09-26). Signed-out routes get bounded pumps.
  if (signedOutRoutes.contains(route)) {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  } else {
    // Bounded pumps, never a settle: the app opens on Home, and Home in
    // direction D (F-141) carries live stage bars in its desk ledger and
    // Recently added whenever a source is being read — the seed's always is.
    // A settle waited for a quiet frame that never came, and every hold hung
    // before reaching its own route.
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }
  // Mark as read's frame is of an UNREAD passage: the dwell clock is paused
  // before the reader opens, or it would count the subject read mid-hold.
  // Favorite's frame stands beside that passage's Mark as read, so the same.
  ManuscriptPanel.debugPauseDwell = h.state == 'mark-as-read' ||
      h.state == 'favorite' ||
      h.state == 'lift-favorite';
  // F-144 (folds F-133, 5.29.0 ADR-186): the AI-off frames are of an account
  // that switched generative AI off — written through the endpoint (its one
  // writer, the shim's fn_ai_settings) BEFORE the route opens, so the page's
  // first frame already reads it rather than redrawing under the capture.
  if (h.state.startsWith('ai-off')) {
    await Api.instance.updateAiSettings(generativeAI: false);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }
  // Notion, for its own frames (F-160): the mono mark and the single-type sync
  // control are Notion's alone. The reference's `seedNotionService`, row for
  // row, so its rows point at the seed's documents and show real shelves. A
  // batch lists these holds last: nothing removes them.
  if (const {'service-notion', 'service-notion-types', 'library-services'}
      .contains(h.state)) {
    await _seedNotionService();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }
  // F-203 (ADR-275, INV-44): a picked Drive's page — the mode is the
  // emulator's config/drive, so the connection's `access` is the backend's own
  // answer, as web's `service-drive-picked` sets it. leaveState removes it.
  if (h.state == 'service-drive-picked') {
    await _configDrive({'access': {'stringValue': 'picked'}});
  }
  // F-240 (ADR-308): `side` holds the screen on its side — an iPad's
  // 1180×820, a phone's short screen — turned before the route opens, as
  // every-device's frames are taken. leaveState turns it back.
  // F-245's `sources-shelves` is taken on its side too: the shelves cell is
  // drawn only in a column wider than 768, which a phone in portrait is not.
  if (h.state == 'side' || h.state == 'sources-shelves') {
    await SystemChrome.setPreferredOrientations(
        const [DeviceOrientation.landscapeLeft]);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }
  router.go(route);
  for (var i = 0; i < 30; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
  // Plate I (ADR-178) is a pure function of time, so a frame taken seconds
  // after load is whatever instant its clock reached. Pause it and ask for
  // chapter 05's still — what web's theme-shots drives its landing frame to,
  // and what a reduced-motion visitor opens on.
  if (route == '/landing') {
    await _stillThePlate(tester);
    await _landingPart(tester, h.state);
  } else {
    await reachState(tester, h.state);
  }
  // A state that focuses a field (the shelf picker's search, the create
  // sheet, a typed query) raises the SOFTWARE keyboard on a simulator with no
  // hardware keyboard attached — half the frame, and nothing the reference
  // frame has. Hidden, not unfocused: the caret stays where the reference's
  // is. (A fresh simulator has no hardware keyboard; the 2026-10-09 sitting's
  // reader-shelves frame was half keyboard.)
  await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }

  Future<void> hold(String label, ThemeMode mode) async {
    // `ThemeNotifier` starts an async read of the stored preference in its
    // own constructor, and that read OVERWRITES whatever was set before it
    // lands. Every hold run ends on dark, so it is the light capture that
    // loses the race — and it loses it silently: the file is written, it is
    // named `.light.png`, and it is a dark frame. Set, pump, and CONFIRM the
    // mode the app is in before the marker says it is safe to shoot.
    for (var attempt = 0; attempt < 10; attempt++) {
      if (theme.themeMode == mode && attempt > 0) break;
      await theme.setMode(mode);
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
    }
    if (theme.themeMode != mode) {
      fail('theme is ${theme.themeMode}, not $mode — the capture would be '
          'the wrong theme under the right name');
    }
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    debugPrint('HOLD:$label$mark');
    // A batch holds [batchHoldSeconds] (its driver shoots within seconds of
    // the marker); a single hold keeps the 30s a hand capture was given.
    for (var i = 0; i < (mark.isEmpty ? 150 : batchHoldSeconds * 5); i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  await hold('LIGHT', ThemeMode.light);
  await hold('DARK', ThemeMode.dark);
  await leaveState(tester, h.state);
}

/// §49 Lift (F-225): a finger HELD on one press target across both themes,
/// the way a phone sees the lift — sent as a device event (no crosshair), so
/// the press delay passes and the target stays up; [leaveState] cancels it,
/// so nothing is pressed. Web's frames hover the same target.
(LiveTestWidgetsFlutterBinding, int, Offset)? _heldLift;
const int _liftPointer = 9143;

Future<void> _holdLift(WidgetTester tester, Finder target, String what,
    {bool scroll = true}) async {
  for (var i = 0; i < 60 && target.evaluate().isEmpty; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
  expect(target, findsWidgets, reason: 'no $what to hold');
  final scrollable = find.ancestor(
      of: target.first, matching: find.byType(Scrollable));
  if (scroll && scrollable.evaluate().isNotEmpty) {
    await Scrollable.ensureVisible(tester.element(target.first),
        alignment: 0.35, duration: Duration.zero);
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }
  final at = tester.getCenter(target.first);
  final binding = tester.binding as LiveTestWidgetsFlutterBinding;
  binding.shouldPropagateDevicePointerEvents = true;
  final viewId = tester.view.viewId;
  binding.handlePointerEventForSource(
      PointerDownEvent(pointer: _liftPointer, position: at, viewId: viewId),
      source: TestBindingEventSource.device);
  _heldLift = (binding, viewId, at);
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
  // Up means a KitLift around or inside the target is drawing a rise.
  // matchRoot: the target may BE the KitLift (a page of the set).
  final lifts = find
      .ancestor(
          of: target.first, matching: find.byType(KitLift), matchRoot: true)
      .evaluate()
      .followedBy(find
          .descendant(
              of: target.first,
              matching: find.byType(KitLift),
              matchRoot: true)
          .evaluate());
  final risen = lifts.any((e) {
    final tf = find.descendant(
        of: find.byWidget(e.widget), matching: find.byType(Transform));
    return tf.evaluate().any((t) =>
        (t.widget as Transform).transform.getTranslation().y < -4);
  });
  expect(risen, isTrue, reason: 'the held $what did not lift');
}

/// The boundary drag `edit-drag` holds down across both themes — sent as
/// device events (no crosshair), so it is cancelled the same way.
(LiveTestWidgetsFlutterBinding, int, Offset)? _heldDrag;
const int _dragPointer = 9142;

/// Undo what [reachState] WROTE. A batch is one emulator boot, so a state that
/// changes stored data (not only the screen) would otherwise draw itself under
/// every later hold's name — the `reader` frame after `reader-priority` would
/// show High lit.
Future<void> leaveState(WidgetTester tester, String holdState) async {
  // The player closed: no later hold in a batch draws the bar.
  if (holdState == 'now-playing') await NowPlaying.instance.stop();
  if (holdState == 'side' || holdState == 'sources-shelves') {
    await SystemChrome.setPreferredOrientations(const []);
  }
  // Generative AI back on: every later hold in the batch is of an account
  // that never switched it off.
  if (holdState.startsWith('ai-off')) {
    await Api.instance.updateAiSettings(generativeAI: true);
  }
  final lift = _heldLift;
  if (lift != null) {
    final (binding, viewId, at) = lift;
    binding.handlePointerEventForSource(
        PointerCancelEvent(pointer: _liftPointer, position: at, viewId: viewId),
        source: TestBindingEventSource.device);
    binding.shouldPropagateDevicePointerEvents = false;
    _heldLift = null;
    await tester.pump(const Duration(milliseconds: 300));
  }
  // The Grid the cover and switch frames set: List is the device's default.
  if (holdState == 'lift-cover' || holdState == 'lift-switch') {
    await LocalFlags.setSourceView('list');
  }
  switch (holdState) {
    case 'camera-setup':
    case 'camera-looking-back':
    case 'camera-review':
    case 'camera-panel':
      // OFF and empty: no later hold, and no device run, starts a pass.
      final host = _sweepHost(tester);
      await host.disable();
      host.service?.clearTray();
      final store = AppGroupLedgerStore();
      for (final k in SweepLedger.keys) {
        await store.write(k, null);
      }
    // Direction D (F-141): List / Grid is ONE choice on the device
    // (`nl-source-view`), List when none is stored — give it back.
    case 'recent-list':
    case 'sources-cards':
    case 'letter-chips':
      await LocalFlags.setSourceView('list');
    case 'unpin-held':
    case 'letters-length-saving':
      ApiService.instance.resetTestSeams();
    case 'oauth-picked-refused':
    case 'oauth-picked-empty':
      ApiService.instance.resetTestSeams();
    case 'service-drive-picked':
      await _configDrive(null);
    // The stored proposal goes: no later hold draws its row (F-228).
    case 'review-backfill':
    case 'review-reshelve':
    case 'review-syllabus':
    case 'review-reorg':
    case 'review-split':
      await deleteReviewTask(holdState);
    case 'sources-arrivals-grid':
    case 'sources-sync-grid':
    case 'shelves-grid':
      await LocalFlags.setSourceView('list');
    // Every note the account holds, deleted through the endpoint (its volume
    // goes with its last note): no later hold draws a Notes volume.
    case 'quick-notes':
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid != null) {
        final notes = await FirebaseFirestore.instance
            .collection('notes')
            .where('user_id', isEqualTo: uid)
            .get();
        for (final n in notes.docs) {
          await Api.instance.deleteNote(n.id);
        }
      }
    case 'letter-cards':
      // Grid is the reader's stored choice; give List back, or every later
      // Home and Library frame draws covers.
      await LocalFlags.setSourceView('list');
    case 'priority-high':
      await _pressPriority(tester, 'Default');
    case 'mark-as-read' || 'favorite' || 'lift-favorite':
      ManuscriptPanel.debugPauseDwell = false;
    case 'edit-drag':
      final held = _heldDrag;
      if (held != null) {
        final (binding, viewId, at) = held;
        binding.handlePointerEventForSource(
            PointerCancelEvent(
                pointer: _dragPointer, position: at, viewId: viewId),
            source: TestBindingEventSource.device);
        binding.shouldPropagateDevicePointerEvents = false;
        await tester.pump(const Duration(milliseconds: 100));
      }
      _heldDrag = null;
    case 'summary-reset-confirm':
      // The panel is cancelled — nothing it offers is sent — and the stored
      // style the hold wrote is taken away, as web's `fsRestoreSummaryPrompt`
      // puts back what it read (the seed holds none).
      final keep = find.text('Keep my style');
      if (keep.evaluate().isNotEmpty) {
        await tester.tap(keep.first);
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 200));
        }
      }
      await Api.instance.updateSummarySettings(null);
  }
}

/// Pause the landing's film on its last chapter's still, then put the page
/// back at its top: 06 of the film in depth on a phone (F-192), 05 of the reel
/// above one. The controls may be below the fold, so the page scrolls to them
/// first — on screen, a playing film's clock runs, which is how a play is told
/// from a pause.
Future<void> _stillThePlate(WidgetTester tester) async {
  final depth = find.byKey(const ValueKey('depth-play')).evaluate().isNotEmpty;
  final play = find.byKey(ValueKey(depth ? 'depth-play' : 'reel-play'));
  if (play.evaluate().isEmpty) fail('the landing has no Plate I controls');
  final page = Scrollable.of(tester.element(play)).position;
  await Scrollable.ensureVisible(tester.element(play), alignment: .6);
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
  final code = find.textContaining(RegExp(r'^\d\d:\d\d / \d\d:\d\d$'));
  String tc() => tester.widget<Text>(code.first).data ?? '';
  Future<bool> moving() async {
    final a = tc();
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    return tc() != a;
  }

  if (await moving()) {
    await tester.tap(play);
    await tester.pump(const Duration(milliseconds: 200));
  }
  if (await moving()) fail('Plate I would not pause');
  await tester.tap(find.byKey(ValueKey(depth ? 'depth-ch-5' : 'reel-ch-4')));
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
  if (!depth && tc() != '00:33 / 00:36') {
    fail('Plate I is at ${tc()}, not chapter 05\'s still');
  }
  page.jumpTo(0);
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

/// The landing under its film is a walk (ADR-313), so it is shot a window at a
/// time, where web's theme-shots stops: `afternoon`, `filing`, `dusk`,
/// `night`, `morning`, `year`, `close`. No state is the top of the page.
Future<void> _landingPart(WidgetTester tester, String part) async {
  if (part.isEmpty) return;
  final day = tester.state<LandingDayState>(find.byType(LandingDay));
  final page = Scrollable.of(tester.element(find.byType(LandingDay))).position;
  double topOf(Finder f) => page.pixels + tester.getTopLeft(f).dy;
  page.jumpTo(switch (part) {
    'afternoon' => day.offsetOf(dayStills[0])!,
    'filing' => day.offsetOf(dayStills[5])!,
    'dusk' => day.offsetOf(DayAt.dusk + .24)!,
    'night' => day.offsetOf(dayStills[6])!,
    'morning' => topOf(find.text(LandingCopy.letterTitle)) - 170,
    'year' => topOf(find.byType(LandingYear)) + 260,
    'close' => page.maxScrollExtent,
    _ => throw ArgumentError('the landing has no part "$part"'),
  });
  // the letter's remarks draw themselves in; the year plays itself out
  for (var i = 0; i < (part == 'year' ? 110 : 25); i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

/// A Contents jump on the source page (direction D, kit §29): on a phone the
/// sheet is the running head — open it, then tap the section's row, which
/// folds it again and scrolls the page to the section 24 under the top; wider,
/// the row is in the sheet beside the column. Until D this revealed a jump on
/// the sticky §19 rail.
Future<void> _readerJump(WidgetTester tester, String label) async {
  final page = find.byKey(const ValueKey('rx-page'));
  for (var i = 0; i < 60 && page.evaluate().isEmpty; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
  expect(page, findsOneWidget, reason: 'the source page never loaded');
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
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

/// *Edit shelf* (library.md §Editing a shelf): the bar's pencil on a shelf.
Future<void> _openShelfEdit(WidgetTester tester) async {
  final edit = find.byWidgetPredicate(
      (w) => w is KitSettingsButton && w.settings.label == 'Edit shelf');
  for (var i = 0; i < 60 && edit.evaluate().isEmpty; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
  expect(edit, findsWidgets, reason: 'no Edit shelf in the bar');
  await tester.tap(edit.first);
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
  expect(find.byType(KitOverlaySheet), findsOneWidget,
      reason: 'the Edit shelf sheet did not open');
}

/// Open the page's settings panel (kit §28): the app header's gear at 1024
/// and under, the masthead's wider — the source page's *Source details*.
Future<void> _openPageSettings(WidgetTester tester, String label) async {
  // By the widget, not its semantics label: a hold runs with no semantics
  // tree, so `bySemanticsLabel` finds nothing (the first batch, 2026-10-30).
  final page = find.byKey(const ValueKey('rx-page'));
  final gear = find.byWidgetPredicate(
      (w) => w is KitSettingsButton && w.settings.label == label);
  // The source page's own key, or any page's gear: a shelf has no `rx-page`.
  for (var i = 0;
      i < 60 && page.evaluate().isEmpty && gear.evaluate().isEmpty;
      i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
  for (var i = 0; i < 60 && gear.evaluate().isEmpty; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
  if (gear.evaluate().isEmpty) {
    debugPrint('HOLD-DIAG gears=${[
      for (final w in tester.widgetList<KitSettingsButton>(
          find.byType(KitSettingsButton, skipOffstage: false)))
        w.settings.label
    ]} tools=${KitPageTools.instance.settings?.label} '
        'page=${page.evaluate().length} '
        'route=${page.evaluate().isEmpty ? '-' : '${ModalRoute.of(tester.element(page))?.settings.name}/${ModalRoute.of(tester.element(page))?.isCurrent}/${ModalRoute.of(tester.element(page))?.isActive}'} '
        'routes=${[for (final e in find.byType(Navigator, skipOffstage: false).evaluate()) (e as StatefulElement).state is NavigatorState ? 'nav' : '?']} '
        'header=${find.byType(KitAppHeader, skipOffstage: false).evaluate().length}');
  }
  expect(gear, findsWidgets, reason: 'no $label gear');
  await tester.tap(gear.first);
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
  expect(find.byKey(const ValueKey('d-panel')), findsOneWidget,
      reason: 'the $label panel did not open');
}

/// A row of the sheet's *Also* (kit §29): opened from the running head on a
/// phone, brought on inside it, and tapped.
Future<void> _tapAlso(WidgetTester tester, String label) async {
  final peek = find.byKey(const ValueKey('d-peek'));
  if (peek.evaluate().isNotEmpty) {
    await tester.tap(peek);
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }
  }
  final row = find.descendant(
      of: find.byType(KitAlsoButton), matching: find.text(label));
  expect(row, findsOneWidget, reason: 'no $label in the sheet\'s Also');
  await tester.ensureVisible(row);
  await tester.pump(const Duration(milliseconds: 200));
  await tester.tap(row);
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

/// Press a segment of the reader's Priority row and wait for the server to
/// accept it — the segment moves only then (write before you move).
Future<void> _pressPriority(WidgetTester tester, String label) async {
  final track = find.descendant(
      of: find.byType(SourcePriorityRow),
      matching: find.byType(KitSlideSwitch<String>));
  String lit() {
    final sw = tester.widget<KitSlideSwitch<String>>(track);
    return sw.options.firstWhere((o) => o.value == sw.value).label;
  }

  await tester.ensureVisible(track);
  await tester.pump(const Duration(milliseconds: 200));
  if (lit() == label) return;
  await tester.tap(find.descendant(of: track, matching: find.text(label)));
  for (var i = 0; i < 40 && lit() != label; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
  expect(lit(), label,
      reason: 'the Priority write was not accepted — the frame would show the '
          'row before the press');
}

/// Drive the screen into [holdState]. Bounded `pump` loops, never
/// `pumpAndSettle`: a screen with a live animation does not settle, and the
/// wait reads as green until something is actually pulsing on it.
Future<void> reachState(WidgetTester tester, String holdState) async {
  Future<void> settle() async {
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  switch (holdState) {
    case '':
    case 'side':
      return;
    // §49 Lift (F-225) — web's gate:lift frames, each a finger held on one
    // press target (web hovers it; a phone has no hover).
    //   sources-grid-lift · /sources  lift-cover        a cover on the wall
    //   switch-lift       · /sources  lift-switch       List · Grid, by List
    //   button-lift       · /sources  lift-button       the Add (the phone's
    //                                                   Add a source)
    //   library-card-lift · /sources  lift-library-card the rail's card
    //   reader-card-lift  · /sources  lift-reader-card  the reader's card
    //   activity-row-lift · /activity lift-activity-row a feed row
    //   letters-row-lift  · /letters  lift-letters-row  a §36 letter row
    //   reader-image-set-lift · /reader/shot-image-set  lift-image-set
    // The Library frames are over tool/seed_recipe_and_sources.py, as web's.
    // F-227's, the ghost face and the row face's edge, over the canonical
    // seed alone (nothing written):
    //   ghost-button-lift    · /letters  lift-ghost-button  Letter settings
    //   reader-favorite-lift · /reader/seed-doc-pdf-complete  lift-favorite
    //                          the first passage's Favorite (dwell paused)
    //   facet-row-lift       · /sources  lift-facet-row  a line of Kind in
    //                          the running head (Documents)
    //   contents-row-lift    · /reader/seed-doc-pdf-complete
    //                          lift-contents-row  a line of In this volume
    //                          in the running head (Manuscript)
    case 'lift-cover':
    case 'lift-switch':
      await LocalFlags.setSourceView('grid');
      await settle();
      final wall = find.text('The catalog', skipOffstage: false);
      for (var i = 0; i < 60 && wall.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(wall, findsWidgets, reason: 'no catalogue');
      // 0.1, not 0: the title clears the pinned facet bar.
      await Scrollable.ensureVisible(tester.element(wall.first),
          alignment: 0.1, duration: Duration.zero);
      await settle();
      if (holdState == 'lift-cover') {
        await _holdLift(tester, find.byType(KitCoverItem), 'cover',
            scroll: false);
      } else {
        await _holdLift(
            tester,
            find.descendant(
                of: find.byType(KitViewToggle),
                matching: find.text('List')),
            'List option',
            scroll: false);
      }
      return;
    case 'lift-button':
      await _holdLift(tester, find.byKey(const ValueKey('d-tab-action')),
          'Add');
      return;
    case 'lift-library-card':
    case 'lift-reader-card':
      await tester.tap(find.byIcon(Icons.menu));
      await settle();
      expect(find.byType(KitChromeRail), findsOneWidget,
          reason: 'the drawer did not open');
      await _holdLift(
          tester,
          holdState == 'lift-library-card'
              ? find.byType(KitRailCard)
              : find.byKey(const ValueKey('reader-card-settings')),
          holdState == 'lift-library-card' ? 'library card' : "reader's card");
      return;
    case 'lift-activity-row':
      await _holdLift(
          tester,
          find.byWidgetPredicate(
              (w) => w is KitTimelineRow && w.onTap != null),
          'activity row');
      return;
    case 'lift-letters-row':
      await _holdLift(
          tester,
          find.descendant(
              of: find.byType(KitLetterArchiveRow),
              matching: find.byType(KitRowHover)),
          'letter row');
      return;
    case 'lift-ghost-button':
      await _holdLift(tester, find.byKey(const ValueKey('d-letters-settings')),
          'ghost button (Letter settings)');
      return;
    case 'lift-favorite':
      await _readerJump(tester, 'Manuscript');
      await settle();
      final fav = find.byWidgetPredicate((w) =>
          w is KitReadFootAction &&
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith('ms-fav-'));
      await _holdLift(tester, fav, "the reader's Favorite");
      return;
    case 'lift-facet-row':
    case 'lift-contents-row':
      final peek = find.byKey(const ValueKey('d-peek'));
      for (var i = 0; i < 60 && peek.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      await tester.tap(peek);
      await settle();
      final facet = holdState == 'lift-facet-row';
      await _holdLift(
          tester,
          find.descendant(
              of: find.byType(facet ? KitFacet : KitContents),
              matching: find.text(facet ? 'Documents' : 'Manuscript')),
          facet ? 'line of Kind' : 'line of In this volume',
          scroll: false);
      return;
    case 'lift-image-set':
      await _readerJump(tester, 'Original');
      await settle();
      await _holdLift(
          tester,
          find.descendant(
              of: find.byType(KitSourceSetGallery),
              matching: find.byType(KitLift)),
          'page of the set');
      return;
    // Now playing (component-kit §45, 5.102.0; F-219), web's theme-shots
    // `now-playing`: the app's player keeps a source playing after the
    // reader leaves it, and the bar stands in for its card at the foot of the
    // pane — above the tab bar on a phone. Started from the reader's Listen
    // (the PDF's narration, put there by `tool/seed_listen_audio.py
    // --seconds 90` — run it with `--remove` after), then the Library opened
    // INSIDE the app. Paused at 30 s of 90, so the rule's fill is the same on
    // every run.
    case 'now-playing':
      final router = GoRouter.of(tester.element(find.byType(Scaffold).first));
      router.go('/reader/seed-doc-pdf-complete');
      await settle();
      await _readerJump(tester, 'Listen');
      await settle();
      final play = find.descendant(
          of: find.byType(ListenPanel), matching: find.byTooltip('Play'));
      expect(play, findsOneWidget,
          reason: 'run tool/seed_listen_audio.py --seconds 90 first — the '
              'PDF has no narration to play');
      await tester.tap(play);
      final np = NowPlaying.instance;
      for (var i = 0;
          i < 80 && !(np.playing && np.time > Duration.zero);
          i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(np.playing, isTrue,
          reason: 'the narration did not play: ${np.error}');
      router.go('/sources');
      await settle();
      await np.pause();
      await np.seek(30);
      await settle();
      expect(find.byKey(const ValueKey('np-bar')), findsOneWidget,
          reason: 'the bar did not stand in for the card');
      return;
    // F-141: the empty Library, scrolled to its catalogue's drop zone as
    // web's phone frame is (`inEmptyAccount` scrolls `.lx .lx-dz` into view).
    case 'empty-account':
      final dz = find.text('Drop files to begin');
      for (var i = 0; i < 40 && dz.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      if (dz.evaluate().isEmpty) {
        fail('the empty Library drew no drop zone — this frame would be '
            'another state under sources-empty');
      }
      // Sources opens on its catalogue's head, the drop zone under it, as
      // web's phone frame does (F-218); a route with no catalogue (Home), on
      // the drop zone.
      final head = find.text('The catalog');
      if (head.evaluate().isNotEmpty) {
        await Scrollable.ensureVisible(tester.element(head.first),
            duration: Duration.zero);
      } else {
        await tester.ensureVisible(dz.first);
      }
      await settle();
      return;
    // A stored proposal's review on /review (F-228, Open source): web's
    // `review-backfill`, `review-reshelve`, `review-syllabus` and
    // `review-reorg`, the same task written through the emulator's owner REST,
    // opened from its row's Review. [leaveState] deletes it.
    case 'review-backfill':
    case 'review-reshelve':
    case 'review-syllabus':
    case 'review-reorg':
      final id = await putReviewTask(holdState);
      final row = find.byKey(ValueKey('task-$id'));
      for (var i = 0; i < 75 && row.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(row, findsOneWidget,
          reason: 'For your review never listed the stored proposal');
      final review = find.descendant(of: row, matching: find.text('Review'));
      await tester.ensureVisible(review);
      await settle();
      await tester.tap(review);
      await settle();
      final open = find.text('Open source');
      for (var i = 0; i < 25 && open.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(open, findsWidgets,
          reason: 'the review opened with no Open source — this frame would '
              'be of the old sheet');
      await settle();
      return;
    // Web's `review-split`: a stored shelf split opened from its row's
    // Review — the split editor, each part's name typed on its §35 label
    // (UI-only at 5.114.0). A split names no source, so there is no Open
    // source to wait for; the editor's own heading says it opened.
    case 'review-split':
      final sid = await putReviewTask(holdState);
      final srow = find.byKey(ValueKey('task-$sid'));
      for (var i = 0; i < 75 && srow.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(srow, findsOneWidget,
          reason: 'For your review never listed the stored split');
      final sreview = find.descendant(of: srow, matching: find.text('Review'));
      await tester.ensureVisible(sreview);
      await settle();
      await tester.tap(sreview);
      await settle();
      // The §15 sheet's title, web's words (no quotes).
      final heading = find.text('Split Finance');
      for (var i = 0; i < 25 && heading.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(heading, findsOneWidget,
          reason: 'the split editor did not open — this frame would be the '
              'review list');
      expect(find.byType(KitShelfNameField), findsWidgets,
          reason: 'the parts drew no label to type on');
      await settle();
      return;
    // F-145: For your review in an account with nothing waiting — web's
    // `review-empty` (`inEmptyAccount(page, out, '/review', '.review-empty')`).
    case 'empty-review':
      final none = find.text('Nothing waiting for you');
      for (var i = 0; i < 40 && none.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      if (none.evaluate().isEmpty) {
        fail('For your review drew no empty state — this frame would be '
            'another state under review-empty');
      }
      await settle();
      return;
    // The camera roll in D (F-146, 5.43.0) on /sources —
    // `tool/sweep_tray_test.sh frames` adds the three pages and sets full
    // photo access first. Web has no camera roll: the reference is the
    // prototype (`app-camera.jsx`), so these frames pair with nothing.
    case 'camera-setup':
    case 'camera-looking-back':
    case 'camera-review':
    case 'camera-panel':
      await _reachCamera(tester, holdState);
      return;
    // The landing below its fold (F-68) — for LOOKING only: the reference's
    // frames are the page top, so these are never checked in.
    case 'landing-curve':
    case 'landing-footer':
      final target = find.textContaining(
          holdState == 'landing-curve'
              ? 'Each mark is a letter'
              : 'Independent, and staying that way',
          findRichText: true);
      await Scrollable.ensureVisible(tester.element(target.first),
          alignment: holdState == 'landing-curve' ? 0.6 : 0.95);
      await settle();
      return;
    // Web `signin-fail` — the §14.2 line in `.si-fail`'s slot.
    // The reference's own shot presses "Forgot it?" with the email empty, a
    // refusal the page makes itself; this does the same, so the pair compares
    // the same sentence in the same place.
    case 'signin-fail':
      await settle();
      await tester.tap(find.text('Forgot it?'));
      await settle();
      expect(find.byType(KitFailureInline), findsOneWidget,
          reason: 'no refusal rendered — this frame would be the page at rest');
      return;
    // letters.md — the letter itself is a state of the Letters screen, opened
    // from its archive. The letterheaded letter `tool/seed_letters.py` writes
    // is the top row.
    case 'letter':
      // Direction D (F-144): *Read the letter* under the latest letter's
      // kicker opens it (web theme-shots' `letter-reader`).
      final read = find.byKey(const ValueKey('d-letters-read'));
      for (var i = 0; i < 60 && read.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(read, findsOneWidget,
          reason: 'run tool/seed_letters.py first — no readable letter to open');
      // `warnIfMissed` stays ON, deliberately: a tap that lands on nothing is
      // silent, and the capture would then be the LIST under the name of the
      // reader. The assertion below is the other half of the same point.
      await tester.ensureVisible(read);
      await settle();
      await tester.tap(read);
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(
          find.byWidgetPredicate(
              (w) => w is KitDBackControl && w.label == 'All letters'),
          findsOneWidget,
          reason: 'the letter did not open — this frame would be the list');
      return;
    // F-144 (folds F-133): generative AI is switched off before the route
    // opens (the main flow). Settings' frame is its Generative AI section,
    // the caption brought into view as web's `settings-ai-off` does; Ask's
    // and the reader's are the page at rest.
    case 'ai-off-settings':
      final caption = find.textContaining(
          'NoteLetter still uses AI to read what you add',
          skipOffstage: false);
      for (var i = 0; i < 60 && caption.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(caption, findsOneWidget,
          reason: 'Settings does not read generative AI as off — this frame '
              'would be the AI-on page under the off name');
      await Scrollable.ensureVisible(tester.element(caption),
          alignment: 0.5, duration: Duration.zero);
      await settle();
      return;
    case 'ai-off':
      await settle();
      return;
    // The wizard's Librarian step with its *Use generative AI* check row
    // (5.29.0): Run setup, Begin, Continue — web's `onboarding-librarian`.
    case 'onboarding-librarian':
      // Settings' *Run setup again* row (the native list, 2026-12-21).
      await tester.ensureVisible(find.byKey(const ValueKey('set-row-setup')));
      await settle();
      await tester.tap(find.byKey(const ValueKey('set-row-setup')));
      await settle();
      await tester.tap(find.text('Begin'));
      await settle();
      await tester.tap(find.text('Continue'));
      await settle();
      expect(find.byKey(const ValueKey('ob-use-ai')), findsOneWidget,
          reason: 'setup did not reach its Librarian step');
      return;
    // The shelf map with a shelf selected (component-kit §24, 5.107.0,
    // ADR-300) — web theme-shots' `shelf-map-selected`: the first shelf's
    // label pressed, the inspector holding it and the field lighting its path.
    // A coarse pointer has no hover, so web's `shelf-map-hover` has no pair.
    case 'shelf-map-selected':
      final label = find.byWidgetPredicate((w) =>
          w.key is ValueKey<String> &&
          (w.key as ValueKey<String>).value.startsWith('relmap-node-shelf:'));
      expect(label, findsWidgets, reason: 'the map drew no shelf label');
      // The reference's frame: the inspector at the top of the window, the
      // map under it.
      await Scrollable.ensureVisible(
          tester.element(find.byKey(const Key('relmap-help'))),
          alignment: 0.02);
      await settle();
      await tester.tap(label.first, warnIfMissed: false);
      await settle();
      expect(find.text('Open shelf'), findsOneWidget,
          reason: 'the press selected no shelf');
      return;
    // ask.md — a recorded turn (4.53.0, ADR-090), in direction D (F-143):
    // the conversation is the page, the conversations its running head.
    // `/ask` alone is the §37 empty state. This drives a REAL turn
    // (fn_ask_turn through the shim, retrieval and the written answer
    // included).
    case 'ask-thread':
    case 'ask-rail':
    case 'ask-answer-note':
      final field = find.descendant(
          of: find.byKey(const ValueKey('ask-field')),
          matching: find.byType(TextField));
      // The reference's own questions (theme-shots.mjs): `ask-thread` and
      // `ask-answer-note` ask about pasta COOKING, `ask-rail` about pasta.
      await tester.enterText(
          field,
          holdState == 'ask-rail'
              ? 'What have I been reading about pasta?'
              : 'What have I been reading about pasta cooking?');
      await settle();
      // The send CONTROL: a soft keyboard's return is a new line (§38).
      await tester.tap(find.byKey(const ValueKey('ask-send')));
      final cited = find.byType(KitAskCitation);
      for (var i = 0; i < 200; i++) {
        await tester.pump(const Duration(milliseconds: 200));
        if (cited.evaluate().isNotEmpty ||
            find.text('Try again').evaluate().isNotEmpty) {
          break;
        }
      }
      await settle();
      // A refused turn draws the responder's label too: the 2026-09-25
      // re-shoot caught "Ask failed." under this state's filename, against a
      // shim without the model. An answer is a turn that did not fail.
      expect(find.text('Try again'), findsNothing,
          reason: 'the turn failed — this frame would be a refusal under the '
              'name of an answer (the turn needs the model: run the 5599 shim '
              'with NL_DEV_FAKES=1)');
      expect(cited, findsWidgets,
          reason: 'no answer came back — this frame would be the empty state');
      // The answer draws on `/ask` BEFORE the screen moves to the thread it
      // made (`context.go('/ask/thread/{id}')` follows the send). Wait for
      // the thread's own page first.
      for (var i = 0; i < 50; i++) {
        final pages = find.byType(ChatPage).evaluate();
        if (pages.length == 1 &&
            (pages.single.widget as ChatPage).threadId != null) {
          break;
        }
        await tester.pump(const Duration(milliseconds: 200));
      }
      await settle();
      FocusManager.instance.primaryFocus?.unfocus();
      await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
      await settle();
      if (holdState == 'ask-answer-note') {
        // An answer asked for and not written (5.30.0, ADR-187): the stored
        // answer is replaced by what the backend stores when the model's call
        // fails — no shim knob reaches it from a client, so it is written
        // into the emulator as the owner, exactly as web's shot does.
        final chat = Provider.of<ChatNotifier>(
            tester.element(find.byType(ChatPage)),
            listen: false);
        // The thread is the ROUTED page's: a PATCH upserts, so a wrong path
        // answers 200 and changes nothing on screen.
        final threadId =
            (find.byType(ChatPage).evaluate().single.widget as ChatPage)
                .threadId;
        final reply = chat.messages.lastWhere((m) => m.role == AskRole.library);
        debugPrint('HOLD ask-answer-note: thread=$threadId '
            'active=${chat.activeId} reply=${reply.id} '
            'msgs=${chat.messages.map((m) => '${m.role.name}:${m.id}').join(',')}');
        final rest = Dio(BaseOptions(
          baseUrl: 'http://${ApiService.emulatorHost}:${ApiService.firestorePort}'
              '/v1/projects/${DefaultFirebaseOptions.currentPlatform.projectId}'
              '/databases/(default)/documents',
          headers: {'Authorization': 'Bearer owner'},
        ));
        // The mask spelled out: Dio's list formats write `fieldPaths[]=`,
        // which Firestore does not read (the first batch, 2026-10-30).
        final patched = await rest.patch(
          '/ask_threads/$threadId/messages/${reply.id}'
          '?updateMask.fieldPaths=answer&updateMask.fieldPaths=answer_note',
          data: {
            'fields': {
              'answer_note': {
                'stringValue': "NoteLetter couldn't write an answer this "
                    'time. These are the passages it found.',
              },
            },
          },
        );
        debugPrint('HOLD ask-answer-note: PATCH ${patched.statusCode} '
            '${patched.realUri}');
        final note = find.byKey(const ValueKey('ask-answer-note'));
        for (var i = 0; i < 50 && note.evaluate().isEmpty; i++) {
          await tester.pump(const Duration(milliseconds: 200));
        }
        await settle();
        debugPrint('HOLD ask-answer-note: after, '
            'note=${chat.messages.lastWhere((m) => m.role == AskRole.library).answerNote} '
            'answer=${chat.messages.lastWhere((m) => m.role == AskRole.library).answer?.length}');
        expect(note, findsOneWidget,
            reason: 'the note did not draw — this frame would be the answer');
        // KitAskAnswer draws the note in the answer's place: the answer's
        // own paragraphs are what must be gone.
        expect(find.byKey(const ValueKey('ask-answer')), findsNothing);
      }
      if (holdState == 'ask-rail') {
        // The conversations are the running head on a phone (ask.md
        // §Composition): dropped, the open one marked, with §9.1's actions —
        // unconditional on a touch client, which has no hover to reveal them.
        final peek = find.byKey(const ValueKey('d-peek'));
        await tester.tap(peek);
        await settle();
        expect(find.byType(KitAskConvo).hitTestable(), findsWidgets,
            reason: 'the running head did not drop — this frame would show '
                'no conversations');
        expect(find.byIcon(Icons.delete_outline).hitTestable(), findsWidgets,
            reason: 'no §9.1 entry actions — this frame would be the old rail');
      }
      return;
    // ask.md §States — a turn the endpoint REFUSED (4.61.0, ADR-097). The
    // question stays in the transcript with the server's sentence and a retry;
    // it is never returned to the composer. No route reaches this state and no
    // fake produces it, so it is driven by a REAL refusal — and which refusal
    // is not a free choice. It is held on `/ask/shelf/{id}` for a shelf that
    // does not exist, whose turn is the endpoint's own documented 404 ("Shelf
    // not found.", `api/ask.md`).
    //
    // NOT on `/ask/thread/{id}` for a missing thread, which was the first
    // attempt: the messages subscription is denied by the rules before any
    // turn is sent, so the screen correctly draws INV-24's "This conversation
    // could not be read." and the frame would have been that state under this
    // one's filename. (Which is itself worth recording: that is the thread
    // half of INV-24 rendering against a real permission-denied.) A dead
    // functions port would work too and would render OUR fallback sentence
    // instead of the server's — and the server's words, verbatim, are the half
    // of §14.2 that matters.
    case 'ask-turn-failed':
      final failField = find.descendant(
          of: find.byKey(const ValueKey('ask-field')),
          matching: find.byType(TextField));
      await tester.enterText(failField, 'Which of these recipes can use steak?');
      await settle();
      // The shim runs with fakes and answers, so the refusal is stood in, as
      // web's frame refuses it at the route. The next hold gets the real wire.
      ApiService.instance.httpClientAdapter = _RefuseAskTurn();
      await tester.tap(find.byKey(const ValueKey('ask-send')));
      for (var i = 0; i < 200; i++) {
        await tester.pump(const Duration(milliseconds: 200));
        if (find.text('Try again').evaluate().isNotEmpty) break;
      }
      ApiService.instance.resetTestSeams();
      await settle();
      // Say which branch this run took, the way the device run does: a frame
      // that is not the state its filename claims is false evidence, and the
      // notifier is the only thing that can say which state it is.
      final chat = Provider.of<ChatNotifier>(
        tester.element(find.byType(KitAskComposer)),
        listen: false,
      );
      debugPrint('HOLD ask-turn-failed: sent=${chat.sentQuestion} '
          'err=${chat.sentError} msgs=${chat.messages.length} '
          'thread=${chat.activeId}');
      expect(find.text('Try again'), findsOneWidget,
          reason: 'the turn was not refused — this frame would be an answer, '
              'under a filename claiming otherwise');
      expect(find.text('Which of these recipes can use steak?'), findsOneWidget,
          reason: 'the question left the screen — the frame would show the '
              'defect ADR-097 closed rather than the state it requires');
      // A refused turn hands the focus back to the composer, and on a device
      // that raises the KEYBOARD: half the screen, and the transcript — the
      // question, the server's sentence, Try again — squeezed out of the
      // frame. Every assertion above passed while the photograph showed an
      // empty scoped screen (F-78 (6), 2026-10-05 and 2026-10-09). The
      // reference's frame has no keyboard, so neither does this one.
      FocusManager.instance.primaryFocus?.unfocus();
      await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
      await settle();
      return;
    // reader.md §Panels — the manuscript is a BODY SWAP under the reader's one
    // header, not a route, so no URL reaches it and the frame has to select the
    // tab first. Without this the `reader-manuscript` pair would be two frames
    // of the summary panel under a filename claiming otherwise, which is worse
    // than no pair: a frame is evidence, and a mislabelled one is false
    // evidence nobody re-checks.
    case 'manuscript':
      // Direction D: a Contents jump from the running head (kit §29/§30), as
      // web's `readerJump` is; it lands the section 24 under the top.
      await _readerJump(tester, 'Manuscript');
      await settle();
      // byType, not the panel's copy. The first version asserted
      // `textContaining('Manuscript · the extracted text')` and failed on a
      // screen that was rendering perfectly: `Eyebrow` draws
      // `text.toUpperCase()`, so what is on screen is
      // `MANUSCRIPT · THE EXTRACTED TEXT`. A finder written from the source
      // string rather than from the renderer is a test that fails for its own
      // reasons — the same slip as looking for 'SpeedRead' where the label is
      // 'Speed read'. The type is what "the panel opened" actually means.
      expect(find.byType(ManuscriptPanel), findsOneWidget,
          reason: 'the manuscript panel did not open — this frame would be the '
              'summary');
      return;
    // reader.md §Re-process (5.27.0, ADR-183; F-130 folded into F-142): the
    // §18 panel, danger, over the reader, opened from the sheet's Also (the
    // running head on a phone). Photographed, never confirmed — a confirm
    // would queue the seed document for every later frame (web's own hold).
    case 'reprocess-confirm':
      await _tapAlso(tester, 'Re-process');
      expect(find.text('Re-process this source?'), findsOneWidget,
          reason: 'the confirmation did not open — this frame would be the '
              'sheet');
      return;
    // reader.md §Reading state, Mark as read (5.27.0, ADR-184): its own
    // document (tool/seed_unread_doc.py, web's `web-shot-unread`) — the first
    // passage stored READ, the next two unread and long enough to sit at the
    // 10 s cap. The dwell clock is paused for the hold (set before the route
    // opened, below), so the frame cannot turn the subject read mid-shot. On
    // touch the control is shown on every unread passage.
    case 'mark-as-read':
      final mark = find.byKey(
          const ValueKey('ms-readmark-web-shot-unread-chunk-1'),
          skipOffstage: false);
      for (var i = 0; i < 60 && mark.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(mark, findsOneWidget,
          reason: 'run tool/seed_unread_doc.py first — Mark as read is not '
              'drawn on the unread passage');
      await Scrollable.ensureVisible(tester.element(mark),
          alignment: 0.6, duration: Duration.zero);
      await settle();
      expect(find.byKey(const ValueKey('ms-readmark-web-shot-unread-chunk-0'),
              skipOffstage: false),
          findsNothing,
          reason: 'the read passage offers Mark as read');
      return;
    // reader.md §Favorite a passage (5.110.0, ADR-303; F-223): Mark as
    // read's document, its second passage favorited through the REAL
    // endpoint — the press, then the answer — as web's `reader-favorite`
    // frame does, so the frame shows the ON state at the start of the foot
    // beside that passage's Mark as read. The passage above is read and not a
    // favorite; on touch its foot shows the offer. The document goes with
    // `tool/seed_unread_doc.py --remove`, and the favorite with it.
    case 'favorite':
      final fav = find.byKey(
          const ValueKey('ms-fav-web-shot-unread-chunk-1'),
          skipOffstage: false);
      for (var i = 0; i < 60 && fav.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(fav, findsOneWidget,
          reason: 'run tool/seed_unread_doc.py first — Favorite is not '
              'drawn on the passage');
      await Scrollable.ensureVisible(tester.element(fav),
          alignment: 0.5, duration: Duration.zero);
      await settle();
      await tester.tap(fav);
      final on = find.descendant(
          of: fav, matching: find.byIcon(Icons.star_rounded));
      for (var i = 0; i < 100 && on.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      // Asserted, not assumed: the star fills only on the endpoint's answer.
      expect(on, findsOneWidget,
          reason: 'fn_set_passage_favorite did not answer — is the shim on '
              'a revision that serves it?');
      return;
    // reader.md §Moving a passage boundary (F-132 folded into F-142): edit
    // mode, passage 2's grip held and carried up to the top of passage 1's
    // picture, so the frame shows the drop line and the dragging states — as
    // web's `reader-edit-drag`. The gesture stays DOWN through both themes;
    // [leaveState] cancels it, so nothing is re-cut and no unsaved edit is
    // left behind.
    case 'edit-drag':
      await _readerJump(tester, 'Manuscript');
      await settle();
      await tester.tap(find.text('Edit text'));
      await settle();
      final grip = find.byKey(const ValueKey('ms-grip-2'), skipOffstage: false);
      expect(grip, findsOneWidget, reason: 'no grip on passage 2');
      final picture = find
          .descendant(
              of: find.byType(ManuscriptPanel),
              matching: find.byType(Image, skipOffstage: false))
          .first;
      await Scrollable.ensureVisible(tester.element(picture),
          alignment: 0.3, duration: Duration.zero);
      await settle();
      final from = tester.getCenter(grip);
      final to = Offset(from.dx, tester.getTopLeft(picture).dy + 6);
      // As DEVICE events: the live test binding paints a red crosshair over
      // every held TEST pointer, which would sit in both frames (2026-10-30).
      final binding = tester.binding as LiveTestWidgetsFlutterBinding;
      binding.shouldPropagateDevicePointerEvents = true;
      final viewId = tester.view.viewId;
      void send(PointerEvent e) => binding.handlePointerEventForSource(e,
          source: TestBindingEventSource.device);
      send(PointerDownEvent(
          pointer: _dragPointer, position: from, viewId: viewId));
      _heldDrag = (binding, viewId, to);
      var at = from;
      for (var i = 1; i <= 8; i++) {
        final next = Offset.lerp(from, to, i / 8)!;
        send(PointerMoveEvent(
            pointer: _dragPointer,
            position: next,
            delta: next - at,
            viewId: viewId));
        at = next;
        await tester.pump(const Duration(milliseconds: 60));
      }
      await settle();
      expect(find.byKey(const ValueKey('ms-dropline')), findsOneWidget,
          reason: 'no drop line — the drag did not take');
      return;
    // Three sections the reference now frames (F-43): a rail jump each, as
    // `manuscript` is. `listen` draws the PLAYER only once
    // tool/seed_listen_audio.py has put a recording on the document — run it
    // before the shot and with `--remove` after, as the reference's own shot
    // does; without it this frame is the "No narration yet." empty state.
    case 'speed-read':
    case 'listen':
    case 'history':
      final label = {
        'speed-read': 'Speed read',
        'listen': 'Listen',
        'history': 'History',
      }[holdState]!;
      // A Contents jump (direction D): the section mounts on the way.
      await _readerJump(tester, label);
      await settle();
      final panel = {
        'speed-read': SpeedReadPanel,
        'listen': ListenPanel,
        'history': HistoryPanel,
      }[holdState]!;
      expect(find.byType(panel), findsOneWidget,
          reason: 'the $label section did not mount');
      return;
    // The OAuth return (5.46.0, ADR-201; F-151; 5.52.0, ADR-203; F-156), the
    // reference's theme-shots `oauth-*` states, reached as a reader reaches
    // them: an error return is held as the app's session would hand it back;
    // a claim is PARKED in the emulator in the callback's own shape and its
    // return held, so the claim, the shim's faked exchange and the listing
    // all run for real. Drive is in the seed (its claim answers
    // `reconnected`); Notion is not (its fake workspace lists nothing). Route:
    // /sources — the held return opens /connect/{provider} over it, as the
    // app's own return does. `oauth-granted-notion-ticked` stands in for
    // Notion's listing (the provider is the external edge; the shim's Notion
    // lists nothing) with the reference frame's three rows.
    case 'oauth-denied':
    case 'oauth-expired':
    case 'oauth-failed':
      CloudReturn.hold(CloudReturn('error',
          provider: const {'oauth-denied': 'google_drive', 'oauth-expired': 'onedrive',
              'oauth-failed': 'dropbox'}[holdState],
          reason: const {'oauth-denied': 'access_denied', 'oauth-expired': 'invalid_state',
              'oauth-failed': 'server_error'}[holdState]));
      await settle();
      expect(find.text(const {'oauth-denied': 'Nothing Was Shared',
          'oauth-expired': 'The Link Expired', 'oauth-failed': 'Not Connected'}[holdState]!),
          findsOneWidget, reason: 'the $holdState notice did not draw');
      return;
    case 'oauth-already':
    case 'oauth-granted':
    case 'oauth-granted-picked':
    case 'oauth-empty':
    case 'oauth-granted-notion-ticked':
    // F-203 (ADR-275, INV-44) — the reference's `oauth-picked-refused` and
    // `oauth-picked-empty`: a Google Drive picker consent whose claim queued
    // nothing. The claim runs against the parked row as above; its ANSWER is
    // web's SHOT_OAUTH_NEW with the picked counts (the picker is Google's
    // window, the external edge), so the page draws Not Brought In with the
    // server's sentence, or Nothing Picked.
    case 'oauth-picked-refused':
    case 'oauth-picked-empty':
      final ticked = holdState == 'oauth-granted-notion-ticked';
      final notion = holdState == 'oauth-empty' || ticked;
      final pickedAnswer = const {
        'oauth-picked-refused': {
          'cloud_connect': 'success', 'provider': 'google_drive',
          'connection': 'reconnected', 'picked_files': 2, 'queued_files': 0,
          'import_error': 'Your library holds 100 of the Free plan\u2019s 100 '
              'sources, so 2 more will not fit. Remove some to add others, or '
              'ask about upgrading.',
        },
        'oauth-picked-empty': {
          'cloud_connect': 'success', 'provider': 'google_drive',
          'connection': 'new', 'picked_files': 0, 'queued_files': 0,
          'import_error': null,
        },
      }[holdState];
      final provider = notion ? 'notion' : 'google_drive';
      if (ticked) ApiService.instance.httpClientAdapter = _NotionOffer();
      if (pickedAnswer != null) {
        ApiService.instance.httpClientAdapter = _PickedClaim(pickedAnswer);
      }
      final token = 'hold-$holdState-${DateTime.now().microsecondsSinceEpoch}';
      final rest = Dio(BaseOptions(
        baseUrl: 'http://${ApiService.emulatorHost}:${ApiService.firestorePort}'
            '/v1/projects/${DefaultFirebaseOptions.currentPlatform.projectId}'
            '/databases/(default)/documents',
        headers: {'Authorization': 'Bearer owner'},
        validateStatus: (_) => true,
      ));
      final uid = FirebaseAuth.instance.currentUser!.uid;
      if (notion) await rest.delete('/users/$uid/integrations/notion');
      final now = DateTime.now().toUtc();
      await rest.post('/oauth_claims',
          queryParameters: {'documentId': sha256.convert(utf8.encode(token)).toString()},
          data: {
            'fields': {
              'uid': {'stringValue': uid},
              'provider': {'stringValue': provider},
              'purpose': {'stringValue': 'connect'},
              'write': {'booleanValue': false},
              'code': {'stringValue': 'hold-code'},
              'created_at': {'timestampValue': now.toIso8601String()},
              'expires_at': {
                'timestampValue': now.add(const Duration(minutes: 10)).toIso8601String()
              },
            },
          });
      CloudReturn.hold(CloudReturn('claim', claim: token, provider: provider));
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      if (ticked) {
        expect(find.text('Notion, Connected'), findsOneWidget,
            reason: 'the Notion claim did not open the manifest');
        expect(find.text('Bring in 3 items'), findsOneWidget,
            reason: 'Notion\'s offer did not arrive ticked');
        return;
      }
      if (notion) {
        expect(find.text('Nothing to Bring In'), findsOneWidget,
            reason: 'the empty listing did not draw');
        return;
      }
      if (pickedAnswer != null) {
        final title = holdState == 'oauth-picked-refused'
            ? 'Not Brought In'
            : 'Nothing Picked';
        expect(find.text(title), findsOneWidget,
            reason: 'the picker consent did not answer $title');
        return;
      }
      expect(find.text('Already Connected'), findsOneWidget,
          reason: 'the Drive claim did not answer reconnected');
      if (holdState == 'oauth-already') return;
      await tester.tap(find.text('Choose what comes across'));
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(find.text('Google Drive, Connected'), findsOneWidget,
          reason: 'the manifest did not open');
      if (holdState == 'oauth-granted-picked') {
        // No File under since 5.52.0 (ADR-203): the pick is the frame.
        await tester.tap(find.bySemanticsLabel('Bring in Docs').first);
        await settle();
      }
      return;
    // A source's History (5.44.0, ADR-199; F-147), the reference's
    // `reader-history-activity` / `-refused` / `-empty`. The rows are
    // tool/seed_history.py's (web theme-shots writes the same ones):
    // `history-activity` after a plain run, `history-refused` after
    // `--deny-reads` (a real permission-denied from the read_events query,
    // the Activity half still answering), `history-empty` after
    // `--deny-creates` (no rows, and opening the source logs no read).
    case 'history-activity':
    case 'history-refused':
    case 'history-empty':
      await _readerJump(tester, 'History');
      await settle();
      expect(find.byType(HistoryPanel), findsOneWidget,
          reason: 'the History section did not mount');
      if (holdState == 'history-activity') {
        final option = find.descendant(
            of: find.byType(KitSlideSwitch<String>), matching: find.text('Activity'));
        expect(option, findsOneWidget, reason: 'no Activity filter — no rows?');
        await tester.tap(option);
        await settle();
      } else if (holdState == 'history-refused') {
        expect(find.byType(KitFailureBlock), findsOneWidget,
            reason: 'the read_events refusal drew no §14.1 block');
      } else {
        expect(find.text('No history yet.'), findsOneWidget,
            reason: 'the empty state did not draw — a leftover row?');
      }
      return;
    // §6.1 Waiting (4.107.0, ADR-140) — the reference's `summary-wait`: a
    // real 429 carrying `retry_after_s`, from Regenerate summary. The refusal
    // is the SERVER's: stamp the seed document's `last_summary_regen_at`
    // ahead of its clock first (the wait is capped at the 60s window, so it
    // holds for the whole batch), as web theme-shots stamps it; this hold only
    // presses, and waits for the countdown on the control.
    case 'summary-wait':
      // Offstage on open: on a phone the chapter opening fills the screen,
      // and a default finder skips what is not painted, so the first shot of
      // this hold found no control at all (2026-10-07). Find it mounted,
      // bring it on, then press the on-screen one. Summary is a plain sliver,
      // not the pinned rail, so this reveal lands where it says.
      final mounted =
          find.textContaining('Regenerate summary', skipOffstage: false);
      expect(mounted, findsOneWidget, reason: 'no Regenerate summary control');
      await Scrollable.ensureVisible(tester.element(mounted),
          alignment: 0.45, duration: Duration.zero);
      await settle();
      final regen = find.textContaining('Regenerate summary');
      expect(regen, findsOneWidget,
          reason: 'Regenerate summary was not brought on screen');
      await tester.tap(regen);
      final waiting = find.textContaining('Regenerate summary · ');
      for (var i = 0; i < 75 && waiting.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(waiting, findsOneWidget,
          reason: 'the control is not waiting — was last_summary_regen_at '
              'stamped ahead? This frame would be the idle panel');
      return;
    // §6.1 Waiting (4.107.0, ADR-140) — web's four held cooldowns
    // (theme-shots `letter-send-wait`, `study-wait`, `retry-wait`,
    // `sync-wait`, 7ef365c). `tool/seed_wait_states.py` stamps each endpoint's
    // own cooldown field first; the hold presses the control, and the frame is
    // of something only if the SERVER refused it — the held label counting
    // down (` · m:ss`) is that refusal's own number.
    case 'letter-send-wait':
    case 'study-wait':
    case 'retry-wait':
    case 'sync-wait':
      final label = switch (holdState) {
        'letter-send-wait' => 'Send now',
        'study-wait' => 'Study now',
        'retry-wait' => 'Retry',
        _ => 'Sync now',
      };
      final Finder control;
      if (holdState == 'retry-wait') {
        // The seed's failed DOCX (seed-doc-error, "corrupt.docx") — the
        // document the seed stamps — and its own row's Retry: another failed
        // row's Retry is ACCEPTED (2026-10-14, the first run pressed the
        // overlay's scan and retried it).
        // D's Being catalogued draws the row as KitLibProcRow; the card is
        // the pre-D host's (F-207: the hold found no row on D's page).
        final row = find.ancestor(
            of: find.text('corrupt.docx', skipOffstage: false),
            matching: find.byWidgetPredicate(
                (w) => w is KitProcCard || w is KitLibProcRow,
                skipOffstage: false));
        for (var i = 0; i < 60 && row.evaluate().isEmpty; i++) {
          await tester.pump(const Duration(milliseconds: 200));
        }
        expect(row, findsOneWidget, reason: 'no row for seed-doc-error');
        control = find.descendant(
            of: row, matching: find.text(label, skipOffstage: false));
      } else {
        control = find.text(label, skipOffstage: false);
        for (var i = 0; i < 60 && control.evaluate().isEmpty; i++) {
          await tester.pump(const Duration(milliseconds: 200));
        }
      }
      expect(control, findsWidgets, reason: 'no $label control');
      await Scrollable.ensureVisible(tester.element(control.first),
          alignment: 0.45, duration: Duration.zero);
      await settle();
      await tester.tap(control.first);
      final counting =
          find.textContaining(RegExp('^$label · \\d+:\\d\\d\$'));
      // On a phone Send now is the tab bar's action, whose short label
      // carries no clock (the wait is in its accessible name): there the
      // refusal shows as the server's sentence under the masthead, as web's
      // phone frame does (F-207).
      final said = holdState == 'letter-send-wait'
          ? find.textContaining('before sending another')
          : null;
      Finder? waiting;
      for (var i = 0; i < 75 && waiting == null; i++) {
        await tester.pump(const Duration(milliseconds: 200));
        if (counting.evaluate().isNotEmpty) {
          waiting = counting;
        } else if (said != null && said.evaluate().isNotEmpty) {
          waiting = said;
        }
      }
      expect(waiting, isNotNull,
          reason: '$label is not waiting — run tool/seed_wait_states.py '
              'first; this frame would be the control at rest');
      await Scrollable.ensureVisible(tester.element(waiting!.first),
          alignment: 0.45, duration: Duration.zero);
      await settle();
      return;
    // reader.md §Recipe body — the §5.4 body swap. Same route, same header,
    // same Manuscript panel: only the BODY differs, which is the whole claim
    // the pattern makes, so the frame has to be the manuscript of a distilled
    // document rather than a screen of its own.
    case 'recipe':
      await _readerJump(tester, 'Manuscript');
      await settle();
      expect(find.byType(KitRecipeBody), findsOneWidget,
          reason: 'no recipe body — run tool/seed_recipe_and_sources.py first; '
              'this frame would be ordinary passage prose');
      // A whole recipe is several times a phone viewport, and the body begins
      // BELOW the reader's header and panel strip — so the frame at rest is a
      // picture of the header with the pattern out of shot. Aligned to the top
      // rather than merely "visible": `ensureVisible` stops as soon as an inch
      // of it has entered the screen, which is the same frame again.
      await Scrollable.ensureVisible(
          tester.element(find.byType(KitRecipeBody)),
          alignment: 0.0, duration: Duration.zero);
      await settle();
      return;
    // component-kit §15.1 / §15.2 — the §15 overlay SHEET opened from a
    // processing row on Sources, as the reference frames both (theme-shots
    // `source-file`, `source-set`): a failed DOCX whose bytes are stored, and
    // a pending image set with two of three pages landed. These holds framed
    // the reader's Original section until F-82 — another surface under the
    // same name, so the pairs compared nothing. Run
    // tool/seed_overlay_sources.py first, and with `--remove` after.
    // F-152 — web theme-shots `quickadd-image-set`: three screenshots picked
    // on quick add together, the one-source question open. Opened from the
    // tab bar's centre on Home (web: the tab bar's on a phone). Nothing is
    // sent until it is answered, so the frame writes nothing.
    // F-172 — web theme-shots `quickadd-shelves`: kit §20.3 in quick add with a
    // shelf chosen, and §20.1's picker open over the sheet. Nothing is sent.
    case 'quickadd-shelves':
      await settle();
      await tester.tap(find.byKey(const ValueKey('d-tab-action')));
      for (var i = 0; i < 30 && find.byType(QuickAdd).evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(find.byType(QuickAdd), findsOneWidget,
          reason: "the tab bar's Add did not open quick add");
      await settle();
      final plus = find.bySemanticsLabel('Add a shelf');
      await tester.tap(plus);
      await settle();
      await tester.tap(find.byKey(const ValueKey('shelf-pick-row-0')));
      await settle();
      await tester.tap(plus);
      await settle();
      return;
    // F-217 — web theme-shots `quickadd-priority`: kit §20.4 in quick add under
    // §20.3, High lit and the pin ticked. A draft: nothing is sent.
    case 'quickadd-priority':
      await settle();
      await tester.tap(find.byKey(const ValueKey('d-tab-action')));
      for (var i = 0; i < 30 && find.byType(QuickAdd).evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(find.byType(QuickAdd), findsOneWidget,
          reason: "the tab bar's Add did not open quick add");
      await settle();
      await tester.tap(find.text('High'));
      await settle();
      final pin = find.text(KitAddPriority.pinTitle);
      await tester.ensureVisible(pin);
      await settle();
      await tester.tap(pin);
      await settle();
      return;
    case 'quickadd-image-set':
      await settle();
      await tester.tap(find.byKey(const ValueKey('d-tab-action')));
      for (var i = 0; i < 30 && find.byType(QuickAdd).evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(find.byType(QuickAdd), findsOneWidget,
          reason: "the tab bar's Add did not open quick add");
      await settle();
      final real = FakePicker.install(FakePicker.screenshots(3));
      try {
        await tester.tap(find.text('Drop files, or tap to add one'));
        final ask = find.text('Add these 3 images as one source?');
        for (var i = 0; i < 30 && ask.evaluate().isEmpty; i++) {
          await tester.pump(const Duration(milliseconds: 200));
        }
        expect(ask, findsOneWidget, reason: 'the one-source question is not open');
      } finally {
        FilePicker.platform = real;
      }
      await settle();
      return;
    case 'source-file':
    case 'source-set':
      await settle();
      final title = holdState == 'source-file'
          ? 'minutes-2026-08.docx'
          : 'Kitchen notebook, three pages';
      // Direction D's row (`KitLibProcRow`), lower in the Library than the
      // first screen, in a list that builds only what it shows: scroll for it.
      final row = find.ancestor(
          of: find.text(title), matching: find.byType(KitLibProcRow));
      for (var i = 0; i < 20 && row.evaluate().isEmpty; i++) {
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -300));
        await settle();
      }
      expect(row, findsOneWidget,
          reason: 'run tool/seed_overlay_sources.py first — no processing '
              'row for "$title"');
      // A set's control is "View images", a file's "View file"
      // (source_sheet.dart, the reference's `.proc-view` labels).
      final view = find.descendant(
          of: row,
          matching: find.text(
              holdState == 'source-file' ? 'View file' : 'View images'));
      await tester.ensureVisible(view);
      await settle();
      await tester.tap(view);
      final want = holdState == 'source-file'
          ? find.byType(KitSourceFileView)
          : find.byType(KitSourceSetGallery);
      for (var i = 0; i < 60 && want.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(want, findsOneWidget,
          reason: 'the §15 sheet did not open on its viewer');
      await settle();
      return;
    // component-kit §15.2 rule 5 (5.112.0, ADR-305; F-230) — theme-shots
    // `source-stitched` and `source-stitched-joined`: a stitched scroll
    // mid-indexing, its row's View images opening the §15 sheet on the six
    // screenshots as uploaded, and under the grid "Joined from 6 screenshots
    // of one scroll." with View joined picture. `-joined` presses it: the
    // picture in place at the stage's width, the stage scrolling (§15.1 rule
    // 4). Run `tool/seed_overlay_sources.py --stitched` first, and with
    // `--remove` after.
    case 'source-stitched':
    case 'source-stitched-joined':
      await settle();
      final row = find.ancestor(
          of: find.text('A long thread, six screenshots'),
          matching: find.byType(KitLibProcRow));
      for (var i = 0; i < 20 && row.evaluate().isEmpty; i++) {
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -300));
        await settle();
      }
      expect(row, findsOneWidget,
          reason: 'run tool/seed_overlay_sources.py --stitched first');
      final view = find.descendant(of: row, matching: find.text('View images'));
      expect(view, findsOneWidget,
          reason: 'a stitched scroll is set-shaped: its row offers View images');
      await tester.ensureVisible(view);
      await settle();
      await tester.tap(view);
      final caption = find.text('Joined from 6 screenshots of one scroll.');
      for (var i = 0; i < 60 && caption.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(find.byType(KitSourceSetGallery), findsOneWidget,
          reason: 'the §15 sheet did not open on the screenshots');
      expect(caption, findsOneWidget,
          reason: 'no joined part under the grid');
      expect(find.text('6 pages'), findsOneWidget,
          reason: 'every frame should have landed — reseed with --stitched');
      // The frames' bytes: a bounded pump, never pumpAndSettle.
      for (var i = 0; i < 15; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      if (holdState == 'source-stitched-joined') {
        final press = find.text('View joined picture');
        await tester.ensureVisible(press);
        await settle();
        await tester.tap(press);
        // The press scrolls the joined bar to the top of the sheet's body
        // and the picture decodes: the frame is what the reader sees after.
        for (var i = 0; i < 25; i++) {
          await tester.pump(const Duration(milliseconds: 200));
        }
        expect(find.text('Hide joined picture'), findsOneWidget,
            reason: 'the press did not reveal the joined picture');
        final stage = find.descendant(
            of: find.byType(KitSourceSetGallery),
            matching: find.byType(SingleChildScrollView));
        expect(stage, findsOneWidget,
            reason: 'the joined picture must sit in a stage that scrolls');
        // Only a real gesture proves a pane scrolls (umbrella trap): an
        // offset set by hand moves even a pane whose physics refuse a drag,
        // so it is DRAGGED, read, and put back to the top for the frame.
        final scrollable = find
            .descendant(of: stage, matching: find.byType(Scrollable))
            .first;
        final pos = tester.state<ScrollableState>(scrollable).position;
        await tester.drag(stage, const Offset(0, -300));
        await settle();
        expect(pos.pixels, greaterThan(0),
            reason: 'the tall stage did not scroll under a real drag');
        pos.jumpTo(0);
        await settle();
      }
      return;
    // search.md — a route alone renders the idle suggestions, so the query is
    // typed. The reference's own shot types `budget` and waits: the seed's
    // chunks are the corpus and it hits the PDF. The frame has to be of
    // RESULTS, since every part this pair is compared on — the standfirst's
    // count, the ruled register, the score meter — exists only once
    // something has been searched for (direction D, F-143).
    case 'query':
      // Wait for the route to land before typing: entered too early, the text
      // went into nothing and no search was ever sent (seen 2026-09-25).
      await settle();
      final field = find.byType(EditableText).first;
      await tester.enterText(field, 'budget');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      for (var i = 0; i < 100; i++) {
        await tester.pump(const Duration(milliseconds: 200));
        if (find.byType(SearchResultD).evaluate().isNotEmpty) break;
      }
      await settle();
      expect(find.byType(SearchResultD), findsWidgets,
          reason: 'no results came back — this frame would be the idle offer, '
              'and every part the pair compares is drawn only under results');
      return;
    // settings.md §Plan row (4.79.0, ADR-113) — the Account section, which is
    // the bottom of Settings and is never in the screen's own top frame. The
    // reference shoots the same state for the same reason, clipped to the
    // section (`theme-shots.mjs` `settings-plan`), so the pair compares the
    // row rather than two pictures of a header.
    //
    // The assertion is what makes this a frame OF something: `fn_plan_status`
    // has to have ANSWERED. Without it the row draws the title `Plan` and no
    // figures (ADR-109) — correct behaviour, and a photograph of the loading
    // state under the name of the row.
    // settings.md 4.108.0 — Reset to default is destructive and confirms
    // first: web's `summary-reset-confirm`, the §18 panel over a stored custom
    // style. The style is WRITTEN (through fn_summary_settings, the way the
    // reader would save it), the reset is pressed, and the panel is held; it
    // is cancelled and the style removed in [leaveState].
    case 'summary-reset-confirm':
      await Api.instance.updateSummarySettings(
          'Summarize as a field note: what the source claims, in two plain '
          'sentences.');
      final reset = find.text('Reset to default', skipOffstage: false);
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 200));
        if (reset.evaluate().isNotEmpty) break;
      }
      expect(reset, findsWidgets,
          reason: 'no Reset to default — the stored style did not reach '
              'Settings, so this frame would be the default style');
      await tester.ensureVisible(reset.first);
      await settle();
      await tester.tap(reset.first);
      await settle();
      expect(find.byType(KitConfirm), findsOneWidget,
          reason: 'Reset to default sent nothing and opened no §18 panel');
      return;
    case 'settings-plan':
      await settle();
      expect(find.textContaining(RegExp(r'\d+ of \d+ sources')), findsOneWidget,
          reason: 'the Plan row has no measured figures — fn_plan_status did '
              'not answer, so this frame would be the unread state under the '
              "row's name");
      await Scrollable.ensureVisible(
          tester.element(find.textContaining(RegExp(r'\d+ of \d+ sources'))),
          alignment: 0.5, duration: Duration.zero);
      await settle();
      return;
    // sources.md §Document processing — the tray's affordances. The frame is
    // the processing section: the seed carries a failed docx (`file` — View
    // file), a queued article (`link` — Open the link) and an uploading image,
    // so every §6.4.2 branch the tray can draw is in one picture. Scrolled to
    // the section, because at rest it sits under the header and the drop zone.
    // A picture already in the library (5.50.0/5.51.0, ADR-202; F-155), web's
    // theme-shots `sources-copy-row`: `tool/seed_picture_copy.py` writes the
    // original and its copy word for word (run it with `--remove` after).
    // The frame opens on Being catalogued with the copy on top, its line
    // read from the original's own record — so the hold waits for that line.
    // F-220 (5.105.0, ADR-297) — web theme-shots `quick-notes`: two notes
    // written on Baking's page through its composer (kit §46) — each a note
    // capture (5.114.0, F-239), filed by the shim's in-process
    // fn_file_capture — then Read the notes opens the shelf's
    // Notes volume, whose entries (kit §47) are the frame. leaveState deletes
    // them through fn_delete_note.
    case 'quick-notes':
      const written = [
        'Rest the dough overnight before shaping; the crumb opens up.',
        'Try the rye starter with a longer proof. The last loaf was dense.',
      ];
      final field = find.descendant(
          of: find.byType(KitNoteComposer, skipOffstage: false),
          matching: find.byType(TextField, skipOffstage: false));
      for (var i = 0; i < 100 && field.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(field, findsOneWidget, reason: 'no note composer on the shelf');
      for (final text in written) {
        await tester.ensureVisible(field);
        await tester.enterText(field, text);
        await tester.pump();
        // Save itself brought into view: the field is three lines tall while
        // empty (F-226), so once the field was in view Save sat under the
        // keyboard and the tap missed — no request, and the field kept its
        // words.
        final save = find.descendant(
            of: find.byType(KitNoteComposer), matching: find.text('Save note'));
        await Scrollable.ensureVisible(tester.element(save),
            alignment: 0.3, duration: Duration.zero);
        for (var i = 0; i < 4; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        await tester.tap(save);
        final ctl = tester.widget<TextField>(field).controller!;
        for (var i = 0; i < 150 && ctl.text.isNotEmpty; i++) {
          await tester.pump(const Duration(milliseconds: 200));
        }
        expect(ctl.text, isEmpty,
            reason: 'a saved note clears the field; a refused one keeps it');
      }
      final read = find.text('Read the notes', skipOffstage: false);
      for (var i = 0; i < 150 && read.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(read, findsOneWidget,
          reason: 'the volume never reached the documents read');
      await tester.ensureVisible(read);
      await tester.pump();
      await tester.tap(read);
      final entries = find.byType(KitNoteEntry, skipOffstage: false);
      for (var i = 0;
          i < 150 && entries.evaluate().length != written.length;
          i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(entries, findsNWidgets(written.length));
      await settle();
      return;
    case 'sources-copy-row':
      final since = find.textContaining('In your library since');
      for (var i = 0; i < 100 && since.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(since, findsOneWidget,
          reason: "the copy row never read its original — run "
              "tool/seed_picture_copy.py first, or the frame is the tray "
              "without the row it is a frame OF");
      final copyHead = find.textContaining(
          RegExp(r'^Being (catalogued|processed)', caseSensitive: false));
      await Scrollable.ensureVisible(
          tester.element(copyHead.evaluate().isEmpty ? since : copyHead.first),
          alignment: copyHead.evaluate().isEmpty ? 0.3 : 0.0,
          duration: Duration.zero);
      await settle();
      return;
    case 'proc-affordances':
      await settle();
      expect(find.text('View file'), findsWidgets,
          reason: 'no source affordance — this frame would be the tray without '
              'the thing it is a frame OF');
      // The web frame opens on the section head; so does this one, now the
      // rows are cards tall enough that the first control sits well below it.
      final procHead = find.textContaining(
          RegExp(r'^Being processed', caseSensitive: false));
      await Scrollable.ensureVisible(
          tester.element(procHead.evaluate().isEmpty
              ? find.text('View file').first
              : procHead.first),
          alignment: procHead.evaluate().isEmpty ? 0.3 : 0.0,
          duration: Duration.zero);
      await settle();
      return;
    // sources.md §Document processing / component-kit §15 — the sheet a
    // processing row opens, holding §15.1. Opened from the FAILED row, which
    // is the case the affordance exists for: `error_message` is a claim about
    // a source, and this is the only surface that shows the source.
    case 'source-file-stage':
      await settle();
      // The FAILED row that has bytes — `tool/seed_recipe_and_sources.py`
      // writes it. Not the first View file on the screen: that one belongs to
      // the uploading docx, whose sheet is correctly the "hasn't finished
      // uploading yet" state and NOT the §15.1 stage this frame is of.
      final failed = find.ancestor(
        of: find.text('scan-2026-07-02.png'),
        // A processing card since 4.98.0 (F-69), no longer a §4.1 row.
        matching: find.byType(KitProcCard),
      );
      expect(failed, findsOneWidget,
          reason: 'run tool/seed_recipe_and_sources.py first — without a '
              'failed document that HAS its bytes there is no stage to shoot');
      final view = find.descendant(of: failed, matching: find.text('View file'));
      // The control sits in the card's attention strip, which is under the
      // fold at rest — a tap at its unscrolled
      // position lands on nothing, warns, and leaves the frame showing the
      // tray under the name of the sheet.
      await tester.ensureVisible(view);
      await settle();
      await tester.tap(view);
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 200));
        if (find.byType(KitSourceFileView).evaluate().isNotEmpty ||
            find.byType(KitFailureBlock).evaluate().isNotEmpty ||
            find.byType(KitProcNote).evaluate().isNotEmpty) {
          break;
        }
      }
      await settle();
      expect(find.byType(KitOverlaySheet), findsOneWidget,
          reason: 'the §15 sheet did not open — this frame would be the tray');
      return;
    // library.md §Shelf color — the twenty swatches live in *Edit shelf* here
    // (§Editing a shelf, 2026-12-22; Shelf settings wider), which no route
    // reaches. A shelf whose stored colour is a legacy hex (Stories,
    // the seed's auto-created shelf) draws one more, read-only swatch (ruled
    // 2026-10-08); a shelf holding one of the twenty draws twenty.
    case 'color-picker':
      await _openShelfEdit(tester);
      expect(find.byType(KitSwatch), findsAtLeastNWidgets(20),
          reason: 'the picker did not open — this frame would be the shelf');
      return;
    // library.md §Editing a shelf (2026-12-22): *Edit shelf*, at its top.
    case 'shelf-edit':
      await _openShelfEdit(tester);
      return;
    // A shelf scrolled past its masthead: the bar's second row under its
    // controls, no title over it, because the line names the page (§30.1).
    case 'shelf-scrolled':
      final shelfMast = find.byType(KitMasthead);
      for (var i = 0; i < 60 && shelfMast.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      await settle();
      final shelfPos = Scrollable.of(tester.element(shelfMast.first)).position;
      shelfPos.jumpTo(700.0.clamp(0.0, shelfPos.maxScrollExtent));
      await settle();
      expect(find.byKey(const ValueKey('d-peek')), findsOneWidget,
          reason: 'the page is too short to scroll its title away');
      return;
    // sources.md §Folder contents (4.59.0, ADR-096) — the import picker with
    // one folder's disclosure open. Needs the shim under NL_DEV_FAKES=1, whose
    // Drive fake carries a small tree (dev_server.py).
    case 'folder-contents':
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 200));
        if (find.text('Browse files…').evaluate().isNotEmpty) break;
      }
      await tester.ensureVisible(find.text('Browse files…').first);
      await tester.tap(find.text('Browse files…').first);
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 200));
        if (find.text('What’s in here?').evaluate().isNotEmpty) break;
      }
      await tester.ensureVisible(find.text('What’s in here?').first);
      await tester.tap(find.text('What’s in here?').first);
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 200));
        if (find.textContaining(RegExp(r'^scanned \d')).evaluate().isNotEmpty) {
          break;
        }
      }
      expect(find.textContaining(RegExp(r'^scanned \d')), findsOneWidget,
          reason: 'the disclosure never reported — this frame would be the list');
      // Frame the ROW with its disclosure, not the disclosure alone: which
      // folder the counts belong to is half of what the frame shows.
      await Scrollable.ensureVisible(tester.element(find.text('Docs').first),
          alignment: 0.3);
      await settle();
      return;
    // library.md §A shelf's place in the letter (4.88.0, ADR-122) — in
    // direction D the first group of Shelf settings (kit §28), the panel the
    // header's gear drops.
    // A shelf's *Passages from other sources* (F-242, 5.115.0, ADR-310):
    // the frame opens on its head, as web's `shelf-elsewhere` crops to it.
    // The two seeded passages' `auto_tag_ids` are written before the run
    // (QUEUE F-242 notes) and put back after.
    case 'shelf-elsewhere':
      final head = find.text('Passages from other sources');
      for (var i = 0; i < 40 && head.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(head, findsOneWidget,
          reason: 'no Passages from other sources — the seed carries no '
              'auto_tag_ids, or the read was refused');
      await Scrollable.ensureVisible(tester.element(head.first),
          duration: Duration.zero);
      await settle();
      return;
    case 'shelf-letter':
    case 'shelf-letter-error':
      await _openShelfEdit(tester);
      await tester.ensureVisible(find.text('Feed today’s letter'));
      await settle();
      if (holdState == 'shelf-letter') return;
      // A REAL refusal, as the web frame's: `letter_mode` is a closed set, so
      // the request is rewritten to `loud` on its way out and the sentence in
      // the frame is fn_update_tag's own, from the emulator backend.
      ApiService.instance.httpClientAdapter = _RewriteLetterMode();
      await tester.tap(find
          .descendant(
              of: find.byType(KitOverlaySheet), matching: find.text('Lead'))
          .first);
      await settle();
      // Nothing is written until Save (library.md §Editing a shelf).
      await tester.tap(find.text('Save'));
      for (var i = 0; i < 50; i++) {
        await tester.pump(const Duration(milliseconds: 200));
        if (find.byType(KitFailureInline).evaluate().isNotEmpty) break;
      }
      ApiService.instance.resetTestSeams();
      expect(find.byType(KitFailureInline), findsOneWidget,
          reason: 'no refusal rendered — this frame would be the section');
      return;
    // onboarding.md §States/Replay — the wizard is a GATE, not a route: it
    // renders only for an unset `nl-onboarded` and a first documents snapshot
    // that arrives EMPTY, and the seed user has a library. Settings' replay
    // control is the other door into the same flow, and the one the web
    // reference's own shot uses, so the pair compares the same picture.
    //
    // It writes nothing — the flow saves on its last step only — so the hold
    // leaves the emulator exactly as it found it.
    case 'onboarding':
      // Settings' *Run setup again* row (the native list, 2026-12-21).
      await tester.ensureVisible(find.byKey(const ValueKey('set-row-setup')));
      await settle();
      await tester.tap(find.byKey(const ValueKey('set-row-setup')));
      await settle();
      expect(find.byType(OnboardingWizard), findsOneWidget,
          reason: 'the wizard did not open — this frame would be Settings');
      return;
    // component-kit §1.2 — the chrome rail. On a phone the rail IS the drawer,
    // so at rest it is off screen entirely: every frame this client captures
    // shows the app bar and nothing of the navigation. A pattern that cannot
    // be photographed is a pattern nobody looks at, which is how the drawer
    // stayed a second, divergent nav through eleven screen recompositions.
    case 'drawer':
      await tester.tap(find.byIcon(Icons.menu));
      await settle();
      expect(find.byType(KitChromeRail), findsOneWidget,
          reason: 'the drawer did not open — this frame would be the screen '
              'behind it');
      return;
    // letters.md §"See all" — the LIVE day behind a readings letter (ADR-029
    // §5, QUEUE F-33). Two states deep and reachable by no route: the letter
    // is opened from its archive row, and the day from the letter. The three
    // searches are real (fn_search_notes through the shim), which is what the
    // frame is of — a replay of the stored passages would be a picture of the
    // letter.
    // The reference's state (F-90 (3)): web theme-shots' readings letter —
    // Friday of week 18 — with the Psalm's search made to fail, so the frame
    // carries the partial notice, the `—` count and the §14.2 line. Run
    // tool/seed_frame_states.py first (and `--remove` after).
    case 'scripture-day':
      // By the ROW's own type: the same text is in the card above it, where
      // it is not a control, and a tap that lands on nothing is silent.
      final row = find.byWidgetPredicate((w) =>
          w is KitLetterRow && w.title.contains('Friday of week 18'));
      // The readings rows sit below the latest letters, past a phone's
      // fold, in a list that builds only what it shows: scroll for it.
      for (var i = 0; i < 20 && row.evaluate().isEmpty; i++) {
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -300));
        await settle();
      }
      expect(row, findsOneWidget,
          reason: 'run tool/seed_frame_states.py first — no readings letter '
              'for Friday of week 18 to open');
      await tester.ensureVisible(row);
      await settle();
      await tester.tap(row);
      await settle();
      final seeAll = find.textContaining('passages for this day');
      expect(seeAll, findsOneWidget,
          reason: 'the letter did not open — this frame would be the list');
      await tester.ensureVisible(seeAll);
      await settle();
      // A REAL refusal, as the reference's: the Psalm's search goes out with
      // `sourceTypes` as a string, which the backend refuses with its own
      // sentence and reference id.
      ApiService.instance.httpClientAdapter = _FailOneReading();
      await tester.tap(seeAll);
      // Three live searches, each a round trip through the shim.
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 200));
        if (find.byType(KitFailureInline).evaluate().isNotEmpty ||
            find.byType(KitFailureBlock).evaluate().isNotEmpty) {
          break;
        }
      }
      await settle();
      ApiService.instance.resetTestSeams();
      // D's back control caps its label, so the type says it, not the text.
      expect(
          find.byWidgetPredicate(
              (w) => w is KitDBackControl && w.label == 'Back to the letter'),
          findsOneWidget,
          reason: 'the day did not open — this frame would be the letter');
      expect(find.textContaining('One reading could not be searched',
              findRichText: true),
          findsOneWidget,
          reason: 'no partial notice — the failure was not armed');
      return;
    // component-kit §20.1 Shelf picker (4.104.0, ADR-137; QUEUE F-39) — the
    // reader's Shelves row with its picker open, and searched for "st" (a
    // prefix match ranked, its run in 600, the create row naming the query),
    // as the reference's `reader-shelves` / `shelf-picker-search` frames are.
    // reader.md §Source priority (F-99) — web's `reader-priority`: High
    // chosen through a REAL fn_update_document (the shim), so the lit segment
    // and the 0.80 beside it are the server's answer. [leaveState] presses
    // Default after both frames: the seed carries no stamp.
    // Direction D: Filing lives in Source details, the page's settings panel
    // (kit §28) — web's `readerDetails` opens it from the gear.
    case 'priority-high':
      await _openPageSettings(tester, 'Source details');
      await _pressPriority(tester, 'High');
      // The press brought the switch on inside the panel's own scroller; put
      // the panel back at its top, as web's frame is (Filing, then Priority).
      tester
          .state<ScrollableState>(find
              .descendant(
                  of: find.byKey(const ValueKey('d-panel')),
                  matching: find.byType(Scrollable))
              .first)
          .position
          .jumpTo(0);
      await settle();
      return;
    // F-196 — web theme-shots `shelves-read-refused`: §14.2 in a §20 host
    // (INV-24). The refusal is the DATABASE's: shots.sh refuses the tags read
    // in the emulator's rules for the hold (HOLD_DENY_READ=tags). Add's
    // Shelves row says the read was refused in its sentence's place, and its
    // Shelf control opens the picker over the same line, offering no shelf
    // and no create row. Nothing is sent.
    case 'shelves-read-refused':
      await settle();
      final shelves = find.byType(KitAddShelves);
      expect(shelves, findsOneWidget, reason: 'Add drew no Shelves row');
      final line = find.descendant(
          of: shelves,
          matching: find.textContaining('Your shelves could not be read'));
      for (var i = 0; i < 100 && line.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(line, findsOneWidget,
          reason: 'the tags read was answered — run this state with '
              'HOLD_DENY_READ=tags tool/shots.sh, which refuses it');
      await Scrollable.ensureVisible(tester.element(shelves), alignment: 0.4);
      await settle();
      await tester.tap(find.descendant(
          of: shelves, matching: find.bySemanticsLabel('Add a shelf')));
      await settle();
      expect(find.byKey(const ValueKey('shelf-pick-row-0')), findsNothing,
          reason: 'the picker over a refused read offered a shelf');
      expect(find.text('New shelf…'), findsNothing,
          reason: 'the picker over a refused read offered to create one');
      return;
    case 'service-drive-picked':
      final addFiles = find.text('Add files…');
      for (var i = 0; i < 60 && addFiles.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(addFiles, findsWidgets,
          reason: 'a picked Drive\'s page offers Add files… — is config/drive '
              'picked, and the shim answering access?');
      await settle();
      return;
    case 'shelf-picker':
    case 'shelf-picker-search':
      await _openPageSettings(tester, 'Source details');
      // Already on screen at the panel's top: an ensureVisible would align
      // it to the top edge and scroll Filing's label away (2026-10-30).
      final plus = find.text('Shelf');
      await tester.tap(plus);
      await settle();
      final search = find.byKey(const ValueKey('shelf-pick-search'));
      expect(search, findsOneWidget,
          reason: 'the picker did not open — this frame would be the row');
      if (holdState == 'shelf-picker-search') {
        await tester.enterText(search, 'st');
        await settle();
      }
      return;
    // `shelf-backfill-review` is RETIRED. Since 4.102.0 (F-72 f) Create with
    // backfill requests a background task and the review waits in For your
    // review — the sheet closes on create. Left reachable, this state
    // photographed the shelves index under the review's name (2026-10-05):
    // false evidence, so it fails. The reference frame is as old as the state
    // (web theme-shots still waits for `.bf-list`, which nothing draws now);
    // the review's pair is web's `review-backfill`, which needs a stored
    // shelf_backfill task to shoot.
    case 'shelf-backfill-review':
      fail('shelf-backfill-review is retired (4.102.0): the backfill review '
          'is a background task now — shoot review-backfill on /review');
    // library.md §Creating a shelf (4.83.0, ADR-117; QUEUE F-38) — the §15
    // sheet over the shell, as the reference's frames open it from the rail's
    // `+`. On a phone the rail is a drawer, so the sheet is opened through the
    // one function the `+` calls. Filled, never submitted: nothing is created.
    case 'shelf-create-sheet':
      final ctx = tester.element(find.byType(Scaffold).first);
      unawaited(showShelfSheet(
        ctx,
        canBackfill: true,
        land: (_) {},
        create: (title, {description, color, parentTagId}) => Api.instance
            .createTag(title, description: description, color: color),
      ));
      await settle();
      final fields = find.descendant(
          of: find.byType(KitOverlaySheet), matching: find.byType(TextField));
      await tester.enterText(fields.at(0), 'Pasta');
      await tester.enterText(
          fields.at(1), 'Fresh and dried pasta, shapes and sauces.');
      await settle();
      return;
    // letters.md §Composition *Archive* (4.98.0, ADR-131) — the letter rows,
    // below the fold on a phone. Look only: the web frame is the page top.
    case 'letters-archive':
      await settle();
      final sent = find.textContaining(RegExp(r'^Sent · ', caseSensitive: false));
      for (var i = 0; i < 40; i++) {
        if (sent.evaluate().isNotEmpty) break;
        await tester.pump(const Duration(milliseconds: 200));
      }
      await Scrollable.ensureVisible(tester.element(sent.first),
          alignment: 0.05);
      await settle();
      return;
    // letters.md §The letter-settings preview (F-53, ADR-131) — the stored
    // letter under the form, below the fold on a phone. Look only: the web's
    // `letter-settings` frame is the top of the page.
    case 'letter-preview':
      await settle();
      final copy = find.text('Copy');
      for (var i = 0; i < 40; i++) {
        if (copy.evaluate().isNotEmpty) break;
        await tester.pump(const Duration(milliseconds: 200));
      }
      final none = find.text('No letter has been built yet.');
      final target = none.evaluate().isNotEmpty ? none : copy;
      await Scrollable.ensureVisible(tester.element(target.first),
          alignment: 0.9);
      await settle();
      return;
    // letters.md §Your librarian (5.48.0, F-149) — the mission's field,
    // Composition's last, above Save settings; web's
    // `letter-settings-librarian` frame scrolls to the same group.
    // Home's study band (5.49.0, F-153): the newest session, under the
    // letter — written by tool/seed_study_band.py (web theme-shots'
    // `home-study-band` / `-started` session, word for word), scrolled to the
    // middle of the frame as web's frame is.
    case 'study-band':
      await settle();
      final band = find.byKey(const ValueKey('hm-due'));
      for (var i = 0; i < 40; i++) {
        if (band.evaluate().isNotEmpty) break;
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(band, findsOneWidget,
          reason: 'no study band — is tool/seed_study_band.py written?');
      await Scrollable.ensureVisible(tester.element(band), alignment: 0.5);
      await settle();
      return;
    // The source page's Also with *Study this* (5.49.0, F-154): the running
    // head opened on a phone, the row brought on — never tapped.
    case 'reader-study-this':
      await settle();
      final peek = find.byKey(const ValueKey('d-peek'));
      if (peek.evaluate().isNotEmpty) {
        await tester.tap(peek);
        await settle();
      }
      final row = find.descendant(
          of: find.byType(KitAlsoButton), matching: find.text('Study this'));
      expect(row, findsOneWidget, reason: 'no Study this in the Also');
      await Scrollable.ensureVisible(tester.element(row), alignment: 0.5);
      await settle();
      return;
    // ...and the new-program editor it opens, pre-filled. Nothing is written:
    // the hold never presses Create program.
    case 'study-this':
      await settle();
      await _tapAlso(tester, 'Study this');
      await settle();
      expect(find.text('A New Program'), findsOneWidget,
          reason: 'Study this did not open the editor');
      return;
    // The letter read aloud (5.100.0, F-215; letters.md §Listen). All three
    // need tool/seed_read_aloud.py (the switch on, and a narration a player
    // can load); web theme-shots' frames of the same names.
    case 'letters-listen':
      final listen = find.byKey(const ValueKey('d-letters-listen'));
      for (var i = 0; i < 60 && listen.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(listen, findsOneWidget,
          reason: 'no Listen on the card — run tool/seed_read_aloud.py');
      // Under the card's passages, below the fold at rest: web's frame is
      // the foot of the card with Listen in the middle of it.
      await Scrollable.ensureVisible(tester.element(listen), alignment: 0.5);
      await settle();
      return;
    // Reached by its route, /letters/latest?listen=1 (the widget's link): the
    // letter opens with its player started, then is paused at the top so the
    // frame holds a still clock, as web's does.
    case 'letter-read-listen':
      final eyebrow = find.text('THE LETTER, READ ALOUD');
      for (var i = 0; i < 100 && eyebrow.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(eyebrow, findsOneWidget,
          reason: 'the player never answered — run tool/seed_read_aloud.py');
      final pause = find.byTooltip('Pause');
      for (var i = 0; i < 25 && pause.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      if (pause.evaluate().isNotEmpty) await tester.tap(pause);
      // ...and back to 0:00 with its own Back 15s, as web's frame is.
      await tester.tap(find.byTooltip('Back 15s'));
      await settle();
      return;
    case 'letter-settings-read-aloud':
      await settle();
      final aloud = find.byKey(const ValueKey('lset-read-aloud'));
      for (var i = 0; i < 40 && aloud.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(aloud, findsOneWidget, reason: 'no Read aloud row');
      await Scrollable.ensureVisible(tester.element(aloud), alignment: 0.15);
      await settle();
      return;
    // F-221: Composition opens on §48 Letter length (web's
    // letter-settings-composition frame).
    case 'letter-settings-composition':
      await settle();
      final length = find.byKey(const ValueKey('lset-length'));
      for (var i = 0; i < 40 && length.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(length, findsOneWidget, reason: 'no Letter length');
      await Scrollable.ensureVisible(tester.element(length), alignment: 0.3);
      await settle();
      return;
    // Web's `letter-settings-draw-from`: the shelves the letter leans on,
    // each its §35 label (UI-only at 5.114.0), the group under the top.
    case 'letter-settings-draw-from':
      await settle();
      final draw = find.byType(LetterDrawFrom, skipOffstage: false);
      for (var i = 0; i < 40 && draw.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(draw, findsOneWidget,
          reason: 'no Draw from — the seed account has no shelves?');
      await Scrollable.ensureVisible(tester.element(draw),
          alignment: 0.05, duration: Duration.zero);
      await settle();
      expect(
          find.descendant(of: draw, matching: find.byType(KitShelfTag)),
          findsWidgets,
          reason: 'Draw from lists no labels');
      return;
    // Being catalogued in Grid (web `sources-arrivals-grid`): the seed's
    // failed and skipped sources stamped, each saying its state once, beside
    // the slips still being read (Xavier 2026-12-14).
    case 'sources-arrivals-grid':
      await LocalFlags.setSourceView('grid');
      await settle();
      final slip = find.byType(KitArrivalSlip, skipOffstage: false);
      for (var i = 0; i < 60 && slip.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(slip, findsWidgets, reason: 'Being catalogued drew no arrivals');
      final head = find.text('Being catalogued', skipOffstage: false);
      await Scrollable.ensureVisible(
          tester.element(head.evaluate().isEmpty ? slip.first : head.first),
          alignment: 0.0,
          duration: Duration.zero);
      await settle();
      return;
    // F-221: the Letters page's settings panel (kit §28), its Letter length
    // a §48 slider (web's letters-settings frame).
    case 'letters-settings':
      await _openPageSettings(tester, 'Letter settings');
      final quick = find.byKey(const ValueKey('d-lq-length'));
      for (var i = 0; i < 40 && quick.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(quick, findsOneWidget, reason: 'the panel drew no Letter length');
      await settle();
      return;
    // F-226: Letter length while its own write is out (kit §48 rule 4,
    // Xavier 2026-12-10) — *Saving…* with the busy mark after the minutes,
    // the slider, ends and note held. The write is held open by an adapter
    // that never answers, as web routes it, so nothing is stored; [leaveState]
    // gives the real one back.
    case 'letters-length-saving':
      await _openPageSettings(tester, 'Letter settings');
      final len = find.byKey(const ValueKey('d-lq-length'));
      for (var i = 0; i < 40 && len.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(len, findsOneWidget, reason: 'the panel drew no Letter length');
      await settle();
      ApiService.instance.httpClientAdapter =
          _NeverAnswers('/fn_newsletter_settings');
      final track =
          tester.getRect(find.descendant(of: len, matching: find.byType(Slider)));
      // A tap at 70% of the track: a pointer's end commits at once (§48).
      await tester.tapAt(
          Offset(track.left + track.width * 0.7, track.center.dy));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.descendant(of: len, matching: find.text('Saving…')),
          findsOneWidget,
          reason: 'the state this frame exists for is not on the screen');
      return;
    case 'letter-settings-librarian':
      await settle();
      final mission = find.byKey(const ValueKey('lset-purpose'));
      for (var i = 0; i < 40; i++) {
        if (mission.evaluate().isNotEmpty) break;
        await tester.pump(const Duration(milliseconds: 200));
      }
      await Scrollable.ensureVisible(tester.element(mission.first),
          alignment: 0.15);
      await settle();
      return;
    // sources.md §Composition — the catalogue, below the fold at rest
    // (direction D, F-141; it was "In your library" with the list / cards /
    // shelf toggle). Shot for looking only: web's `sources` frame is the top
    // of the page.
    case 'sources-browse':
      await settle();
      final head = find.text('The catalog');
      for (var i = 0; i < 40; i++) {
        if (head.evaluate().isNotEmpty) break;
        await tester.pump(const Duration(milliseconds: 200));
      }
      await Scrollable.ensureVisible(tester.element(head.first),
          alignment: 0.05);
      await settle();
      return;
    // The spine shelf's pulled book (F-65) — retired with the spine view in
    // direction D (sources.md §Composition; W1 deleted web's ShelfView). No
    // item lists it; it fails rather than photograph another surface.
    case 'sources-book':
      fail('sources-book: the spine view is retired in direction D (F-141)');
    // library.md — Recently read and Shelves, below the fold at rest, with
    // their list / shelf toggles (F-54). Shot for looking only.
    // library.md §The letter chip (ruled 2026-10-14) — web 91026a9's
    // `library-letter-chips` / `library-letter-off` (the Shelves section's
    // shelf segment, Stories' head at the top) and `library-letter-cards`
    // (the card segment, its section header at the top).
    // `tool/seed_letter_chips.py [--off]` writes the data first.
    case 'letter-chips':
    case 'letter-cards':
      // Direction D (F-141, kit §42): Home's shelves are the catalogue in
      // List (the chips on each column's mark) and covers in Grid — web's
      // D `library-letter-chips` / `-cards` / `-off`.
      final cards = holdState == 'letter-cards';
      await LocalFlags.setSourceView(cards ? 'grid' : 'list');
      await settle();
      final target = cards
          ? find.text('The shelves', skipOffstage: false)
          : find.text('Stories', skipOffstage: false);
      for (var i = 0; i < 60 && target.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(target, findsWidgets,
          reason: cards ? 'no Shelves section' : 'no Stories shelf');
      await Scrollable.ensureVisible(tester.element(target.first),
          alignment: 0.0, duration: Duration.zero);
      await settle();
      return;
    // Web follow-up 3's rulings (2026-10-14; contracts b39e72a, web 7f85b50).
    // `tool/seed_followup3.py uncounted|pinned|stalled` writes the state each
    // needs first, one at a time, and `--remove` puts it back.
    //
    // 1 · library-uncounted: Home's Recently read as its LIST, the uncounted
    // source's count cell empty. sources-uncounted: Sources' card view.
    case 'recent-list':
    case 'sources-cards':
      // Direction D (F-141): library-uncounted is Home's Recently added in
      // List (the uncounted source's count cell empty); sources-uncounted is
      // the Library's catalogue in Grid — the wall (web W1's re-shoot).
      final list = holdState == 'recent-list';
      await LocalFlags.setSourceView(list ? 'list' : 'grid');
      await settle();
      final at = find.text(list ? 'Recently added' : 'The catalog',
          skipOffstage: false);
      for (var i = 0; i < 60 && at.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(at, findsWidgets,
          reason: list ? 'no Recently added' : 'no catalogue');
      await Scrollable.ensureVisible(tester.element(at.first),
          alignment: 0.0, duration: Duration.zero);
      await settle();
      return;
    // F-247 — web's `shelves-grid`: the Shelves page in Grid, each shelf's
    // head led by its mark (kit §35a, UI-only at 5.118.1). The page shares
    // the Library's one List / Grid choice (KitSourceView), so Grid is that.
    case 'shelves-grid':
      await LocalFlags.setSourceView('grid');
      await settle();
      final shelvesHead = find.text('On the shelves', skipOffstage: false);
      for (var i = 0; i < 60 && shelvesHead.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(shelvesHead, findsWidgets, reason: 'no On the shelves');
      await Scrollable.ensureVisible(tester.element(shelvesHead.first),
          alignment: 0.0, duration: Duration.zero);
      await settle();
      return;
    // Kit §32's shelves cell (UI-only at 5.118.0; F-245) — web's
    // `sources-shelves`: the catalog in List, on its side (see above), at
    // Pasta Fundamentals on three shelves and the Quarterly Tax Summary on
    // two, home shelf first. `tool/seed_shelves_many.py` files them first;
    // `--remove` after.
    case 'sources-shelves':
      await LocalFlags.setSourceView('list');
      await settle();
      final pasta = find.descendant(
          of: find.byKey(const ValueKey('reg-seed-doc-article-complete'),
              skipOffstage: false),
          matching: find.byType(KitShelfTag, skipOffstage: false));
      for (var i = 0; i < 100 && pasta.evaluate().length < 3; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(pasta, findsNWidgets(3),
          reason: 'Pasta is not on three shelves — run '
              'tool/seed_shelves_many.py first');
      await Scrollable.ensureVisible(tester.element(pasta.first),
          alignment: 0.55, duration: Duration.zero);
      await settle();
      return;
    // Kit §53, the sync mark (5.118.0, ADR-311; F-244) — web's
    // `sources-sync` / `sources-sync-grid`: the catalog in List and in Grid
    // with all three states — the seed's Drive PDF kept in sync (the sage
    // turn), a OneDrive source paused (the ochre turn), a Dropbox source
    // brought in once (the quiet cloud). `tool/seed_sync_states.py` writes
    // the two services and their sources first; `--remove` after.
    case 'sources-sync':
    case 'sources-sync-grid':
      final grid = holdState == 'sources-sync-grid';
      await LocalFlags.setSourceView(grid ? 'grid' : 'list');
      await settle();
      final head = find.text('The catalog', skipOffstage: false);
      final paused = find.byKey(const ValueKey('sync-mark-paused'),
          skipOffstage: false);
      final synced = find.byKey(const ValueKey('sync-mark-synced'),
          skipOffstage: false);
      for (var i = 0;
          i < 100 &&
              (head.evaluate().isEmpty ||
                  paused.evaluate().isEmpty ||
                  synced.evaluate().isEmpty);
          i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(paused, findsWidgets,
          reason: 'no paused mark — run tool/seed_sync_states.py first');
      expect(synced, findsWidgets, reason: 'no kept-in-sync mark');
      await Scrollable.ensureVisible(tester.element(head.first),
          alignment: 0.0, duration: Duration.zero);
      await settle();
      return;
    // reader.md §Composition (5.118.0; F-244) — web's `reader-sync`: the
    // catalog card's row named for the service, its figure §53's mark and
    // *In sync*. The seed's Drive PDF is stamped in a synced folder.
    case 'reader-sync':
      // On a phone the catalog card is in the bar's sheet, whose line comes
      // into the bar once the masthead has gone under it (kit §28): scroll
      // the page, then open the sheet from its line.
      final page = find.byKey(const ValueKey('rx-page'));
      for (var i = 0; i < 60 && page.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      final peek = find.byKey(const ValueKey('d-peek'));
      for (var i = 0; i < 4 && peek.evaluate().isEmpty; i++) {
        await tester.drag(page.first, const Offset(0, -500));
        await settle();
      }
      expect(peek, findsOneWidget, reason: 'the bar never offered its sheet');
      await tester.tap(peek);
      await settle();
      final fig = find.byType(KitSyncFigure, skipOffstage: false);
      final inSync = find.text('In sync', skipOffstage: false);
      for (var i = 0; i < 60 && inSync.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(inSync, findsOneWidget, reason: 'the catalog card says no In sync');
      await Scrollable.ensureVisible(tester.element(fig),
          alignment: 0.4, duration: Duration.zero);
      await settle();
      return;
    // 2 · reader-type: the Aa popover open over the manuscript — §6.8's
    // compact variant.
    case 'reader-type':
      await _readerJump(tester, 'Manuscript');
      await settle();
      final aa = find.widgetWithText(KitButton, 'Aa', skipOffstage: false);
      expect(aa, findsOneWidget, reason: 'no Aa control on the manuscript');
      await Scrollable.ensureVisible(tester.element(aa),
          alignment: 0.2, duration: Duration.zero);
      await settle();
      await tester.tap(aa);
      await settle();
      expect(find.byType(OverlayPortal), findsWidgets);
      return;
    // ...and onboarding-letter: setup's fourth step, How often the standard
    // sized track.
    case 'onboarding-letter':
      // Settings' *Run setup again* row (the native list, 2026-12-21).
      await tester.ensureVisible(find.byKey(const ValueKey('set-row-setup')));
      await settle();
      await tester.tap(find.byKey(const ValueKey('set-row-setup')));
      await settle();
      await tester.tap(find.text('Begin'));
      await settle();
      for (var i = 0; i < 3; i++) {
        await tester.tap(find.text('Continue'));
        await settle();
      }
      // By the track's own group name: the field's label is drawn in caps.
      expect(
          find.byWidgetPredicate(
              (w) => w is KitSegmented && w.groupLabel == 'How often'),
          findsOneWidget,
          reason: 'setup did not reach its letter step');
      return;
    // letters-sending / letters-send-stale (round 3): a send on its way draws a
    // row at the head of the archive, and one that waited five minutes is §14.1.
    // No record lands, so the row stands for the frame. Web holds the same two
    // (`theme-shots.mjs`), its answer scripted so nothing is written.
    case 'letters-sending':
    case 'letters-send-stale':
      final rows = find.byType(KitLetterArchiveRow, skipOffstage: false);
      for (var i = 0; i < 60 && rows.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      final letters = tester.element(find.byType(KitDPage)).read<NewsletterNotifier>();
      letters.pushPending(letters.knownLetterIds);
      if (holdState == 'letters-send-stale') {
        letters.age(now: DateTime.now().add(const Duration(minutes: 6)));
      }
      await settle();
      // Both states stand under *Sent*, far below the masthead on a phone, as
      // web's frame scrolls there (`scrollUnderChrome(page, '.dp-sent')`).
      final sent = find.text('Sent', skipOffstage: false);
      expect(sent, findsWidgets, reason: 'Letters drew no Sent section');
      await Scrollable.ensureVisible(tester.element(sent.first),
          alignment: 0.1, duration: Duration.zero);
      await settle();
      expect(
          find.text(holdState == 'letters-send-stale'
              ? 'The letter did not start.'
              : 'Gathering the best passages from your library…'),
          findsOneWidget,
          reason: 'the state this frame exists for is not on the screen');
    // 3 · letters-unpin-held: the pinned source's Unpin while its write is in
    // flight — the write held open by an adapter that never answers, as web
    // routes it; [leaveState] gives the real one back.
    case 'unpin-held':
      final unpin = find.text('Unpin', skipOffstage: false);
      for (var i = 0; i < 60 && unpin.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(unpin, findsOneWidget,
          reason: 'no pinned source — run tool/seed_followup3.py pinned first');
      // On a phone the pinned list is in the Contents sheet, which is the
      // folded running head (kit §30): opened first, as web's frame does
      // (`openRunningHead`). Three F-207 batches pressed Unpin inside the
      // FOLDED sheet — found, never on screen — so every tap fell on the page
      // behind it, and a press of the handler photographed the top of Letters.
      final peek = find.byKey(const ValueKey('d-peek'));
      if (peek.evaluate().isNotEmpty) {
        await tester.tap(peek);
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 150));
        }
      }
      await tester.ensureVisible(unpin);
      await settle();
      ApiService.instance.httpClientAdapter = _NeverAnswers('/fn_update_document');
      await tester.tap(unpin);
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Unpinning…'), findsOneWidget);
      return;
    // letters-pinned-failed (screens/letters.md §Pinned sources 4,
    // 2026-12-14): a pin that could not be read says so and takes no place.
    // `tool/seed_followup3.py pinned-failed` first. On a phone the list is in
    // the folded running head, opened as unpin-held opens it.
    case 'pinned-failed':
      final failed = find.text(pinFailedNote, skipOffstage: false);
      for (var i = 0; i < 60 && failed.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(failed, findsOneWidget,
          reason: 'no failed pin — run tool/seed_followup3.py pinned-failed');
      final peek = find.byKey(const ValueKey('d-peek'));
      if (peek.evaluate().isNotEmpty) {
        await tester.tap(peek);
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 150));
        }
      }
      await tester.ensureVisible(failed);
      await settle();
      return;
    // 4 · activity-stalled: the stalled queued document drawn Stalled.
    case 'activity-stalled':
      final chip = find.text('STALLED', skipOffstage: false);
      for (var i = 0; i < 75 && chip.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(chip, findsWidgets,
          reason: 'no Stalled row — run tool/seed_followup3.py stalled first');
      await Scrollable.ensureVisible(tester.element(chip.first),
          alignment: 0.3, duration: Duration.zero);
      await settle();
      return;
    // 5 · activity-retry-error: the newest failure row's Retry, refused with
    // a REAL 404 — the request goes out naming a document that does not
    // exist, as web rewrites it, so "Not found" is the backend's own.
    case 'activity-retry-error':
      final retry = find.widgetWithText(KitButton, 'Retry', skipOffstage: false);
      for (var i = 0; i < 75 && retry.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(retry, findsWidgets, reason: 'no Retry on a failed document row');
      await Scrollable.ensureVisible(tester.element(retry.first),
          alignment: 0.4, duration: Duration.zero);
      await settle();
      ApiService.instance.httpClientAdapter = _RewriteRetryDoc();
      await tester.tap(retry.first);
      for (var i = 0; i < 50; i++) {
        await tester.pump(const Duration(milliseconds: 200));
        final confirm = find.text('Retry and replace');
        if (confirm.evaluate().isNotEmpty) {
          await tester.tap(confirm.last);
        }
        if (find.byType(KitFailureInline).evaluate().isNotEmpty) break;
      }
      ApiService.instance.resetTestSeams();
      expect(find.byType(KitFailureInline), findsWidgets,
          reason: 'no refusal rendered — this frame would be the Retry');
      await settle();
      return;
    // reader.md §Source freshness (5.12.0, ADR-172; F-118) — web's
    // reader-original-update: the Original section, its "Imported from
    // {Provider}" line and Update from {Provider} beneath the intro, before
    // the file. The seed PDF came from Google Drive.
    case 'original-update':
      await _readerJump(tester, 'Original');
      await settle();
      // Direction D: the jump's row sits in the bar's sheet, which offers no
      // peek while the page rests at its masthead, so the tap can miss and
      // leave the page there — unseen while the jump went to Manuscript,
      // which is on screen anyway. Scroll to the section's own heading.
      final heading = find
          .text('Original', skipOffstage: false)
          .evaluate()
          .where((e) => e.findAncestorWidgetOfExactType<KitContents>() == null);
      if (heading.isNotEmpty) {
        await Scrollable.ensureVisible(heading.first,
            alignment: 0.0, duration: Duration.zero);
        await settle();
      }
      final update = find.textContaining(RegExp(r'^Update from '),
          skipOffstage: false);
      for (var i = 0; i < 60 && update.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(update, findsOneWidget,
          reason: 'no Update from {Provider} in the Original section');
      // Scroll only if the button is below the fold. The rail marks the
      // section at the top of the page, so pulling the button to 0.3 moved
      // Original down and framed it under a lit *Listen* (2026-10-17).
      await Scrollable.ensureVisible(tester.element(update),
          duration: Duration.zero,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
      await settle();
      return;
    case 'library-shelves':
      await settle();
      final recentHead = find.text('Recently added');
      for (var i = 0; i < 40; i++) {
        if (recentHead.evaluate().isNotEmpty) break;
        await tester.pump(const Duration(milliseconds: 200));
      }
      await Scrollable.ensureVisible(tester.element(recentHead.first),
          alignment: 0.02);
      await settle();
      return;
    // sources.md §Organized folders — Rescan all held on the PROVIDER's clock
    // (4.107.0 / 4.108.0, ADR-140 / ADR-145; Flutter adad438), the reference's
    // `org-scan-wait`. The refusal is the server's: stamp the Drive
    // integration's `organization.last_manual_scan_at` to now first, as web
    // theme-shots does, and remove it after. This hold only presses Rescan
    // all and waits for the 409's countdown on the link.
    // sources.md §Cloud import / §Trust & feedback (F-102) — web's
    // `import-activity` and `import-activity-failed`: an import job's card,
    // framed with its section at the top (the reference scrolls the header to
    // 32px under whatever covers the page). The seed's own jobs, nothing
    // written: `old-notes.pdf` waits in Cloud imports; Import history, opened,
    // holds taxes.pdf imported, its duplicate (View · Import again) and
    // report.docx failed ("download failed: 503 from provider").
    // A service's own page (F-160, 5.59.0, ADR-213): web's frames of the same
    // names. `service-page` itself is the route alone.
    case 'service-notion':
      final shelves = find.byType(KitImportShelves);
      for (var i = 0; i < 60 && shelves.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(shelves, findsWidgets, reason: 'no import row drew its shelves');
      final history = find.byWidgetPredicate((w) =>
          w is Text && (w.data ?? '').toUpperCase() == 'IMPORT HISTORY');
      expect(history, findsWidgets);
      await Scrollable.ensureVisible(tester.element(history.first));
      await settle();
      return;
    case 'service-notion-types':
      // A caps label is drawn upper-cased, so ask for the words in any case.
      final types = find.byWidgetPredicate((w) =>
          w is Text &&
          (w.data ?? '').toLowerCase() == 'what a sync brings in');
      for (var i = 0; i < 60 && types.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(types, findsWidgets, reason: "no type control on Notion's page");
      await tester.ensureVisible(types.first);
      await settle();
      return;
    case 'library-services':
      final manage = find.widgetWithText(KitLibAct, 'Manage');
      for (var i = 0; i < 60 && manage.evaluate().length < 2; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(manage.evaluate().length, greaterThanOrEqualTo(2),
          reason: 'the two connected services did not both say Manage');
      final rowEl = tester.element(manage.first);
      await Scrollable.ensureVisible(rowEl, alignment: 0.2);
      await settle();
      return;
    // F-161 (5.60.0, ADR-214). A phone's form, as web's: the page scrolls the
    // crumb away, then the running head opens on the way back.
    case 'reader-way-back':
      final crumb = find.byType(KitDBackControl);
      for (var i = 0; i < 60 && crumb.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(crumb, findsWidgets);
      final pagePos = Scrollable.of(tester.element(crumb.first)).position;
      pagePos.jumpTo(420.0.clamp(0.0, pagePos.maxScrollExtent));
      await settle();
      await tester.tap(find.byKey(const ValueKey('d-peek')));
      await settle();
      expect(find.byType(KitSheetBack), findsOneWidget,
          reason: 'the sheet did not head with the way back');
      return;
    // The source's title in the phone's bar (2026-12-21, kit §30.1): the
    // reader scrolled past its masthead, so the bar carries the title over
    // the running line.
    case 'reader-scrolled':
      final mast = find.byType(KitMasthead);
      for (var i = 0; i < 60 && mast.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      await settle();
      final readerPos = Scrollable.of(tester.element(mast.first)).position;
      readerPos.jumpTo(900.0.clamp(0.0, readerPos.maxScrollExtent));
      await settle();
      expect(find.byKey(const ValueKey('d-bar-title')), findsOneWidget,
          reason: 'the bar did not carry the title');
      expect(find.byKey(const ValueKey('d-peek')), findsOneWidget,
          reason: 'nor the running line under it');
      return;
    // The full letter, drawn natively in its sheet (letters.md §The full
    // letter, 2026-12-21): Read the letter on the card, then scrolled into
    // its second passage so the bar's running head has moved.
    case 'letter-sheet':
    case 'letter-sheet-scrolled':
      final readIt = find.byKey(const ValueKey('d-letters-read'));
      for (var i = 0; i < 60 && readIt.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(readIt, findsOneWidget,
          reason: 'run tool/seed_letters.py first — no readable letter');
      await tester.tap(readIt);
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final native = find.byType(KitLetterNative);
      expect(native, findsOneWidget,
          reason: 'the letter opened as its email, not drawn natively');
      if (holdState == 'letter-sheet-scrolled') {
        final heads = find.descendant(
            of: native, matching: find.byType(KitSecHead));
        final sheetPos = Scrollable.of(tester.element(native)).position;
        final second = heads.evaluate().length > 1 ? heads.at(1) : heads.first;
        final dy = tester.getTopLeft(second).dy - 200;
        sheetPos.jumpTo((sheetPos.pixels + dy)
            .clamp(0.0, sheetPos.maxScrollExtent));
      }
      await settle();
      return;
    case 'sources-sheet':
      // The bar opens the sheet (kit §30.1, F-248): its running line once the
      // page is scrolled past its masthead (`d-peek`), its sheet button
      // before that (`d-bar-sheet`). This hold tapped only the line, which
      // F-248 shows only when scrolled.
      final peek = find.byKey(const ValueKey('d-peek'));
      final sheetButton = find.byKey(const ValueKey('d-bar-sheet'));
      for (var i = 0;
          i < 60 && peek.evaluate().isEmpty && sheetButton.evaluate().isEmpty;
          i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      await tester.tap(peek.evaluate().isNotEmpty ? peek : sheetButton);
      await settle();
      return;
    case 'import-activity':
    case 'import-activity-failed':
      final failed = holdState == 'import-activity-failed';
      final head = failed ? 'IMPORT HISTORY' : 'CLOUD IMPORTS';
      final header = find.byWidgetPredicate((w) =>
          w is Text && (w.data ?? '').toUpperCase().startsWith(head));
      final row = find.text(failed ? 'report.docx' : 'old-notes.pdf');
      for (var i = 0; i < 60 && header.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(header, findsWidgets,
          reason: 'no $head section — the seed\'s import jobs did not load');
      // A service's Import history is open (5.59.0, ADR-213), so nothing
      // presses Show any more.
      for (var i = 0; i < 60 && row.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(row, findsWidgets, reason: 'the section drew no import card');
      final el = tester.element(header.first);
      await Scrollable.ensureVisible(el);
      await settle();
      final pos = Scrollable.of(el).position;
      pos.jumpTo((pos.pixels - 32).clamp(0, pos.maxScrollExtent));
      await settle();
      return;
    case 'org-scan-wait':
      final rescan = find.textContaining(RegExp(r'^Rescan all'));
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 200));
        if (rescan.evaluate().isNotEmpty) break;
      }
      expect(rescan, findsWidgets,
          reason: 'no Organized folders header — is organization enabled on '
              'the seed Drive integration?');
      await tester.ensureVisible(rescan.first);
      await settle();
      await tester.tap(rescan.first);
      final held = find.textContaining(RegExp(r'^Rescan all · \d:\d\d$'));
      for (var i = 0; i < 50; i++) {
        await tester.pump(const Duration(milliseconds: 200));
        if (held.evaluate().isNotEmpty) break;
      }
      // On a scratch boot nothing has stamped `last_manual_scan_at`, so the
      // first Rescan all is ACCEPTED (202) and starts no clock; it stamps it,
      // and the second is refused with the cooldown — the state framed.
      if (held.evaluate().isEmpty) {
        final again = find.text('Rescan all');
        for (var i = 0; i < 50; i++) {
          await tester.pump(const Duration(milliseconds: 200));
          if (again.evaluate().isNotEmpty) break;
        }
        await tester.tap(again.first);
        for (var i = 0; i < 50; i++) {
          await tester.pump(const Duration(milliseconds: 200));
          if (held.evaluate().isNotEmpty) break;
        }
      }
      expect(held, findsOneWidget,
          reason: 'Rescan all is not held — stamp '
              'organization.last_manual_scan_at first, or the frame is the '
              'panel at rest under this name');
      await Scrollable.ensureVisible(tester.element(held.first),
          alignment: 0.15, duration: Duration.zero);
      await settle();
      return;
    // sources.md §Sync control — the sync-folder chooser (F-67), which no
    // route reaches: the Drive sync panel opened from its "Import from" header
    // (the connect card is fixed since 2026-10-08), then its folder picker.
    // Needs the shim under NL_DEV_FAKES=1 for the Drive tree.
    //
    // `sync-folders` is web's frame since 5.12.0 (F-118): the panel's Sync
    // folders group — its chips and Change folders… — not the picker, because
    // the panel is now taller than a screen and web crops to the group.
    // `sync-auto-update` is the auto-sync group with 5.12.0's second switch,
    // "Update changed files automatically", and its caption (ADR-172).
    case 'sync-folders':
    case 'sync-auto-update':
    case 'sync-folders-saved':
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 200));
        if (find.text('Sync settings').evaluate().isNotEmpty) break;
      }
      await tester.ensureVisible(find.text('Sync settings').first);
      await tester.tap(find.text('Sync settings').first);
      await settle();
      if (holdState != 'sync-folders-saved') {
        final at = holdState == 'sync-auto-update'
            ? find.text('Update changed files automatically',
                skipOffstage: false)
            : find.textContaining(RegExp(r'^(Choose|Change) folders…$'),
                skipOffstage: false);
        for (var i = 0; i < 40 && at.evaluate().isEmpty; i++) {
          await tester.pump(const Duration(milliseconds: 200));
        }
        expect(at, findsWidgets,
            reason: holdState == 'sync-auto-update'
                ? 'no Update changed files automatically row'
                : 'no Sync folders group');
        await Scrollable.ensureVisible(tester.element(at.first),
            alignment: 0.5, duration: Duration.zero);
        await settle();
        return;
      }
      final choose = find.textContaining(RegExp(r'^(Choose|Change) folders…$'));
      await tester.ensureVisible(choose.first);
      await tester.tap(choose.first);
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 200));
        if (find.text('What’s in here?').evaluate().isNotEmpty) break;
      }
      expect(find.textContaining('folders selected'), findsOneWidget,
          reason: 'the sync picker did not open — this frame would be the panel');
      await Scrollable.ensureVisible(
          tester.element(find.textContaining('folders selected')),
          alignment: 0.2);
      await settle();
      // 5.9.0 (look-only; web has no frame): tick the first folder not yet
      // chosen, save, and hold the panel's chips — the saved folder drawn by
      // the name the picker listed it under, sent as `folder_names` and read
      // back from the RETURNED integration, not by its provider id.
      final unticked = find.byWidgetPredicate(
          (w) => w is KitCheckbox && w.value == false && w.onChanged != null);
      expect(unticked, findsWidgets, reason: 'no folder left to choose');
      await tester.tap(unticked.first);
      await settle();
      final save = find.textContaining(RegExp(r'^Sync \d+ folders?$'));
      expect(save, findsOneWidget, reason: 'no Sync N folders button');
      await tester.ensureVisible(save);
      await tester.tap(save);
      for (var i = 0; i < 50; i++) {
        await tester.pump(const Duration(milliseconds: 200));
        if (find.byType(SyncFolderPicker).evaluate().isEmpty) break;
      }
      expect(find.byType(SyncFolderPicker), findsNothing,
          reason: 'the save was not answered — the picker is still open');
      final chips = find.byType(KitTag);
      expect(chips, findsWidgets, reason: 'no folder chip after the save');
      await Scrollable.ensureVisible(tester.element(chips.first),
          alignment: 0.35, duration: Duration.zero);
      await settle();
      return;
    default:
      fail('hold_screen_test knows no HOLD_STATE "$holdState"');
  }
}


/// Notion's root listing, stood in with the reference frame's three rows (web
/// theme-shots `SHOT_OAUTH_NOTION`): the shim's Notion workspace lists
/// nothing. Every other request — the claim, the import — goes through.
class _NotionOffer implements HttpClientAdapter {
  final _inner = IOHttpClientAdapter();

  static const _items = [
    {'id': 'sn-db-1', 'name': 'Reading notes', 'type': 'folder',
     'mime_type': 'application/x-notion-database', 'size': 0,
     'modified_at': '2026-10-29T10:00:00Z'},
    {'id': 'sn-pg-1', 'name': 'Commonplace book', 'type': 'file',
     'mime_type': 'application/x-notion-page', 'size': 0,
     'modified_at': '2026-10-27T10:00:00Z'},
    {'id': 'sn-pg-2', 'name': 'Research memos', 'type': 'file',
     'mime_type': 'application/x-notion-page', 'size': 0,
     'modified_at': '2026-10-12T10:00:00Z'},
  ];

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    if (!options.path.endsWith('/fn_list_cloud_files') ||
        options.queryParameters['provider'] != 'notion') {
      return _inner.fetch(options, requestStream, cancelFuture);
    }
    return ResponseBody.fromString(
        jsonEncode({'items': _items, 'nextPageToken': null}), 200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType]
        });
  }

  @override
  void close({bool force = false}) => _inner.close(force: force);
}

/// Forwards every request to the real transport but the claim, which answers
/// as a Google Drive picker consent did (F-203; web theme-shots' stubbed
/// `oauth-picked-*` answers). The claim's own request still goes out first,
/// so the parked row is spent as a real return spends it.
class _PickedClaim implements HttpClientAdapter {
  _PickedClaim(this.answer);
  final Map<String, Object?> answer;
  final _inner = IOHttpClientAdapter();

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    if (!options.path.endsWith('/fn_claim_cloud_connection')) {
      return _inner.fetch(options, requestStream, cancelFuture);
    }
    await _inner.fetch(options, requestStream, cancelFuture);
    return ResponseBody.fromString(jsonEncode(answer), 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType]
    });
  }

  @override
  void close({bool force = false}) => _inner.close(force: force);
}

/// Forwards every request to the real transport, with the Psalm's
/// `fn_search_notes` carrying `sourceTypes` as a string — not a list
/// Firestore's `in` can take — so the readings day's failed row is the
/// backend's own refusal, as web theme-shots' `scripture-day` arms it.
class _FailOneReading implements HttpClientAdapter {
  final _inner = IOHttpClientAdapter();

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) {
    final data = options.data;
    if (!options.path.endsWith('/fn_search_notes') ||
        data is! Map ||
        data['query'] != 'Psalm 42') {
      return _inner.fetch(options, requestStream, cancelFuture);
    }
    final body = utf8.encode(jsonEncode({...data, 'sourceTypes': 'pdf'}));
    options.headers['content-length'] = body.length.toString();
    return _inner.fetch(
        options, Stream.value(Uint8List.fromList(body)), cancelFuture);
  }

  @override
  void close({bool force = false}) => _inner.close(force: force);
}

/// Forwards every request to the real transport, with `fn_update_tag`'s
/// `letter_mode` swapped for a value outside the closed set — so the refusal
/// in the `shelf-letter-error` frame is the backend's, not one this test wrote.
/// A request to [path] that never answers — the in-flight state web routes
/// with `page.route(…, () => {})`. Every other request goes through.
class _NeverAnswers implements HttpClientAdapter {
  _NeverAnswers(this.path);
  final String path;
  final _inner = IOHttpClientAdapter();

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) {
    if (options.path.endsWith(path)) return Completer<ResponseBody>().future;
    return _inner.fetch(options, requestStream, cancelFuture);
  }

  @override
  void close({bool force = false}) => _inner.close(force: force);
}

/// fn_retry_document sent for a document that does not exist, so the 404 and
/// its sentence are the backend's own (web's activity-retry-error).
class _RewriteRetryDoc implements HttpClientAdapter {
  final _inner = IOHttpClientAdapter();

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) {
    if (!options.path.endsWith('/fn_retry_document') || options.data is! Map) {
      return _inner.fetch(options, requestStream, cancelFuture);
    }
    final body = utf8.encode(jsonEncode(
        {...(options.data as Map), 'docId': 'shot-no-such-document'}));
    options.headers['content-length'] = body.length.toString();
    return _inner.fetch(
        options, Stream.value(Uint8List.fromList(body)), cancelFuture);
  }

  @override
  void close({bool force = false}) => _inner.close(force: force);
}

class _RewriteLetterMode implements HttpClientAdapter {
  final _inner = IOHttpClientAdapter();

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) {
    if (!options.path.endsWith('/fn_update_tag') || options.data is! Map) {
      return _inner.fetch(options, requestStream, cancelFuture);
    }
    final body = utf8.encode(jsonEncode(
        {...(options.data as Map), 'letter_mode': 'loud'}));
    options.headers['content-length'] = body.length.toString();
    return _inner.fetch(
        options, Stream.value(Uint8List.fromList(body)), cancelFuture);
  }

  @override
  void close({bool force = false}) => _inner.close(force: force);
}


// ── The camera roll's holds (F-146, 5.43.0; F-125 S3's until then) ───────────

CameraSweepHost _sweepHost(WidgetTester tester) => Provider.of<CameraSweepHost>(
    tester.element(find.byType(NoteLetterApp)),
    listen: false);

/// The frames' pages are dated 2026-10-10..12 (tool/sweep_test_photos.py
/// --pages); the device test's photos are older, so this window holds only
/// the pages.
final _pagesSince = DateTime.utc(2026, 10, 10);

/// The camera roll's D states on /sources: the setup's first step (off),
/// Looking back once its pass stopped, the review (its first photo already
/// in NoteLetter), and the settings panel.
Future<void> _reachCamera(WidgetTester tester, String state) async {
  Future<void> pumpFor(int ms) async {
    for (var i = 0; i < ms ~/ 200; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  final host = _sweepHost(tester);
  await host.ready;
  final bridge = host.bridge!;
  if (await bridge.access() != SweepAccess.granted) {
    throw StateError('no full photo access — run through '
        'tool/sweep_tray_test.sh frames');
  }
  final library = tester.element(find.byType(SourcesPage));
  if (state == 'camera-setup') {
    if (host.ledger!.enabled) await host.disable();
    await pumpFor(600);
    unawaited(CameraRollFlow.open(library, CameraRollStep.intro));
    await pumpFor(2000);
    return;
  }

  // The book page is ALREADY IN NoteLetter, its bytes landed: what a photo
  // another install filed looks like. Filed through the session, completed
  // through the emulator's REST (owner bearer), as the pipeline would.
  final page = await bridge.fetchImages(since: _pagesSince);
  final identified = [
    for (final l in page.assets) await bridge.identify(l.localIdentifier)
  ];
  final book = identified.firstWhere((a) => a.originalFilename == 'sweep-page-book.jpg');
  final opened = await Api.instance.createCaptureSession(
    assetKey: book.assetKey,
    filename: 'sweep-page-book.jpg',
    mimeType: 'image/jpeg',
    size: 1000,
    capturedAt: DateTime.utc(2026, 10, 10, 9),
  );
  final rest = Dio(BaseOptions(
    baseUrl: 'http://${ApiService.emulatorHost}:${ApiService.firestorePort}'
        '/v1/projects/${DefaultFirebaseOptions.currentPlatform.projectId}'
        '/databases/(default)/documents',
    headers: {'Authorization': 'Bearer owner'},
  ));
  await rest.patch('/documents/${opened['docId']}',
      queryParameters: {'updateMask.fieldPaths': 'status'},
      data: {
        'fields': {'status': {'stringValue': 'complete'}},
      });

  // On, Ask me first, looking back to the pages (a date set as D's "The last
  // month" would be — named so the frame reads as D does).
  await host.turnOn(mode: SweepMode.review, start: _pagesSince, reach: SweepReach.month);
  final svc = host.service!;
  for (var i = 0; i < 300 && (svc.isSweeping || svc.candidates.isEmpty); i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
  if (svc.candidates.isEmpty) throw StateError('the pass found no candidates');
  await pumpFor(1000);
  switch (state) {
    case 'camera-looking-back':
      unawaited(CameraRollFlow.open(library, CameraRollStep.lookingBack));
    case 'camera-review':
      // The already-in page first, so the frame shows its note.
      if (!svc.alreadyIn(svc.candidates.first.localIdentifier)) {
        for (final a in List.of(svc.candidates)) {
          if (svc.alreadyIn(a.localIdentifier)) break;
          if (svc.candidates.length == 1) break;
          await svc.dismiss(a);
        }
      }
      unawaited(CameraRollFlow.open(library, CameraRollStep.review));
    case 'camera-panel':
      // The row's Settings, once nothing waits.
      for (final a in List.of(svc.candidates)) {
        await svc.dismiss(a);
      }
      await pumpFor(600);
      final settings = find.descendant(
          of: find.byKey(const ValueKey('camera-roll-row')),
          matching: find.text('Settings'));
      await tester.ensureVisible(settings);
      await pumpFor(400);
      await tester.tap(settings);
  }
  await pumpFor(2500);
}

/// The reference's `seedNotionService` (`theme-shots.mjs`).
/// The emulator's `config/drive` (ADR-275): [fields] written, or the
/// document removed when null.
Future<void> _configDrive(Map<String, Object>? fields) async {
  final rest = Dio(BaseOptions(
    baseUrl: 'http://${ApiService.emulatorHost}:${ApiService.firestorePort}'
        '/v1/projects/${DefaultFirebaseOptions.currentPlatform.projectId}'
        '/databases/(default)/documents',
    headers: {'Authorization': 'Bearer owner'},
    validateStatus: (_) => true,
  ));
  if (fields == null) {
    await rest.delete('/config/drive');
  } else {
    final r = await rest.patch('/config/drive', data: {'fields': fields});
    expect(r.statusCode, 200, reason: 'config/drive: ${r.data}');
  }
}

Future<void> _seedNotionService() async {
  final rest = Dio(BaseOptions(
    baseUrl: 'http://${ApiService.emulatorHost}:${ApiService.firestorePort}'
        '/v1/projects/${DefaultFirebaseOptions.currentPlatform.projectId}'
        '/databases/(default)/documents',
    headers: {'Authorization': 'Bearer owner'},
  ));
  final uid = FirebaseAuth.instance.currentUser!.uid;
  final now = {'timestampValue': DateTime.now().toUtc().toIso8601String()};
  Map<String, dynamic> str(String v) => {'stringValue': v};
  await rest.patch('/users/$uid/integrations/notion', data: {
    'fields': {
      'provider': str('notion'),
      'provider_email': str('reader@noteletter.test'),
      'status': str('connected'),
      'token_valid': {'booleanValue': true},
      'access_token': str('shot'),
      'auto_sync_enabled': {'booleanValue': false},
      'sync_frequency': str('daily'),
      'sync_preferred_hour': {'integerValue': '3'},
      'connected_at': now,
      'sync_config': {
        'mapValue': {
          'fields': {
            'folder_ids': {'arrayValue': {'values': <Object>[]}},
            'include_types': {
              'arrayValue': {
                'values': [str('notion')]
              }
            },
            'exclude_patterns': {'arrayValue': {'values': <Object>[]}},
          },
        },
      },
    },
  });
  const docs = [
    'seed-doc-pdf-complete',
    'seed-doc-article-complete',
    'seed-doc-yt-complete',
  ];
  for (var i = 0; i < docs.length; i++) {
    await rest.patch('/cloud_import_jobs/flutter-shot-notion-$i', data: {
      'fields': {
        'user_id': str(uid),
        'provider': str('notion'),
        'status': str('complete'),
        'provider_file_name': str('Notion page ${i + 1}'),
        'provider_file_id': str('p$i'),
        'mime_type': str('application/x-notion-page'),
        'document_id': str(docs[i]),
        'created_at': now,
      },
    });
  }
  await rest.patch('/cloud_import_jobs/flutter-shot-notion-w', data: {
    'fields': {
      'user_id': str(uid),
      'provider': str('notion'),
      'status': str('downloading'),
      'provider_file_name': str('Reading list'),
      'provider_file_id': str('pw'),
      'mime_type': str('application/x-notion-page'),
      'created_at': now,
    },
  });
}

/// A refused Ask turn (`ask-turn-failed`), everything else on the real wire.
class _RefuseAskTurn implements HttpClientAdapter {
  final HttpClientAdapter _real = IOHttpClientAdapter();

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    if (!options.uri.path.endsWith('/fn_ask_turn')) {
      return _real.fetch(options, requestStream, cancelFuture);
    }
    return ResponseBody.fromString(
        jsonEncode({
          'error': 'Unknown field(s): shelf. Accepted: limit, question, '
              'sourceTypes, tagId, threadId.',
          'error_code': 'UNKNOWN_KEYS',
          'request_id': 'hold-ask-turn-failed',
        }),
        400,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType]
        });
  }

  @override
  void close({bool force = false}) => _real.close(force: force);
}
