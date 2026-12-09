import 'dart:typed_data';

import '../../core/services/api_service.dart';
import 'models/user.dart';

/// Client HTTP untuk seluruh endpoint Autentikasi & Manajemen Pengguna (Modul 1).
class AuthApi {
  static final _api = ApiService.instance;

  static User _parseUser(dynamic json) {
    if (json is! Map<String, dynamic>) {
      throw const ApiException(
        'Format data pengguna dari server tidak sesuai.',
      );
    }
    return User.fromJson(json);
  }

  /// Cek ketersediaan dan validitas format username (`GET /api/auth/username?username=`).
  static Future<UsernameAvailability> checkUsername(String username) async {
    final encoded = Uri.encodeQueryComponent(username.trim());
    final body = await _api.request('GET', 'auth/username?username=$encoded');
    if (body is! Map<String, dynamic>) {
      throw const ApiException('Format respons cek username tidak sesuai.');
    }
    return UsernameAvailability.fromJson(body);
  }

  /// Masuk ke akun HABISIN (`POST /api/auth/login`).
  static Future<User> login({
    required String username,
    required String password,
  }) async {
    final body = await _api.request('POST', 'auth/login', {
      'username': username.trim(),
      'password': password,
    });
    return _parseUser(body);
  }

  /// Mendaftarkan akun Pembeli atau Mitra (`POST /api/auth/register`).
  static Future<User> register({
    required String name,
    required String username,
    required String email,
    required String password,
    required String role,
  }) async {
    final body = await _api.request('POST', 'auth/register', {
      'name': name.trim(),
      'username': username.trim(),
      'email': email.trim(),
      'password': password,
      'role': role,
    });
    return _parseUser(body);
  }

  /// Mengambil profil akun yang sedang masuk (`GET /api/auth/me`).
  static Future<User> me() async {
    final body = await _api.request('GET', 'auth/me');
    return _parseUser(body);
  }

  /// Memperbarui nama, email, atau foto profil (`PATCH /api/auth/me`, JSON atau multipart).
  static Future<User> updateProfile({
    required String name,
    required String email,
    bool removePicture = false,
    Uint8List? imageBytes,
    String? imageFileName,
  }) async {
    final payload = <String, dynamic>{
      'name': name.trim(),
      'email': email.trim(),
      if (removePicture && imageBytes == null) 'profile_picture': '',
    };
    final body = imageBytes != null
        ? await _api.requestMultipart(
            'PATCH',
            'auth/me',
            payload,
            fileBytes: imageBytes,
            fileName: imageFileName ?? 'profile.png',
            fileField: 'profile_picture',
          )
        : await _api.request('PATCH', 'auth/me', payload);
    return _parseUser(body);
  }

  /// Mengganti kata sandi pengguna (`POST /api/auth/password`).
  static Future<void> changePassword({
    required String oldPassword,
    required String newPassword,
    required String newPasswordConfirm,
  }) async {
    await _api.request('POST', 'auth/password', {
      'old_password': oldPassword,
      'new_password': newPassword,
      'new_password_confirm': newPasswordConfirm,
    });
  }

  /// Keluar dari sesi saat ini (`POST /api/auth/logout`).
  static Future<void> logout() async {
    try {
      await _api.request('POST', 'auth/logout');
    } on ApiException catch (e) {
      if (!e.needsLogin) rethrow;
    } finally {
      await _api.clearSession();
    }
  }

  /// Menghapus akun secara permanen (`DELETE /api/auth/me`).
  static Future<void> deleteAccount(String password) async {
    await _api.request('DELETE', 'auth/me', {'password': password});
    await _api.clearSession();
  }
}
