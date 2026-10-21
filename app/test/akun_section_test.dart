/// Akun section widget tests — fake [AuthService], no network.
///
/// Covers the three states the brief requires:
/// unconfigured (disabled button + calm note), signed out (working
/// "Masuk dengan Google"), signed in (email + "Keluar").
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qris_ledger/screens/akun_section.dart';
import 'package:qris_ledger/services/auth_service.dart';
import 'package:qris_ledger/theme.dart';

class FakeAuthService implements AuthService {
  FakeAuthService({this.configured = true, String? email}) : _email = email;

  final bool configured;
  String? _email;
  int signInCalls = 0;
  final _ctrl = StreamController<String?>.broadcast();

  @override
  bool get isGoogleConfigured => configured;

  @override
  bool get isSignedIn => _email != null;

  @override
  String? get currentUserEmail => _email;

  @override
  Stream<String?> get userEmailStream async* {
    yield _email;
    yield* _ctrl.stream;
  }

  @override
  Future<GoogleSignInResult> signInWithGoogle() async {
    signInCalls++;
    if (!configured) {
      return GoogleSignInResult.error(
          'Masuk dengan Google belum dikonfigurasi.');
    }
    _email = 'darren@example.com';
    _ctrl.add(_email);
    return GoogleSignInResult.success();
  }

  @override
  Future<void> signOut() async {
    _email = null;
    _ctrl.add(null);
  }
}

Widget _wrap(AuthService auth) => MaterialApp(
      theme: appTheme,
      home: Scaffold(body: AkunSection(auth: auth)),
    );

void main() {
  testWidgets('unconfigured: disabled Google button + calm note',
      (tester) async {
    final fake = FakeAuthService(configured: false);
    await tester.pumpWidget(_wrap(fake));
    await tester.pump();

    expect(find.text('Masuk dengan Google'), findsOneWidget);
    final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Masuk dengan Google'));
    expect(button.onPressed, isNull, reason: 'button must be disabled');
    expect(find.text('Masuk dengan Google belum dikonfigurasi.'),
        findsOneWidget);
    expect(find.text('Keluar'), findsNothing);
  });

  testWidgets('signed out: button signs in and UI flips to signed in',
      (tester) async {
    final fake = FakeAuthService(configured: true);
    await tester.pumpWidget(_wrap(fake));
    await tester.pump();

    expect(find.text('Belum masuk. Masuk dengan Google untuk menyiapkan '
        'sinkron ke perangkat lain. Tanpa masuk pun, Saku '
        'tetap berfungsi penuh dari HP ini.'), findsOneWidget);
    final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Masuk dengan Google'));
    expect(button.onPressed, isNotNull);

    await tester.tap(find.text('Masuk dengan Google'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(fake.signInCalls, 1);
    expect(find.text('darren@example.com'), findsOneWidget);
    expect(find.text('Keluar'), findsOneWidget);
    expect(find.text('Masuk dengan Google'), findsNothing);
  });

  testWidgets('signed in: email shown, Keluar signs back out',
      (tester) async {
    final fake = FakeAuthService(configured: true, email: 'darren@example.com');
    await tester.pumpWidget(_wrap(fake));
    await tester.pump();

    expect(find.text('Masuk sebagai'), findsOneWidget);
    expect(find.text('darren@example.com'), findsOneWidget);
    expect(find.text('Masuk dengan Google'), findsNothing);

    await tester.tap(find.text('Keluar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(fake.isSignedIn, isFalse);
    expect(find.text('Masuk dengan Google'), findsOneWidget);
    expect(find.text('Keluar'), findsNothing);
  });
}
