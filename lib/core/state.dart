import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../modules/auth/auth_store.dart';
import '../modules/catalog/catalog_store.dart';
import '../modules/listing/partner_listing_store.dart';
import '../modules/order/order_store.dart';
import '../modules/store/partner_store_notifier.dart';
import '../modules/verification/cashier_store.dart';
import 'services/api_service.dart';

/// Semua provider aplikasi. Tiap modul cukup menambah SATU baris di [providers]
/// (dan di [clearUserData] bila menyimpan data milik akun).
///
/// Pakai di halaman:
/// ```dart
/// final orders = context.watch<OrderStore>(); // ikut rebuild saat berubah
/// context.read<OrderStore>().load();           // memanggil aksi, tanpa rebuild
/// ```
class AppProviders extends StatelessWidget {
  const AppProviders({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => AuthStore()), // Modul 1
          ChangeNotifierProvider(create: (_) => PartnerStoreNotifier()), // Modul 2
          ChangeNotifierProvider(create: (_) => PartnerListingStore()), // Modul 3
          ChangeNotifierProvider(create: (_) => CatalogStore()), // Modul 4 & 5
          ChangeNotifierProvider(create: (_) => OrderStore()), // Modul 7
          ChangeNotifierProvider(create: (_) => PartnerOrderStore()), // Modul 7
          ChangeNotifierProvider(create: (_) => CashierStore()), // Modul 8
        ],
        child: child,
      );
}

/// Panggil setelah login/logout (Modul 1) agar data akun sebelumnya tidak terlihat akun berikutnya.
void clearUserData(BuildContext context) {
  context.read<PartnerStoreNotifier>().clear();
  context.read<PartnerListingStore>().clear();
  context.read<OrderStore>().clear();
  context.read<PartnerOrderStore>().clear();
  context.read<CashierStore>().clear();
}

/// Data dari API dengan tiga status yang selalu sama di semua modul:
/// memuat ([loading]), berhasil ([data]), atau gagal ([error]).
///
/// Turunkan kelas ini, isi [fetch], lalu panggil [load]. Data lama tetap ditampilkan
/// selama memuat ulang, dan [error] terisi bila pemuatan terakhir gagal.
abstract class LoadNotifier<T> extends ChangeNotifier {
  T? data;
  ApiException? error;
  bool loading = false;

  int _generation = 0;
  bool _disposed = false;

  @protected
  Future<T> fetch();

  /// Simpan hasil [fetch]. Hanya dipanggil untuk pemuatan terbaru, jadi aman untuk
  /// memperbarui state turunan (mis. penanda offline) di sini, bukan di [fetch].
  @protected
  void commit(T result) => data = result;

  /// Aman dipanggil dari `initState`/`didChangeDependencies`: pemberitahuan pertama
  /// ditunda sampai build selesai (memberi tahu di tengah build membuat Flutter error).
  Future<void> load() async {
    final generation = ++_generation;
    await Future<void>.microtask(() {});
    if (generation != _generation) return;
    loading = true;
    notifyListeners();
    try {
      final result = await fetch();
      if (generation != _generation) return;
      commit(result);
      error = null;
    } on ApiException catch (e) {
      if (generation != _generation) return;
      if (e.needsLogin) data = null; // jangan tampilkan data akun lain/sesi lama
      error = e;
    } finally {
      if (generation == _generation) {
        loading = false;
        notifyListeners();
      }
    }
  }

  /// Abaikan jawaban [load] yang dimulai sebelum perubahan lokal (mis. optimistic update),
  /// supaya data lama dari server tidak menimpa perubahan yang lebih baru.
  /// [loading] ikut dimatikan: pemuatan yang diabaikan tidak akan mematikannya sendiri.
  @protected
  void invalidate() {
    _generation++;
    loading = false;
  }

  void clear() {
    _generation++;
    data = null;
    error = null;
    loading = false;
    notifyListeners();
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
