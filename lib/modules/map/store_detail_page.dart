import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/services/api_service.dart';
import '../../core/theme.dart';
import '../../core/widgets/components.dart';
import '../catalog/catalog_store.dart';
import '../catalog/listing_detail_page.dart';
import '../catalog/models/listing.dart';
import '../catalog/models/store_detail.dart';
import '../review/store_reviews_page.dart';

/// Halaman Profil Toko Publik (Modul 4, design.pen 16a–16a-3).
/// Menampilkan header toko, daftar listing aktif, mini peta OSM, jam buka, dan ulasan pembeli.
class StoreDetailPage extends StatefulWidget {
  const StoreDetailPage({
    super.key,
    required this.storeId,
    this.initialStoreName,
  });

  final int storeId;
  final String? initialStoreName;

  @override
  State<StoreDetailPage> createState() => _StoreDetailPageState();
}

class _StoreDetailPageState extends State<StoreDetailPage> {
  StoreDetail? _store;
  List<Listing> _listings = const [];
  StoreReviewOverview? _reviews;
  bool _reviewsFailed = false;
  bool _loading = true;
  ApiException? _error;
  int _loadGen = 0; // Penanda generasi request agar respons lama tidak menimpa data terbaru
  String _reviewSort = 'newest';

  @override
  void initState() {
    super.initState();
    _loadStore(); // Ambil profil toko, listing aktif, dan ulasan secara paralel
  }

  /// Muat detail toko (`GET /stores/<id>`), listing aktif, dan ulasan dari backend DRF.
  Future<void> _loadStore() async {
    final gen = ++_loadGen;
    setState(() {
      _loading = true;
      _error = null;
      _reviewsFailed = false;
    });

    try {
      // Jalankan 3 request sekaligus; kegagalan ulasan ditandai terpisah agar profil tetap tampil
      var reviewsError = false;
      final storeFuture = ApiService.instance.fetchStoreDetail(widget.storeId);
      final listingsFuture = ApiService.instance.fetchStoreListings(widget.storeId);
      final reviewsFuture = ApiService.instance.fetchStoreReviews(widget.storeId).catchError((_) {
        reviewsError = true;
        return StoreReviewOverview(
          storeId: widget.storeId,
          averageRating: null,
          reviewCount: 0,
          reviews: const [],
        );
      });

      final results = await Future.wait<Object>([storeFuture, listingsFuture, reviewsFuture]);
      if (!mounted || gen != _loadGen) return; // Abaikan hasil dari request yang sudah basi
      setState(() {
        _store = results[0] as StoreDetail;
        _listings = results[1] as List<Listing>;
        _reviews = results[2] as StoreReviewOverview;
        _reviewsFailed = reviewsError;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted || gen != _loadGen) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || gen != _loadGen) return;
      setState(() {
        _error = const ApiException('Gagal memuat profil toko.');
        _loading = false;
      });
    }
  }

  /// Buka rute menuju toko di OpenStreetMap melalui browser eksternal.
  Future<void> _openDirections(StoreDetail store) async {
    final opened = await openOsmDirections(store.latitude, store.longitude);
    if (!opened && mounted) {
      showMessage(context, 'Tidak bisa membuka aplikasi peta.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final catalog = context.watch<CatalogStore>();

    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_store?.name ?? widget.initialStoreName ?? 'Halaman Toko'),
            Text(
              'Halaman toko publik',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: c.textMuted),
            ),
          ],
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _loadStore,
        child: _buildBody(context, catalog),
      ),
    );
  }

  Widget _buildBody(BuildContext context, CatalogStore catalog) {
    if (_loading && _store == null) {
      return const StateView.loading();
    }
    if (_error != null && _store == null) {
      return LoadError(_error!, onRetry: _loadStore);
    }
    final store = _store!;
    final distanceMeters = catalog.distanceMeters(store.latitude, store.longitude);
    final distanceText = CatalogStore.formatDistance(distanceMeters);
    final walkMinutes = distanceMeters.isFinite ? (distanceMeters / 75).ceil().clamp(1, 999) : null;

    // Banner error inline jika refresh gagal sementara data profil lama masih ditampilkan
    final refreshErrorBanner = _error != null
        ? [
            ErrorBand(_error!.message),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: _loadStore,
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('Coba lagi'),
              ),
            ),
            const SizedBox(height: AppSpace.sm),
          ]
        : const <Widget>[];

    // Susun blok kiri (utama) dan blok kanan (info lokasi & jam buka) agar otomatis 2 kolom di layar lebar
    final leftBlocks = <Widget>[
      ...refreshErrorBanner,
      _buildHeaderCard(context, store, distanceText),
      const SizedBox(height: AppSpace.xl),
      _buildListingsSection(context, store),
      const SizedBox(height: AppSpace.xl),
      _buildReviewsSection(context),
      if (store.description.isNotEmpty) ...[
        const SizedBox(height: AppSpace.xl),
        _buildAboutSection(context, store),
      ],
    ];

    final rightBlocks = <Widget>[
      _buildLocationCard(context, store, distanceText, walkMinutes),
      if (store.weeklyHours.isNotEmpty) ...[
        const SizedBox(height: AppSpace.xl),
        _buildHoursCard(context, store),
      ],
    ];

    // Di HP (< 720px), urutkan sesuai design.pen 16a: Header → Listing → Lokasi → Jam Buka → Ulasan → Tentang
    final mobileOrder = <Widget>[
      ...refreshErrorBanner,
      _buildHeaderCard(context, store, distanceText),
      const SizedBox(height: AppSpace.xl),
      _buildListingsSection(context, store),
      const SizedBox(height: AppSpace.xl),
      _buildLocationCard(context, store, distanceText, walkMinutes),
      if (store.weeklyHours.isNotEmpty) ...[
        const SizedBox(height: AppSpace.xl),
        _buildHoursCard(context, store),
      ],
      const SizedBox(height: AppSpace.xl),
      _buildReviewsSection(context),
      if (store.description.isNotEmpty) ...[
        const SizedBox(height: AppSpace.xl),
        _buildAboutSection(context, store),
      ],
    ];

    return ResponsiveColumns(
      left: leftBlocks,
      right: rightBlocks,
      narrow: mobileOrder,
      rightWidth: 360,
    );
  }

  /// Header toko: foto 72px, kategori/area, nama, rating, jarak, dan status buka/tutup.
  Widget _buildHeaderCard(BuildContext context, StoreDetail store, String distanceText) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final subtitleParts = [
      if (store.category.isNotEmpty) store.category.toUpperCase(),
      if (store.neighborhood.isNotEmpty) store.neighborhood.toUpperCase(),
    ];
    final reviewCount = _reviews?.reviewCount ?? 0;
    final avgRating = _reviews?.averageRating;
    final isOpenNow = store.isOpen && !store.isPermanentlyClosed;

    return Container(
      padding: const EdgeInsets.all(AppSpace.lg),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: c.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Foto profil toko 72x72 atau ikon fallback
              ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.md),
                child: Container(
                  width: 72,
                  height: 72,
                  color: c.primaryTint,
                  child: store.profilePicture != null
                      ? Image.network(
                          store.profilePicture!,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => Icon(Icons.storefront, size: 32, color: c.primary),
                        )
                      : Icon(Icons.storefront, size: 32, color: c.primary),
                ),
              ),
              const SizedBox(width: AppSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (subtitleParts.isNotEmpty)
                      Text(
                        subtitleParts.join(' · '),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.4,
                          color: c.primary,
                        ),
                      ),
                    const SizedBox(height: 2),
                    Text(store.name, style: t.titleLarge),
                    const SizedBox(height: AppSpace.xs),
                    // Rating (tidak pernah menampilkan 0,0★ sesuai design.pen) + jarak relatif
                    Wrap(
                      spacing: AppSpace.sm,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (_reviewsFailed)
                          Text('Ulasan tidak tersedia', style: t.bodySmall?.copyWith(color: c.textMuted))
                        else if (reviewCount > 0 && avgRating != null)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.star_rounded, size: 16, color: c.warning),
                              const SizedBox(width: 2),
                              Text(
                                '${avgRating.toStringAsFixed(1).replaceAll('.', ',')} ($reviewCount ulasan)',
                                style: t.bodySmall?.copyWith(fontWeight: FontWeight.w700),
                              ),
                            ],
                          )
                        else
                          Text('Belum ada ulasan', style: t.bodySmall?.copyWith(color: c.textMuted)),
                        if (distanceText.isNotEmpty)
                          Text('· $distanceText', style: t.bodySmall?.copyWith(color: c.textMuted)),
                      ],
                    ),
                    const SizedBox(height: AppSpace.sm),
                    // Badge status buka / tutup toko
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                      decoration: BoxDecoration(
                        color: isOpenNow ? c.primaryTint : c.surface2,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                      child: Text(
                        isOpenNow
                            ? (store.defaultHoursLabel.isNotEmpty
                                ? 'Buka · ${store.defaultHoursLabel}'
                                : 'Buka')
                            : (store.isPermanentlyClosed ? 'Tutup permanen' : 'Tutup sementara'),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: isOpenNow ? c.primary : c.textMuted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.md),
          AppButton.secondary(
            'Buka rute di OpenStreetMap',
            icon: Icons.directions_outlined,
            expand: true,
            onPressed: (store.latitude != 0.0 || store.longitude != 0.0)
                ? () => _openDirections(store)
                : null,
          ),
        ],
      ),
    );
  }

  /// Daftar makanan surplus yang sedang tayang di toko ini (16a / 16a-2).
  Widget _buildListingsSection(BuildContext context, StoreDetail store) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(child: SectionHeader('Sedang tayang')),
            Text(
              '${_listings.length} listing',
              style: t.bodySmall?.copyWith(color: c.textMuted, fontWeight: FontWeight.w600),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.sm),
        if (_listings.isEmpty)
          // State 16a-2: toko tutup atau belum ada listing tayang
          Container(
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
                Text('Belum ada listing tayang', style: t.titleSmall),
                const SizedBox(height: AppSpace.xs),
                Text(
                  store.isOpen
                      ? '${store.name} belum menayangkan makanan surplus saat ini. Cek lagi nanti.'
                      : '${store.name} sedang tutup. Cek lagi saat toko buka kembali.',
                  style: t.bodySmall?.copyWith(color: c.textMuted),
                ),
                const SizedBox(height: AppSpace.md),
                AppButton.secondary(
                  'Cari toko lain yang masih buka',
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          )
        else
          Container(
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(color: c.divider),
            ),
            child: Column(
              children: [
                for (var i = 0; i < _listings.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  _buildListingItem(context, _listings[i]),
                ],
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildListingItem(BuildContext context, Listing item) {
    final ratio = item.pickupEnd != null ? (item.timeLeft.inMinutes / 180).clamp(0.0, 1.0) : 1.0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
      child: ListingRow(
        title: item.name,
        shop: item.category,
        deadline: item.deadlineFormatted,
        price: item.price,
        normalPrice: item.originalPrice > 0 ? item.originalPrice : null,
        stockLabel: '${item.stock} porsi tersisa',
        imageUrl: item.image,
        timeLeft: ratio,
        onTap: () {
          // Buka Detail Produk (2a–2f) lalu muat ulang stok toko saat kembali
          Navigator.push<void>(
            context,
            MaterialPageRoute(builder: (_) => ListingDetailPage(listing: item)),
          ).then((_) {
            if (mounted) _loadStore();
          });
        },
      ),
    );
  }

  /// Kartu mini peta OSM 180px + alamat lengkap + estimasi jarak jalan kaki.
  Widget _buildLocationCard(
    BuildContext context,
    StoreDetail store,
    String distanceText,
    int? walkMinutes,
  ) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final hasCoords = store.latitude != 0.0 || store.longitude != 0.0;
    final point = LatLng(store.latitude, store.longitude);

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: c.divider),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (hasCoords)
            SizedBox(
              height: 180,
              child: Stack(
                children: [
                  FlutterMap(
                    options: MapOptions(
                      initialCenter: point,
                      initialZoom: 16.0,
                      interactionOptions: const InteractionOptions(flags: InteractiveFlag.none),
                    ),
                    children: [
                      TileLayer(
                        urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'com.habisin.habisin_mobile',
                      ),
                      MarkerLayer(
                        markers: [
                          Marker(
                            point: point,
                            width: 140,
                            height: 44,
                            alignment: Alignment.topCenter,
                            child: const FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Sticker('Lokasi toko', kind: StickerKind.selected),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  // Atribusi wajib sesuai OpenStreetMap Foundation Tile Usage Policy
                  Positioned(
                    right: 8,
                    bottom: 6,
                    child: InkWell(
                      onTap: () => launchUrl(
                        Uri.parse('https://www.openstreetmap.org/copyright'),
                        mode: LaunchMode.externalApplication,
                      ).catchError((_) => false),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.88),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text(
                          '© OpenStreetMap',
                          style: TextStyle(fontSize: 10, color: Color(0xFF14301F)),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(AppSpace.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Lokasi pengambilan', style: t.titleSmall),
                const SizedBox(height: AppSpace.xs),
                Text(store.address, style: t.bodyMedium),
                if (store.landmark.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text('Patokan: ${store.landmark}', style: t.bodySmall?.copyWith(color: c.textMuted)),
                ],
                if (distanceText.isNotEmpty) ...[
                  const SizedBox(height: AppSpace.xs),
                  Text(
                    walkMinutes != null
                        ? '$distanceText dari lokasi acuan · sekitar $walkMinutes menit jalan kaki'
                        : '$distanceText dari lokasi acuan',
                    style: t.bodySmall?.copyWith(color: c.textMuted),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Kartu jadwal jam buka mingguan (Senin–Minggu) dengan sorotan hari ini.
  Widget _buildHoursCard(BuildContext context, StoreDetail store) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final todayIndex = DateTime.now().weekday - 1; // 0 = Senin .. 6 = Minggu

    return Container(
      padding: const EdgeInsets.all(AppSpace.lg),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: c.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('Jam buka', style: t.titleSmall),
              const Spacer(),
              Text('WIB', style: t.bodySmall?.copyWith(color: c.textMuted)),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          for (var i = 0; i < store.weeklyHours.length; i++)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: 6),
              decoration: i == todayIndex
                  ? BoxDecoration(
                      color: c.primaryTint,
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                    )
                  : null,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      i == todayIndex ? '${store.weeklyHours[i].day} · hari ini' : store.weeklyHours[i].day,
                      style: t.bodySmall?.copyWith(
                        fontWeight: i == todayIndex ? FontWeight.w700 : FontWeight.w500,
                        color: i == todayIndex ? c.primary : c.text,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  Text(
                    store.weeklyHours[i].formatted,
                    style: AppText.mono.copyWith(
                      fontSize: 12,
                      fontWeight: i == todayIndex ? FontWeight.w700 : FontWeight.w500,
                      color: i == todayIndex ? c.primary : c.textMuted,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// Seksi ulasan pembeli untuk toko ini (`GET /api/stores/<id>/reviews`).
  Widget _buildReviewsSection(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final overview = _reviews;
    final list = [...?overview?.reviews]
      ..sort((a, b) => switch (_reviewSort) {
        'high' => b.rating.compareTo(a.rating),
        'low' => a.rating.compareTo(b.rating),
        _ => _compareReviewDates(a.createdAt, b.createdAt),
      });
    final counts = [
      for (var star = 1; star <= 5; star++)
        list.where((review) => review.rating == star).length,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader('Ulasan pembeli'),
        const SizedBox(height: AppSpace.sm),
        if (_reviewsFailed)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppSpace.lg),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(color: c.divider),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Gagal memuat ulasan pembeli.',
                    style: t.bodySmall?.copyWith(color: c.textMuted),
                  ),
                ),
                TextButton(onPressed: _loadStore, child: const Text('Coba lagi')),
              ],
            ),
          )
        else ...[
          if (overview != null) _buildRatingSummary(overview, counts, c),
          const SizedBox(height: AppSpace.md),
          if (list.isNotEmpty)
            Wrap(
              spacing: AppSpace.sm,
              children: [
                _reviewSortChip('newest', 'Terbaru'),
                _reviewSortChip('high', 'Tertinggi'),
                _reviewSortChip('low', 'Terendah'),
              ],
            ),
          const SizedBox(height: AppSpace.md),
          if (list.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppSpace.lg),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(color: c.divider),
            ),
            child: Text(
              'Belum ada ulasan pembeli untuk toko ini.',
              style: t.bodySmall?.copyWith(color: c.textMuted),
            ),
          )
          else ...[
            for (final review in list.take(5)) _buildReviewCard(review, c),
            if (list.length > 5)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => Navigator.push<void>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => StoreReviewsPage(
                        storeId: widget.storeId,
                        storeName: _store?.name ?? 'Toko',
                      ),
                    ),
                  ),
                  icon: const Icon(Icons.keyboard_arrow_down),
                  label: Text('Lihat ${list.length - 5} ulasan lainnya'),
                ),
              ),
          ],
        ],
      ],
    );
  }

  Widget _buildRatingSummary(
    StoreReviewOverview overview,
    List<int> counts,
    AppColors c,
  ) =>
      Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.lg),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      overview.averageRating
                              ?.toStringAsFixed(1)
                              .replaceAll('.', ',') ??
                          '—',
                      style: Theme.of(context).textTheme.displaySmall
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    Row(
                      children: [
                        for (var star = 1; star <= 5; star++)
                          Icon(
                            Icons.star,
                            size: 17,
                            color: overview.averageRating != null &&
                                    star <= overview.averageRating!.round()
                                ? c.sticker
                                : c.divider,
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpace.xs),
                    Text(
                      'dari ${overview.reviewCount} ulasan',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpace.md),
              Expanded(
                flex: 2,
                child: Column(
                  children: [
                    for (var star = 5; star >= 1; star--)
                      _ratingDistributionRow(
                        star,
                        counts[star - 1],
                        overview.reviewCount,
                        c,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );

  Widget _ratingDistributionRow(
    int star,
    int count,
    int total,
    AppColors c,
  ) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
        child: Row(
          children: [
            SizedBox(
              width: 14,
              child: Text('$star', style: Theme.of(context).textTheme.labelSmall),
            ),
            Icon(Icons.star_outline, size: 14, color: c.textMuted),
            const SizedBox(width: AppSpace.xs),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.sm),
                child: LinearProgressIndicator(
                  minHeight: 7,
                  value: total == 0 ? 0 : count / total,
                  color: c.primary,
                  backgroundColor: c.divider,
                ),
              ),
            ),
            SizedBox(
              width: 30,
              child: Text(
                '$count',
                textAlign: TextAlign.end,
                style: Theme.of(context).textTheme.labelSmall
                    ?.copyWith(color: c.textMuted),
              ),
            ),
          ],
        ),
      );

  Widget _reviewSortChip(String value, String label) => ChoiceChip(
    label: Text(label),
    selected: _reviewSort == value,
    onSelected: (_) => setState(() => _reviewSort = value),
  );

  Widget _buildReviewCard(StoreReviewItem review, AppColors c) {
    final t = Theme.of(context).textTheme;
    final date = review.createdAt?.toLocal();
    final dateLabel = date == null
        ? ''
        : ' · ${date.day} ${_monthName(date.month)}';
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: AppSpace.sm),
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: c.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(review.userName, style: t.titleSmall)),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var star = 1; star <= 5; star++)
                    Icon(
                      star <= review.rating ? Icons.star : Icons.star_border,
                      size: 16,
                      color: c.sticker,
                    ),
                ],
              ),
            ],
          ),
          if (review.listingName.isNotEmpty || dateLabel.isNotEmpty) ...[
            const SizedBox(height: AppSpace.xs),
            Text(
              '${review.listingName}$dateLabel',
              style: t.bodySmall?.copyWith(color: c.textMuted),
            ),
          ],
          if (review.comment.isNotEmpty) ...[
            const SizedBox(height: AppSpace.sm),
            Text(review.comment, style: t.bodyMedium),
          ],
        ],
      ),
    );
  }

  int _compareReviewDates(DateTime? a, DateTime? b) {
    final epoch = DateTime.fromMillisecondsSinceEpoch(0);
    return (b ?? epoch).compareTo(a ?? epoch);
  }

  String _monthName(int month) => const [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ][month - 1];

  /// Seksi tentang toko (deskripsi singkat dari mitra).
  Widget _buildAboutSection(BuildContext context, StoreDetail store) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;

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
          Text('Tentang toko', style: t.titleSmall),
          const SizedBox(height: AppSpace.xs),
          Text(store.description, style: t.bodyMedium),
        ],
      ),
    );
  }
}
