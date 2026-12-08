import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/services/api_service.dart';
import 'models/reservation.dart';

/// Endpoint Modul 7 (dan data tiket Modul 8).
class OrderApi {
  static final _api = ApiService.instance;

  static Reservation _parse(dynamic json) => Reservation.fromJson(json as Map<String, dynamic>);

  static Future<List<Reservation>> list() async {
    final epoch = TicketCache.epoch;
    try {
      final orders = [for (final o in await _api.request('GET', 'reservations') as List) _parse(o)];
      // Cache dikosongkan (logout/ganti akun) selagi request berjalan: jangan tulis ulang tiket akun lama.
      await TicketCache.save(orders.where((o) => o.status == OrderStatus.paid), since: epoch);
      return orders;
    } on ApiException catch (e) {
      // Sesi berakhir: tiket akun sebelumnya tidak boleh tertinggal di perangkat.
      // Request basi (dimulai sebelum clear) tidak boleh mengosongkan cache sesi yang lebih baru.
      if (e.needsLogin && TicketCache.epoch == epoch) await TicketCache.clear();
      rethrow;
    }
  }

  static Future<Reservation> get(int id) async => _parse(await _api.request('GET', 'reservations/$id'));

  static Future<ReservationPolicy> policy(int listingId) async => ReservationPolicy.fromJson(
      await _api.request('GET', 'listings/$listingId/reservation-policy') as Map<String, dynamic>);

  static Future<Reservation> create(int listingId, int quantity, String note) async => _parse(
      await _api.request('POST', 'reservations', {'listing_id': listingId, 'quantity': quantity, 'note': note}));

  static Future<Reservation> update(int id, {required int quantity, required String note}) async =>
      _parse(await _api.request('PATCH', 'reservations/$id', {'quantity': quantity, 'note': note}));

  /// Aman diulang: bila jawaban pertama hilang di jalan, status terbaru yang dipakai.
  static Future<Reservation> pay(int id) async {
    try {
      return _parse(await _api.request('POST', 'reservations/$id/pay'));
    } on ApiException catch (e) {
      if (e.status != 409) rethrow;
      final fresh = await get(id);
      if (fresh.status != OrderStatus.paid) rethrow;
      return fresh;
    }
  }

  static Future<Reservation> cancel(int id) async => _parse(await _api.request('POST', 'reservations/$id/cancel'));

  static Future<void> remove(int id) => _api.request('DELETE', 'reservations/$id');

  static Future<({List<Reservation> orders, int count, Map<String, int> counts})> partnerOrders({
    required String status,
    required int limit,
    int? storeId,
    String? from,
    String? to,
  }) async {
    // Server membatasi page_size 100; di atas itu ambil halaman berikutnya.
    // ponytail: refresh mengulang semua halaman yang sudah dimuat; ganti ke cursor bila daftarnya ribuan.
    final size = limit < 100 ? limit : 100;
    final orders = <Reservation>[];
    for (var page = 1;; page++) {
      final query = Uri(queryParameters: {
        'status': status,
        if (storeId != null) 'store_id': '$storeId',
        if (page > 1) 'page': '$page',
        'page_size': '$size',
        'from': ?from,
        'to': ?to,
      }).query;
      final json = await _api.request('GET', 'partner/orders?$query') as Map<String, dynamic>;
      orders.addAll([for (final o in json['results'] as List) _parse(o)]);
      final count = json['count'] as int;
      if (orders.length >= limit || page * size >= count) {
        return (orders: orders.take(limit).toList(), count: count, counts: (json['counts'] as Map).cast<String, int>());
      }
    }
  }

  static Future<Reservation> partnerCancel(int id, String reason) async =>
      _parse(await _api.request('POST', 'partner/reservations/$id/cancel', {'reason': reason}));
}

/// Tiket aktif disimpan di perangkat agar tetap bisa dibuka tanpa internet (desain 6g/7a).
class TicketCache {
  static const _key = 'habisin-active-tickets';

  /// Naik setiap [clear], agar hasil request yang dimulai sebelumnya tidak disimpan.
  static int epoch = 0;

  /// Panggil saat logout atau ganti akun (Modul 1), supaya tiket tidak terbawa ke akun lain.
  static Future<void> clear() async {
    epoch++;
    await (await SharedPreferences.getInstance()).remove(_key);
  }

  /// [since] = epoch saat data diambil; bila cache dikosongkan sejak itu, data tidak ditulis.
  static Future<void> save(Iterable<Reservation> paid, {int? since}) async {
    final at = since ?? epoch;
    final prefs = await SharedPreferences.getInstance();
    if (at != epoch) return;
    await prefs.setString(_key, jsonEncode([for (final o in paid) o.toJson()]));
  }

  /// Tiket dibatalkan atau sudah diambil: jangan tampilkan QR-nya lagi saat offline.
  static Future<void> drop(int id) async {
    final at = ++epoch; // daftar yang dimuat sebelumnya masih memuat tiket ini sebagai aktif
    await save((await load()).where((o) => o.id != id), since: at);
  }

  static Future<List<Reservation>> load() async {
    final raw = (await SharedPreferences.getInstance()).getString(_key);
    if (raw == null) return [];
    try {
      return [for (final o in jsonDecode(raw) as List) Reservation.fromJson(o as Map<String, dynamic>)];
    } catch (_) {
      return []; // simpanan dari versi lama yang tidak terbaca
    }
  }
}
