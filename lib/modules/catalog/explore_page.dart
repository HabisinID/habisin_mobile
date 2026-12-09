import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core/widgets/components.dart';
import '../map/map_page.dart';
import 'catalog_page.dart';
import 'catalog_store.dart';
import 'listing_detail_page.dart';
import 'models/listing.dart';

/// Tab Jelajahi (Modul 4 & 5, design.pen A81HUB 1a–1c):
/// Satu Top overlay (baris cari 48px + toggle Peta/Daftar + chip filter 36px) berbagi state via CatalogStore.
class ExplorePage extends StatefulWidget {
  const ExplorePage({super.key});

  @override
  State<ExplorePage> createState() => _ExplorePageState();
}

class _ExplorePageState extends State<ExplorePage> {
  bool _showMap = true;
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;

  // Kategori utama sesuai chip di design.pen A81HUB (1a–1c)
  static const List<String> _chipCategories = [
    'Semua',
    'Makanan berat',
    'Roti & kue',
    'Camilan',
    'Sehat',
    'Minuman',
  ];

  @override
  void initState() {
    super.initState();
    final store = context.read<CatalogStore>();
    _searchController.text = store.query;
    // Selalu segarkan daftar publik saat tab Jelajahi dibuka (mis. setelah logout/login/posting mitra)
    if (!store.loading) {
      store.load();
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  /// Buka halaman Detail Produk (2a–2f) dari Peta maupun Daftar.
  void _openListingDetail(Listing item) {
    Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => ListingDetailPage(listing: item)),
    );
  }

  /// Batalkan timer debounce yang tertunda, bersihkan kolom cari, dan reset query di store.
  void _clearSearch() {
    _debounce?.cancel();
    _searchController.clear();
    context.read<CatalogStore>().setQuery('');
  }

  /// Tunda pembaruan pencarian 300ms agar tidak memfilter di setiap ketukan huruf.
  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (mounted) context.read<CatalogStore>().setQuery(value);
    });
  }

  /// Buka Bottom Sheet Filter sesuai design.pen A81HUB (1c).
  void _showFilterSheet(BuildContext context) {
    final store = context.read<CatalogStore>();
    // Salin nilai filter sementara agar perubahan baru berlaku saat "Tampilkan" ditekan
    var tempMaxPrice = store.maxPrice;
    var tempCategory = store.selectedCategory;
    var tempFreeOnly = store.freeOnly;
    var tempSort = store.sortBy;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final c = AppColors.of(ctx);
          final t = Theme.of(ctx).textTheme;

          // Hitung pratinjau hasil memakai logika yang sama persis dengan CatalogStore.filteredListings
          final previewCount = store.countMatching(
            category: tempCategory,
            priceCeiling: tempMaxPrice,
            onlyFree: tempFreeOnly,
          );

          return Container(
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(16),
              ),
              boxShadow: AppShadow.e2,
            ),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            child: SafeArea(
              top: false,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Handle bar 40x4
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: c.divider,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),

                    // Header: Filter + Reset filter
                    Row(
                      children: [
                        Text('Filter', style: t.titleLarge),
                        const Spacer(),
                        TextButton(
                          onPressed: () {
                            setSheetState(() {
                              tempMaxPrice = CatalogStore.maxPriceLimit;
                              tempCategory = 'Semua';
                              tempFreeOnly = false;
                              tempSort = 'nearest';
                            });
                          },
                          child: const Text('Reset filter'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // 1. Harga maksimal (slider Rp0–Rp60.000 kelipatan Rp5.000)
                    Row(
                      children: [
                        Text('Harga maksimal', style: t.titleSmall),
                        const Spacer(),
                        Text(
                          tempMaxPrice >= CatalogStore.maxPriceLimit
                              ? 'Semua harga'
                              : rupiah(tempMaxPrice),
                          style: AppText.mono.copyWith(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: c.primary,
                          ),
                        ),
                      ],
                    ),
                    Slider(
                      value: tempMaxPrice.toDouble(),
                      min: 0,
                      max: CatalogStore.maxPriceLimit.toDouble(),
                      divisions: 12, // Kelipatan Rp5.000
                      onChanged: (val) =>
                          setSheetState(() => tempMaxPrice = val.round()),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Rp0',
                          style: t.bodySmall?.copyWith(color: c.textMuted),
                        ),
                        Text(
                          'kelipatan Rp5.000',
                          style: t.bodySmall?.copyWith(color: c.textMuted),
                        ),
                        Text(
                          'Rp60.000',
                          style: t.bodySmall?.copyWith(color: c.textMuted),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),

                    // 2. Kategori
                    Text('Kategori', style: t.titleSmall),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final cat in _chipCategories)
                          AppChip(
                            cat,
                            selected: tempCategory == cat,
                            onSelected: (_) =>
                                setSheetState(() => tempCategory = cat),
                          ),
                      ],
                    ),
                    const SizedBox(height: 18),

                    // 3. Donasi gratis saja
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Donasi gratis saja', style: t.titleSmall),
                              Text(
                                'Tampilkan hanya makanan yang dibagikan gratis',
                                style: t.bodySmall?.copyWith(
                                  color: c.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value: tempFreeOnly,
                          onChanged: (val) =>
                              setSheetState(() => tempFreeOnly = val),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),

                    // 4. Urutkan (maksimal 1 dari 3, bisa di-unselect untuk kembali ke urutan bawaan)
                    Text('Urutkan', style: t.titleSmall),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<String>(
                        emptySelectionAllowed: true,
                        multiSelectionEnabled: false,
                        segments: const [
                          ButtonSegment(
                            value: 'nearest',
                            label: Text('Terdekat'),
                          ),
                          ButtonSegment(
                            value: 'urgent',
                            label: Text('Batas ambil'),
                          ),
                          ButtonSegment(
                            value: 'price_asc',
                            label: Text('Termurah'),
                          ),
                        ],
                        selected:
                            {
                              'nearest',
                              'urgent',
                              'price_asc',
                            }.contains(tempSort)
                            ? {tempSort}
                            : const <String>{},
                        onSelectionChanged: (s) => setSheetState(
                          () => tempSort = s.isEmpty ? 'default' : s.first,
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Tombol CTA terapkan filter
                    AppButton(
                      'Tampilkan $previewCount makanan',
                      expand: true,
                      onPressed: () {
                        store
                          ..setMaxPrice(tempMaxPrice)
                          ..setCategory(tempCategory)
                          ..setFreeOnly(tempFreeOnly)
                          ..setSortBy(tempSort);
                        Navigator.pop(ctx);
                      },
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  /// Top overlay sesuai design.pen A81HUB (1a/1b) untuk HP & docked header (XjvjM) untuk layar lebar.
  Widget _buildTopOverlay(
    BuildContext context,
    CatalogStore store, {
    required bool docked,
  }) {
    final c = AppColors.of(context);
    final filterCount = store.activeFilterCount;

    final content = SafeArea(
      bottom: false,
      child: Padding(
        padding: EdgeInsets.only(top: docked ? 10 : 8, bottom: docked ? 10 : 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Baris 1: Search input 48px + Toggle Peta/Daftar 48px
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      height: 48,
                      decoration: BoxDecoration(
                        color: docked ? c.bg : c.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: c.divider),
                        boxShadow: docked ? null : AppShadow.e1,
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Row(
                        children: [
                          Icon(Icons.search, size: 20, color: c.textMuted),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _searchController,
                              onChanged: _onSearchChanged,
                              style: Theme.of(context).textTheme.bodyMedium,
                              decoration: InputDecoration(
                                hintText: 'Cari makanan',
                                hintStyle: TextStyle(
                                  color: c.textMuted,
                                  fontSize: 14,
                                ),
                                filled: false, // Hindari kotak fillColor bawaan AppTheme di dalam kapsul cari
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                isDense: true,
                                contentPadding: EdgeInsets.zero,
                              ),
                            ),
                          ),
                          if (_searchController.text.isNotEmpty)
                            GestureDetector(
                              onTap: _clearSearch,
                              child: Icon(
                                Icons.close,
                                size: 18,
                                color: c.textMuted,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Toggle Peta / Daftar kompak (tinggi 48, radius 12, pad 3) sesuai design.pen 1a
                  Container(
                    height: 48,
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: docked ? c.bg : c.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: c.divider),
                      boxShadow: docked ? null : AppShadow.e1,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _ModePill(
                          label: 'Peta',
                          icon: Icons.map_outlined,
                          selected: _showMap,
                          onTap: () => setState(() => _showMap = true),
                        ),
                        const SizedBox(width: 2),
                        _ModePill(
                          label: 'Daftar',
                          icon: Icons.format_list_bulleted,
                          selected: !_showMap,
                          onTap: () => setState(() => _showMap = false),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),

            // Baris 2: Chip Filter + Donasi gratis + Kategori (tinggi 36, scroll horizontal)
            SizedBox(
              height: 36,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  _FloatingChip(
                    label: filterCount > 0 ? 'Filter ($filterCount)' : 'Filter',
                    icon: Icons.tune,
                    highlighted: filterCount > 0,
                    elevated: !docked,
                    onTap: () => _showFilterSheet(context),
                  ),
                  const SizedBox(width: 8),
                  _FloatingChip(
                    label: 'Donasi gratis',
                    selected: store.freeOnly,
                    elevated: !docked,
                    onTap: () => store.setFreeOnly(!store.freeOnly),
                  ),
                  const SizedBox(width: 8),
                  for (final cat in _chipCategories) ...[
                    _FloatingChip(
                      label: cat,
                      selected: store.selectedCategory == cat,
                      elevated: !docked,
                      onTap: () => store.setCategory(cat),
                    ),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );

    if (!docked) return content;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(bottom: BorderSide(color: c.divider)),
      ),
      child: content,
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<CatalogStore>();

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= wideBreakpoint;

        // Di HP mode Peta (< 720px): Top overlay melayang di atas peta full-bleed (design.pen 1a).
        if (_showMap && !isWide) {
          return Stack(
            children: [
              MapPage(
                onOpenListing: _openListingDetail,
                onOpenFilter: () => _showFilterSheet(context),
                onResetSearch: _clearSearch,
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: _buildTopOverlay(context, store, docked: false),
              ),
            ],
          );
        }

        // Di layar lebar (>= 720px) atau mode Daftar (1b): header terpasang solid di atas konten (XjvjM).
        return Column(
          children: [
            _buildTopOverlay(context, store, docked: true),
            Expanded(
              child: _showMap
                  ? MapPage(
                      onOpenListing: _openListingDetail,
                      onOpenFilter: () => _showFilterSheet(context),
                      onResetSearch: _clearSearch,
                    )
                  : CatalogPage(onResetSearch: _clearSearch),
            ),
          ],
        );
      },
    );
  }
}

/// Tombol pil Peta / Daftar kompak di dalam toggle 48px (design.pen A81HUB 1a).
class _ModePill extends StatelessWidget {
  const _ModePill({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(9),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? c.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: selected ? c.onPrimary : c.textMuted),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: selected ? c.onPrimary : c.text,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Chip filter ramping 36px melayang dengan bayangan halus (design.pen A81HUB 1a/1b).
class _FloatingChip extends StatelessWidget {
  const _FloatingChip({
    required this.label,
    required this.onTap,
    this.icon,
    this.selected = false,
    this.highlighted = false,
    this.elevated = true,
  });

  final String label;
  final IconData? icon;
  final bool selected;
  final bool highlighted;
  final bool elevated;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final bg = selected
        ? c.primary
        : highlighted
        ? c.primaryTint
        : c.surface;
    final fg = selected
        ? c.onPrimary
        : highlighted
        ? c.primary
        : c.text;

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(AppRadius.pill),
      elevation: 0,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        child: Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(color: selected ? c.primary : c.divider),
            boxShadow: elevated ? AppShadow.e1 : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 15, color: fg),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
