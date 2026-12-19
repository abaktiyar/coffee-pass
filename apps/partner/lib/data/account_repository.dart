/// The barista's account. This one is the sample for running without the
/// backend (tests, `--dart-define=SAMPLE_DATA=true`): always signed in.
/// [SupabaseAccountRepository] is the real one.
class AccountRepository {
  bool get isSignedIn => true;

  /// Shown so the barista knows which account is in use.
  String get email => 'barista@example.com';

  Future<void> signIn({required String email, required String password}) async {}

  Future<void> signOut() async {}
}
