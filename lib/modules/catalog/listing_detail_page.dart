import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core/widgets/components.dart';
import '../map/store_detail_page.dart';
import '../order/order_summary_page.dart';
import '../order/order_ui.dart';
import 'catalog_store.dart';
import 'models/listing.dart';

/// Halaman Detail Produk Makanan Surplus (Modul 5, design.pen v8tPfY 2a–2f).
/// Menampilkan foto 4:3, harga & penghematan, countdown ambil, info kebersihan,
/// alamat + rute OSM, link ke halaman toko, dan sticky CTA pemesanan (Modul 7).
class ListingDetailPage extends StatelessWidget {
  const ListingDetailPage({super.key, required this.listing});

  final Listing listing;

  /// Buka halaman profil toko publik dari halaman detail produk.
  void _openStore(BuildContext context) {
    if (listing.storeId <= 0) {
      showMessage(context, 'Profil toko belum tersedia untuk makanan ini.');
      return;
    }
    Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => StoreDetailPage(storeId: listing.storeId, initialStoreName: listing.store),
      ),
    );
  }

  /// Buka halaman ringkasan pesanan (Modul 7), lalu segarkan stok saat kembali.
  void _openOrder(BuildContext context) {
    Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => OrderSummaryPage.create(listing)),
    ).then((_) {
      if (context.mounted) context.read<CatalogStore>().load();
    });
  }

  /// Buka rute menuju toko di OpenStreetMap lewat browser eksternal.
  Future<void> _openRoute(BuildContext context) async {
    final opened = await openOsmDirections(listing.latitude, listing.longitude);
    if (!opened && context.mounted) {
      showMessage(context, 'Tidak bisa membuka aplikasi peta.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final store = context.watch<CatalogStore>();
    final distanceText = store.distanceLabel(listing);
    final savingsAmount =
        listing.originalPrice > listing.price ? listing.originalPrice - listing.price : 0;

    return Scaffold(
      backgroundColor: c.bg,
      bottomNavigationBar: _buildStickyCta(context),
      body: LayoutBuilder(
        builder: (context, constraints) {
          // Layar lebar (>= 720px): 2 kolom (kiri foto + info utama, kanan ambil + kebersihan + lokasi)
          if (constraints.maxWidth >= wideBreakpoint) {
            return Scaffold(
              backgroundColor: c.bg,
              appBar: AppBar(title: Text(listing.name)),
              body: ResponsiveColumns(
                left: [
                  _buildHeroPhoto(context, showBackButton: false),
                  const SizedBox(height: AppSpace.lg),
                  _buildTitleAndPrice(context, distanceText, savingsAmount),
                  if (listing.description.isNotEmpty) ...[
                    const SizedBox(height: AppSpace.xl),
                    _buildDescriptionSection(context),
                  ],
                ],
                right: [
                  _buildPickupCard(context),
                  const SizedBox(height: AppSpace.lg),
                  _buildHygieneSection(context),
                  const SizedBox(height: AppSpace.lg),
                  _buildLocationSection(context),
                ],
                rightWidth: 380,
              ),
            );
          }

          // Layar ponsel (< 720px): persis denah design.pen Baris 2 (foto 4:3 penuh di atas + body gulir)
          return SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeroPhoto(context, showBackButton: true),
                Padding(
                  padding: const EdgeInsets.all(AppSpace.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildTitleAndPrice(context, distanceText, savingsAmount),
                      const SizedBox(height: AppSpace.xl),
                      _buildPickupCard(context),
                      if (listing.description.isNotEmpty) ...[
                        const SizedBox(height: AppSpace.xl),
                        _buildDescriptionSection(context),
                      ],
                      const SizedBox(height: AppSpace.xl),
                      _buildHygieneSection(context),
                      const SizedBox(height: AppSpace.xl),
                      _buildLocationSection(context),
                      const SizedBox(height: AppSpace.lg),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  /// Foto produk 4:3 dengan tombol kembali lingkaran putih 44px dan stiker harga di kiri bawah (2a).
  Widget _buildHeroPhoto(BuildContext context, {required bool showBackButton}) {
    final c = AppColors.of(context);
    final stickerKind = listing.isDonation
        ? StickerKind.free
        : listing.isUrgent
            ? StickerKind.urgent
            : StickerKind.price;
    final stickerLabel = listing.isDonation ? 'Gratis' : rupiah(listing.price);

    return ClipRRect(
      borderRadius: showBackButton ? BorderRadius.zero : BorderRadius.circular(AppRadius.md),
      child: AspectRatio(
        aspectRatio: 4 / 3,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Container(
              color: c.surface2,
              child: listing.image != null && listing.image!.isNotEmpty
                  ? Image.network(
                      listing.image!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) =>
                          Icon(Icons.fastfood_outlined, size: 56, color: c.textMuted),
                    )
                  : Icon(Icons.fastfood_outlined, size: 56, color: c.textMuted),
            ),
            if (showBackButton)
              Positioned(
                top: MediaQuery.paddingOf(context).top + 12,
                left: 16,
                child: Material(
                  color: AppColors.light.surface,
                  shape: const CircleBorder(),
                  elevation: 2,
                  child: IconButton(
                    tooltip: 'Kembali',
                    icon: const Icon(Icons.arrow_back, color: Color(0xFF14301F)),
                    onPressed: () => Navigator.pop(context),
                  ),
                ),
              ),
            // Stiker harga di kiri bawah foto (persis design.pen 2a)
            Positioned(
              left: 16,
              bottom: 14,
              child: Sticker(stickerLabel, kind: stickerKind),
            ),
          ],
        ),
      ),
    );
  }

  /// Nama toko (bisa diklik ke StoreDetailPage), jarak, judul 24/800, dan blok harga + hemat.
  Widget _buildTitleAndPrice(BuildContext context, String distanceText, int savingsAmount) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Baris toko + jarak (klik untuk membuka halaman profil toko 16a)
        InkWell(
          onTap: () => _openStore(context),
          borderRadius: BorderRadius.circular(AppRadius.sm),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.storefront_outlined, size: 16, color: c.primary),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    distanceText.isNotEmpty ? '${listing.store} · $distanceText' : listing.store,
                    style: t.bodyMedium?.copyWith(color: c.primary, fontWeight: FontWeight.w700),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Icon(Icons.chevron_right, size: 18, color: c.primary),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpace.xs),
        Text(listing.name, style: t.headlineSmall),
        const SizedBox(height: AppSpace.sm),

        // Blok harga: harga sekarang 24 mono + normal dicoret + persentase hemat
        Wrap(
          spacing: AppSpace.sm,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              listing.isDonation ? 'Gratis (Donasi)' : rupiah(listing.price),
              style: AppText.mono.copyWith(
                fontSize: 24,
                fontWeight: FontWeight.w700,
                color: listing.isDonation ? c.success : c.text,
              ),
            ),
            if (listing.originalPrice > 0 && !listing.isDonation)
              Text(
                rupiah(listing.originalPrice),
                style: AppText.mono.copyWith(
                  fontSize: 14,
                  color: c.textMuted,
                  decoration: TextDecoration.lineThrough,
                ),
              ),
          ],
        ),
        if (listing.discountPercent > 0 && savingsAmount > 0 && !listing.isDonation) ...[
          const SizedBox(height: 4),
          Text(
            'Hemat ${listing.discountPercent}% · kamu hemat ${rupiah(savingsAmount)} per porsi',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: c.primary),
          ),
        ],
      ],
    );
  }

  /// Kartu batas waktu pengambilan + Countdown + sisa porsi (berubah oranye saat < 30 menit, 2d).
  Widget _buildPickupCard(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final urgent = listing.isUrgent;
    final ratio = listing.pickupEnd != null ? (listing.timeLeft.inMinutes / 180).clamp(0.0, 1.0) : 1.0;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpace.lg),
      decoration: BoxDecoration(
        color: urgent ? c.warning.withValues(alpha: 0.12) : c.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: urgent ? c.warning : c.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpace.sm,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('Ambil sebelum ${listing.deadlineFormatted}', style: t.titleMedium),
              if (listing.pickupEnd != null) Countdown.fromDuration(listing.timeLeft),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          LinearProgressIndicator(
            value: ratio,
            minHeight: 4,
            color: urgent ? c.warning : c.primary,
          ),
          const SizedBox(height: AppSpace.sm),
          Text(
            listing.stock > 0 ? '${listing.stock} porsi tersisa' : 'Stok habis',
            style: t.bodySmall?.copyWith(
              color: listing.stock > 0 ? c.textMuted : c.error,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  /// Seksi deskripsi makanan ("Tentang makanan ini").
  Widget _buildDescriptionSection(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Tentang makanan ini', style: t.titleSmall),
        const SizedBox(height: AppSpace.xs),
        Text(listing.description, style: t.bodyMedium),
      ],
    );
  }

  /// Seksi "Kebersihan & penyimpanan" (4 baris ikon sesuai design.pen 2a).
  Widget _buildHygieneSection(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;

    final preparedLabel = listing.preparedAt != null
        ? '${relativeDay(listing.preparedAt!)} ${clock(listing.preparedAt!)} WIB'
        : 'Disiapkan hari ini';
    final packagingLabel =
        listing.packaging.isNotEmpty ? listing.packaging : 'Kemasan tertutup dari toko';
    final storageLabel =
        listing.storageNotes.isNotEmpty ? listing.storageNotes : 'Disimpan di etalase tertutup';
    final allergenLabel =
        listing.allergens.isNotEmpty ? listing.allergens : 'Tidak ada catatan alergen khusus';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpace.lg),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: c.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Kebersihan & penyimpanan', style: t.titleSmall),
          const SizedBox(height: AppSpace.md),
          _InfoIconRow(icon: Icons.schedule_outlined, label: 'Dibuat', value: preparedLabel),
          const SizedBox(height: AppSpace.sm),
          _InfoIconRow(icon: Icons.inventory_2_outlined, label: 'Kemasan', value: packagingLabel),
          const SizedBox(height: AppSpace.sm),
          _InfoIconRow(icon: Icons.kitchen_outlined, label: 'Disimpan', value: storageLabel),
          const SizedBox(height: AppSpace.sm),
          _InfoIconRow(
            icon: Icons.warning_amber_outlined,
            label: 'Mengandung',
            value: allergenLabel,
            highlight: listing.allergens.isNotEmpty,
          ),
        ],
      ),
    );
  }

  /// Seksi tempat pengambilan + tombol "Buka rute di OpenStreetMap".
  Widget _buildLocationSection(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final hasCoords = listing.latitude != 0.0 || listing.longitude != 0.0;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpace.lg),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: c.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Tempat ambil', style: t.titleSmall),
          const SizedBox(height: AppSpace.xs),
          Text(
            listing.address.isNotEmpty ? '${listing.store}, ${listing.address}' : listing.store,
            style: t.bodyMedium,
          ),
          if (listing.buyerNotes.isNotEmpty) ...[
            const SizedBox(height: AppSpace.xs),
            Text(listing.buyerNotes, style: t.bodySmall?.copyWith(color: c.textMuted)),
          ],
          const SizedBox(height: AppSpace.md),
          AppButton.secondary(
            'Buka rute di OpenStreetMap',
            icon: Icons.directions_outlined,
            expand: true,
            onPressed: hasCoords ? () => _openRoute(context) : null,
          ),
        ],
      ),
    );
  }

  /// Sticky CTA di bagian bawah layar (sesuai design.pen 2a/2b/2d).
  Widget _buildStickyCta(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;

    final note = listing.isDonation
        ? 'Donasi gratis · tanpa layar pembayaran'
        : listing.isUrgent
            ? 'Batas ambil < 30 menit · pesanan tidak bisa dibatalkan'
            : 'Tunjukkan kode klaim di kasir sebelum ${listing.deadlineFormatted}';

    final buttonLabel = !listing.isAvailable
        ? 'Stok Habis'
        : listing.isDonation
            ? 'Klaim gratis'
            : 'Pesan makanan ini';

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(top: BorderSide(color: c.divider)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              note,
              style: t.bodySmall?.copyWith(color: listing.isUrgent ? c.warning : c.textMuted),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            AppButton(
              buttonLabel,
              expand: true,
              icon: listing.isDonation ? Icons.volunteer_activism_outlined : Icons.shopping_bag_outlined,
              onPressed: listing.isAvailable ? () => _openOrder(context) : null,
            ),
          ],
        ),
      ),
    );
  }
}

/// Satu baris info berikon pada blok Kebersihan & penyimpanan.
class _InfoIconRow extends StatelessWidget {
  const _InfoIconRow({
    required this.icon,
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: highlight ? c.error : c.textMuted),
        const SizedBox(width: AppSpace.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: t.bodySmall?.copyWith(color: c.textMuted)),
              Text(
                value,
                style: t.bodyMedium?.copyWith(color: highlight ? c.error : c.text),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
