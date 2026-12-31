// F-44a — the signed-out surfaces against the reference: one error
// vocabulary, the router's signed-out routes, and the Google button on a build that is not set up for it.
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_app/router.dart';
import 'package:flutter_app/services/api_service.dart';
import 'package:flutter_app/services/auth_errors.dart';
import 'package:flutter_app/services/google_sign_in_setup.dart';
import 'package:flutter_app/site/signin_page.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

/// The BUNDLED faces — the test font draws every glyph a full em wide, and
/// would overflow what the real type fits at a phone's width.
Future<void> _loadFonts() async {
  const faces = {
    'Geist': ['Geist-Variable.ttf'],
    'Geist Mono': ['GeistMono-Regular.ttf', 'GeistMono-Medium.ttf'],
    'Source Serif 4': [
      'SourceSerif4-Variable.ttf',
      'SourceSerif4-Italic-Variable.ttf',
    ],
  };
  for (final e in faces.entries) {
    final loader = FontLoader(e.key);
    for (final f in e.value) {
      loader.addFont(rootBundle.load('assets/fonts/$f'));
    }
    await loader.load();
  }
}

void main() {
  setUpAll(_loadFonts);

  group('auth errors', () {
    // Client against client: the reference's MAP, read from its source, must
    // be this client's sentence for sentence. A copy that is only compared to
    // itself drifts the day either side is edited.
    test('every reference code has the reference sentence', () {
      final js =
          File('../NoteLetter-web/src/shared/authErrors.js').readAsStringSync();
      final pairs = RegExp(r"'auth/([a-z-]+)':\s*'([^']*)'").allMatches(js);
      expect(pairs.length, greaterThanOrEqualTo(11));
      for (final m in pairs) {
        expect(humanizeAuthCode(m.group(1)), m.group(2),
            reason: 'auth/${m.group(1)}');
      }
      final fallback = RegExp(r"\|\|\s*'([^']*)'").firstMatch(js)!.group(1);
      expect(humanizeAuthCode('something-new'), fallback);
    });

    // 5.128.0, ADR-321. The reset mail is one of our endpoints: its sentence
    // is shown as it came, and a request nothing answered has web's.
    test('a reset says what web says', () {
      final js =
          File('../NoteLetter-web/src/shared/authErrors.js').readAsStringSync();
      expect(js, contains("RESET_SAID = '$resetSaid'"));
      final unanswered = resetRefusal(const ApiException(0, 'a constant'));
      expect(js, contains("|| '$unanswered'"));
      expect(
          resetRefusal(const ApiException(502, 'The server said this.',
              serverSentence: true)),
          'The server said this.');
    });

    test('the SDK exception reaches the same sentence', () {
      expect(humanizeAuthError(FirebaseAuthException(code: 'wrong-password')),
          'Incorrect password.');
      expect(humanizeAuthError(const GoogleSignInNotSetUp()),
          'Google sign-in isn’t set up on this build.');
      expect(humanizeAuthError(StateError('x')),
          'Something went wrong. Please try again.');
    });
  });

  test('the router lets a signed-out reader stay on the signed-out routes', () {
    expect(signedOutRoutes, {'/landing', '/signin', '/start'});
  });

  testWidgets(
      'Continue with Google on an unconfigured build says so, and does not '
      'crash',
      // iOS and Android are both set up, so the unconfigured build is macOS's.
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      (tester) async {
    expect(GoogleSignInSetup.available, isFalse);
    tester.view.physicalSize = const Size(402 * 3, 874 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp.router(
        theme: AppTheme.light,
        routerConfig: GoRouter(routes: [GoRoute(path: '/', builder: (_, _) => const SignInPage())])));
    await tester.pump();
    final google = find.text('Continue with Google');
    await tester.ensureVisible(google);
    await tester.tap(google);
    await tester.pump();
    await tester.pump();
    expect(find.text(GoogleSignInSetup.notSetUp), findsOneWidget);
  });
}
