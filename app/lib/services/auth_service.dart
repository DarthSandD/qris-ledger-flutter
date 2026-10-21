/// Auth abstraction for the Akun UI.
///
/// The settings screen talks ONLY to [AuthService], never to Google or
/// Supabase directly, so widget tests can inject a fake and never touch
/// the network. The production implementation is [SupabaseGoogleAuthService]:
/// native Google account picker (google_sign_in) -> ID token -> Supabase
/// session via [SupabaseService.signInWithGoogleIdToken]. No Firebase,
/// no browser-redirect OAuth.
///
/// Local-first law: sign-in is OPTIONAL identity for future sync. Nothing
/// in the app is gated by it and no local (Hive) data moves behind it.
library;

import 'dart:async';

import 'package:google_sign_in/google_sign_in.dart';

import 'supabase_service.dart';

/// Outcome of a Google sign-in attempt. Cancellation is its own outcome
/// (not an error): the user changed their mind, so the UI stays silent.
enum GoogleSignInOutcome { success, cancelled, error }

class GoogleSignInResult {
  const GoogleSignInResult._(this.outcome, this.message);

  factory GoogleSignInResult.success() =>
      const GoogleSignInResult._(GoogleSignInOutcome.success, null);

  factory GoogleSignInResult.cancelled() =>
      const GoogleSignInResult._(GoogleSignInOutcome.cancelled, null);

  factory GoogleSignInResult.error(String message) =>
      GoogleSignInResult._(GoogleSignInOutcome.error, message);

  final GoogleSignInOutcome outcome;

  /// Bahasa error text, present only when [outcome] is error.
  final String? message;

  bool get isSuccess => outcome == GoogleSignInOutcome.success;
}

abstract class AuthService {
  /// True when Google sign-in can actually run: Supabase backend AND
  /// the Google web client ID are both configured (dart-define).
  bool get isGoogleConfigured;

  bool get isSignedIn;

  /// Email of the signed-in account, or null when signed out.
  String? get currentUserEmail;

  /// Emits the current account email (null = signed out) now and on
  /// every auth change, so the UI follows sign-in/sign-out live.
  Stream<String?> get userEmailStream;

  /// Runs the Google sign-in flow. Never throws: an unconfigured install
  /// returns an error result as a no-op, cancellation returns
  /// [GoogleSignInOutcome.cancelled].
  Future<GoogleSignInResult> signInWithGoogle();

  Future<void> signOut();
}

/// Production [AuthService]: google_sign_in + [SupabaseService].
class SupabaseGoogleAuthService implements AuthService {
  SupabaseGoogleAuthService._();
  static final SupabaseGoogleAuthService instance =
      SupabaseGoogleAuthService._();

  SupabaseService get _svc => SupabaseService.instance;

  bool _googleReady = false;

  @override
  bool get isGoogleConfigured => SupabaseConfig.isGoogleConfigured;

  @override
  bool get isSignedIn => _svc.isAuthed;

  @override
  String? get currentUserEmail => _svc.currentUserEmail;

  @override
  Stream<String?> get userEmailStream async* {
    // Current value first, then follow the Supabase auth stream.
    yield _svc.currentUserEmail;
    yield* _svc.authStateChanges.map((_) => _svc.currentUserEmail);
  }

  /// google_sign_in v7 requires a one-time initialize() carrying the
  /// web client ID as serverClientId before authenticate() can run.
  Future<void> _ensureGoogleReady() async {
    if (_googleReady) return;
    await GoogleSignIn.instance.initialize(
      serverClientId: SupabaseConfig.googleWebClientId,
    );
    _googleReady = true;
  }

  @override
  Future<GoogleSignInResult> signInWithGoogle() async {
    // Config guard: unconfigured install = calm no-op, never an exception.
    if (!isGoogleConfigured) {
      return GoogleSignInResult.error(
          'Masuk dengan Google belum dikonfigurasi.');
    }
    try {
      await _ensureGoogleReady();
      final account = await GoogleSignIn.instance.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        return GoogleSignInResult.error(
            'Masuk dengan Google gagal. Coba lagi.');
      }
      final err = await _svc.signInWithGoogleIdToken(idToken);
      if (err != null) return GoogleSignInResult.error(err);
      return GoogleSignInResult.success();
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) {
        return GoogleSignInResult.cancelled();
      }
      return GoogleSignInResult.error(
          'Masuk dengan Google gagal. Periksa koneksi.');
    } catch (_) {
      return GoogleSignInResult.error(
          'Masuk dengan Google gagal. Periksa koneksi.');
    }
  }

  @override
  Future<void> signOut() async {
    // Clear the Google account too, so the next sign-in shows the
    // account picker again instead of silently reusing the last account.
    try {
      if (_googleReady) await GoogleSignIn.instance.signOut();
    } catch (_) {}
    await _svc.signOut();
  }
}
