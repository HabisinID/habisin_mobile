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

  /// Hasil terakhir yang berasal dari simpanan perangkat (lihat [commit]).
  List<Reservation>? _cached;

  /// Pesanan yang sedang/sudah dihapus: GET yang tumpang tindih tidak boleh memunculkannya lagi.
  final _removed = <int>{};

  /// Naik saat [clear] (ganti akun): aksi akun sebelumnya tidak boleh mengubah data akun baru.
  int _account = 0;

  /// Baca terakhir per pesanan: jawaban yang lebih lama dari baca berikutnya diabaikan.
  final _reads = <int, int>{};

  /// Penanda akun saat ini; aksi yang selesai setelah ganti akun dibandingkan dengan ini.
  int get account => _account;

  @override
  Future<List<Reservation>> fetch() async {
    try {
      return await OrderApi.list();
    } on ApiException catch (e) {
      if (!e.isOffline || data != null) rethrow;
      final saved = await TicketCache.load();
      if (saved.isEmpty) rethrow;
      return _cached = saved;
    }
  }

  @override
  void commit(List<Reservation> result) {
    offline = identical(result, _cached);
    data = [...result.where((o) => !_removed.contains(o.id))];
  }

  /// Masukkan atau ganti satu pesanan (mis. setelah dibuat, dibayar, atau dibaca ulang).
  void upsert(Reservation order) {
    final list = data;
    if (list == null) return; // daftar belum dimuat; akan dimuat saat tab Pesanan dibuka
    if (_removed.contains(order.id)) return; // jawaban terlambat tidak boleh memunculkan pesanan terhapus
    invalidate();
    final i = list.indexWhere((o) => o.id == order.id);
    data = i < 0 ? [order, ...list] : ([...list]..[i] = order);
    notifyListeners();
  }

  /// Baca ulang satu pesanan dari server dan perbarui daftar.
  /// null bila ada perubahan lokal (mis. pembatalan) selagi menunggu: jawaban itu sudah basi.
  Future<Reservation?> refreshOne(int id) async {
    final writes = _writes, account = _account;
    final read = _reads[id] = (_reads[id] ?? 0) + 1;
    final fresh = await OrderApi.get(id);
    bool stale() => writes != _writes || read != _reads[id] || account != _account;
    if (stale()) return null;
    // Batal/diambil: jangan tampilkan QR-nya lagi saat offline.
    if (fresh.status != OrderStatus.paid) await TicketCache.drop(id);
    if (stale()) return null;
    upsert(fresh);
    return fresh;
  }

  int _writes = 0;

  /// Optimistic update: tampilan langsung "Dibatalkan", dikembalikan bila server menolak.
  Future<Reservation> cancel(Reservation order) {
    final account = _account;
    final preview = order.withStatus(OrderStatus.cancelled);
    return _optimistic(
      preview: () => upsert(preview),
      // Hanya bila yang tampil masih pratinjau ini. Data yang menggantinya (refreshOne, load) lebih baru: biarkan.
      rollback: () {
        if (identical(byId(order.id), preview)) upsert(order);
      },
      request: () async {
        final cancelled = await OrderApi.cancel(order.id);
        // Akun sudah berganti: cache itu milik akun baru, jangan disentuh.
        if (account == _account) await TicketCache.drop(order.id);
        return cancelled;
      },
    );
  }

  /// Optimistic update: langsung hilang dari riwayat, dikembalikan bila server menolak.
  Future<void> remove(Reservation order) {
    final index = data?.indexWhere((o) => o.id == order.id) ?? -1;
    return _optimistic(
      preview: () {
        _removed.add(order.id);
        invalidate();
        data = [...?data?.where((o) => o.id != order.id)];
        notifyListeners();
      },
      rollback: () {
        _removed.remove(order.id);
        final list = data;
        if (list == null || list.any((o) => o.id == order.id)) return;
        invalidate();
        data = [...list]..insert(index.clamp(0, list.length), order);
        notifyListeners();
      },
      request: () async {
        await OrderApi.remove(order.id);
        return order;
      },
      keep: false,
    );
  }

  /// Rollback hanya mengembalikan pesanan ini, jadi perubahan lain yang berjalan bersamaan tetap utuh.
  Future<Reservation> _optimistic({
    required void Function() preview,
    required void Function() rollback,
    required Future<Reservation> Function() request,
    bool keep = true,
  }) async {
    final account = _account;
    _writes++;
    preview();
    try {
      final result = await request();
      if (account == _account) {
        _writes++;
        if (keep) upsert(result);
      }
      return result;
    } on ApiException {
      if (account == _account) rollback();
      rethrow;
    }
  }

  @override
  void clear() {
    _account++;
    _removed.clear();
    _reads.clear();
    offline = false;
    TicketCache.clear();
    super.clear();
  }
}

/// Pesanan masuk mitra (Modul 7), dengan filter yang dipilih di halaman.
class PartnerOrderStore extends LoadNotifier<({List<Reservation> orders, int count, Map<String, int> counts})> {
  static const pageStep = 25;

  String status = 'paid';
  int? storeId;
  DateTimeRange? range;
  int pageSize = pageStep;

  @override
  Future<({List<Reservation> orders, int count, Map<String, int> counts})> fetch() async {
    String? iso(DateTime? d) => d?.toIso8601String().substring(0, 10);
    return OrderApi.partnerOrders(
      status: status,
      limit: pageSize,
      storeId: storeId,
      from: iso(range?.start),
      to: iso(range?.end),
    );
  }

  /// Ganti filter: data lama dibuang agar tidak tertukar dengan filter baru.
  void setFilter({
    String? status,
    int? storeId,
    bool clearStore = false,
    DateTimeRange? range,
    bool clearRange = false,
  }) {
    this.status = status ?? this.status;
    if (clearStore) {
      this.storeId = null;
    } else if (storeId != null) {
      this.storeId = storeId;
    }
    if (range != null || clearRange) this.range = range;
    pageSize = pageStep;
    data = null;
    error = null;
    load();
  }

  @override
  void clear() {
    storeId = null;
    range = null;
    status = 'paid';
    pageSize = pageStep;
    super.clear();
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
