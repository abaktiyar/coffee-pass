import 'package:shared_preferences/shared_preferences.dart';

import '../models/user.dart';

/// The signed-in user. Until the backend exists, signing in uses a sample
/// account and only a "signed in" flag is stored on the device.
class AccountRepository {
  static const _signedInKey = 'signed_in';
  static const _sampleUser = User(name: 'Алия', phone: '+7 700 000 00 00');

  Future<User?> fetchCurrentUser() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_signedInKey) == true ? _sampleUser : null;
  }

  /// The real sign-in will be by phone number and SMS code.
  Future<User> signIn() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_signedInKey, true);
    return _sampleUser;
  }

  Future<void> signOut() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_signedInKey);
  }

  /// The real backend must delete the account and all its data.
  Future<void> deleteAccount() async {
    await Future<void>.delayed(const Duration(milliseconds: 600));
    await signOut();
  }
}
