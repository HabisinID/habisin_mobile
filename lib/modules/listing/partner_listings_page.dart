import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/routes.dart';
import '../../core/services/api_service.dart';
import '../../core/theme.dart';
import '../../core/widgets/components.dart';
import '../auth/auth_store.dart';
import '../catalog/models/listing.dart';
import '../store/models/partner_store.dart';
import '../store/partner_store_notifier.dart';
import 'partner_listing_form_page.dart';
import 'partner_listing_store.dart';

/// Halaman Manajemen Produk Makanan Surplus Mitra (Modul 3, design.pen QPWV9 Baris 17).
/// Mendukung CRUD penuh: tambah, lihat inventaris, filter status, edit, ubah stok,
/// tandai habis/pulihkan, aktif/nonaktifkan, dan hapus.
/// Terintegrasi dengan Modul 1 (autentikasi, peran mitra, persetujuan admin)
/// dan Modul 2 (mitra wajib memiliki toko terdaftar & memilih `store_id`).
class PartnerListingsPage extends StatefulWidget {
  const PartnerListingsPage({super.key});

  @override
  State<PartnerListingsPage> createState() => _PartnerListingsPageState();
}

class _PartnerListingsPageState extends State<PartnerListingsPage> {
  // ID listing yang sedang memproses aksi (ubah stok / toggle / hapus) agar tidak double-tap
  final Set<int> _busyIds = {};

  /// ID user terakhir yang memuat data; digunakan untuk memuat ulang saat pergantian akun.
  int? _lastUserId;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(() {
      if (mounted) _loadAll();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Muat ulang bila akun berganti agar data akun sebelumnya tidak terbawa.
    final userId = context.read<AuthStore>().user?.id;
    if (userId != _lastUserId) {
      _lastUserId = userId;
      Future<void>.microtask(() {
        if (mounted) _loadAll();
      });
    }
  }

  /// Muat inventaris listing dan daftar toko milik mitra secara bersamaan.
  Future<void> _loadAll() async {
    final auth = context.read<AuthStore>();
    if (auth.user != null && !auth.user!.isPartner) return;

    await Future.wait([
      context.read<PartnerListingStore>().load(),
      context.read<PartnerStoreNotifier>().load(),
    ]);
  }

  /// Buka halaman Profil Toko (Modul 2) bila mitra belum punya toko terdaftar.
  Future<void> _openStoreOnboarding() async {
    await Navigator.pushNamed(context, AppRoutes.store);
    if (mounted) await _loadAll();
  }

  /// Jalankan aksi mutasi per item sambil menampilkan indikator sibuk dan pesan hasil/error.
  Future<void> _runItemAction(
    int id,
    Future<void> Function() action,
    String successMsg,
  ) async {
    setState(() => _busyIds.add(id));
    try {
      await action();
      if (!mounted) return;
      showMessage(context, successMsg);
    } on ApiException catch (e) {
      if (!mounted) return;
      showMessage(context, e.message);
    } catch (_) {
      if (!mounted) return;
      showMessage(context, 'Gagal memperbarui listing.');
    } finally {
      if (mounted) setState(() => _busyIds.remove(id));
    }
  }

  /// Buka halaman penuh Tambah atau Ubah Listing (design.pen ob72c / 17b).
  void _openForm({Listing? editing}) {
    final store = context.read<PartnerListingStore>();
    Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => PartnerListingFormPage(
          editing: editing,
          copySource: editing == null ? store.latestItem : null,
        ),
      ),
    );
  }

  /// Tampilkan dialog konfirmasi sebelum menghapus listing permanen.
  Future<void> _confirmDelete(Listing item) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus listing?'),
        content: Text(
          '"${item.name}" akan dihapus permanen dari daftar inventaris toko.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.of(ctx).error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _runItemAction(
      item.id,
      () => context.read<PartnerListingStore>().remove(item.id),
      '"${item.name}" berhasil dihapus.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final auth = context.watch<AuthStore>();
    final store = context.watch<PartnerListingStore>();
    final storeNotifier = context.watch<PartnerStoreNotifier>();
    final items = store.filteredItems;
    final activeStores = storeNotifier.stores
        .where((s) => !s.isPermanentlyClosed)
        .toList();
    final canCreate =
        auth.isAuthenticated &&
        auth.user!.isPartner &&
        store.error == null &&
        storeNotifier.error == null &&
        activeStores.isNotEmpty;

    return Scaffold(
      backgroundColor: c.bg,
      body: RefreshIndicator(
        onRefresh: _loadAll,
        child: Column(
          children: [
            // Header Kelola Listing + tombol Tambah (mempertahankan judul 'Kelola Listing' untuk widget test)
            Container(
              color: c.surface,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Kelola Listing', style: t.titleLarge),
                            const SizedBox(height: 2),
                            Text(
                              'Stok tersimpan otomatis · stok 0 jadi Habis',
                              style: t.bodySmall?.copyWith(color: c.textMuted),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: AppSpace.sm),
                      AppButton(
                        'Tambah',
                        icon: Icons.add,
                        onPressed: canCreate ? () => _openForm() : null,
                      ),
                    ],
                  ),
                  // Chip filter cabang toko bila mitra memiliki lebih dari 1 toko
                  if (store.stores.length > 1) ...[
                    const SizedBox(height: AppSpace.sm),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          AppChip(
                            'Semua toko',
                            icon: Icons.storefront_outlined,
                            selected: store.selectedStoreId == null,
                            onSelected: (_) => store.setStoreFilter(null),
                          ),
                          const SizedBox(width: AppSpace.sm),
                          for (final s in store.stores) ...[
                            AppChip(
                              s.name,
                              selected: store.selectedStoreId == s.id,
                              onSelected: (_) => store.setStoreFilter(s.id),
                            ),
                            const SizedBox(width: AppSpace.sm),
                          ],
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: AppSpace.md),

                  // Chip status bergulir horizontal (design.pen QPWV9)
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final entry in [
                          (PartnerListingFilter.all, 'Semua'),
                          (PartnerListingFilter.live, 'Tayang'),
                          (PartnerListingFilter.soldOut, 'Habis'),
                          (PartnerListingFilter.inactive, 'Nonaktif'),
                        ]) ...[
                          AppChip(
                            '${entry.$2} (${store.countBy(entry.$1)})',
                            selected: store.filter == entry.$1,
                            onSelected: (_) => store.setFilter(entry.$1),
                          ),
                          const SizedBox(width: AppSpace.sm),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),

            // Area daftar inventaris (1 kolom di HP, 2 kolom Grid di layar lebar)
            Expanded(
              child: _buildBody(
                context,
                auth,
                store,
                storeNotifier,
                activeStores,
                items,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    AuthStore auth,
    PartnerListingStore store,
    PartnerStoreNotifier storeNotifier,
    List<PartnerStore> activeStores,
    List<Listing> items,
  ) {
    if (auth.user != null && !auth.user!.isPartner) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: const [
          StateView(
            icon: Icons.lock_outline,
            title: 'Akses ditolak',
            message: 'Pengelolaan listing hanya tersedia untuk akun mitra.',
          ),
        ],
      );
    }

    if ((store.loading && store.data == null) ||
        (storeNotifier.loading && storeNotifier.data == null)) {
      return const StateView.loading();
    }

    final authErr = store.error ?? storeNotifier.error;
    if (authErr != null && store.data == null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [LoadError(authErr, onRetry: _loadAll)],
      );
    }

    if (!auth.isAuthenticated && store.data == null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          LoadError(
            const ApiException(
              'Authentication credentials were not provided.',
              status: 403,
            ),
            onRetry: _loadAll,
          ),
        ],
      );
    }

    // Mitra belum mendaftarkan toko: arahkan ke Profil Toko (Modul 2) sebelum bisa menambah listing.
    if (storeNotifier.data != null &&
        storeNotifier.stores.isEmpty &&
        store.allItems.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          StateView(
            icon: Icons.storefront_outlined,
            title: 'Daftarkan toko dulu',
            message: 'Kamu perlu mendaftarkan profil dan pin lokasi toko sebelum menambahkan makanan surplus.',
            action: 'Daftarkan toko',
            onAction: _openStoreOnboarding,
          ),
        ],
      );
    }

    if (storeNotifier.data != null &&
        activeStores.isEmpty &&
        store.allItems.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          StateView(
            icon: Icons.store_mall_directory_outlined,
            title: 'Semua toko sudah ditutup permanen',
            message: 'Tambahkan toko baru di Profil Toko untuk mulai menayangkan makanan surplus.',
            action: 'Buka Profil Toko',
            onAction: _openStoreOnboarding,
          ),
        ],
      );
    }

    if (store.error != null && store.allItems.isEmpty) {
      return LoadError(store.error!, onRetry: store.load);
    }
    if (items.isEmpty) {
      final isFiltered = store.filter != PartnerListingFilter.all;
      return StateView(
        icon: Icons.inventory_2_outlined,
        title: isFiltered
            ? 'Tidak ada listing di status ini'
            : 'Belum ada produk makanan surplus',
        message: isFiltered
            ? 'Pilih tab status lain atau tambahkan makanan surplus baru.'
            : 'Mulai tambahkan makanan surplus toko agar langsung tampil di peta pembeli.',
        action: isFiltered
            ? 'Lihat semua'
            : (activeStores.isNotEmpty ? 'Tambah listing' : 'Daftarkan toko'),
        onAction: isFiltered
            ? () => store.setFilter(PartnerListingFilter.all)
            : (activeStores.isNotEmpty
                  ? () => _openForm()
                  : _openStoreOnboarding),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= wideBreakpoint) {
          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1200),
              child: GridView.builder(
                padding: const EdgeInsets.all(16),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: 16,
                  mainAxisSpacing: 16,
                  mainAxisExtent: 204,
                ),
                itemCount: items.length,
                itemBuilder: (context, index) =>
                    _buildCard(context, items[index]),
              ),
            ),
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: items.length,
          separatorBuilder: (_, _) => const SizedBox(height: AppSpace.md),
          itemBuilder: (context, index) => _buildCard(context, items[index]),
        );
      },
    );
  }

  /// Kartu satu listing mitra (foto 56, nama, harga mono, sakelar aktif, stepper stok, aksi).
  Widget _buildCard(BuildContext context, Listing item) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final store = context.read<PartnerListingStore>();
    final busy = _busyIds.contains(item.id);
    final isSoldOut = item.stock == 0 || !item.active;

    return Container(
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: c.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Baris atas: foto 56x56 + info nama/harga + sakelar Tayang/Nonaktif
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.sm),
                child: Container(
                  width: 56,
                  height: 56,
                  color: c.surface2,
                  child: item.image != null && item.image!.isNotEmpty
                      ? Image.network(
                          item.image!,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => Icon(
                            Icons.fastfood_outlined,
                            size: 24,
                            color: c.textMuted,
                          ),
                        )
                      : Icon(
                          Icons.fastfood_outlined,
                          size: 24,
                          color: c.textMuted,
                        ),
                ),
              ),
              const SizedBox(width: AppSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      style: t.titleSmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      store.stores.length > 1
                          ? '${item.store} · ${item.category} · s.d. ${item.deadlineFormatted}'
                          : '${item.category} · s.d. ${item.deadlineFormatted}',
                      style: t.bodySmall?.copyWith(color: c.textMuted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          item.isDonation ? 'Gratis' : rupiah(item.price),
                          style: AppText.mono.copyWith(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: item.isDonation ? c.success : c.primary,
                          ),
                        ),
                        if (item.originalPrice > 0 && !item.isDonation)
                          Text(
                            rupiah(item.originalPrice),
                            style: AppText.mono.copyWith(
                              fontSize: 12,
                              color: c.textMuted,
                              decoration: TextDecoration.lineThrough,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              // Sakelar aktif/nonaktif listing
              Switch(
                value: item.active && !item.takenDown,
                onChanged: busy || item.takenDown
                    ? null
                    : (val) => _runItemAction(
                        item.id,
                        () => store.toggleActive(item, val),
                        val
                            ? '"${item.name}" diaktifkan.'
                            : '"${item.name}" dinonaktifkan.',
                      ),
              ),
            ],
          ),
          const Divider(height: AppSpace.lg),

          // Baris bawah: stepper ubah stok cepat (`− N +`) + tombol Tandai Habis, Ubah, Hapus
          Row(
            children: [
              // Stepper stok kompak
              Container(
                decoration: BoxDecoration(
                  color: c.bg,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  border: Border.all(color: c.divider),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Kurangi stok',
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints(
                        minWidth: 34,
                        minHeight: 34,
                      ),
                      icon: const Icon(Icons.remove, size: 16),
                      onPressed: busy || item.stock <= 0
                          ? null
                          : () => _runItemAction(
                              item.id,
                              () => store.adjustStock(item, -1),
                              'Stok "${item.name}" diperbarui.',
                            ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Text(
                        '${item.stock}',
                        style: AppText.mono.copyWith(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: item.stock == 0 ? c.error : c.text,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Tambah stok',
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints(
                        minWidth: 34,
                        minHeight: 34,
                      ),
                      icon: const Icon(Icons.add, size: 16),
                      onPressed: busy
                          ? null
                          : () => _runItemAction(
                              item.id,
                              () => store.adjustStock(item, 1),
                              'Stok "${item.name}" diperbarui.',
                            ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              // Tombol cepat Tandai Habis / Pulihkan
              TextButton(
                onPressed: busy
                    ? null
                    : () => _runItemAction(
                        item.id,
                        () => store.toggleSoldOut(item),
                        isSoldOut
                            ? '"${item.name}" dipulihkan.'
                            : '"${item.name}" ditandai habis.',
                      ),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 36),
                ),
                child: Text(
                  isSoldOut ? 'Pulihkan' : 'Habis',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: isSoldOut ? c.primary : c.warning,
                  ),
                ),
              ),
              TextButton(
                onPressed: busy ? null : () => _openForm(editing: item),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 36),
                ),
                child: const Text(
                  'Ubah',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
              IconButton(
                tooltip: 'Hapus listing',
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                icon: Icon(Icons.delete_outline, size: 18, color: c.error),
                onPressed: busy ? null : () => _confirmDelete(item),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
