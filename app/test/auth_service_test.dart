/// Auth config-guard tests — real services, no network, no dart-defines.
///
/// In the test environment SUPABASE_URL / SUPABASE_ANON_KEY /
/// GOOGLE_WEB_CLIENT_ID are all empty, so Google sign-in must report
/// itself unconfigured and a sign-in attempt must be a calm no-op
/// (error result), never an exception and never a platform call.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:qris_ledger/services/auth_service.dart';
import 'package:qris_ledger/services/supabase_service.dart';

void main() {
  test('config guard: Google sign-in unconfigured without dart-defines', () {
    expect(SupabaseConfig.isConfigured, isFalse);
    expect(SupabaseConfig.googleWebClientId, isEmpty);
    expect(SupabaseConfig.isGoogleConfigured, isFalse);
    expect(SupabaseGoogleAuthService.instance.isGoogleConfigured, isFalse);
  });

  test('config guard: unconfigured sign-in attempt is a no-op error', () async {
    final auth = SupabaseGoogleAuthService.instance;
    expect(auth.isSignedIn, isFalse);
    expect(auth.currentUserEmail, isNull);
    final result = await auth.signInWithGoogle();
    expect(result.outcome, GoogleSignInOutcome.error);
    expect(result.message, contains('belum dikonfigurasi'));
    // Still signed out, nothing exploded.
    expect(auth.isSignedIn, isFalse);
  });

  test('userEmailStream emits null first in local-only mode', () async {
    final first =
        await SupabaseGoogleAuthService.instance.userEmailStream.first;
    expect(first, isNull);
  });
}
