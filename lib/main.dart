import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kDebugMode;
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'services/api_service.dart';
import 'services/share_config_channel.dart';
import 'services/share_intake.dart';
import 'services/analytics.dart';
import 'services/carplay.dart';
import 'services/now_playing.dart';
import 'package:provider/provider.dart';
import 'firebase_options.dart';
import 'guide/guide.dart';
import 'app.dart';
import 'app_providers.dart';
import 'router.dart';
import 'state/auth_notifier.dart';
import 'state/camera_sweep_host.dart';
import 'widgets/kit/kit_ground.dart';
import 'widgets/kit/kit_opening.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await _boot();

  // F-122: where the iOS share extension sends a DEBUG build's traffic — the
  // emulator this app is on, or nowhere (it then refuses). Release: a no-op.
  await ShareConfigChannel.publish();

  // INV-25(a). Both manifests ship analytics collection OFF, and this is the
  // only thing that turns it on — under the emulator or under `flutter test` it
  // returns without touching the SDK, so a development build measures nothing.
  // Awaited, not fired: the SDK queues nothing while collection is disabled.
  await Analytics.start();

  final authNotifier = AuthNotifier();
  final router = createRouter(authNotifier);
  attachAnalytics(router);
  LinkClearsOverlays(router).attach();
  // The app's player and the system's (component-kit §45, 5.102.0): iOS's
  // Now Playing and Android's media notification. Not awaited — a platform
  // that will not connect leaves Listen playing with no system entry, never
  // a launch that waits on it.
  unawaited(NowPlaying.connectSystem());
  // The car (features/carplay.md): before anything here that a screen would
  // wait for, since a car opens the app with no screen at all.
  if (defaultTargetPlatform == TargetPlatform.iOS) {
    unawaited(
      CarPlay(
        session: authNotifier,
        reader: () => authNotifier.user?.uid,
      ).start(),
    );
  }
  // The Guide's words (screens/guide.md): read now, so the Guide and *What can
  // I add?* draw on their first frame. Not awaited — a launch never waits on it.
  unawaited(Guide.load());
  // Android's share target (F-123): the share that launched the app, if any,
  // then each one that arrives while it runs.
  ShareIntake.instance.start(router);

  await KitGround.prepare();

  // Component kit §52: this launch draws the opening (`--dart-define=
  // NL_OPENING=off` leaves it out, for a run that shoots frames from the
  // first one).
  KitOpening.armed =
      const String.fromEnvironment('NL_OPENING', defaultValue: 'on') != 'off';

  runApp(
    MultiProvider(
      providers: appProviders(authNotifier),
      child: NoteLetterApp(router: router),
    ),
  );
}

/// The camera-roll sweep's background pass on Android when the app is NOT
/// running (F-125 S5c; features/camera-roll-sweep.md §5): WorkManager's job
/// starts an engine on this entrypoint, and it builds the sweep's host and
/// nothing else — no widgets, no frames, so nothing here waits on a frame.
/// The host attaches to the background channel as it does in the app, the
/// job asks it to run one pass, and stops this engine when the pass ends.
@pragma('vm:entry-point')
Future<void> sweepBackgroundMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  await _boot();
  CameraSweepHost.forApp(AuthNotifier(), observeLifecycle: false);
}

/// What every engine needs before anything reads Firebase: the app, the
/// prod guard, and the emulator wiring.
Future<void> _boot() async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  // Umbrella law 1: Firestore/Functions development runs against the emulator
  // suite, never prod `noteletter-7a111`. This client points at REAL PROD by
  // default and writes real counters, so the switch is compile-time
  // (`--dart-define=USE_EMULATOR=true`, per /emu) and cannot be flipped at
  // runtime by accident.
  //
  // And a DEBUG build without that switch refuses to boot. A bare `flutter run`
  // is the one command every newcomer reaches for, and it would land INV-03
  // counter writes on the production library of whoever is signed in — the
  // same counters a backfill has already corrected once. `tool/dev.sh` passes
  // the defines; `--dart-define=ALLOW_PROD=true` is the deliberate override
  // for the rare debug session that must see prod. Release builds are
  // untouched: this is a guard on development, not on the app.
  const allowProd = bool.fromEnvironment('ALLOW_PROD', defaultValue: false);
  if (kDebugMode && !ApiService.useEmulator && !allowProd) {
    throw StateError(
      'NoteLetter: a debug build is pointed at PROD noteletter-7a111. '
      'Run through tool/dev.sh (emulator, umbrella law 1), or pass '
      '--dart-define=ALLOW_PROD=true on purpose.',
    );
  }
  if (ApiService.useEmulator) {
    final host = ApiService.emulatorHost;
    FirebaseFirestore.instance.useFirestoreEmulator(
      host,
      ApiService.firestorePort,
    );
    await FirebaseAuth.instance.useAuthEmulator(host, ApiService.authPort);
    // No Storage redirect: this client has no firebase_storage dependency —
    // uploads go through signed GCS URLs minted by fn_create_upload_session
    // (INV-08), so there is no Storage SDK here to point anywhere.
    debugPrint(
      'NoteLetter: EMULATOR mode — $host (functions '
      '${ApiService.functionsPort}, firestore ${ApiService.firestorePort}, '
      'auth ${ApiService.authPort})',
    );
  }
}
