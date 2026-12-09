import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart' show Uint8List, kIsWeb;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'api_http_client_stub.dart'
    if (dart.library.js_interop) 'api_http_client_web.dart' as api_http;

import '../../modules/catalog/models/listing.dart';
import '../../modules/catalog/models/store_detail.dart';

/// Error dari backend. [status] null = tidak ada jawaban (koneksi putus/timeout).
class ApiException implements Exception {
  const ApiException(this.message, {this.status, this.body});

  final String message;
  final int? status;
  final Object? body;

  bool get isOffline => status == null;
  bool get needsLogin => status == 401 || status == 403;

  @override
  String toString() => message;
}

/// Service HTTP terpadu untuk integrasi aplikasi mobile dengan backend Django REST Framework (DRF).
/// Menangani endpoint publik, otentikasi sesi, serta proteksi CSRF.
class ApiService {
  ApiService._();
  static final ApiService instance = ApiService._();

  // Default mengarah ke backend PWS; bisa diganti lokal lewat `--dart-define=API_URL=http://127.0.0.1:8000/api`
  static const String baseUrl = String.fromEnvironment(
    'API_URL',
    defaultValue: 'https://rozan-laudzai-habisin-backend.pws.cs.ui.ac.id/api',
  );
  static const String _sessionPrefsKey = 'habisin-session-cookies';

  // Cookie jar sederhana untuk menyimpan sesi dan CSRF token
  final Map<String, String> _cookies = {};
  String? _csrfToken;
  bool _sessionRestored = false;
  Future<void>? _restoreFuture;

  /// Ambil cookie format Header: `csrftoken=...; sessionid=...`
  String get _cookieHeader {
    if (_cookies.isEmpty) return '';
    return _cookies.entries.map((e) => '${e.key}=${e.value}').join('; ');
  }

  /// Muat cookie sesi tersimpan dari SharedPreferences (untuk login persisten di mobile).
  Future<void> restoreSession() {
    if (kIsWeb || _sessionRestored) return Future.value();
    return _restoreFuture ??= _doRestoreSession();
  }

  Future<void> _doRestoreSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_sessionPrefsKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        for (final entry in decoded.entries) {
          final k = entry.key.toString();
          final v = entry.value.toString();
          if (v.isNotEmpty) {
            _cookies[k] = v;
            if (k == 'csrftoken') _csrfToken = v;
          }
        }
      }
    } catch (_) {
      // Abaikan jika SharedPreferences belum tersedia (mis. unit test tanpa mock prefs).
    } finally {
      _sessionRestored = true;
      _restoreFuture = null;
    }
  }

  Future<void> _persistCookies() async {
    if (kIsWeb) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_cookies.isEmpty) {
        await prefs.remove(_sessionPrefsKey);
      } else {
        await prefs.setString(_sessionPrefsKey, jsonEncode(_cookies));
      }
    } catch (_) {
      // Abaikan jika SharedPreferences belum tersedia.
    }
  }

  /// Hapus cookie sesi & CSRF token lokal saat logout atau hapus akun.
  Future<void> clearSession() async {
    _cookies.clear();
    _csrfToken = null;
    _restoreFuture = null;
    await _persistCookies();
    _sessionRestored = false;
  }

  /// Simpan cookies dari response header `set-cookie`
  void _updateCookies(http.Response response) {
    final rawCookie = response.headers['set-cookie'];
    if (rawCookie == null || rawCookie.isEmpty) return;
    // Pisahkan hanya pada awal cookie baru (name=value) agar koma pada Expires=... tidak memecah header.
    final parts = rawCookie.split(RegExp(r',(?=\s*[^;=,\s]+=)'));
    var changed = false;
    for (final part in parts) {
      final segments = part.split(';');
      final pair = segments[0].trim();
      final eq = pair.indexOf('=');
      if (eq <= 0) continue;
      final name = pair.substring(0, eq).trim();
      final val = pair.substring(eq + 1).trim();
      final expired = val.isEmpty ||
          val == '""' ||
          segments.skip(1).any((s) => s.trim().toLowerCase() == 'max-age=0');
      if (expired) {
        if (_cookies.remove(name) != null) changed = true;
        if (name == 'csrftoken') _csrfToken = null;
      } else {
        if (_cookies[name] != val) changed = true;
        _cookies[name] = val;
        if (name == 'csrftoken') _csrfToken = val;
      }
    }
    if (changed) {
      unawaited(_persistCookies());
    }
  }

  /// Handshake CSRF token dari backend
  Future<String> ensureCsrfToken({bool forceRefresh = false}) async {
    if (_restoreFuture != null) await _restoreFuture;
    if (!forceRefresh && _csrfToken != null && _csrfToken!.isNotEmpty) {
      return _csrfToken!;
    }
    try {
      final uri = Uri.parse('$baseUrl/auth/csrf');
      final res = await client.get(uri, headers: _buildHeaders(isJson: false));
      _updateCookies(res);
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (data is Map && data['csrfToken'] != null) {
          _csrfToken = data['csrfToken'] as String;
        }
      }
    } catch (_) {
      // Abaikan error jaringan saat pra-handshake
    }
    return _csrfToken ?? '';
  }

  /// Header standar untuk setiap request (lewati Referer/Cookie di Web karena diblokir browser).
  Map<String, String> _buildHeaders({bool isJson = true}) {
    final headers = <String, String>{
      'Accept': 'application/json',
    };
    if (!kIsWeb) {
      headers['Referer'] = 'https://rozan-laudzai-habisin-backend.pws.cs.ui.ac.id/';
    }
    if (isJson) {
      headers['Content-Type'] = 'application/json';
    }
    if (!kIsWeb) {
      final cookie = _cookieHeader;
      if (cookie.isNotEmpty) {
        headers['Cookie'] = cookie;
      }
    }
    if (_csrfToken != null && _csrfToken!.isNotEmpty) {
      headers['X-CSRFToken'] = _csrfToken!;
    }
    return headers;
  }

  /// Client untuk [request]; diganti MockClient saat tes.
  http.Client client = api_http.createApiHttpClient();

  /// Request JSON umum yang memakai cookie sesi & CSRF yang sama. Dipakai Modul 7 & 8.
  /// Mengembalikan body JSON (null untuk 204) atau melempar [ApiException].
  Future<dynamic> request(String method, String path, [Map<String, dynamic>? data]) async {
    final http.Response response;
    try {
      if (_restoreFuture != null) await _restoreFuture;
      if (method != 'GET') await ensureCsrfToken().timeout(const Duration(seconds: 15));
      final req = http.Request(method, Uri.parse('$baseUrl/$path'))
        ..headers.addAll(_buildHeaders(isJson: data != null));
      if (data != null) req.body = jsonEncode(data);
      response = await client.send(req).then(http.Response.fromStream).timeout(const Duration(seconds: 15));
    } on Exception {
      // Pesan netral agar panduan pemulihan koneksi tetap akurat saat offline/timeout di semua platform
      throw const ApiException('Koneksi terputus. Periksa internet, lalu coba lagi.');
    }
    _updateCookies(response);

    Object? body;
    try {
      if (response.bodyBytes.isNotEmpty) body = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      // Halaman error HTML; ditangani sebagai body kosong di bawah.
    }
    if (response.statusCode >= 200 && response.statusCode < 300) return body;

    final message = switch (body) {
      {'detail': final Object detail} => '$detail',
      {'message': final Object message} => '$message',
      Map() when body.isNotEmpty => body.values.map((v) => v is List ? v.join(', ') : '$v').join('\n'),
      _ when response.statusCode == 404 => 'Layanan ini belum tersedia di server.',
      _ => 'Server bermasalah (status ${response.statusCode}). Coba lagi.',
    };
    throw ApiException(message, status: response.statusCode, body: body);
  }

  /// Request multipart/form-data untuk unggah file foto (mis. foto listing Modul 3).
  Future<dynamic> requestMultipart(
    String method,
    String path,
    Map<String, dynamic> fields, {
    required Uint8List fileBytes,
    required String fileName,
    String fileField = 'image_file',
  }) async {
    final http.Response response;
    try {
      await ensureCsrfToken().timeout(const Duration(seconds: 15));
      final req = http.MultipartRequest(method, Uri.parse('$baseUrl/$path'))
        ..headers.addAll(_buildHeaders(isJson: false));
      // Konversi semua field non-null menjadi string form-data
      for (final entry in fields.entries) {
        if (entry.value != null) req.fields[entry.key] = '${entry.value}';
      }
      req.files.add(http.MultipartFile.fromBytes(fileField, fileBytes, filename: fileName));
      response = await client.send(req).then(http.Response.fromStream).timeout(const Duration(seconds: 25));
    } on Exception {
      throw ApiException(
        kIsWeb
            ? 'Gagal mengakses API dari browser (diblokir CORS PWS). Jalankan di Android, iOS, atau macOS.'
            : 'Koneksi terputus saat mengunggah foto. Periksa internet, lalu coba lagi.',
      );
    }
    _updateCookies(response);

    Object? body;
    try {
      if (response.bodyBytes.isNotEmpty) body = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      // Halaman error HTML ditangani di bawah
    }
    if (response.statusCode >= 200 && response.statusCode < 300) return body;

    final message = switch (body) {
      {'detail': final Object detail} => '$detail',
      {'message': final Object message} => '$message',
      Map() when body.isNotEmpty => body.values.map((v) => v is List ? v.join(', ') : '$v').join('\n'),
      _ => 'Gagal mengunggah data (status ${response.statusCode}).',
    };
    throw ApiException(message, status: response.statusCode, body: body);
  }

  // ===========================================================================
  // Modul 5 & 4: Katalog Publik & Peta Sebaran Makanan
  // ===========================================================================

  /// Mengambil seluruh listing makanan aktif publik via `request()` agar ikut MockClient & timeout.
  Future<List<Listing>> fetchListings() async {
    final body = await request('GET', 'listings');
    try {
      if (body is List) {
        return body
            .whereType<Map<String, dynamic>>()
            .map(Listing.fromJson)
            .where((l) => !l.takenDown) // Sembunyikan listing yang diturunkan admin
            .toList();
      }
      return [];
    } catch (_) {
      throw const ApiException('Format data katalog dari server tidak sesuai.');
    }
  }

  /// Mengambil detail lengkap toko publik berdasarkan store ID (`GET /api/stores/<id>`).
  Future<StoreDetail> fetchStoreDetail(int storeId) async {
    final body = await request('GET', 'stores/$storeId');
    try {
      return StoreDetail.fromJson(body as Map<String, dynamic>);
    } catch (_) {
      throw const ApiException('Format data profil toko dari server tidak sesuai.');
    }
  }

  /// Mengambil listing makanan aktif milik toko tertentu (`GET /api/stores/<id>/listings`).
  Future<List<Listing>> fetchStoreListings(int storeId) async {
    final body = await request('GET', 'stores/$storeId/listings');
    try {
      if (body is List) {
        return body.whereType<Map<String, dynamic>>().map(Listing.fromJson).toList();
      }
      return [];
    } catch (_) {
      throw const ApiException('Format data makanan toko dari server tidak sesuai.');
    }
  }

  /// Mengambil ringkasan rating dan daftar ulasan toko (`GET /api/stores/<id>/reviews`).
  Future<StoreReviewOverview> fetchStoreReviews(int storeId) async {
    final body = await request('GET', 'stores/$storeId/reviews');
    try {
      return StoreReviewOverview.fromJson(body as Map<String, dynamic>);
    } catch (_) {
      throw const ApiException('Format data ulasan toko dari server tidak sesuai.');
    }
  }

  // ===========================================================================
  // Modul 3: Manajemen Produk Makanan Surplus (Mitra)
  // ===========================================================================

  /// Mengambil daftar cabang toko milik mitra (`GET /api/partner/stores`).
  Future<List<StoreDetail>> fetchPartnerStores() async {
    try {
      final body = await request('GET', 'partner/stores');
      final raw = body is Map ? body['stores'] : body;
      if (raw is List) {
        return raw.whereType<Map<String, dynamic>>().map(StoreDetail.fromJson).toList();
      }
      return [];
    } on ApiException catch (e) {
      if (e.needsLogin) return [];
      rethrow;
    }
  }

  /// Mengambil inventaris listing toko milik mitra (`GET /api/partner/listings`).
  Future<List<Listing>> fetchPartnerListings() async {
    final body = await request('GET', 'partner/listings');
    try {
      if (body is List) {
        return body.whereType<Map<String, dynamic>>().map(Listing.fromJson).toList();
      }
      return [];
    } catch (_) {
      throw const ApiException('Format data inventaris mitra dari server tidak sesuai.');
    }
  }

  /// Membuat listing makanan surplus baru (`POST /api/partner/listings`, JSON atau multipart foto).
  Future<Listing> createPartnerListing(
    Map<String, dynamic> data, {
    Uint8List? imageBytes,
    String? imageFileName,
  }) async {
    final body = imageBytes != null
        ? await requestMultipart(
            'POST',
            'partner/listings',
            data,
            fileBytes: imageBytes,
            fileName: imageFileName ?? 'listing.jpg',
          )
        : await request('POST', 'partner/listings', data);
    try {
      return Listing.fromJson(body as Map<String, dynamic>);
    } catch (_) {
      throw const ApiException('Format data listing baru dari server tidak sesuai.');
    }
  }

  /// Memperbarui listing makanan (`PATCH /api/partner/listings/<id>`, JSON atau multipart foto).
  Future<Listing> updatePartnerListing(
    int id,
    Map<String, dynamic> data, {
    Uint8List? imageBytes,
    String? imageFileName,
  }) async {
    final body = imageBytes != null
        ? await requestMultipart(
            'PATCH',
            'partner/listings/$id',
            data,
            fileBytes: imageBytes,
            fileName: imageFileName ?? 'listing.jpg',
          )
        : await request('PATCH', 'partner/listings/$id', data);
    try {
      return Listing.fromJson(body as Map<String, dynamic>);
    } catch (_) {
      throw const ApiException('Format data pembaruan listing dari server tidak sesuai.');
    }
  }

  /// Menghapus listing makanan (`DELETE /api/partner/listings/<id>`).
  Future<void> deletePartnerListing(int id) async {
    await request('DELETE', 'partner/listings/$id');
  }

  /// Menandai stok listing menjadi habis (`POST /api/partner/listings/<id>/sold-out`).
  /// Mengembalikan `undo_token` (jika ada) untuk pembatalan dalam 60 detik.
  Future<String?> markListingSoldOut(int id) async {
    final body = await request('POST', 'partner/listings/$id/sold-out');
    if (body is Map<String, dynamic>) {
      return body['undo_token'] as String?;
    }
    return null;
  }

  /// Membatalkan tanda habis (`POST /api/partner/listings/<id>/undo-sold-out`).
  Future<void> undoListingSoldOut(int id, {String? token}) async {
    await request('POST', 'partner/listings/$id/undo-sold-out', token != null ? {'token': token} : null);
  }
}
