import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core/widgets/components.dart';
import '../catalog/catalog_store.dart';
import '../catalog/models/listing.dart';
import '../order/order_summary_page.dart';
import 'store_detail_page.dart';

/// Halaman Peta Sebaran Makanan Interaktif (Modul 4, design.pen nFSW5 1a, 1f–1j & Desktop 1440).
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
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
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
                      width: 36,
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
  String _stickerLabel(StoreMapPin pin) => pin.hasDonation ? 'Gratis' : rupiah(pin.lowestPrice);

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
                    child: _buildListingPanel(context, store, listings, pinCount: pins.length),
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

  /// Tumpukan peta OSM bersih dengan kontrol kanan-atas (anti bentrok sheet) dan sheet ringkas.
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
        // 1. Peta Interaktif OpenStreetMap (OSM) penuh tanpa terhalang header ganda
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
                if (store.usingGps)
                  Marker(
                    point: store.userLocation,
                    width: 22,
                    height: 22,
                    child: Container(
                      decoration: BoxDecoration(
                        color: c.primary,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 3),
                        boxShadow: AppShadow.e1,
                      ),
                    ),
                  ),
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

        // 2. Banner fallback lokasi (hanya muncul bila izin GPS ditolak, design.pen 1h)
        if (store.locationDenied)
          Positioned(
            top: AppSpace.md,
            left: AppSpace.md,
            right: 64,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.md, vertical: 8),
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(color: c.divider),
                boxShadow: AppShadow.e1,
              ),
              child: Row(
                children: [
                  Icon(Icons.location_off_outlined, size: 16, color: c.textMuted),
                  const SizedBox(width: AppSpace.xs),
                  Expanded(
                    child: Text(
                      'Lokasi tidak tersedia. Memakai Beji, Depok.',
                      style: TextStyle(fontSize: 12, color: c.textMuted),
                    ),
                  ),
                  TextButton(
                    onPressed: () => _handleMyLocation(store),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('Coba lagi', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
            ),
          ),

        // 3. Indikator loading melayang ramping di atas tengah peta
        if (store.loading)
          Positioned(
            top: AppSpace.md,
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

        // 4. Kontrol peta kanan-atas (Zoom +/-, Refresh, Lokasiku) — tidak pernah tertabrak bottom sheet
        Positioned(
          top: AppSpace.md,
          right: AppSpace.md,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Grup tombol Zoom (+/-) bergaya Leaflet di design.pen 1a
              Container(
                decoration: BoxDecoration(
                  color: AppColors.light.surface,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(color: AppColors.light.divider),
                  boxShadow: AppShadow.e1,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _MapControlButton(
                      icon: Icons.add,
                      tooltip: 'Perbesar peta',
                      onTap: () => _zoomBy(1),
                    ),
                    Container(width: 28, height: 1, color: AppColors.light.divider),
                    _MapControlButton(
                      icon: Icons.remove,
                      tooltip: 'Perkecil peta',
                      onTap: () => _zoomBy(-1),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpace.sm),
              // Tombol Muat Ulang
              _MapControlButton(
                icon: Icons.refresh,
                tooltip: 'Muat ulang data toko',
                standalone: true,
                onTap: store.load,
              ),
              const SizedBox(height: AppSpace.sm),
              // Tombol Lokasiku (GPS)
              _MapControlButton(
                icon: Icons.my_location,
                tooltip: 'Lokasiku',
                standalone: true,
                primary: true,
                loading: store.locationBusy,
                onTap: store.locationBusy ? null : () => _handleMyLocation(store),
              ),
            ],
          ),
        ),

        // 5. Bottom sheet ringkas di ponsel (design.pen 1a) dengan snap halus
        if (showSheet)
          DraggableScrollableSheet(
            initialChildSize: 0.30,
            minChildSize: 0.16,
            maxChildSize: 0.80,
            snap: true,
            snapSizes: const [0.16, 0.30, 0.78],
            builder: (context, scrollController) => Container(
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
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

  /// Panel daftar makanan (dipakai baik di kolom kiri Desktop maupun bottom sheet Mobile).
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
            padding: const EdgeInsets.fromLTRB(AppSpace.lg, AppSpace.sm, AppSpace.lg, AppSpace.md),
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
                // Baris header ringkas: judul peta + badge jumlah toko + lokasi acuan
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  'Peta Sebaran Makanan',
                                  style: t.titleSmall,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: AppSpace.sm),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: c.primaryTint,
                                  borderRadius: BorderRadius.circular(AppRadius.pill),
                                ),
                                child: Text(
                                  '$pinCount Toko',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: c.primary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${listings.length} makanan tersedia · ${store.locationCaption}',
                            style: t.bodySmall?.copyWith(color: c.textMuted),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Text(
                      'Urut: terdekat',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: c.primary),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SliverToBoxAdapter(child: Divider(height: 1)),

        // Jika gagal memuat & belum ada data, tampilkan satu pesan error rapi + tombol Coba Lagi (tanpa duplikasi)
        if (store.error != null && listings.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.lg),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  ErrorBand(store.error!.message),
                  const SizedBox(height: AppSpace.md),
                  AppButton.secondary(
                    'Coba lagi',
                    icon: Icons.refresh,
                    onPressed: store.load,
                  ),
                ],
              ),
            ),
          )
        else if (listings.isEmpty && !store.loading)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.lg),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.storefront_outlined, size: 28, color: c.textMuted),
                  const SizedBox(height: AppSpace.xs),
                  Text(
                    'Belum ada makanan surplus di area ini.',
                    style: t.bodySmall?.copyWith(color: c.textMuted),
                    textAlign: TextAlign.center,
                  ),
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
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg),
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

/// Tombol kontrol peta ramping 40x40 (mengikuti palet terang peta OSM di design.pen 1a).
class _MapControlButton extends StatelessWidget {
  const _MapControlButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.standalone = false,
    this.primary = false,
    this.loading = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final bool standalone;
  final bool primary;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    const light = AppColors.light;
    final bg = primary ? light.primary : light.surface;
    final fg = primary ? light.onPrimary : light.text;

    final button = Material(
      color: standalone ? bg : Colors.transparent,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: SizedBox(
          width: 40,
          height: 40,
          child: Tooltip(
            message: tooltip,
            child: Center(
              child: loading
                  ? SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: fg),
                    )
                  : Icon(icon, size: 20, color: fg),
            ),
          ),
        ),
      ),
    );

    if (!standalone) return button;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: primary ? null : Border.all(color: light.divider),
        boxShadow: AppShadow.e1,
      ),
      child: button,
    );
  }
}
