import 'dart:async';
import 'dart:typed_data';

import '../../core/services/api_service.dart';
import '../../core/session.dart';
import '../../core/state.dart';
import '../order/order_api.dart';
import 'auth_api.dart';
import 'models/user.dart';

/// State terpusat untuk akun yang sedang login (Modul 1).
/// Mengsinkronkan [currentRole] di `core/session.dart` setelah login, registrasi, atau `GET /api/auth/me`.
class AuthStore extends LoadNotifier<User?> {
  bool _restored = false;
  int _accountGeneration = 0;
  bool _logoutPending = false;
  Future<void> _authTransition = Future<void>.value();

  User? get user => data;
  bool get isAuthenticated => data != null;

  @override
  Future<User?> fetch() => AuthApi.me();

  @override
  void commit(User? result) {
    data = result;
    if (result != null) {
      currentRole.value = result.appRole;
    }
  }

  /// Muat ulang sesi tersimpan saat aplikasi pertama kali dibuka tanpa menimpa peran manual bila belum login.
  Future<void> restoreSession() async {
    if (_restored) return;
    _restored = true;
    await ApiService.instance.restoreSession();
    final generation = _accountGeneration;
    try {
      final me = await AuthApi.me();
      if (generation != _accountGeneration) return;
      invalidate();
      commit(me);
      error = null;
      notifyListeners();
    } on ApiException catch (e) {
      if (generation != _accountGeneration) return;
      if (e.needsLogin && data != null) {
        invalidate();
        data = null;
        currentRole.value = Role.pembeli;
        notifyListeners();
      }
    }
  }

  /// Muat profil akun aktif; bila server menolak (401/403), kembali ke mode Tamu.
  Future<void> refreshProfile() async {
    await load();
    if (error != null && error!.needsLogin) {
      data = null;
      currentRole.value = Role.pembeli;
      notifyListeners();
    }
  }

  Future<User> login({required String username, required String password}) =>
      _serializeAuthTransition(
        () => _login(username: username, password: password),
      );

  Future<User> _login({
    required String username,
    required String password,
  }) async {
    _ensureAccountMutationAllowed();
    final generation = _accountGeneration;
    final loggedIn = await AuthApi.login(
      username: username,
      password: password,
    );
    if (generation != _accountGeneration || _logoutPending) return loggedIn;
    _accountGeneration++;
    await TicketCache.clear();
    invalidate();
    commit(loggedIn);
    error = null;
    notifyListeners();
    return loggedIn;
  }

  Future<User> register({
    required String name,
    required String username,
    required String email,
    required String password,
    required String role,
  }) => _serializeAuthTransition(
    () => _register(
      name: name,
      username: username,
      email: email,
      password: password,
      role: role,
    ),
  );

  Future<User> _register({
    required String name,
    required String username,
    required String email,
    required String password,
    required String role,
  }) async {
    _ensureAccountMutationAllowed();
    final generation = _accountGeneration;
    final created = await AuthApi.register(
      name: name,
      username: username,
      email: email,
      password: password,
      role: role,
    );
    if (generation != _accountGeneration || _logoutPending) return created;
    _accountGeneration++;
    await TicketCache.clear();
    invalidate();
    commit(created);
    error = null;
    notifyListeners();
    return created;
  }

  Future<User> updateProfile({
    required String name,
    required String email,
    bool removePicture = false,
    Uint8List? imageBytes,
    String? imageFileName,
  }) async {
    _ensureAccountMutationAllowed();
    final generation = _accountGeneration;
    final updated = await AuthApi.updateProfile(
      name: name,
      email: email,
      removePicture: removePicture,
      imageBytes: imageBytes,
      imageFileName: imageFileName,
    );
    if (generation != _accountGeneration) return updated;
    invalidate();
    commit(updated);
    error = null;
    notifyListeners();
    return updated;
  }

  Future<void> changePassword({
    required String oldPassword,
    required String newPassword,
    required String newPasswordConfirm,
  }) async {
    _ensureAccountMutationAllowed();
    await AuthApi.changePassword(
      oldPassword: oldPassword,
      newPassword: newPassword,
      newPasswordConfirm: newPasswordConfirm,
    );
  }

  Future<void> logout() => _serializeAuthTransition(_logout);

  Future<void> _logout() async {
    _logoutPending = true;
    _accountGeneration++;
    try {
      await AuthApi.logout();
    } finally {
      _accountGeneration++;
      try {
        await TicketCache.clear();
      } finally {
        invalidate();
        data = null;
        error = null;
        currentRole.value = Role.pembeli;
        _logoutPending = false;
        notifyListeners();
      }
    }
  }

  Future<void> deleteAccount(String password) =>
      _serializeAuthTransition(() => _deleteAccount(password));

  Future<void> _deleteAccount(String password) async {
    _ensureAccountMutationAllowed();
    await AuthApi.deleteAccount(password);
    _accountGeneration++;
    try {
      await TicketCache.clear();
    } finally {
      invalidate();
      data = null;
      error = null;
      currentRole.value = Role.pembeli;
      notifyListeners();
    }
  }

  Future<T> _serializeAuthTransition<T>(Future<T> Function() action) async {
    final previous = _authTransition;
    final next = Completer<void>();
    _authTransition = next.future;
    await previous;
    try {
      return await action();
    } finally {
      next.complete();
    }
  }

  void _ensureAccountMutationAllowed() {
    if (_logoutPending) throw StateError('Logout is still in progress.');
  }
}
