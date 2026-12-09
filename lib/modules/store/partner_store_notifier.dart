import 'dart:typed_data';

import '../../core/state.dart';
import 'models/partner_store.dart';
import 'store_api.dart';

/// State daftar toko milik mitra (Modul 2).
class PartnerStoreNotifier extends LoadNotifier<List<PartnerStore>> {
  int? _selectedStoreId;
  int _sessionEpoch = 0;

  List<PartnerStore> get stores => data ?? const [];

  PartnerStore? get selectedStore {
    final list = stores;
    if (list.isEmpty) return null;
    if (_selectedStoreId != null) {
      for (final s in list) {
        if (s.id == _selectedStoreId) return s;
      }
    }
    return list.first;
  }

  void selectStore(int id) {
    if (_selectedStoreId == id) return;
    _selectedStoreId = id;
    notifyListeners();
  }

  @override
  Future<List<PartnerStore>> fetch() => StoreApi.listStores();

  @override
  void commit(List<PartnerStore> result) {
    super.commit(result);
    if (result.isEmpty) {
      _selectedStoreId = null;
    } else if (_selectedStoreId == null ||
        !result.any((s) => s.id == _selectedStoreId)) {
      _selectedStoreId = result.first.id;
    }
  }

  void _upsert(PartnerStore store, {required int? selectionAtRequestStart}) {
    invalidate();
    final current = [...stores];
    final idx = current.indexWhere((s) => s.id == store.id);
    if (idx < 0) {
      current.add(store);
      _selectedStoreId = store.id;
    } else {
      current[idx] = store;
      if (_selectedStoreId == selectionAtRequestStart) {
        _selectedStoreId = store.id;
      }
    }
    data = current;
    error = null;
    notifyListeners();
  }

  Future<PartnerStore> saveStore({
    PartnerStore? existing,
    required Map<String, dynamic> payload,
    Uint8List? imageBytes,
    String? imageFileName,
  }) async {
    final epoch = _sessionEpoch;
    final selectionAtRequestStart = _selectedStoreId;
    final saved = existing == null
        ? await StoreApi.createStore(
            payload,
            imageBytes: imageBytes,
            imageFileName: imageFileName,
          )
        : await StoreApi.updateStore(
            existing.id,
            payload,
            imageBytes: imageBytes,
            imageFileName: imageFileName,
          );
    if (epoch == _sessionEpoch) {
      _upsert(saved, selectionAtRequestStart: selectionAtRequestStart);
    }
    return saved;
  }

  Future<PartnerStore> toggleOpen(PartnerStore store) async {
    final epoch = _sessionEpoch;
    final selectionAtRequestStart = _selectedStoreId;
    final updated = await StoreApi.toggleOpen(store);
    if (epoch == _sessionEpoch) {
      _upsert(updated, selectionAtRequestStart: selectionAtRequestStart);
    }
    return updated;
  }

  Future<PartnerStore> closePermanently(
    PartnerStore store,
    String confirmationName,
  ) async {
    final epoch = _sessionEpoch;
    final selectionAtRequestStart = _selectedStoreId;
    final updated = await StoreApi.closeStore(store.id, confirmationName);
    if (epoch == _sessionEpoch) {
      _upsert(updated, selectionAtRequestStart: selectionAtRequestStart);
    }
    return updated;
  }

  Future<void> deleteStore(PartnerStore store, String confirmationName) async {
    final epoch = _sessionEpoch;
    await StoreApi.deleteStore(store.id, confirmationName);
    if (epoch != _sessionEpoch) return;
    invalidate();
    final remaining = stores.where((s) => s.id != store.id).toList();
    data = remaining;
    _selectedStoreId = remaining.isEmpty ? null : remaining.first.id;
    notifyListeners();
  }

  @override
  void clear() {
    _sessionEpoch++;
    _selectedStoreId = null;
    super.clear();
  }
}
