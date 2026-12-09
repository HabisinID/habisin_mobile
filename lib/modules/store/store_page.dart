import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../core/services/api_service.dart';
import '../../core/theme.dart';
import '../../core/widgets/components.dart';
import '../listing/partner_listing_store.dart';
import '../map/store_detail_page.dart';
import 'models/partner_store.dart';
import 'partner_store_notifier.dart';
import 'store_form_page.dart';

/// Halaman Profil Toko Mitra: daftar cabang, onboarding, edit, tutup sementara/permanen, dan hapus toko (Modul 2).
class StorePage extends StatefulWidget {
  const StorePage({super.key});

  @override
  State<StorePage> createState() => _StorePageState();
}

class _StorePageState extends State<StorePage> {
  bool _busyAction = false;

  @override
  void initState() {
    super.initState();
    final notifier = context.read<PartnerStoreNotifier>();
    if (notifier.data == null && !notifier.loading) {
      notifier.load();
    }
  }

  Future<void> _openForm({PartnerStore? store}) async {
    final saved = await Navigator.push<PartnerStore>(
      context,
      MaterialPageRoute(builder: (_) => StoreFormPage(store: store)),
    );
    if (saved == null || !mounted) return;
    await context.read<PartnerListingStore>().load();
  }

  Future<void> _toggleOpen(PartnerStore store) async {
    setState(() => _busyAction = true);
    try {
      final updated = await context.read<PartnerStoreNotifier>().toggleOpen(
        store,
      );
      if (!mounted) return;
      showMessage(
        context,
        updated.isOpen
            ? 'Toko kembali aktif.'
            : 'Toko ditutup sementara. Profil tetap dapat dilihat.',
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      showMessage(context, e.message);
    } catch (_) {
      if (!mounted) return;
      showMessage(context, 'Gagal mengubah status toko.');
    } finally {
      if (mounted) setState(() => _busyAction = false);
    }
  }

  Future<void> _confirmNameAction({
    required PartnerStore store,
    required String title,
    required String description,
    required String actionLabel,
    required Future<void> Function(String confirmationName) onConfirm,
  }) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ConfirmStoreNameDialog(
        storeName: store.name,
        title: title,
        description: description,
        actionLabel: actionLabel,
        onConfirm: onConfirm,
      ),
    );
  }

  Future<void> _closePermanently(PartnerStore store) async {
    await _confirmNameAction(
      store: store,
      title: 'Tutup toko permanen?',
      description:
          'Toko "${store.name}" akan ditutup permanen dan semua listing dinonaktifkan. Tindakan ini tidak bisa dibatalkan.',
      actionLabel: 'Tutup permanen',
      onConfirm: (name) async {
        await context.read<PartnerStoreNotifier>().closePermanently(
          store,
          name,
        );
        if (mounted) showMessage(context, 'Toko ditutup permanen.');
      },
    );
  }

  Future<void> _deleteStore(PartnerStore store) async {
    await _confirmNameAction(
      store: store,
      title: 'Hapus toko permanen?',
      description:
          'Profil dan lokasi "${store.name}" akan dihapus permanen. Untuk berhenti sementara, gunakan Tutup toko sementara.',
      actionLabel: 'Hapus toko',
      onConfirm: (name) async {
        await context.read<PartnerStoreNotifier>().deleteStore(store, name);
        if (mounted) showMessage(context, 'Toko berhasil dihapus.');
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final notifier = context.watch<PartnerStoreNotifier>();

    return Scaffold(
      appBar: AppBar(title: const Text('Profil Toko')),
      body: RefreshIndicator(
        onRefresh: notifier.load,
        child: _buildBody(context, notifier),
      ),
    );
  }

  Widget _buildBody(BuildContext context, PartnerStoreNotifier notifier) {
    if (notifier.loading && notifier.data == null) {
      return const StateView.loading();
    }

    if (notifier.error != null && notifier.data == null) {
      final err = notifier.error!;
      if (err.status == 403 &&
          err.message.toLowerCase().contains('disetujui')) {
        return ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            StateView(
              icon: Icons.hourglass_top_outlined,
              title: 'Menunggu persetujuan admin',
              message: err.message,
              action: 'Muat ulang status',
              onAction: notifier.load,
            ),
          ],
        );
      }
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [LoadError(err, onRetry: notifier.load)],
      );
    }

    final stores = notifier.stores;
    if (stores.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpace.lg),
        children: [
          StateView(
            icon: Icons.storefront_outlined,
            title: 'Belum ada toko terdaftar',
            message: 'Daftarkan profil, lokasi pin peta, dan jam buka tokomu agar pembeli mudah menemukannya.',
            action: 'Daftarkan toko',
            onAction: () => _openForm(),
          ),
        ],
      );
    }

    final store = notifier.selectedStore!;
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final schedule = store.effectiveSchedule();
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            AppSpace.lg,
            AppSpace.lg,
            AppSpace.lg,
            AppSpace.xxxl + bottomInset,
          ),
          children: [
            if (notifier.error != null) ErrorBand(notifier.error!.message),
            SectionHeader(
              'Toko saya (${stores.length})',
              action: '+ Tambah toko',
              onAction: _busyAction ? null : () => _openForm(),
            ),
            if (stores.length > 1) ...[
              const SizedBox(height: AppSpace.sm),
              Wrap(
                spacing: AppSpace.sm,
                runSpacing: AppSpace.sm,
                children: [
                  for (final item in stores)
                    AppChip(
                      '${item.name} · ${item.statusLabel}',
                      selected: item.id == store.id,
                      onSelected: (_) => notifier.selectStore(item.id),
                    ),
                ],
              ),
            ],
            const SizedBox(height: AppSpace.md),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpace.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            color: c.primaryTint,
                            borderRadius: BorderRadius.circular(AppRadius.md),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child:
                              store.profilePicture != null &&
                                  store.profilePicture!.isNotEmpty
                              ? Image.network(
                                  store.profilePicture!,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => Icon(
                                    Icons.storefront_outlined,
                                    color: c.primary,
                                    size: 28,
                                  ),
                                )
                              : Icon(
                                  Icons.storefront_outlined,
                                  color: c.primary,
                                  size: 28,
                                ),
                        ),
                        const SizedBox(width: AppSpace.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(store.name, style: t.titleLarge),
                              const SizedBox(height: 2),
                              Text(
                                [
                                  if (store.category.isNotEmpty) store.category,
                                  if (store.neighborhood.isNotEmpty)
                                    store.neighborhood,
                                  if (store.city.isNotEmpty) store.city,
                                ].join(' · '),
                                style: t.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpace.sm,
                            vertical: AppSpace.xs,
                          ),
                          decoration: BoxDecoration(
                            color: store.isPermanentlyClosed
                                ? c.errorTint
                                : store.isOpen
                                ? c.primaryTint
                                : c.surface2,
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                          ),
                          child: Text(
                            store.statusLabel,
                            style: t.labelSmall?.copyWith(
                              color: store.isPermanentlyClosed
                                  ? c.error
                                  : store.isOpen
                                  ? c.primary
                                  : c.textMuted,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpace.md),
                    Text(store.description, style: t.bodyMedium),
                    const Divider(height: AppSpace.xl),
                    Text('Alamat & Lokasi', style: t.titleMedium),
                    const SizedBox(height: AppSpace.xs),
                    Text(store.address, style: t.bodyMedium),
                    if (store.landmark.isNotEmpty) ...[
                      const SizedBox(height: AppSpace.xs),
                      Text('Patokan: ${store.landmark}', style: t.bodySmall),
                    ],
                    const SizedBox(height: AppSpace.md),
                    Container(
                      height: 180,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        border: Border.all(color: c.divider),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Stack(
                        children: [
                          FlutterMap(
                            // Key berbasis id & koordinat agar peta otomatis bergeser saat pindah toko atau edit pin
                            key: ValueKey(
                              'store-map-${store.id}-${store.latitude}-${store.longitude}',
                            ),
                            options: MapOptions(
                              initialCenter: LatLng(
                                store.latitude,
                                store.longitude,
                              ),
                              initialZoom: 16.0,
                              interactionOptions: const InteractionOptions(
                                flags: InteractiveFlag.none,
                              ),
                            ),
                            children: [
                              TileLayer(
                                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                                userAgentPackageName:
                                    'com.habisin.habisin_mobile',
                              ),
                              MarkerLayer(
                                markers: [
                                  Marker(
                                    point: LatLng(
                                      store.latitude,
                                      store.longitude,
                                    ),
                                    width: 140,
                                    height: 44,
                                    alignment: Alignment.topCenter,
                                    child: const FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Sticker(
                                        'Pin toko',
                                        kind: StickerKind.selected,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          Positioned(
                            right: AppSpace.sm,
                            bottom: AppSpace.xs,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.light.surface.withValues(
                                  alpha: 0.9,
                                ),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                '© OpenStreetMap',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: AppColors.light.text,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpace.xs),
                    Text(
                      'Koordinat pin: ${store.latitude.toStringAsFixed(6)}, ${store.longitude.toStringAsFixed(6)}',
                      style: t.bodySmall,
                    ),
                    const Divider(height: AppSpace.xl),
                    Text('Jam Operasional', style: t.titleMedium),
                    const SizedBox(height: AppSpace.sm),
                    for (final day in schedule)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 84,
                              child: Text(day.dayName, style: t.bodyMedium),
                            ),
                            Expanded(
                              child: Text(
                                day.formatted,
                                style: t.bodyMedium?.copyWith(
                                  color: day.enabled ? c.text : c.textMuted,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: AppSpace.lg),
                    if (!store.isPermanentlyClosed) ...[
                      AppButton(
                        'Edit toko',
                        icon: Icons.edit_outlined,
                        expand: true,
                        onPressed: _busyAction
                            ? null
                            : () => _openForm(store: store),
                      ),
                      const SizedBox(height: AppSpace.sm),
                      AppButton.secondary(
                        store.isOpen
                            ? 'Tutup toko sementara'
                            : 'Aktifkan kembali toko',
                        expand: true,
                        loading: _busyAction,
                        onPressed: _busyAction
                            ? null
                            : () => _toggleOpen(store),
                      ),
                      const SizedBox(height: AppSpace.sm),
                    ],
                    AppButton.secondary(
                      'Lihat profil publik',
                      icon: Icons.open_in_new,
                      expand: true,
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => StoreDetailPage(
                            storeId: store.id,
                            initialStoreName: store.name,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (!store.isPermanentlyClosed) ...[
              const SizedBox(height: AppSpace.lg),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpace.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Tutup Permanen & Hapus Toko', style: t.titleMedium),
                      const SizedBox(height: AppSpace.xs),
                      Text(
                        'Menutup permanen menonaktifkan seluruh listing tanpa menghapus riwayat. Menghapus toko menghapus data toko jika tidak ada listing terkait.',
                        style: t.bodySmall,
                      ),
                      const SizedBox(height: AppSpace.md),
                      AppButton.secondary(
                        'Tutup toko permanen',
                        expand: true,
                        onPressed: _busyAction
                            ? null
                            : () => _closePermanently(store),
                      ),
                      const SizedBox(height: AppSpace.md),
                      AppButton.destructive(
                        'Hapus toko',
                        icon: Icons.delete_outline,
                        expand: true,
                        onPressed: _busyAction
                            ? null
                            : () => _deleteStore(store),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ConfirmStoreNameDialog extends StatefulWidget {
  const _ConfirmStoreNameDialog({
    required this.storeName,
    required this.title,
    required this.description,
    required this.actionLabel,
    required this.onConfirm,
  });

  final String storeName;
  final String title;
  final String description;
  final String actionLabel;
  final Future<void> Function(String confirmationName) onConfirm;

  @override
  State<_ConfirmStoreNameDialog> createState() =>
      _ConfirmStoreNameDialogState();
}

class _ConfirmStoreNameDialogState extends State<_ConfirmStoreNameDialog> {
  final _ctrl = TextEditingController();
  String? _error;
  bool _submitting = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await widget.onConfirm(_ctrl.text);
      if (mounted) Navigator.pop(context);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _error = e.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _error = 'Operasi gagal. Coba lagi.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final matches = _ctrl.text == widget.storeName;
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.description),
            const SizedBox(height: AppSpace.md),
            if (_error != null) ErrorBand(_error!),
            AppInput(
              label: 'Ketik "${widget.storeName}" untuk konfirmasi',
              controller: _ctrl,
              enabled: !_submitting,
              onChanged: (_) => setState(() => _error = null),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        AppButton.destructive(
          widget.actionLabel,
          loading: _submitting,
          onPressed: matches && !_submitting ? _submit : null,
        ),
      ],
    );
  }
}
