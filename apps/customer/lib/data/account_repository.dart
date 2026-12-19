import 'package:shared_preferences/shared_preferences.dart';

import '../models/user.dart';

/// The signed-in user. This one is the sample account for running without the
/// backend (tests, `--dart-define=SAMPLE_DATA=true`): signing in needs no
/// email and only a "signed in" flag is stored on the device.
/// [SupabaseAccountRepository] is the real one.
class AccountRepository {
  static const _signedInKey = 'signed_in';
  static const _sampleUser = User(name: 'Алия', contact: 'aliya@example.com');

  /// True when signing in asks for an email and a password.
  bool get usesEmailSignIn => false;

  Future<User?> fetchCurrentUser() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_signedInKey) == true ? _sampleUser : null;
  }

  Future<User> signIn({String email = '', String password = ''}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_signedInKey, true);
    return _sampleUser;
  }

  Future<User> signUp({
    required String name,
    required String email,
    required String password,
  }) => signIn(email: email, password: password);

  Future<void> signOut() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_signedInKey);
  }

  Future<void> deleteAccount() async {
    await Future<void>.delayed(const Duration(milliseconds: 600));
    await signOut();
  }
}
