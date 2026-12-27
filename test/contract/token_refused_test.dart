// A request whose sign-in token cannot be fetched ANSWERS.
//
// The token is asked for inside the client's interceptor. When asking threw (an
// hour-old token with no signal, a session revoked elsewhere) nothing told the
// client, so the request was never sent, no timeout applied, and the control
// that asked ran until the app was killed. A confirmation could not be closed.
import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/services/api.dart';
import 'package:flutter_app/services/api_service.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit.dart';

class _Never implements HttpClientAdapter {
  int sent = 0;
  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    sent++;
    return ResponseBody.fromString('{}', 200);
  }

  @override
  void close({bool force = false}) {}
}

const _offline =
    'Could not connect to the server. Check your internet connection.';

/// What [call] came to, or 'still waiting'.
Future<Object?> _outcome(Future<Object?> Function() call) => call()
    .then<Object?>((v) => v, onError: (Object e) => e)
    .timeout(const Duration(seconds: 1), onTimeout: () => 'still waiting');

void main() {
  late _Never wire;
  void tokenThrows(Object e) =>
      ApiService.instance.tokenProvider = () async => throw e;

  setUp(() {
    wire = _Never();
    ApiService.instance.httpClientAdapter = wire;
  });
  tearDown(ApiService.instance.resetTestSeams);

  test('no signal to refresh it with: a failed connection, and nothing sent',
      () async {
    tokenThrows(FirebaseAuthException(code: 'network-request-failed'));
    for (final call in <Future<Object?> Function()>[
      () => Api.instance.searchNotes('grace'),
      () => Api.instance.deleteNote('n1'),
      () => Api.instance.updateDocument('d1', {'tagIds': <String>[]}),
      () => Api.instance.captureLink(mintCaptureId(), 'https://e.com', 'article'),
      () => Api.instance.captureNote(mintCaptureId(), 'Lentils.'),
    ]) {
      final e = await _outcome(call);
      expect(e, isA<ApiException>(), reason: '$e');
      expect(e, isNot(isA<UnauthorizedException>()));
      expect((e as ApiException).message, _offline);
    }
    expect(wire.sent, 0);
  });

  test('a session that is over is the expired session, as a 401 is', () async {
    for (final code in ['user-token-expired', 'user-disabled', 'user-not-found']) {
      tokenThrows(FirebaseAuthException(code: code));
      expect(await _outcome(() => Api.instance.searchNotes('grace')),
          isA<UnauthorizedException>(),
          reason: code);
      expect(
          await _outcome(() =>
              Api.instance.captureLink(mintCaptureId(), 'https://e.com', 'article')),
          isA<UnauthorizedException>(),
          reason: code);
    }
  });

  testWidgets('a confirmation says so, and can be closed', (tester) async {
    tokenThrows(FirebaseAuthException(code: 'network-request-failed'));
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => KitConfirm.show(
            context,
            title: 'Delete this note?',
            body: 'It is deleted for good.',
            confirmLabel: 'Delete note',
            cancelLabel: 'Keep it',
            onConfirm: () async {
              try {
                await Api.instance.deleteNote('n1');
                return null;
              } on ApiException catch (e) {
                return e.message;
              }
            },
          ),
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Delete note'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text(_offline), findsOneWidget);
    await tester.tap(find.text('Keep it'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Delete this note?'), findsNothing);
  });
}
