import '../../core/services/api_service.dart';
import 'models/partner_store.dart';

/// Client HTTP untuk seluruh endpoint Onboarding Mitra & Geocoding Toko (Modul 2).
class StoreApi {
  static final _api = ApiService.instance;

  static String normalizeAddress(String address) => address.trim().replaceAll(RegExp(r'\s+'), ' ');

  static PartnerStore _parseStore(dynamic json) {
    if (json is! Map<String, dynamic>) {
      throw const ApiException('Format data toko dari server tidak sesuai.');
    }
    return PartnerStore.fromJson(json);
  }

  /// Cari koordinat alamat melalui endpoint geocoding Nominatim backend (`POST /api/partner/geocode`).
  static Future<GeocodeResponse> geocode(String address) async {
    final body = await _api.request('POST', 'partner/geocode', {
      'address': normalizeAddress(address),
    });
    if (body is! Map<String, dynamic>) {
      throw const ApiException('Format respons geocoding tidak sesuai.');
    }
    return GeocodeResponse.fromJson(body);
  }

  /// Ambil semua toko milik mitra (`GET /api/partner/stores`).
  static Future<List<PartnerStore>> listStores() async {
    final body = await _api.request('GET', 'partner/stores');
    if (body is! Map<String, dynamic> || body['stores'] is! List) {
      throw const ApiException('Format daftar toko dari server tidak sesuai.');
    }
    return (body['stores'] as List)
        .whereType<Map<String, dynamic>>()
        .map(PartnerStore.fromJson)
        .toList();
  }

  /// Ambil detail satu toko milik mitra (`GET /api/partner/stores/<id>`).
  static Future<PartnerStore> getStore(int id) async =>
      _parseStore(await _api.request('GET', 'partner/stores/$id'));

  /// Ambil toko utama mitra untuk kompatibilitas endpoint tunggal (`GET /api/partner/store`).
  static Future<PartnerStore?> getPrimaryStore() async {
    final body = await _api.request('GET', 'partner/store');
    if (body is! Map<String, dynamic>) {
      throw const ApiException('Format data toko dari server tidak sesuai.');
    }
    final raw = body['store'];
    if (raw == null) return null;
    return _parseStore(raw);
  }

  /// Daftarkan toko baru (`POST /api/partner/stores`).
  static Future<PartnerStore> createStore(Map<String, dynamic> payload) async =>
      _parseStore(await _api.request('POST', 'partner/stores', payload));

  /// Perbarui profil, lokasi, jadwal, atau status buka/tutup toko (`PATCH /api/partner/stores/<id>`).
  static Future<PartnerStore> updateStore(int id, Map<String, dynamic> payload) async =>
      _parseStore(await _api.request('PATCH', 'partner/stores/$id', payload));

  /// Tutup sementara atau aktifkan kembali toko (`PATCH /api/partner/stores/<id>`).
  static Future<PartnerStore> toggleOpen(PartnerStore store) =>
      updateStore(store.id, {'is_open': !store.isOpen});

  /// Tutup toko secara permanen dengan konfirmasi nama toko (`POST /api/partner/stores/<id>/close`).
  static Future<PartnerStore> closeStore(int id, String confirmationName) async =>
      _parseStore(await _api.request('POST', 'partner/stores/$id/close', {
        'confirmation_name': confirmationName,
      }));

  /// Hapus toko secara permanen dengan konfirmasi nama toko (`DELETE /api/partner/stores/<id>`).
  static Future<void> deleteStore(int id, String confirmationName) async {
    await _api.request('DELETE', 'partner/stores/$id', {
      'confirmation_name': confirmationName,
    });
  }
}
