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
import 'partner_listing_store.dart';

/// Halaman Manajemen Produk Makanan Surplus Mitra (Modul 3).
///
/// Terintegrasi dengan Modul 1 (autentikasi, peran mitra, persetujuan admin)
/// dan Modul 2 (mitra wajib memiliki toko terdaftar & memilih `store_id`).
class PartnerListingsPage extends StatefulWidget {
  const PartnerListingsPage({super.key});

  @override
  State<PartnerListingsPage> createState() => _PartnerListingsPageState();
}

class _PartnerListingsPageState extends State<PartnerListingsPage> {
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
    final userId = context.read<AuthStore>().user?.id;
    if (userId != _lastUserId) {
      _lastUserId = userId;
      Future<void>.microtask(() {
        if (mounted) _loadAll();
      });
    }
  }

  Future<void> _loadAll() async {
    final auth = context.read<AuthStore>();
    final listingStore = context.read<PartnerListingStore>();
    final storeNotifier = context.read<PartnerStoreNotifier>();

    if (auth.user != null && !auth.user!.isPartner) return;

    await Future.wait([
      listingStore.load(),
      storeNotifier.load(),
    ]);
  }

  Future<void> _openStoreOnboarding() async {
    await Navigator.pushNamed(context, AppRoutes.store);
    if (mounted) await _loadAll();
  }

  Future<void> _toggleSoldOut(Listing item) async {
    final isCurrentlySoldOut = item.stock == 0 || !item.active;
    final messenger = ScaffoldMessenger.of(context);
    final errorColor = AppColors.of(context).error;

    try {
      await context.read<PartnerListingStore>().toggleSoldOut(item);
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            isCurrentlySoldOut
                ? 'Status "${item.name}" berhasil dipulihkan menjadi aktif.'
                : '"${item.name}" ditandai habis (Sold Out).',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text('Gagal mengubah status: ${e.message}'),
          backgroundColor: errorColor,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: const Text('Gagal mengubah status listing.'),
          backgroundColor: errorColor,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _deleteListing(Listing item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Makanan Surplus?'),
        content: Text(
          'Apakah Anda yakin ingin menghapus "${item.name}" dari inventaris? Tindakan ini tidak dapat dibatalkan.',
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

    if (confirmed == true && mounted) {
      final messenger = ScaffoldMessenger.of(context);
      final errorColor = AppColors.of(context).error;

      try {
        await context.read<PartnerListingStore>().delete(item.id);
        if (!mounted) return;
        messenger.showSnackBar(
          SnackBar(
            content: Text('"${item.name}" berhasil dihapus dari inventaris.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      } on ApiException catch (e) {
        if (!mounted) return;
        messenger.showSnackBar(
          SnackBar(
            content: Text('Gagal menghapus: ${e.message}'),
            backgroundColor: errorColor,
            behavior: SnackBarBehavior.floating,
          ),
        );
      } catch (_) {
        if (!mounted) return;
        messenger.showSnackBar(
          SnackBar(
            content: const Text('Gagal menghapus listing.'),
            backgroundColor: errorColor,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  void _showFormDialog({Listing? existingItem}) {
    final storeNotifier = context.read<PartnerStoreNotifier>();
    final activeStores = storeNotifier.stores.where((s) => !s.isPermanentlyClosed).toList();
    if (activeStores.isEmpty) {
      showMessage(context, 'Daftarkan toko aktif terlebih dahulu di Profil Toko.');
      return;
    }

    int initialStoreId = activeStores.first.id;
    if (existingItem != null && activeStores.any((s) => s.id == existingItem.storeId)) {
      initialStoreId = existingItem.storeId;
    } else if (storeNotifier.selectedStore != null &&
        activeStores.any((s) => s.id == storeNotifier.selectedStore!.id && s.isOpen)) {
      initialStoreId = storeNotifier.selectedStore!.id;
    } else {
      final firstOpen = activeStores.where((s) => s.isOpen).firstOrNull;
      if (firstOpen != null) initialStoreId = firstOpen.id;
    }

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ListingFormSheet(
        existingItem: existingItem,
        stores: activeStores,
        initialStoreId: initialStoreId,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final auth = context.watch<AuthStore>();
    final listingStore = context.watch<PartnerListingStore>();
    final storeNotifier = context.watch<PartnerStoreNotifier>();

    final listings = listingStore.listings;
    final activeStores = storeNotifier.stores.where((s) => !s.isPermanentlyClosed).toList();
    final canCreate = auth.isAuthenticated &&
        auth.user!.isPartner &&
        listingStore.error == null &&
        storeNotifier.error == null &&
        activeStores.isNotEmpty;

    return Scaffold(
      backgroundColor: c.bg,
      body: RefreshIndicator(
        onRefresh: _loadAll,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.lg,
                AppSpace.lg,
                AppSpace.lg,
                AppSpace.sm,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Kelola Listing',
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${listings.length} produk di inventaris toko',
                          style: TextStyle(fontSize: 12, color: c.textMuted),
                        ),
                      ],
                    ),
                  ),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: c.primary,
                      foregroundColor: c.onPrimary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                    ),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Tambah'),
                    onPressed: canCreate ? () => _showFormDialog() : null,
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: _buildBody(context, auth, listingStore, storeNotifier, activeStores),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    AuthStore auth,
    PartnerListingStore listingStore,
    PartnerStoreNotifier storeNotifier,
    List<PartnerStore> activeStores,
  ) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;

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

    if ((listingStore.loading && listingStore.data == null) ||
        (storeNotifier.loading && storeNotifier.data == null)) {
      return const StateView.loading();
    }

    final authErr = listingStore.error ?? storeNotifier.error;
    if (authErr != null && listingStore.data == null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [LoadError(authErr, onRetry: _loadAll)],
      );
    }

    if (!auth.isAuthenticated && listingStore.data == null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          LoadError(
            const ApiException('Authentication credentials were not provided.', status: 403),
            onRetry: _loadAll,
          ),
        ],
      );
    }

    final listings = listingStore.listings;
    if (storeNotifier.data != null && storeNotifier.stores.isEmpty && listings.isEmpty) {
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

    if (storeNotifier.data != null && activeStores.isEmpty && listings.isEmpty) {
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

    if (listings.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          StateView(
            icon: Icons.inventory_2_outlined,
            title: 'Belum ada produk makanan surplus',
            message: 'Mulai tambahkan makanan surplus toko Anda untuk mengurangi limbah makanan.',
            action: activeStores.isNotEmpty ? 'Tambah Makanan Pertama' : 'Daftarkan toko',
            onAction: activeStores.isNotEmpty ? () => _showFormDialog() : _openStoreOnboarding,
          ),
        ],
      );
    }

    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
        AppSpace.lg,
        AppSpace.md,
        AppSpace.lg,
        AppSpace.xxl,
      ),
      itemCount: listings.length,
      separatorBuilder: (_, _) => const SizedBox(height: AppSpace.md),
      itemBuilder: (context, index) {
        final item = listings[index];
        final isSoldOut = item.stock == 0 || !item.active;

        return Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
            side: BorderSide(
              color: isSoldOut ? c.divider : c.border.withValues(alpha: 0.5),
            ),
          ),
          color: isSoldOut ? c.surface2.withValues(alpha: 0.5) : c.surface,
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                      child: Container(
                        width: 64,
                        height: 64,
                        color: c.surface2,
                        child: item.image != null && item.image!.isNotEmpty
                            ? Image.network(
                                item.image!,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => Icon(Icons.fastfood, color: c.textMuted),
                              )
                            : Icon(Icons.fastfood, color: c.textMuted),
                      ),
                    ),
                    const SizedBox(width: AppSpace.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: isSoldOut ? c.errorTint : c.primaryTint,
                                  borderRadius: BorderRadius.circular(AppRadius.sm),
                                ),
                                child: Text(
                                  isSoldOut ? 'Habis (Sold Out)' : 'Tersedia: ${item.stock} porsi',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: isSoldOut ? c.error : c.primary,
                                  ),
                                ),
                              ),
                              const Spacer(),
                              PopupMenuButton<String>(
                                icon: Icon(
                                  Icons.more_vert,
                                  size: 20,
                                  color: c.textMuted,
                                ),
                                onSelected: (action) {
                                  if (action == 'edit') {
                                    _showFormDialog(existingItem: item);
                                  } else if (action == 'toggle') {
                                    _toggleSoldOut(item);
                                  } else if (action == 'delete') {
                                    _deleteListing(item);
                                  }
                                },
                                itemBuilder: (ctx) => [
                                  const PopupMenuItem(
                                    value: 'edit',
                                    child: Row(
                                      children: [
                                        Icon(Icons.edit_outlined, size: 18),
                                        SizedBox(width: 8),
                                        Text('Edit Produk'),
                                      ],
                                    ),
                                  ),
                                  PopupMenuItem(
                                    value: 'toggle',
                                    child: Row(
                                      children: [
                                        Icon(
                                          isSoldOut ? Icons.replay_outlined : Icons.block_outlined,
                                          size: 18,
                                        ),
                                        const SizedBox(width: 8),
                                        Text(isSoldOut ? 'Batalkan Habis' : 'Tandai Habis'),
                                      ],
                                    ),
                                  ),
                                  PopupMenuItem(
                                    value: 'delete',
                                    child: Row(
                                      children: [
                                        Icon(
                                          Icons.delete_outline,
                                          size: 18,
                                          color: c.error,
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          'Hapus',
                                          style: TextStyle(color: c.error),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            item.name,
                            style: t.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              decoration: isSoldOut ? TextDecoration.lineThrough : null,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${item.store} · ${item.category}',
                            style: t.bodySmall?.copyWith(color: c.textMuted),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const Divider(height: AppSpace.lg),
                Row(
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.isDonation ? 'Donasi Gratis' : rupiah(item.price),
                          style: AppText.mono.copyWith(
                            fontSize: 16,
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
                    const Spacer(),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        side: BorderSide(
                          color: isSoldOut ? c.primary : c.urgency,
                        ),
                      ),
                      icon: Icon(
                        isSoldOut ? Icons.check_circle_outline : Icons.highlight_off,
                        size: 16,
                        color: isSoldOut ? c.primary : c.urgency,
                      ),
                      label: Text(
                        isSoldOut ? 'Aktifkan' : 'Tandai Habis',
                        style: TextStyle(
                          fontSize: 12,
                          color: isSoldOut ? c.primary : c.urgency,
                        ),
                      ),
                      onPressed: () => _toggleSoldOut(item),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ListingFormSheet extends StatefulWidget {
  const _ListingFormSheet({
    required this.existingItem,
    required this.stores,
    required this.initialStoreId,
  });

  final Listing? existingItem;
  final List<PartnerStore> stores;
  final int initialStoreId;

  @override
  State<_ListingFormSheet> createState() => _ListingFormSheetState();
}

class _ListingFormSheetState extends State<_ListingFormSheet> {
  static const List<String> _categories = [
    'Makanan berat',
    'Roti & kue',
    'Camilan',
    'Sehat',
    'Minuman',
    'Katering',
    'Kue basah',
    'Sayur & buah',
    'Lainnya',
  ];

  final _formKey = GlobalKey<FormState>();
  late final _nameCtrl = TextEditingController(text: widget.existingItem?.name ?? '');
  late final _descCtrl = TextEditingController(text: widget.existingItem?.description ?? '');
  late final _normalPriceCtrl = TextEditingController(
    text: widget.existingItem != null ? widget.existingItem!.originalPrice.toString() : '',
  );
  late final _priceCtrl = TextEditingController(
    text: widget.existingItem != null ? widget.existingItem!.price.toString() : '0',
  );
  late final _stockCtrl = TextEditingController(
    text: widget.existingItem != null ? widget.existingItem!.stock.toString() : '5',
  );
  late final _imageCtrl = TextEditingController(text: widget.existingItem?.image ?? '');
  late final _allergensCtrl = TextEditingController(text: widget.existingItem?.allergens ?? '');

  late String _category = _categories.contains(widget.existingItem?.category)
      ? widget.existingItem!.category
      : 'Roti & kue';
  late int _selectedStoreId = widget.initialStoreId;
  bool _isSubmitting = false;
  String? _formError;

  bool get _isEditing => widget.existingItem != null;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _normalPriceCtrl.dispose();
    _priceCtrl.dispose();
    _stockCtrl.dispose();
    _imageCtrl.dispose();
    _allergensCtrl.dispose();
    super.dispose();
  }

  PartnerStore get _selectedStore =>
      widget.stores.firstWhere((s) => s.id == _selectedStoreId, orElse: () => widget.stores.first);

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final store = _selectedStore;
    if (!store.isOpen) {
      setState(() => _formError = 'Toko "${store.name}" sedang ditutup sementara. Buka toko atau pilih toko yang aktif.');
      return;
    }

    setState(() {
      _isSubmitting = true;
      _formError = null;
    });

    final now = DateTime.now();
    final imageUrl = _imageCtrl.text.trim();
    final existing = widget.existingItem;

    final payload = <String, dynamic>{
      'store_id': _selectedStoreId,
      'name': _nameCtrl.text.trim(),
      'category': _category,
      'description': _descCtrl.text.trim(),
      'original_price': int.tryParse(_normalPriceCtrl.text) ?? 0,
      'price': int.tryParse(_priceCtrl.text) ?? 0,
      'stock': int.tryParse(_stockCtrl.text) ?? 1,
      if (imageUrl.isNotEmpty) 'image': imageUrl,
      'allergens': _allergensCtrl.text.trim(),
      'active': true,
      'prepared_at': (existing?.preparedAt ?? now).toIso8601String(),
      'pickup_start': (existing?.pickupStart ?? now).toIso8601String(),
      'pickup_end': (existing?.pickupEnd != null && existing!.pickupEnd!.isAfter(now)
              ? existing.pickupEnd!
              : now.add(const Duration(hours: 4)))
          .toIso8601String(),
    };

    final messenger = ScaffoldMessenger.of(context);
    final listingStore = context.read<PartnerListingStore>();
    try {
      if (_isEditing) {
        await listingStore.update(existing!.id, payload);
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Listing berhasil diperbarui!'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      } else {
        await listingStore.create(payload);
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Makanan surplus baru berhasil ditambahkan!'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      if (mounted) Navigator.pop(context);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _formError = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _formError = 'Gagal menyimpan listing.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadius.md)),
        boxShadow: AppShadow.e2,
      ),
      padding: EdgeInsets.fromLTRB(
        AppSpace.xl,
        AppSpace.lg,
        AppSpace.xl,
        MediaQuery.of(context).viewInsets.bottom + AppSpace.xl,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: AppSpace.md),
                  decoration: BoxDecoration(
                    color: c.divider,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Text(
                _isEditing ? 'Edit Makanan Surplus' : 'Tambah Makanan Surplus Baru',
                style: t.titleLarge,
              ),
              const SizedBox(height: AppSpace.xs),
              Text(
                'Pastikan toko aktif, batas waktu, dan harga diskon sudah sesuai.',
                style: t.bodySmall?.copyWith(color: c.textMuted),
              ),
              const SizedBox(height: AppSpace.lg),
              if (_formError != null) ErrorBand(_formError!),
              DropdownButtonFormField<int>(
                initialValue: _selectedStoreId,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: 'Toko Penjual *',
                  labelStyle: t.labelMedium,
                ),
                items: [
                  for (final s in widget.stores)
                    DropdownMenuItem(
                      value: s.id,
                      child: Text(
                        s.isOpen ? s.name : '${s.name} (Tutup sementara)',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: _isSubmitting
                    ? null
                    : (val) {
                        if (val != null) setState(() => _selectedStoreId = val);
                      },
              ),
              const SizedBox(height: AppSpace.md),
              AppInput(
                label: 'Nama Makanan *',
                controller: _nameCtrl,
                hint: 'Contoh: Roti Manis Cokelat Sisa Siang',
                enabled: !_isSubmitting,
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return 'Nama makanan wajib diisi';
                  if (v.trim().length > 60) return 'Maksimal 60 karakter';
                  return null;
                },
              ),
              const SizedBox(height: AppSpace.md),
              DropdownButtonFormField<String>(
                initialValue: _category,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: 'Kategori Makanan',
                  labelStyle: t.labelMedium,
                ),
                items: [
                  for (final cat in _categories) DropdownMenuItem(value: cat, child: Text(cat)),
                ],
                onChanged: _isSubmitting
                    ? null
                    : (val) {
                        if (val != null) setState(() => _category = val);
                      },
              ),
              const SizedBox(height: AppSpace.md),
              Row(
                children: [
                  Expanded(
                    child: AppInput(
                      label: 'Harga Normal (Rp) *',
                      controller: _normalPriceCtrl,
                      keyboardType: TextInputType.number,
                      hint: '20000',
                      enabled: !_isSubmitting,
                      validator: (v) {
                        final n = int.tryParse(v ?? '');
                        if (n == null || n < 0) return 'Nominal tidak valid';
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: AppSpace.md),
                  Expanded(
                    child: AppInput(
                      label: 'Harga Surplus / 0 (Rp) *',
                      controller: _priceCtrl,
                      keyboardType: TextInputType.number,
                      hint: '0 = Donasi',
                      enabled: !_isSubmitting,
                      validator: (v) {
                        final p = int.tryParse(v ?? '');
                        final n = int.tryParse(_normalPriceCtrl.text) ?? 0;
                        if (p == null || p < 0) return 'Nominal tidak valid';
                        if (p > 0 && n > 0 && p >= n) return 'Harus < harga normal';
                        return null;
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.md),
              AppInput(
                label: 'Stok Porsi Tersedia *',
                controller: _stockCtrl,
                keyboardType: TextInputType.number,
                hint: 'Jumlah porsi (misal 5)',
                enabled: !_isSubmitting,
                validator: (v) {
                  final s = int.tryParse(v ?? '');
                  if (s == null || s < 1) return 'Stok minimal 1 porsi';
                  return null;
                },
              ),
              const SizedBox(height: AppSpace.md),
              AppInput(
                label: 'Deskripsi Makanan *',
                controller: _descCtrl,
                hint: 'Kondisi makanan, alasan surplus, dll.',
                maxLines: 2,
                enabled: !_isSubmitting,
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Deskripsi wajib diisi' : null,
              ),
              const SizedBox(height: AppSpace.md),
              AppInput(
                label: 'Catatan Alergen (Opsional)',
                controller: _allergensCtrl,
                hint: 'Misal: Mengandung susu, kacang, telur',
                enabled: !_isSubmitting,
              ),
              const SizedBox(height: AppSpace.md),
              AppInput(
                label: _isEditing ? 'URL Foto Makanan' : 'URL Foto Makanan *',
                controller: _imageCtrl,
                hint: 'https://images.unsplash.com/...',
                enabled: !_isSubmitting,
                validator: (v) {
                  final url = (v ?? '').trim();
                  if (!_isEditing && url.isEmpty) {
                    return 'URL foto wajib diisi.';
                  }
                  if (url.isNotEmpty && !url.startsWith('http://') && !url.startsWith('https://')) {
                    return 'Gunakan URL HTTP/HTTPS.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppSpace.xl),
              AppButton(
                _isEditing ? 'Simpan Perubahan' : 'Tambah ke Inventaris',
                loading: _isSubmitting,
                expand: true,
                icon: _isEditing ? Icons.save : Icons.add_circle_outline,
                onPressed: _isSubmitting ? null : _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
