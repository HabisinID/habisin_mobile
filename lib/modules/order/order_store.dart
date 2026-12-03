import 'package:flutter/material.dart' show DateTimeRange;

import '../../core/services/api_service.dart';
import '../../core/state.dart';
import 'models/reservation.dart';
import 'order_api.dart';

/// Pesanan pembeli (Modul 7). Satu sumber data untuk Pesanan saya, tiket, dan ringkasan,
/// sehingga perubahan di satu halaman langsung terlihat di halaman lain.
class OrderStore extends LoadNotifier<List<Reservation>> {
  /// true = [data] berasal dari tiket yang tersimpan di perangkat, bukan dari server.
  bool offline = false;

  List<Reservation> get active =>
      [...?data?.where((o) => o.isActive)]..sort((a, b) => a.deadline.compareTo(b.deadline));
  List<Reservation> get history => [...?data?.where((o) => !o.isActive)];

  Reservation? byId(int id) => data?.where((o) => o.id == id).firstOrNull;

  @override
  Future<List<Reservation>> fetch() async {
    try {
      final orders = await OrderApi.list();
      offline = false;
      return orders;
    } on ApiException catch (e) {
      if (e.needsLogin) data = null; // jangan tampilkan pesanan akun lain/sesi lama
      if (!e.isOffline || data != null) rethrow;
      final saved = await TicketCache.load();
      if (saved.isEmpty) rethrow;
      offline = true;
      return saved;
    }
  }

  /// Masukkan atau ganti satu pesanan (mis. setelah dibuat, dibayar, atau dibaca ulang).
  void upsert(Reservation order) {
    final list = data;
    if (list == null) return; // daftar belum dimuat; akan dimuat saat tab Pesanan dibuka
    invalidate();
    final i = list.indexWhere((o) => o.id == order.id);
    data = i < 0 ? [order, ...list] : ([...list]..[i] = order);
    notifyListeners();
  }

  /// Baca ulang satu pesanan dari server dan perbarui daftar.
  /// null bila ada perubahan lokal (mis. pembatalan) selagi menunggu: jawaban itu sudah basi.
  Future<Reservation?> refreshOne(int id) async {
    final writes = _writes;
    final fresh = await OrderApi.get(id);
    // Batal/diambil: jangan tampilkan QR-nya lagi saat offline.
    if (fresh.status != OrderStatus.paid) await TicketCache.drop(id);
    if (writes != _writes) return null;
    upsert(fresh);
    return fresh;
  }

  int _writes = 0;

  /// Optimistic update: tampilan langsung "Dibatalkan", dikembalikan bila server menolak.
  Future<Reservation> cancel(Reservation order) =>
      _optimistic(order, () => upsert(order.withStatus(OrderStatus.cancelled)), () async {
        final cancelled = await OrderApi.cancel(order.id);
        await TicketCache.drop(order.id);
        return cancelled;
      });

  /// Optimistic update: langsung hilang dari riwayat, dikembalikan bila server menolak.
  Future<void> remove(Reservation order) => _optimistic(order, () {
        invalidate();
        data = [...?data?.where((o) => o.id != order.id)];
        notifyListeners();
      }, () async {
        await OrderApi.remove(order.id);
        return order;
      }, keep: false);

  Future<Reservation> _optimistic(
    Reservation order,
    void Function() preview,
    Future<Reservation> Function() request, {
    bool keep = true,
  }) async {
    final before = data;
    _writes++;
    preview();
    try {
      final result = await request();
      _writes++;
      if (keep) upsert(result);
      return result;
    } on ApiException {
      invalidate();
      data = before;
      notifyListeners();
      rethrow;
    }
  }

  @override
  void clear() {
    offline = false;
    TicketCache.clear();
    super.clear();
  }
}

/// Pesanan masuk mitra (Modul 7), dengan filter yang dipilih di halaman.
class PartnerOrderStore extends LoadNotifier<({List<Reservation> orders, int count, Map<String, int> counts})> {
  static const pageStep = 25;

  String status = 'paid';
  DateTimeRange? range;
  int pageSize = pageStep;

  @override
  Future<({List<Reservation> orders, int count, Map<String, int> counts})> fetch() async {
    try {
      String? iso(DateTime? d) => d?.toIso8601String().substring(0, 10);
      return await OrderApi.partnerOrders(
          status: status, limit: pageSize, from: iso(range?.start), to: iso(range?.end));
    } on ApiException catch (e) {
      if (e.needsLogin) data = null;
      rethrow;
    }
  }

  /// Ganti filter: data lama dibuang agar tidak tertukar dengan filter baru.
  void setFilter({String? status, DateTimeRange? range, bool clearRange = false}) {
    this.status = status ?? this.status;
    if (range != null || clearRange) this.range = range;
    pageSize = pageStep;
    data = null;
    error = null;
    load();
  }

  bool get canLoadMore => (data?.orders.length ?? 0) < (data?.count ?? 0);

  void loadMore() {
    pageSize += pageStep;
    load();
  }

  Future<void> cancel(Reservation order, String reason) async {
    await OrderApi.partnerCancel(order.id, reason);
    await load();
  }
}
