import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

import 'package:habisin_mobile/core/services/api_service.dart';
import 'package:habisin_mobile/core/theme.dart';
import 'package:habisin_mobile/modules/catalog/catalog_page.dart';
import 'package:habisin_mobile/modules/catalog/catalog_store.dart';
import 'package:habisin_mobile/modules/catalog/listing_detail_page.dart';
import 'package:habisin_mobile/modules/catalog/models/listing.dart';

final _catalogListingsJson = [
  {
    'id': 1,
    'name': 'Roti Sisir Mentega',
    'store': 'Toko Roti Margonda',
    'store_id': 10,
    'category': 'Roti & kue',
    'description': 'Roti sisir olesan mentega dan gula, dipanggang pagi ini.',
    'address': 'Jl. Margonda Raya No. 358',
    'price': 8000,
    'original_price': 20000,
    'stock': 3,
    'image': null,
    'latitude': -6.3698,
    'longitude': 106.82025,
    'pickup_end': '2026-12-06T20:30:00+07:00',
    'prepared_at': '2026-12-06T06:00:00+07:00',
    'packaging': 'Plastik tertutup, label tanggal',
    'storage_notes': 'Etalase tertutup, suhu ruang',
    'allergens': 'Gandum, susu, telur',
    'active': true,
    'taken_down': false,
  },
  {
    'id': 2,
    'name': 'Nasi Ayam Geprek',
    'store': 'Warung Bu Sri',
    'store_id': 11,
    'category': 'Makanan berat',
    'description': 'Nasi ayam geprek sambal bawang.',
    'address': 'Jl. Kukusan Raya No. 7',
    'price': 15000,
    'original_price': 25000,
    'stock': 4,
    'image': null,
    'latitude': -6.3650,
    'longitude': 106.8180,
    'pickup_end': '2026-12-06T19:15:00+07:00',
    'active': true,
    'taken_down': false,
  },
  {
    'id': 3,
    'name': 'Bolu Pandan Donasi',
    'store': 'Dapur Mak Ijah',
    'store_id': 12,
    'category': 'Roti & kue',
    'description': 'Sisa etalase dibagikan gratis.',
    'address': 'Jl. Beji Timur No. 12',
    'price': 0,
    'original_price': 18000,
    'stock': 2,
    'image': null,
    'latitude': -6.3720,
    'longitude': 106.8220,
    'pickup_end': '2026-12-06T21:00:00+07:00',
    'active': true,
    'taken_down': false,
  },
];

void main() {
  setUp(() {
    ApiService.instance.client = MockClient((req) async {
      if (req.url.path.endsWith('/api/listings')) {
        return http.Response(jsonEncode(_catalogListingsJson), 200);
      }
      return http.Response('{"detail":"not found"}', 404);
    });
  });

  test('CatalogStore menyaring kata kunci, kategori, harga maksimal, donasi, dan pengurutan', () {
    final store = CatalogStore();
    store.data = _catalogListingsJson.map(Listing.fromJson).toList();

    // Pencarian kata kunci
    store.setQuery('roti');
    expect(store.filteredListings.map((e) => e.id).toList(), [1]);
    store.setQuery('');

    // Filter kategori
    store.setCategory('Makanan berat');
    expect(store.filteredListings.map((e) => e.id).toList(), [2]);
    store.setCategory('Semua');

    // Filter harga maksimal Rp10.000 (hanya Rp0 dan Rp8.000 yang lolos)
    store.setMaxPrice(10000);
    expect(store.filteredListings.length, 2);
    expect(store.filteredListings.every((e) => e.price <= 10000), isTrue);

    // Filter donasi gratis
    store.setFreeOnly(true);
    expect(store.filteredListings.map((e) => e.id).toList(), [3]);

    // Reset filter & uji pengurutan harga terendah
    store.resetFilters(clearQuery: true);
    store.setSortBy('price_asc');
    expect(store.filteredListings.map((e) => e.price).toList(), [0, 8000, 15000]);

    // Pengurutan diskon tertinggi (60% vs 40% vs 0% untuk donasi)
    store.setSortBy('discount_desc');
    expect(store.filteredListings.first.id, 1);
  });

  for (final (label, size, theme) in [
    ('ponsel 390 terang', const Size(390, 844), AppTheme.light),
    ('ponsel 390 gelap', const Size(390, 844), AppTheme.dark),
    ('lebar 1000 grid', const Size(1000, 800), AppTheme.light),
  ]) {
    testWidgets('CatalogPage render tanpa overflow di layar $label', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ChangeNotifierProvider(
          create: (_) => CatalogStore(),
          child: MaterialApp(theme: theme, home: const CatalogPage()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Katalog & Pencarian'), findsOneWidget);
      expect(find.text('Roti Sisir Mentega'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('CatalogPage menampilkan state kosong 1e dan tombol reset filter berfungsi', (tester) async {
    final store = CatalogStore();
    store.data = _catalogListingsJson.map(Listing.fromJson).toList();
    store.setQuery('sushi');

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: store,
        child: MaterialApp(theme: AppTheme.light, home: const CatalogPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Belum ada yang cocok.'), findsOneWidget);
    await tester.tap(find.text('Lihat semua makanan'));
    await tester.pumpAndSettle();

    expect(store.query, isEmpty);
    expect(find.text('Roti Sisir Mentega'), findsOneWidget);
  });

  for (final (label, size) in [('ponsel 390', const Size(390, 844)), ('lebar 1000', const Size(1000, 800))]) {
    testWidgets('ListingDetailPage render 2a (berbayar) tanpa overflow di layar $label', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final item = Listing.fromJson(_catalogListingsJson.first);
      await tester.pumpWidget(
        ChangeNotifierProvider(
          create: (_) => CatalogStore(),
          child: MaterialApp(theme: AppTheme.light, home: ListingDetailPage(listing: item)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Roti Sisir Mentega'), findsWidgets);
      expect(find.text('Pesan makanan ini'), findsOneWidget);
      expect(find.text('Kebersihan & penyimpanan'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('ListingDetailPage menampilkan tombol Klaim gratis untuk donasi (2b)', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final freeItem = Listing.fromJson(_catalogListingsJson[2]);
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => CatalogStore(),
        child: MaterialApp(theme: AppTheme.light, home: ListingDetailPage(listing: freeItem)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Gratis (Donasi)'), findsOneWidget);
    expect(find.text('Klaim gratis'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
