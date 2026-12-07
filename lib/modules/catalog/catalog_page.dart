import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core/widgets/components.dart';
import 'catalog_store.dart';
import 'listing_detail_page.dart';
import 'models/listing.dart';

/// Halaman Katalog & Pencarian Makanan Surplus (Modul 5, design.pen A81HUB 1b, 1d, 1e & Desktop Grid).
/// Berbagi state pencarian, filter, dan lokasi GPS dengan MapPage melalui CatalogStore (Provider).
class CatalogPage extends StatefulWidget {
  const CatalogPage({super.key, this.onResetSearch});

  /// Callback opsional untuk mengosongkan kolom ketik di ExplorePage saat tombol reset ditekan.
  final VoidCallback? onResetSearch;

  @override
  State<CatalogPage> createState() => _CatalogPageState();
}

class _CatalogPageState extends State<CatalogPage> {
  @override
  void initState() {
    super.initState();
    final store = context.read<CatalogStore>();
    if (store.data == null && !store.loading) {
      store.load(); // Muat data listing sekali bila belum tersedia
    }
  }

  /// Buka halaman Detail Produk (2a–2f) saat kartu makanan diketuk.
  void _openDetail(Listing item) {
    Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => ListingDetailPage(listing: item)),
    );
  }

  /// Label urutan aktif untuk tombol Urutkan di kepala daftar.
  String _sortLabel(String sortBy) => switch (sortBy) {
        'nearest' => 'Terdekat',
        'urgent' => 'Batas ambil',
        'price_asc' => 'Termurah',
        'discount_desc' => 'Diskon tertinggi',
        _ => 'Urutkan',
      };

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final store = context.watch<CatalogStore>();
    final listings = store.filteredListings;
    final trimmedQuery = store.query.trim();

    return Scaffold(
      backgroundColor: c.bg,
      body: RefreshIndicator(
        onRefresh: store.load,
        child: Column(
          children: [
            // Kepala daftar (design.pen 1b / 1d): jumlah hasil + lokasi acuan | tombol Urutkan
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          trimmedQuery.isNotEmpty
                              ? '${listings.length} hasil untuk "$trimmedQuery"'
                              : '${listings.length} makanan tersedia',
                          style: t.titleMedium,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        // Mempertahankan label 'Katalog & Pencarian' secara rapi untuk widget test tim
                        Wrap(
                          spacing: 4,
                          children: [
                            Text(
                              'Katalog & Pencarian',
                              style: t.bodySmall?.copyWith(color: c.textMuted),
                            ),
                            Text(
                              '· ${store.locationCaption}',
                              style: t.bodySmall?.copyWith(color: c.textMuted),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  PopupMenuButton<String>(
                    tooltip: 'Urutkan hasil',
                    initialValue: store.sortBy,
                    onSelected: store.setSortBy,
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'nearest', child: Text('Terdekat')),
                      PopupMenuItem(value: 'urgent', child: Text('Batas ambil terdekat')),
                      PopupMenuItem(value: 'price_asc', child: Text('Harga terendah')),
                      PopupMenuItem(value: 'discount_desc', child: Text('Diskon tertinggi')),
                    ],
                    child: Container(
                      height: 36,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: c.surface,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        border: Border.all(color: c.divider),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.sort, size: 16, color: c.primary),
                          const SizedBox(width: 4),
                          Text(
                            _sortLabel(store.sortBy),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: c.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),

            // Jika refresh gagal sementara daftar cache masih tampil, beri tahu user + tombol Coba lagi
            if (store.error != null && listings.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ErrorBand(store.error!.message),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: store.load,
                        icon: const Icon(Icons.refresh, size: 16),
                        label: const Text('Coba lagi'),
                      ),
                    ),
                  ],
                ),
              ),

            // Area konten utama: loading, error, kosong (1e), atau daftar/grid responsif
            Expanded(child: _buildBody(context, store, listings)),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, CatalogStore store, List<Listing> listings) {
    if (store.loading && store.data == null) {
      return const StateView.loading();
    }

    if (store.error != null && listings.isEmpty) {
      return LoadError(store.error!, onRetry: store.load);
    }

    // State kosong sesuai design.pen A81HUB 1e
    if (listings.isEmpty) {
      return StateView(
        icon: Icons.search_off_outlined,
        title: 'Belum ada yang cocok.',
        message: 'Coba kata kunci lain atau ubah filter pencarianmu.',
        action: 'Lihat semua makanan',
        onAction: () {
          widget.onResetSearch?.call();
          store.resetFilters(clearQuery: true);
        },
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        // Layar lebar (>= 720px): tampilkan Grid 2–3 kolom sesuai design.pen Desktop Daftar
        if (constraints.maxWidth >= wideBreakpoint) {
          final columns = constraints.maxWidth >= 1100 ? 3 : 2;
          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1280),
              child: GridView.builder(
                padding: const EdgeInsets.all(16),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  crossAxisSpacing: 16,
                  mainAxisSpacing: 16,
                  mainAxisExtent: 288,
                ),
                itemCount: listings.length,
                itemBuilder: (context, index) {
                  final item = listings[index];
                  return _CatalogGridCard(
                    listing: item,
                    distance: store.distanceLabel(item),
                    onTap: () => _openDetail(item),
                  );
                },
              ),
            ),
          );
        }

        // Layar ponsel (< 720px): daftar 1 kolom memakai ListingRow sesuai design.pen 1b
        return ListView.separated(
          padding: const EdgeInsets.only(bottom: AppSpace.xxl),
          itemCount: listings.length,
          separatorBuilder: (_, _) => const Divider(height: 1),
          itemBuilder: (context, index) {
            final item = listings[index];
            final dist = store.distanceLabel(item);
            final ratio = item.pickupEnd != null ? (item.timeLeft.inMinutes / 180).clamp(0.0, 1.0) : 1.0;

            return Container(
              color: AppColors.of(context).surface,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: ListingRow(
                title: item.name,
                shop: dist.isNotEmpty ? '${item.store} · $dist' : item.store,
                deadline: item.deadlineFormatted,
                price: item.price,
                normalPrice: item.originalPrice > 0 ? item.originalPrice : null,
                stockLabel: '${item.stock} porsi tersisa',
                imageUrl: item.image,
                timeLeft: ratio,
                onTap: () => _openDetail(item),
              ),
            );
          },
        );
      },
    );
  }
}

/// Kartu produk untuk tampilan Grid di layar lebar (>= 720px).
class _CatalogGridCard extends StatelessWidget {
  const _CatalogGridCard({
    required this.listing,
    required this.distance,
    required this.onTap,
  });

  final Listing listing;
  final String distance;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final ratio = listing.pickupEnd != null ? (listing.timeLeft.inMinutes / 180).clamp(0.0, 1.0) : 1.0;

    return Material(
      color: c.surface,
      borderRadius: BorderRadius.circular(AppRadius.md),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: c.divider),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Foto 16:9 + badge kategori/diskon
              SizedBox(
                height: 132,
                width: double.infinity,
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
                                  Icon(Icons.fastfood_outlined, size: 32, color: c.textMuted),
                            )
                          : Icon(Icons.fastfood_outlined, size: 32, color: c.textMuted),
                    ),
                    Positioned(
                      left: 10,
                      bottom: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: listing.isDonation ? c.primary : AppColors.light.sticker,
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                        ),
                        child: Text(
                          listing.isDonation
                              ? 'Gratis'
                              : (listing.discountPercent > 0
                                  ? 'Hemat ${listing.discountPercent}%'
                                  : listing.category),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: listing.isDonation ? c.onPrimary : AppColors.light.onSticker,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        listing.name,
                        style: t.titleMedium,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        distance.isNotEmpty ? '${listing.store} · $distance' : listing.store,
                        style: t.bodySmall?.copyWith(color: c.textMuted),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Ambil sebelum ${listing.deadlineFormatted} · Sisa ${listing.stock}',
                        style: AppText.mono.copyWith(fontSize: 12, color: c.textMuted),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const Spacer(),
                      Row(
                        children: [
                          Text(
                            listing.isDonation ? 'Gratis' : rupiah(listing.price),
                            style: AppText.mono.copyWith(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: listing.isDonation ? c.success : c.text,
                            ),
                          ),
                          if (listing.originalPrice > 0 && !listing.isDonation) ...[
                            const SizedBox(width: 6),
                            Text(
                              rupiah(listing.originalPrice),
                              style: AppText.mono.copyWith(
                                fontSize: 12,
                                color: c.textMuted,
                                decoration: TextDecoration.lineThrough,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              LinearProgressIndicator(value: ratio, minHeight: 3),
            ],
          ),
        ),
      ),
    );
  }
}
