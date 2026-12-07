import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core/widgets/components.dart';
import '../catalog/catalog_store.dart';
import '../catalog/models/listing.dart';
import '../order/order_summary_page.dart';
import 'store_detail_page.dart';

/// Halaman Peta Sebaran Makanan Interaktif (Modul 4, design.pen A81HUB 1a, 1f–1j & Desktop 1440).
/// Menggunakan CatalogStore (Provider) agar data, pencarian, dan filter sinkron dengan Daftar (Modul 5).
class MapPage extends StatefulWidget {
  const MapPage({super.key, this.onOpenListing, this.onOpenFilter, this.onResetSearch});

  /// Callback opsional saat pengguna memilih makanan (di Modul 5 diarahkan ke ListingDetailPage).
  final ValueChanged<Listing>? onOpenListing;

  /// Callback opsional untuk membuka Bottom Sheet Filter (1c) dari header sheet.
  final VoidCallback? onOpenFilter;

  /// Callback opsional untuk mengosongkan kolom cari di ExplorePage saat reset.
  final VoidCallback? onResetSearch;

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
    final store = context.read<CatalogStore>();
    if (store.data == null && !store.loading) {
      store.load(); // Muat listing sekali dari CatalogStore
    }
  }

  /// Ubah tingkat zoom peta dengan batas aman (11..18).
  void _zoomBy(double delta) {
    final camera = _mapController.camera;
    final nextZoom = (camera.zoom + delta).clamp(11.0, 18.0);
    _mapController.move(camera.center, nextZoom);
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
          'Lokasi hanya dipakai saat aplikasi dibuka untuk mengurutkan makanan terdekat '
          'dan memusatkan peta OpenStreetMap di sekitarmu. Tanpa izin, pencarian memakai Beji, Depok.',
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
      if (mounted) context.read<CatalogStore>().load();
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
    ).then((_) {
      // Muat ulang katalog bersama agar perubahan stok setelah memesan di halaman toko langsung terlihat
      if (mounted) context.read<CatalogStore>().load();
    });
  }

  /// Tampilkan popup marker saat stiker toko diketuk (design.pen 1f).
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
            borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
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
                  Text('Makanan Surplus di Toko Ini (${pin.listings.length})', style: t.titleSmall),
                  const SizedBox(height: AppSpace.sm),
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
      if (mounted) setState(() => _selectedStoreKey = null);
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
  String _stickerLabel(StoreMapPin pin) => pin.hasDonation ? 'Gratis' : rupiah(pin.lowestPrice);

  /// Label urutan aktif untuk sudut kanan header sheet.
  String _sortLabel(String sortBy) => switch (sortBy) {
        'nearest' => 'Urut: terdekat',
        'urgent' => 'Urut: batas ambil',
        'price_asc' => 'Urut: termurah',
        'discount_desc' => 'Urut: diskon',
        _ => 'Urutkan',
      };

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
          // Mode layar lebar (>= 720px): 2 kolom (daftar di kiri, peta OSM di kanan) di bawah header solid
          if (constraints.maxWidth >= wideBreakpoint) {
            // Lebar kolom kiri responsif: 360px di tablet sedang, maksimal 420px di desktop lebar
            final panelWidth = (constraints.maxWidth * 0.42).clamp(320.0, 420.0);
            return Row(
              children: [
                SizedBox(
                  width: panelWidth,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: c.surface,
                      border: Border(right: BorderSide(color: c.divider)),
                    ),
                    child: _buildListingPanel(context, store, listings, pinCount: pins.length),
                  ),
                ),
                Expanded(child: _buildMapStack(context, store, pins, showSheet: false)),
              ],
            );
          }
          // Mode ponsel (< 720px): peta full-bleed + kontrol kanan + sheet ringkas 304px (design.pen 1a)
          return _buildMapStack(context, store, pins, showSheet: true);
        },
      ),
    );
  }

  /// Lapisan peta OSM 1:1 design.pen A81HUB (1a): peta penuh, user accuracy dot, Zoom+GPS kanan, sheet ringkas.
  Widget _buildMapStack(
    BuildContext context,
    CatalogStore store,
    List<StoreMapPin> pins, {
    required bool showSheet,
  }) {
    final c = AppColors.of(context);
    final listings = store.filteredListings;
    // Di HP (showSheet == true), beri ruang di bawah Top overlay melayang; di layar lebar, header sudah solid di atas
    final controlsTop = showSheet ? MediaQuery.paddingOf(context).top + 112 : 16.0;

    return Stack(
      children: [
        // 1. Peta Interaktif OpenStreetMap (OSM) memenuhi seluruh layar di belakang semua lapisan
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
                // Titik lokasi pengguna + lingkaran akurasi biru 80x80 (persis design.pen 1a)
                Marker(
                  point: store.userLocation,
                  width: 64,
                  height: 64,
                  child: Center(
                    child: Container(
                      width: 64,
                      height: 64,
                      decoration: const BoxDecoration(
                        color: Color(0x333388FF),
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: Container(
                          width: 16,
                          height: 16,
                          decoration: BoxDecoration(
                            color: const Color(0xFF3388FF),
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2.5),
                            boxShadow: AppShadow.e1,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                // Pin stiker per toko memakai displayPoint (koordinat geser anti-tumpuk)
                for (final pin in pins)
                  Marker(
                    point: pin.displayPoint,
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

        // 2. Banner fallback izin lokasi ditolak (design.pen 1h) — hanya muncul jika izin ditolak
        if (store.locationDenied)
          Positioned(
            top: controlsTop,
            left: 16,
            right: 76,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: c.divider),
                boxShadow: AppShadow.e1,
              ),
              child: Row(
                children: [
                  Icon(Icons.location_off_outlined, size: 16, color: c.textMuted),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Lokasi tidak tersedia. Pencarian tetap di Beji, Depok.',
                      style: TextStyle(fontSize: 11, color: c.textMuted),
                    ),
                  ),
                  TextButton(
                    onPressed: store.locationBusy ? null : () => _handleMyLocation(store),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('Coba lagi', style: TextStyle(fontSize: 11)),
                  ),
                ],
              ),
            ),
          ),

        // 3. Indikator loading ramping di bawah Top overlay
        if (store.loading)
          Positioned(
            top: controlsTop,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  boxShadow: AppShadow.e1,
                  border: Border.all(color: c.divider),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox.square(
                      dimension: 14,
                      child: CircularProgressIndicator(strokeWidth: 2, color: c.primary),
                    ),
                    const SizedBox(width: 8),
                    Text('Memuat toko...', style: TextStyle(fontSize: 12, color: c.textMuted)),
                  ],
                ),
              ),
            ),
          ),

        // 4. Kontrol kanan: Leaflet Zoom (+/-) + jarak 12 + tombol Lokasiku 48x48 (persis design.pen 1a)
        Positioned(
          top: controlsTop,
          right: 16,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                decoration: BoxDecoration(
                  color: AppColors.light.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.light.divider),
                  boxShadow: AppShadow.e1,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _MapControlButton(icon: Icons.add, tooltip: 'Perbesar', onTap: () => _zoomBy(1)),
                    Container(width: 28, height: 1, color: AppColors.light.divider),
                    _MapControlButton(icon: Icons.remove, tooltip: 'Perkecil', onTap: () => _zoomBy(-1)),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              _MapControlButton(
                icon: Icons.my_location,
                tooltip: 'Lokasiku',
                size: 48,
                standalone: true,
                loading: store.locationBusy,
                onTap: store.locationBusy ? null : () => _handleMyLocation(store),
              ),
            ],
          ),
        ),

        // 5. Bottom sheet ringkas 304px (radius atas 12, pad horizontal 16, snap halus) sesuai design.pen 1a
        if (showSheet)
          DraggableScrollableSheet(
            initialChildSize: 0.36,
            minChildSize: 0.18,
            maxChildSize: 0.82,
            snap: true,
            snapSizes: const [0.18, 0.36, 0.80],
            builder: (context, scrollController) => Container(
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
                boxShadow: AppShadow.e2,
                border: Border(top: BorderSide(color: c.divider)),
              ),
              child: _buildListingPanel(
                context,
                store,
                listings,
                pinCount: pins.length,
                scrollController: scrollController,
                showHandle: true,
              ),
            ),
          ),
      ],
    );
  }

  /// Panel daftar makanan (dipakai baik di kolom kiri Desktop maupun bottom sheet 1a Mobile).
  Widget _buildListingPanel(
    BuildContext context,
    CatalogStore store,
    List<Listing> listings, {
    required int pinCount,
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
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Pegangan 20px dengan garis 40x4 sesuai design.pen 1a
                if (showHandle)
                  SizedBox(
                    height: 20,
                    child: Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: c.divider,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  )
                else
                  const SizedBox(height: 12),

                // Sheet header: judul 16/700 + subtitle lokasi 12 muted | tombol urutkan di kanan
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text('${listings.length} makanan', style: t.titleMedium),
                              Text(
                                '$pinCount Toko',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: c.primary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Wrap(
                            spacing: 4,
                            children: [
                              Text(
                                'Peta Sebaran Makanan',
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
                    InkWell(
                      onTap: widget.onOpenFilter,
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _sortLabel(store.sortBy),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: c.primary,
                              ),
                            ),
                            const SizedBox(width: 2),
                            Icon(Icons.expand_more, size: 16, color: c.primary),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SliverToBoxAdapter(child: Divider(height: 1)),

        // Jika refresh gagal tetapi daftar lama masih tampil, tampilkan banner error + Coba lagi
        if (store.error != null && listings.isNotEmpty)
          SliverToBoxAdapter(
            child: Padding(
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
          ),

        // State error jaringan/CORS: tampilkan 1 pesan + tombol Coba lagi (tanpa teks duplikat)
        if (store.error != null && listings.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  ErrorBand(store.error!.message),
                  const SizedBox(height: 12),
                  AppButton.secondary('Coba lagi', icon: Icons.refresh, onPressed: store.load),
                ],
              ),
            ),
          )
        else if (listings.isEmpty && !store.loading)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text('Belum ada yang cocok.', style: t.titleSmall),
                  const SizedBox(height: 4),
                  Text(
                    store.hasActiveFilters || store.query.isNotEmpty
                        ? 'Coba kata kunci lain atau ubah filter pencarianmu.'
                        : 'Belum ada makanan surplus yang tayang di area ini.',
                    style: t.bodySmall?.copyWith(color: c.textMuted),
                    textAlign: TextAlign.center,
                  ),
                  if (store.hasActiveFilters || store.query.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    AppButton.secondary(
                      'Lihat semua makanan',
                      onPressed: () {
                        widget.onResetSearch?.call();
                        store.resetFilters(clearQuery: true);
                      },
                    ),
                  ],
                ],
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
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: ListingRow(
                  title: item.name,
                  shop: dist.isNotEmpty ? '${item.store} · $dist' : item.store,
                  deadline: item.deadlineFormatted,
                  price: item.price,
                  normalPrice: item.originalPrice > 0 ? item.originalPrice : null,
                  stockLabel: 'Sisa ${item.stock}',
                  imageUrl: item.image,
                  timeLeft: ratio,
                  onTap: () => _openListing(item),
                ),
              );
            },
          ),
      ],
    );
  }
}

/// Tombol kontrol peta (Zoom 40x40 & Lokasiku 48x48) berpalet terang di atas peta OSM (design.pen 1a).
class _MapControlButton extends StatelessWidget {
  const _MapControlButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.size = 40,
    this.standalone = false,
    this.loading = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final double size;
  final bool standalone;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    const light = AppColors.light;

    final button = Material(
      color: standalone ? light.surface : Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          width: size,
          height: size,
          child: Tooltip(
            message: tooltip,
            child: Center(
              child: loading
                  ? SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: light.primary),
                    )
                  : Icon(icon, size: 20, color: light.text),
            ),
          ),
        ),
      ),
    );

    if (!standalone) return button;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: light.divider),
        boxShadow: AppShadow.e1,
      ),
      child: button,
    );
  }
}
