import '../../core/services/api_service.dart';
import '../../core/state.dart';
import '../catalog/models/listing.dart';

/// State inventaris makanan surplus milik mitra (Modul 3).
/// Menggunakan [LoadNotifier] agar status 401/403, loading, dan pembersihan sesi sinkron dengan Modul 1.
class PartnerListingStore extends LoadNotifier<List<Listing>> {
  final Map<int, String> _undoTokens = {};

  List<Listing> get listings => data ?? const [];

  @override
  Future<List<Listing>> fetch() => ApiService.instance.fetchPartnerListings();

  Future<Listing> create(Map<String, dynamic> payload) async {
    final created = await ApiService.instance.createPartnerListing(payload);
    await load();
    return created;
  }

  Future<Listing> update(int id, Map<String, dynamic> payload) async {
    final updated = await ApiService.instance.updatePartnerListing(id, payload);
    _undoTokens.remove(id);
    await load();
    return updated;
  }

  Future<void> delete(int id) async {
    await ApiService.instance.deletePartnerListing(id);
    _undoTokens.remove(id);
    invalidate();
    data = listings.where((l) => l.id != id).toList();
    error = null;
    notifyListeners();
  }

  Future<void> toggleSoldOut(Listing item) async {
    final isCurrentlySoldOut = item.stock == 0 || !item.active;
    if (isCurrentlySoldOut) {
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

  @override
  void clear() {
    _undoTokens.clear();
    super.clear();
  }
}
