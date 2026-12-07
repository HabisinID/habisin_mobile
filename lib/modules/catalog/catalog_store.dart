/// State bersama untuk Peta (Modul 4) dan Katalog (Modul 5) memakai Provider.
/// Satu sumber data agar filter, pencarian, dan lokasi GPS otomatis sinkron.
library;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/services/api_service.dart';
import '../../core/state.dart';
import 'models/listing.dart';

/// Kelompok marker satu toko di peta agar listing dari toko yang sama tidak saling menumpuk.
class StoreMapPin {
  final int storeId;
  final String storeName;
  final String address;

  /// Koordinat asli toko untuk perhitungan jarak dan rute OSM.
  final LatLng point;

  /// Koordinat tampilan marker (bisa sedikit digeser bila ada toko lain di titik yang sama).
  final LatLng displayPoint;
  final List<Listing> listings;

  const StoreMapPin({
    required this.storeId,
    required this.storeName,
    required this.address,
    required this.point,
    LatLng? displayPoint,
    required this.listings,
  }) : displayPoint = displayPoint ?? point;

  /// Listing utama yang ditampilkan pada stiker harga di peta (prioritas donasi/urgent/termurah).
  Listing get primary => listings.first;

  /// True jika minimal satu makanan di toko ini dibagikan gratis.
  bool get hasDonation => listings.any((item) => item.isDonation);

  /// True jika minimal satu makanan batas ambilnya kurang dari 30 menit.
  bool get hasUrgent => listings.any((item) => item.isUrgent);

  /// Harga terendah yang tersedia di toko ini untuk label stiker.
  int get lowestPrice => listings.map((e) => e.price).reduce((a, b) => a < b ? a : b);
}

/// Provider utama Modul 4 & 5: memuat listing publik, mengelola filter, serta lokasi GPS.
class CatalogStore extends LoadNotifier<List<Listing>> {
  /// Koordinat default Beji, Depok / Kampus UI saat GPS belum diizinkan (sesuai design.pen 1h).
  static const LatLng defaultLocation = LatLng(-6.3698, 106.82025);

  /// Batas maksimal slider harga (60.000 = tampilkan semua harga).
  static const int maxPriceLimit = 60000;

  /// Daftar kategori yang selaras dengan pilihan di backend Django (`PartnerListingSerializer`).
  static const List<String> categories = [
    'Semua',
    'Makanan berat',
    'Roti & kue',
    'Camilan',
    'Sehat',
    'Minuman',
    'Katering',
    'Lainnya',
  ];

  // State lokasi GPS pengguna
  LatLng userLocation = defaultLocation;
  bool usingGps = false;
  bool locationDenied = false;
  bool locationBusy = false;

  // State pencarian, filter, dan pengurutan (dibagi antara Peta dan Daftar)
  String query = '';
  String selectedCategory = 'Semua';
  int maxPrice = maxPriceLimit;
  bool freeOnly = false;
  String sortBy = 'nearest'; // 'nearest', 'urgent', 'price_asc', 'discount_desc'

  /// Label lokasi singkat untuk header hasil ("dari lokasimu" atau "dari Beji, Depok").
  String get locationCaption => usingGps
      ? 'dari lokasimu'
      : locationDenied
          ? 'dari Beji, Depok (default)'
          : 'dari Beji, Depok';

  /// True jika pengguna sedang mengaktifkan minimal satu filter di luar bawaan.
  bool get hasActiveFilters =>
      selectedCategory != 'Semua' ||
      maxPrice < maxPriceLimit ||
      freeOnly ||
      (sortBy != 'nearest' && sortBy != 'default');

  /// Jumlah filter aktif untuk badge di tombol Filter.
  int get activeFilterCount {
    var count = 0;
    if (selectedCategory != 'Semua') count++;
    if (maxPrice < maxPriceLimit) count++;
    if (freeOnly) count++;
    if (sortBy != 'nearest' && sortBy != 'default') count++;
    return count;
  }

  /// Ambil daftar listing aktif dari backend DRF (`GET /api/listings`).
  @override
  Future<List<Listing>> fetch() => ApiService.instance.fetchListings();

  /// Cari listing terbaru berdasarkan ID dari cache store (dipakai ListingDetailPage setelah pemesanan).
  Listing? byId(int id) => data?.where((item) => item.id == id).firstOrNull;

  /// Minta izin dan baca koordinat GPS; jika ditolak/gagal, tetap memakai Beji, Depok.
  Future<bool> detectUserLocation() async {
    if (locationBusy) return false; // Cegah dua request GPS berjalan bersamaan
    locationBusy = true;
    notifyListeners();
    try {
      // Pastikan layanan GPS di perangkat aktif
      if (!await Geolocator.isLocationServiceEnabled()) {
        _setFallbackLocation();
        return false;
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
        _setFallbackLocation();
        return false;
      }
      // Di Flutter Web, getLastKnownPosition() melempar UnsupportedError -> lewati pada Web
      Position? pos;
      if (!kIsWeb) {
        try {
          pos = await Geolocator.getLastKnownPosition();
        } catch (_) {
          pos = null;
        }
      }
      pos ??= await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.low,
          timeLimit: Duration(seconds: 10),
        ),
      );
      userLocation = LatLng(pos.latitude, pos.longitude); // Simpan koordinat user
      usingGps = true;
      locationDenied = false;
      return true;
    } catch (_) {
      _setFallbackLocation();
      return false;
    } finally {
      locationBusy = false;
      notifyListeners(); // Perbarui tampilan jarak dan titik kamera peta
    }
  }

  void _setFallbackLocation() {
    userLocation = defaultLocation;
    usingGps = false;
    locationDenied = true;
  }

  /// Hitung jarak dalam meter dari lokasi acuan (`userLocation`) ke koordinat target.
  double distanceMeters(double lat, double lng) {
    if (lat == 0.0 && lng == 0.0) return double.infinity;
    return const Distance()(userLocation, LatLng(lat, lng));
  }

  /// Format jarak ramah baca: "350 m" (< 1 km) atau "1,2 km" (>= 1 km).
  static String formatDistance(double meters) {
    if (!meters.isFinite) return '';
    if (meters < 1000) {
      final rounded = (meters / 10).round() * 10;
      return '${rounded < 10 ? 10 : rounded} m';
    }
    return '${(meters / 1000).toStringAsFixed(1).replaceAll('.', ',')} km';
  }

  /// Label jarak dari lokasi acuan ke satu listing makanan.
  String distanceLabel(Listing item) => formatDistance(distanceMeters(item.latitude, item.longitude));

  /// Label jarak dari lokasi acuan ke koordinat toko tertentu.
  String distanceLabelPoint(double lat, double lng) => formatDistance(distanceMeters(lat, lng));

  /// Perbarui kata kunci pencarian dan beri tahu widget yang mendengarkan.
  void setQuery(String value) {
    if (query == value) return;
    query = value;
    notifyListeners();
  }

  /// Perbarui kategori aktif.
  void setCategory(String value) {
    if (selectedCategory == value) return;
    selectedCategory = value;
    notifyListeners();
  }

  /// Perbarui batas harga maksimal dari slider.
  void setMaxPrice(int value) {
    if (maxPrice == value) return;
    maxPrice = value;
    notifyListeners();
  }

  /// Aktifkan/matikan filter hanya donasi gratis (Rp0).
  void setFreeOnly(bool value) {
    if (freeOnly == value) return;
    freeOnly = value;
    notifyListeners();
  }

  /// Ubah kriteria pengurutan hasil.
  void setSortBy(String value) {
    if (sortBy == value) return;
    sortBy = value;
    notifyListeners();
  }

  /// Kembalikan seluruh filter dan kata kunci pencarian ke kondisi awal.
  void resetFilters({bool clearQuery = false}) {
    if (clearQuery) query = '';
    selectedCategory = 'Semua';
    maxPrice = maxPriceLimit;
    freeOnly = false;
    sortBy = 'nearest';
    notifyListeners();
  }

  /// Kriteria pencocokan bersama untuk daftar hasil dan pratinjau tombol Filter.
  bool _matchesFilter(
    Listing item, {
    required String queryText,
    required String category,
    required int priceCeiling,
    required bool onlyFree,
  }) {
    if (!item.isAvailable) return false; // Sembunyikan listing habis / nonaktif / diturunkan
    final q = queryText.trim().toLowerCase();
    final matchText = q.isEmpty ||
        item.name.toLowerCase().contains(q) ||
        item.store.toLowerCase().contains(q) ||
        item.description.toLowerCase().contains(q);
    final matchCategory =
        category == 'Semua' || item.category.toLowerCase() == category.toLowerCase();
    final matchPrice = priceCeiling >= maxPriceLimit || item.price <= priceCeiling;
    final matchFree = !onlyFree || item.isDonation;
    return matchText && matchCategory && matchPrice && matchFree;
  }

  /// Hitung jumlah listing yang cocok untuk pratinjau tombol "Tampilkan X makanan" di Filter sheet.
  int countMatching({
    required String category,
    required int priceCeiling,
    required bool onlyFree,
  }) {
    final all = data ?? const <Listing>[];
    return all
        .where((item) => _matchesFilter(
              item,
              queryText: query,
              category: category,
              priceCeiling: priceCeiling,
              onlyFree: onlyFree,
            ))
        .length;
  }

  /// Saring dan urutkan listing di sisi klien sesuai kata kunci, kategori, harga, dan donasi.
  List<Listing> get filteredListings {
    final all = data ?? const <Listing>[];
    final result = all
        .where((item) => _matchesFilter(
              item,
              queryText: query,
              category: selectedCategory,
              priceCeiling: maxPrice,
              onlyFree: freeOnly,
            ))
        .toList();

    // Urutkan hasil sesuai pilihan pengguna
    switch (sortBy) {
      case 'urgent':
        result.sort((a, b) {
          final aEnd = a.pickupEnd ?? DateTime(2099);
          final bEnd = b.pickupEnd ?? DateTime(2099);
          return aEnd.compareTo(bEnd);
        });
      case 'price_asc':
        result.sort((a, b) => a.price.compareTo(b.price));
      case 'discount_desc':
        result.sort((a, b) => b.discountPercent.compareTo(a.discountPercent));
      case 'nearest':
        // Urutkan berdasarkan jarak terdekat dari lokasi acuan
        result.sort((a, b) {
          final da = distanceMeters(a.latitude, a.longitude);
          final db = distanceMeters(b.latitude, b.longitude);
          return da.compareTo(db);
        });
      default:
        // Urutan bawaan ('default'): pertahankan urutan asli dari server
        break;
    }
    return result;
  }

  /// Kelompokkan listing berkoordinat valid per toko agar pin peta tidak saling menimpa.
  List<StoreMapPin> get mapPins {
    final groups = <String, List<Listing>>{};
    for (final item in filteredListings) {
      if (item.latitude == 0.0 && item.longitude == 0.0) continue; // Lewati data tanpa koordinat
      final key = item.storeId > 0 ? 'id:${item.storeId}' : 'name:${item.store}';
      groups.putIfAbsent(key, () => []).add(item);
    }

    const distance = Distance();
    final pins = <StoreMapPin>[];
    for (final entries in groups.values) {
      // Urutkan listing dalam satu toko agar batas ambil terdekat jadi prioritas utama
      entries.sort((a, b) => (a.pickupEnd ?? DateTime(2099)).compareTo(b.pickupEnd ?? DateTime(2099)));
      final first = entries.first;
      final basePoint = LatLng(first.latitude, first.longitude);
      var displayLat = first.latitude;
      var displayLng = first.longitude;

      // Geser posisi marker terhadap semua pin yang sudah terpasang agar 3+ toko di titik sama tidak menumpuk
      var step = 0;
      while (step < 20 &&
          pins.any((p) => distance(p.displayPoint, LatLng(displayLat, displayLng)) < 15)) {
        step++;
        displayLat = first.latitude + step * 0.00014;
        displayLng = first.longitude + step * 0.00014;
      }

      pins.add(StoreMapPin(
        storeId: first.storeId,
        storeName: first.store,
        address: first.address,
        point: basePoint,
        displayPoint: LatLng(displayLat, displayLng),
        listings: entries,
      ));
    }
    return pins;
  }
}

/// Buka rute menuju koordinat toko di OpenStreetMap lewat browser eksternal (`url_launcher`).
Future<bool> openOsmDirections(double lat, double lng) async {
  final uri = Uri.parse('https://www.openstreetmap.org/directions?to=$lat,$lng');
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}
