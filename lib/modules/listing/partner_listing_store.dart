/// State inventaris makanan surplus milik Mitra (Modul 3) memakai Provider.
/// Mengelola CRUD listing, filter status (Tayang/Habis/Nonaktif/Semua), ubah stok, dan sold-out.
/// Menggunakan [LoadNotifier] agar status 401/403, loading, dan pembersihan sesi sinkron dengan Modul 1.
library;

import 'dart:typed_data';

import '../../core/services/api_service.dart';
import '../../core/state.dart';
import '../catalog/models/listing.dart';
import '../catalog/models/store_detail.dart';

/// Filter status inventaris mitra sesuai design.pen Baris 17 (QPWV9).
enum PartnerListingFilter { all, live, soldOut, inactive }

/// Provider utama Modul 3: satu sumber data untuk daftar inventaris, multi-toko, dan form tambah/ubah.
class PartnerListingStore extends LoadNotifier<List<Listing>> {
  PartnerListingFilter filter = PartnerListingFilter.all;

  /// Token undo per listing dari `POST /sold-out`, dipakai saat memulihkan status habis.
  final Map<int, String> _undoTokens = {};

  /// Daftar toko milik mitra (`GET /api/partner/stores`) untuk pilihan multi-toko.
  List<StoreDetail> stores = const [];

  /// Filter cabang toko aktif (null = tampilkan semua toko).
  int? selectedStoreId;

  /// Ambil daftar toko dan inventaris milik mitra dari backend DRF.
  @override
  Future<List<Listing>> fetch() async {
    final results = await Future.wait<Object>([
      ApiService.instance.fetchPartnerListings(),
      ApiService.instance.fetchPartnerStores().catchError(
        (_) => const <StoreDetail>[],
      ),
    ]);
    final listings = results[0] as List<Listing>;
    final fetchedStores = results[1] as List<StoreDetail>;

    // Jika belum login (403 -> fetchedStores kosong), bentuk daftar toko dari listing demo agar UI multi-toko tetap bisa diuji
    if (fetchedStores.isNotEmpty) {
      stores = fetchedStores;
    } else {
      final seen = <int, StoreDetail>{};
      for (final item in listings) {
        if (item.storeId > 0 && !seen.containsKey(item.storeId)) {
          seen[item.storeId] = StoreDetail(
            id: item.storeId,
            name: item.store,
            description: '',
            address: item.address,
            openingTime: '',
            closingTime: '',
            latitude: item.latitude,
            longitude: item.longitude,
            isOpen: item.storeSummary?.isOpen ?? true,
          );
        }
      }
      stores = seen.values.toList();
    }

    // Reset filter toko jika toko terpilih sudah tidak ada
    if (selectedStoreId != null &&
        !stores.any((s) => s.id == selectedStoreId)) {
      selectedStoreId = null;
    }
    return listings;
  }

  List<Listing> get allItems => data ?? const <Listing>[];

  /// Alias seluruh inventaris tanpa filter (nama getter lama, dipakai modul lain & test integrasi).
  List<Listing> get listings => allItems;

  /// Daftar listing yang sudah disaring berdasarkan cabang toko (bila dipilih).
  List<Listing> get _storeScopedItems => selectedStoreId == null
      ? allItems
      : allItems.where((e) => e.storeId == selectedStoreId).toList();

  /// Hitung jumlah listing per status untuk label chip filter.
  int countBy(PartnerListingFilter target) =>
      _storeScopedItems.where((e) => _matches(e, target)).length;

  /// Daftar listing yang sudah disaring sesuai cabang toko dan chip status aktif.
  List<Listing> get filteredItems =>
      _storeScopedItems.where((e) => _matches(e, filter)).toList();

  /// Listing terbaru untuk fitur "Salin dari listing kemarin" di form tambah (design.pen ob72c).
  Listing? get latestItem =>
      _storeScopedItems.isNotEmpty ? _storeScopedItems.first : null;

  /// Ubah filter cabang toko (null = semua toko).
  void setStoreFilter(int? storeId) {
    if (selectedStoreId == storeId) return;
    selectedStoreId = storeId;
    notifyListeners();
  }

  bool _matches(Listing item, PartnerListingFilter target) => switch (target) {
    PartnerListingFilter.all => true,
    PartnerListingFilter.live =>
      item.active && item.stock > 0 && !item.takenDown,
    PartnerListingFilter.soldOut =>
      item.active && item.stock == 0 && !item.takenDown,
    PartnerListingFilter.inactive => !item.active || item.takenDown,
  };

  /// Ubah chip filter status aktif.
  void setFilter(PartnerListingFilter next) {
    if (filter == next) return;
    filter = next;
    notifyListeners();
  }

  /// Buat listing baru di satu atau beberapa toko sekaligus secara inklusif (`POST /api/partner/listings`).
  Future<List<Listing>> createForStores(
    List<int> storeIds,
    Map<String, dynamic> payload, {
    Uint8List? imageBytes,
    String? imageFileName,
  }) async {
    final targets = storeIds.isEmpty ? <int?>[null] : storeIds.cast<int?>();
    final created = <Listing>[];
    for (final sid in targets) {
      final body = <String, dynamic>{...payload, 'store_id': ?sid};
      created.add(
        await ApiService.instance.createPartnerListing(
          body,
          imageBytes: imageBytes,
          imageFileName: imageFileName,
        ),
      );
    }
    await load(); // Muat ulang inventaris sekali setelah semua toko selesai ditayangkan
    return created;
  }

  /// Buat listing baru (`POST /api/partner/listings`, JSON atau multipart foto) lalu segarkan daftar.
  Future<Listing> create(
    Map<String, dynamic> payload, {
    Uint8List? imageBytes,
    String? imageFileName,
  }) async {
    final created = await ApiService.instance.createPartnerListing(
      payload,
      imageBytes: imageBytes,
      imageFileName: imageFileName,
    );
    await load(); // Muat ulang agar urutan & status sinkron dengan server
    return created;
  }

  /// Perbarui data listing (`PATCH /api/partner/listings/<id>`, JSON atau multipart foto) lalu segarkan daftar.
  Future<Listing> update(
    int id,
    Map<String, dynamic> payload, {
    Uint8List? imageBytes,
    String? imageFileName,
  }) async {
    final updated = await ApiService.instance.updatePartnerListing(
      id,
      payload,
      imageBytes: imageBytes,
      imageFileName: imageFileName,
    );
    _undoTokens.remove(
      id,
    ); // Data berubah, token undo sold-out lama tidak berlaku lagi
    await load();
    return updated;
  }

  /// Ubah stok cepat dari stepper `− N +` pada kartu (`PATCH /api/partner/listings/<id>`).
  Future<void> adjustStock(Listing item, int delta) async {
    final nextStock = (item.stock + delta).clamp(0, 999);
    if (nextStock == item.stock) return;
    await ApiService.instance.updatePartnerListing(item.id, {
      'stock': nextStock,
    });
    await load();
  }

  /// Aktifkan atau nonaktifkan listing dari sakelar kartu (`PATCH /api/partner/listings/<id>`).
  Future<void> toggleActive(Listing item, bool nextActive) async {
    await ApiService.instance.updatePartnerListing(item.id, {
      'active': nextActive,
    });
    await load();
  }

  /// Tandai listing habis (`POST /sold-out`) atau pulihkan kembali (`POST /undo-sold-out`).
  /// Token undo disimpan agar pemulihan memakai token yang diterbitkan server.
  Future<void> toggleSoldOut(Listing item) async {
    final isSoldOut = item.stock == 0 || !item.active;
    if (isSoldOut) {
      final token = _undoTokens.remove(item.id);
      if (token != null) {
        await ApiService.instance.undoListingSoldOut(item.id, token: token);
      } else {
        await ApiService.instance.updatePartnerListing(item.id, {
          'active': true,
          if (item.stock == 0) 'stock': 1,
        });
      }
    } else {
      final token = await ApiService.instance.markListingSoldOut(item.id);
      if (token != null && token.isNotEmpty) {
        _undoTokens[item.id] = token;
      }
    }
    await load();
  }

  /// Hapus listing permanen (`DELETE /api/partner/listings/<id>`) lalu hapus dari daftar lokal.
  Future<void> remove(int id) async {
    await ApiService.instance.deletePartnerListing(id);
    _undoTokens.remove(id);
    invalidate(); // Abaikan load yang masih berjalan agar item terhapus tidak muncul kembali
    data = allItems.where((l) => l.id != id).toList();
    error = null;
    notifyListeners();
  }

  @override
  void clear() {
    _undoTokens.clear();
    super.clear();
  }
}
