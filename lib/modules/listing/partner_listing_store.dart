/// State inventaris makanan surplus milik Mitra (Modul 3) memakai Provider.
/// Mengelola CRUD listing, filter status (Tayang/Habis/Nonaktif/Semua), ubah stok, dan sold-out.
library;

import '../../core/services/api_service.dart';
import '../../core/state.dart';
import '../catalog/models/listing.dart';

/// Filter status inventaris mitra sesuai design.pen Baris 17 (QPWV9).
enum PartnerListingFilter { all, live, soldOut, inactive }

/// Provider utama Modul 3: satu sumber data untuk daftar inventaris dan form tambah/ubah.
class PartnerListingStore extends LoadNotifier<List<Listing>> {
  PartnerListingFilter filter = PartnerListingFilter.all;

  /// Ambil daftar inventaris milik mitra dari backend DRF (`GET /api/partner/listings`).
  @override
  Future<List<Listing>> fetch() => ApiService.instance.fetchPartnerListings();

  List<Listing> get allItems => data ?? const <Listing>[];

  /// Hitung jumlah listing per status untuk label chip filter.
  int countBy(PartnerListingFilter target) => allItems.where((e) => _matches(e, target)).length;

  /// Daftar listing yang sudah disaring sesuai chip status aktif.
  List<Listing> get filteredItems => allItems.where((e) => _matches(e, filter)).toList();

  /// Listing terbaru untuk fitur "Salin dari listing kemarin" di form tambah (design.pen ob72c).
  Listing? get latestItem => allItems.isNotEmpty ? allItems.first : null;

  bool _matches(Listing item, PartnerListingFilter target) => switch (target) {
        PartnerListingFilter.all => true,
        PartnerListingFilter.live => item.active && item.stock > 0 && !item.takenDown,
        PartnerListingFilter.soldOut => item.active && item.stock == 0 && !item.takenDown,
        PartnerListingFilter.inactive => !item.active || item.takenDown,
      };

  /// Ubah chip filter status aktif.
  void setFilter(PartnerListingFilter next) {
    if (filter == next) return;
    filter = next;
    notifyListeners();
  }

  /// Buat listing baru (`POST /api/partner/listings`) lalu segarkan daftar.
  Future<Listing> create(Map<String, dynamic> payload) async {
    final created = await ApiService.instance.createPartnerListing(payload);
    await load(); // Muat ulang agar urutan & status sinkron dengan server
    return created;
  }

  /// Perbarui data listing (`PATCH /api/partner/listings/<id>`) lalu segarkan daftar.
  Future<Listing> update(int id, Map<String, dynamic> payload) async {
    final updated = await ApiService.instance.updatePartnerListing(id, payload);
    await load();
    return updated;
  }

  /// Ubah stok cepat dari stepper `− N +` pada kartu (`PATCH /api/partner/listings/<id>`).
  Future<void> adjustStock(Listing item, int delta) async {
    final nextStock = (item.stock + delta).clamp(0, 999);
    if (nextStock == item.stock) return;
    await ApiService.instance.updatePartnerListing(item.id, {'stock': nextStock});
    await load();
  }

  /// Aktifkan atau nonaktifkan listing dari sakelar kartu (`PATCH /api/partner/listings/<id>`).
  Future<void> toggleActive(Listing item, bool nextActive) async {
    await ApiService.instance.updatePartnerListing(item.id, {'active': nextActive});
    await load();
  }

  /// Tandai listing habis (`POST /sold-out`) atau pulihkan kembali (`POST /undo-sold-out`).
  Future<void> toggleSoldOut(Listing item) async {
    final isSoldOut = item.stock == 0 || !item.active;
    if (isSoldOut) {
      await ApiService.instance.undoListingSoldOut(item.id);
    } else {
      await ApiService.instance.markListingSoldOut(item.id);
    }
    await load();
  }

  /// Hapus listing permanen (`DELETE /api/partner/listings/<id>`) lalu perbarui daftar.
  Future<void> remove(int id) async {
    await ApiService.instance.deletePartnerListing(id);
    await load();
  }
}
