import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core/widgets/components.dart';
import '../catalog/catalog_store.dart';
import '../catalog/models/listing.dart';
import '../order/order_summary_page.dart';
import 'store_detail_page.dart';

/// Halaman Peta Sebaran Makanan Interaktif (Modul 4, design.pen 1a, 1f–1j & Desktop 1440).
/// Menggunakan CatalogStore (Provider) agar data & filter sinkron dengan Katalog (Modul 5).
class MapPage extends StatefulWidget {
  const MapPage({super.key, this.onOpenListing});

  /// Callback opsional saat pengguna memilih makanan (di Modul 5 diarahkan ke ListingDetailPage).
  final ValueChanged<Listing>? onOpenListing;

  @override
  State<MapPage> createState() => _MapPageState();
}

class _MapPageState extends State<MapPage> {
  // Controller untuk memindahkan kamera & zoom pada peta OpenStreetMap
  final MapController _mapController = MapController();

  // Key toko yang sedang dipilih agar stikernya berubah ke warna terpilih (hijau)
  String? _selectedStoreKey;

  @override
  void initState() {
    super.initState();
    // Muat data listing sekali dari CatalogStore bila belum ada
    final store = context.read<CatalogStore>();
    if (store.data == null && !store.loading) {
      store.load();
    }
  }

  /// Tampilkan dialog penjelasan sebelum meminta izin lokasi (design.pen 1g), lalu pusatkan peta.
  Future<void> _handleMyLocation(CatalogStore store) async {
    if (store.usingGps) {
      _mapController.move(store.userLocation, 15.0);
      return;
    }

    final allow = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Pakai lokasimu untuk jarak yang akurat'),
        content: const Text(
          'Lokasi hanya dipakai saat aplikasi dibuka untuk mengurutkan makanan terdekat. '
          'Tanpa izin, pencarian memakai Beji, Depok.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Nanti saja · pakai Beji, Depok'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Aktifkan lokasi'),
          ),
        ],
      ),
    );

    if (allow != true || !mounted) return;
    final ok = await store.detectUserLocation();
    if (!mounted) return;
    _mapController.move(store.userLocation, ok ? 15.0 : 14.5);
  }

  /// Buka halaman detail produk (jika disediakan) atau langsung ke Ringkasan Pesanan (Modul 7).
  void _openListing(Listing item) {
    if (widget.onOpenListing != null) {
      widget.onOpenListing!(item);
      return;
    }
    Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => OrderSummaryPage.create(item)),
    ).then((_) {
      if (mounted) context.read<CatalogStore>().load(); // Muat ulang stok setelah kembali
    });
  }

  /// Buka halaman profil toko publik (`GET /api/stores/<id>` + `/listings` + `/reviews`).
  void _openStoreDetail(StoreMapPin pin) {
    if (pin.storeId <= 0) {
      showMessage(context, 'Profil toko belum tersedia untuk listing ini.');
      return;
    }
    Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => StoreDetailPage(storeId: pin.storeId, initialStoreName: pin.storeName),
      ),
    );
  }

  /// Tampilkan bottom sheet ringkasan toko saat marker Sticker diketuk (design.pen 1f).
  void _showStorePopup(StoreMapPin pin, CatalogStore store) {
    final pinKey = '${pin.storeId}:${pin.storeName}';
    setState(() => _selectedStoreKey = pinKey);
    _mapController.move(pin.point, 15.5);

    final distanceText = store.distanceLabelPoint(pin.point.latitude, pin.point.longitude);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final c = AppColors.of(ctx);
        final t = Theme.of(ctx).textTheme;

        return Container(
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadius.md)),
            boxShadow: AppShadow.e2,
          ),
          padding: const EdgeInsets.fromLTRB(AppSpace.xl, AppSpace.md, AppSpace.xl, AppSpace.xl),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Handle bar geser bottom sheet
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

                  // Header nama toko, alamat, dan jarak relatif
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: c.primaryTint,
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                        ),
                        child: Icon(Icons.storefront, color: c.primary, size: 24),
                      ),
                      const SizedBox(width: AppSpace.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(pin.storeName, style: t.titleMedium),
                            const SizedBox(height: 2),
                            Text(
                              distanceText.isNotEmpty ? '${pin.address} · $distanceText' : pin.address,
                              style: t.bodySmall?.copyWith(color: c.textMuted),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.md),

                  // Tombol aksi menuju Halaman Profil Toko (16a) dan Rute OSM
                  Row(
                    children: [
                      Expanded(
                        child: AppButton.secondary(
                          'Lihat Toko',
                          icon: Icons.store_outlined,
                          onPressed: () {
                            Navigator.pop(ctx);
                            _openStoreDetail(pin);
                          },
                        ),
                      ),
                      const SizedBox(width: AppSpace.sm),
                      AppButton.secondary(
                        'Rute',
                        icon: Icons.directions_outlined,
                        onPressed: () => openOsmDirections(pin.point.latitude, pin.point.longitude),
                      ),
                    ],
                  ),

                  const Divider(height: AppSpace.xl),
                  Text(
                    'Makanan Surplus di Toko Ini (${pin.listings.length})',
                    style: t.titleSmall,
                  ),
                  const SizedBox(height: AppSpace.sm),

                  // Daftar makanan di toko ini — ketuk untuk memesan atau melihat detail
                  for (final food in pin.listings)
                    ListingRow(
                      title: food.name,
                      shop: food.category,
                      deadline: food.deadlineFormatted,
                      price: food.price,
                      normalPrice: food.originalPrice > 0 ? food.originalPrice : null,
                      stockLabel: 'Sisa ${food.stock}',
                      imageUrl: food.image,
                      onTap: () {
                        Navigator.pop(ctx);
                        _openListing(food);
                      },
                    ),
                ],
              ),
            ),
          ),
        );
      },
    ).whenComplete(() {
      if (mounted) setState(() => _selectedStoreKey = null); // Reset warna stiker terpilih
    });
  }

  /// Tentukan warna stiker peta: terpilih > donasi gratis > urgent (< 30 mnt) > harga normal.
  StickerKind _stickerKind(StoreMapPin pin) {
    final pinKey = '${pin.storeId}:${pin.storeName}';
    if (pinKey == _selectedStoreKey) return StickerKind.selected;
    if (pin.hasDonation) return StickerKind.free;
    if (pin.hasUrgent) return StickerKind.urgent;
    return StickerKind.price;
  }

  /// Format label singkat pada stiker pin peta.
  String _stickerLabel(StoreMapPin pin) {
    if (pin.hasDonation) return 'Gratis';
    return rupiah(pin.lowestPrice);
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final store = context.watch<CatalogStore>();
    final pins = store.mapPins;
    final listings = store.filteredListings;

    return Scaffold(
      backgroundColor: c.bg,
      body: LayoutBuilder(
        builder: (context, constraints) {
          // Mode layar lebar (>= 720px): 2 kolom (daftar di kiri, peta OSM di kanan) sesuai design.pen Desktop 1440
          if (constraints.maxWidth >= wideBreakpoint) {
            return Row(
              children: [
                SizedBox(
                  width: 400,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: c.surface,
                      border: Border(right: BorderSide(color: c.divider)),
                    ),
                    child: _buildListingPanel(context, store, listings),
                  ),
                ),
                Expanded(child: _buildMapStack(context, store, pins, showSheet: false)),
              ],
            );
          }
          // Mode ponsel (< 720px): peta penuh + bottom sheet ringkas yang bisa ditarik ke atas (design.pen 1a)
          return _buildMapStack(context, store, pins, showSheet: true);
        },
      ),
    );
  }

  /// Tumpukan peta OSM, bar info atas, tombol floating GPS/Refresh, dan sheet ringkas (mobile).
  Widget _buildMapStack(
    BuildContext context,
    CatalogStore store,
    List<StoreMapPin> pins, {
    required bool showSheet,
  }) {
    final c = AppColors.of(context);
    final listings = store.filteredListings;

    return Stack(
      children: [
        // 1. Peta Interaktif OpenStreetMap (OSM)
        FlutterMap(
          mapController: _mapController,
          options: MapOptions(
            initialCenter: store.userLocation,
            initialZoom: 14.5,
            minZoom: 11.0,
            maxZoom: 18.0,
          ),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.habisin.habisin_mobile',
            ),
            MarkerLayer(
              markers: [
                // Titik lokasi GPS pengguna bila aktif
                if (store.usingGps)
                  Marker(
                    point: store.userLocation,
                    width: 24,
                    height: 24,
                    child: Container(
                      decoration: BoxDecoration(
                        color: c.primary,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 3),
                        boxShadow: AppShadow.e1,
                      ),
                    ),
                  ),
                // Pin stiker per toko
                for (final pin in pins)
                  Marker(
                    point: pin.point,
                    width: 96,
                    height: 44,
                    alignment: Alignment.topCenter,
                    child: GestureDetector(
                      onTap: () => _showStorePopup(pin, store),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Sticker(_stickerLabel(pin), kind: _stickerKind(pin)),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),

        // 2. Bar info atas melayang (mempertahankan judul 'Peta Sebaran Makanan' untuk widget test)
        Positioned(
          top: AppSpace.md,
          left: AppSpace.md,
          right: AppSpace.md,
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.md, vertical: AppSpace.sm),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  boxShadow: AppShadow.e1,
                  border: Border.all(color: c.divider),
                ),
                child: Row(
                  children: [
                    Icon(Icons.map_outlined, size: 20, color: c.primary),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: Text(
                        'Peta Sebaran Makanan',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: c.text),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: c.primaryTint,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                      child: Text(
                        '${pins.length} Toko',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: c.primary),
                      ),
                    ),
                  ],
                ),
              ),
              // Banner fallback jika izin lokasi ditolak (design.pen 1h)
              if (store.locationDenied)
                Container(
                  margin: const EdgeInsets.only(top: AppSpace.xs),
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.md, vertical: 6),
                  decoration: BoxDecoration(
                    color: c.surface,
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    border: Border.all(color: c.divider),
                    boxShadow: AppShadow.e1,
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.location_off_outlined, size: 16, color: c.textMuted),
                      const SizedBox(width: AppSpace.xs),
                      Expanded(
                        child: Text(
                          'Lokasi tidak tersedia. Pencarian tetap di Beji, Depok.',
                          style: TextStyle(fontSize: 11, color: c.textMuted),
                        ),
                      ),
                      TextButton(
                        onPressed: () => _handleMyLocation(store),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text('Coba lagi', style: TextStyle(fontSize: 11)),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),

        // 3. Indikator loading melayang saat memuat data
        if (store.loading)
          Positioned(
            top: 72,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  boxShadow: AppShadow.e1,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: c.primary),
                    ),
                    const SizedBox(width: 8),
                    Text('Memuat titik toko...', style: TextStyle(fontSize: 12, color: c.textMuted)),
                  ],
                ),
              ),
            ),
          ),

        // 4. Tombol aksi melayang: Muat Ulang & Lokasiku (GPS)
        Positioned(
          bottom: showSheet ? 170 : AppSpace.lg,
          right: AppSpace.lg,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FloatingActionButton.small(
                heroTag: 'refresh_map',
                backgroundColor: c.surface,
                foregroundColor: c.text,
                tooltip: 'Muat ulang data toko',
                onPressed: store.load,
                child: const Icon(Icons.refresh, size: 20),
              ),
              const SizedBox(height: AppSpace.sm),
              FloatingActionButton.small(
                heroTag: 'recenter_map',
                backgroundColor: c.primary,
                foregroundColor: c.onPrimary,
                tooltip: 'Lokasiku',
                onPressed: store.locationBusy ? null : () => _handleMyLocation(store),
                child: store.locationBusy
                    ? SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: c.onPrimary),
                      )
                    : const Icon(Icons.my_location, size: 20),
              ),
            ],
          ),
        ),

        // 5. Bottom sheet ringkas di ponsel (design.pen 1a) — daftar tetap bisa dipakai meski peta gagal
        if (showSheet)
          DraggableScrollableSheet(
            initialChildSize: 0.28,
            minChildSize: 0.14,
            maxChildSize: 0.78,
            builder: (context, scrollController) => Container(
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadius.md)),
                boxShadow: AppShadow.e2,
                border: Border(top: BorderSide(color: c.divider)),
              ),
              child: _buildListingPanel(
                context,
                store,
                listings,
                scrollController: scrollController,
                showHandle: true,
              ),
            ),
          ),
      ],
    );
  }

  /// Panel daftar makanan (dipakai baik di kolom kiri Desktop maupun bottom sheet Mobile).
  Widget _buildListingPanel(
    BuildContext context,
    CatalogStore store,
    List<Listing> listings, {
    ScrollController? scrollController,
    bool showHandle = false,
  }) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;

    return CustomScrollView(
      controller: scrollController,
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.lg, AppSpace.sm, AppSpace.lg, AppSpace.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (showHandle)
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: AppSpace.sm),
                      decoration: BoxDecoration(
                        color: c.divider,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${listings.length} makanan tersedia', style: t.titleSmall),
                          Text(
                            store.locationCaption,
                            style: t.bodySmall?.copyWith(color: c.textMuted),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      'Urut: terdekat',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: c.primary),
                    ),
                  ],
                ),
                if (store.error != null) ...[
                  const SizedBox(height: AppSpace.sm),
                  ErrorBand(store.error!.message),
                ],
              ],
            ),
          ),
        ),
        const SliverToBoxAdapter(child: Divider(height: 1)),
        if (listings.isEmpty && !store.loading)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.lg),
              child: Center(
                child: Text(
                  'Belum ada makanan surplus di area ini.',
                  style: t.bodySmall?.copyWith(color: c.textMuted),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          )
        else
          SliverList.separated(
            itemCount: listings.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final item = listings[index];
              final dist = store.distanceLabel(item);
              final ratio = item.pickupEnd != null ? (item.timeLeft.inMinutes / 180).clamp(0.0, 1.0) : 1.0;
              return ListingRow(
                title: item.name,
                shop: dist.isNotEmpty ? '${item.store} · $dist' : item.store,
                deadline: item.deadlineFormatted,
                price: item.price,
                normalPrice: item.originalPrice > 0 ? item.originalPrice : null,
                stockLabel: 'Sisa ${item.stock}',
                imageUrl: item.image,
                timeLeft: ratio,
                onTap: () => _openListing(item),
              );
            },
          ),
      ],
    );
  }
}
