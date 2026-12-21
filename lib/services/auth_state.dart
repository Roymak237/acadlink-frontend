import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models.dart';
import 'api_client.dart';

enum AuthStatus { loading, signedOut, signedIn }

/// Holds the logged-in user and token, and keeps the token across app restarts.
class AuthState extends ChangeNotifier {
  AuthState(this.api) {
    api.onUnauthorized = () {
      if (_status == AuthStatus.signedIn) signOut();
    };
  }

  static const _tokenKey = 'acadlink.token';

  final ApiClient api;
  AuthStatus _status = AuthStatus.loading;
  User? _user;

  AuthStatus get status => _status;
  User? get user => _user;
  bool get isAdmin => _user?.isAdmin ?? false;

  /// Restores a saved session on startup. A rejected token logs out,
  /// but a network error keeps the user on the login screen without wiping the token.
  Future<void> restore() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_tokenKey);
    if (saved == null) {
      _set(AuthStatus.signedOut, null);
      return;
    }
    api.token = saved;
    try {
      _set(AuthStatus.signedIn, await api.me());
    } on ApiException catch (e) {
      api.token = null;
      if (e.isUnauthorized) await prefs.remove(_tokenKey);
      _set(AuthStatus.signedOut, null);
    }
  }

  /// Signs in. When [remember] is false the session only lasts until the app
  /// is closed: the token is kept in memory and never written to storage.
  Future<void> signIn(String email, String password, {bool remember = true}) async {
    final (token, user) = await api.login(email.trim(), password);
    await _store(token, user, remember: remember);
  }

  Future<void> register(String name, String email, String password, {String? adminCode, bool remember = true}) async {
    final (token, user) = await api.register(name.trim(), email.trim(), password, adminCode: adminCode);
    await _store(token, user, remember: remember);
  }

  Future<void> signOut() async {
    api.token = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
    _set(AuthStatus.signedOut, null);
  }

  /// Replaces the cached user (e.g. after the profile name is edited).
  void updateUser(User user) => _set(AuthStatus.signedIn, user);

  Future<void> _store(String token, User user, {required bool remember}) async {
    api.token = token;
    final prefs = await SharedPreferences.getInstance();
    if (remember) {
      await prefs.setString(_tokenKey, token);
    } else {
      await prefs.remove(_tokenKey);
    }
    _set(AuthStatus.signedIn, user);
  }

  void _set(AuthStatus status, User? user) {
    _status = status;
    _user = user;
    notifyListeners();
  }
}
