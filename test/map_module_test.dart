import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

import 'package:habisin_mobile/core/services/api_service.dart';
import 'package:habisin_mobile/core/theme.dart';
import 'package:habisin_mobile/modules/catalog/catalog_store.dart';
import 'package:habisin_mobile/modules/catalog/models/listing.dart';
import 'package:habisin_mobile/modules/catalog/models/store_detail.dart';
import 'package:habisin_mobile/modules/map/map_page.dart';
import 'package:habisin_mobile/modules/map/store_detail_page.dart';

final _sampleListingsJson = [
  {
    'id': 1,
    'name': 'Roti Sisir Mentega',
    'store': 'Toko Roti Margonda',
    'store_id': 10,
    'category': 'Roti & kue',
    'description': 'Dipanggang pagi ini.',
    'address': 'Jl. Margonda Raya No. 358',
    'price': 8000,
    'original_price': 20000,
    'stock': 3,
    'image': null,
    'latitude': -6.3698,
    'longitude': 106.82025,
    'pickup_end': '2026-12-06T20:30:00+07:00',
    'active': true,
    'taken_down': false,
  },
  {
    'id': 2,
    'name': 'Donat Cokelat',
    'store': 'Toko Roti Margonda',
    'store_id': 10,
    'category': 'Roti & kue',
    'description': 'Isi 4 potong.',
    'address': 'Jl. Margonda Raya No. 358',
    'price': 0,
    'original_price': 15000,
    'stock': 2,
    'image': null,
    'latitude': -6.3698,
    'longitude': 106.82025,
    'pickup_end': '2026-12-06T19:30:00+07:00',
    'active': true,
    'taken_down': false,
  },
];

final _sampleStoreJson = {
  'id': 10,
  'name': 'Toko Roti Margonda',
  'description': 'Roti rumahan dipanggang setiap pagi.',
  'address': 'Jl. Margonda Raya No. 358, Pondok Cina, Beji',
  'opening_time': '06:00:00',
  'closing_time': '21:00:00',
  'latitude': -6.3698,
  'longitude': 106.82025,
  'is_open': true,
  'category': 'Roti & kue',
  'neighborhood': 'Pondok Cina',
  'city': 'Depok',
  'landmark': 'Seberang Stasiun Pondok Cina',
  'profile_picture': '/media/stores/roti.jpg',
};

final _sampleReviewsJson = {
  'store_id': 10,
  'average_rating': 4.8,
  'review_count': 2,
  'reviews': [
    {
      'id': 1,
      'listing_id': 1,
      'listing_name': 'Roti Sisir Mentega',
      'user_name': 'Budi',
      'rating': 5,
      'comment': 'Masih lembut dan hangat.',
    },
  ],
};

void main() {
  setUp(() {
    ApiService.instance.client = MockClient((req) async {
      final path = req.url.path;
      if (path.endsWith('/api/listings')) {
        return http.Response(jsonEncode(_sampleListingsJson), 200);
      }
      if (path.endsWith('/api/stores/10')) {
        return http.Response(jsonEncode(_sampleStoreJson), 200);
      }
      if (path.endsWith('/api/stores/10/listings')) {
        return http.Response(jsonEncode(_sampleListingsJson), 200);
      }
      if (path.endsWith('/api/stores/10/reviews')) {
        return http.Response(jsonEncode(_sampleReviewsJson), 200);
      }
      return http.Response('{"detail":"not found"}', 404);
    });
  });

  test('StoreDetail.fromJson mem-parse jam buka & URL foto relatif', () {
    final store = StoreDetail.fromJson(_sampleStoreJson);
    expect(store.name, 'Toko Roti Margonda');
    expect(store.defaultHoursLabel, '06.00 – 21.00');
    expect(store.weeklyHours.length, 7);
    expect(store.profilePicture, startsWith('https://'));
  });

  test('CatalogStore mengelompokkan listing satu toko ke 1 pin & memformat jarak', () {
    final store = CatalogStore();
    store.data = _sampleListingsJson.map(Listing.fromJson).toList();

    // 2 listing dari store_id 10 harus dikelompokkan jadi 1 marker pin
    expect(store.mapPins.length, 1);
    expect(store.mapPins.first.listings.length, 2);
    expect(store.mapPins.first.hasDonation, isTrue);

    expect(CatalogStore.formatDistance(354), '350 m');
    expect(CatalogStore.formatDistance(1250), '1,3 km');
  });

  for (final (label, size) in [('ponsel 390', const Size(390, 844)), ('lebar 1000', const Size(1000, 800))]) {
    testWidgets('MapPage render tanpa overflow di layar $label', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ChangeNotifierProvider(
          create: (_) => CatalogStore(),
          child: MaterialApp(theme: AppTheme.light, home: const MapPage()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Peta Sebaran Makanan'), findsOneWidget);
      expect(find.text('1 Toko'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('StoreDetailPage memuat profil toko, listing aktif, dan ulasan tanpa overflow', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => CatalogStore(),
        child: MaterialApp(
          theme: AppTheme.light,
          home: const StoreDetailPage(storeId: 10, initialStoreName: 'Toko Roti Margonda'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Toko Roti Margonda'), findsWidgets);
    expect(find.text('Sedang tayang'), findsOneWidget);
    expect(find.text('Roti Sisir Mentega'), findsOneWidget);

    // Gulir ke bawah untuk memverifikasi blok Jam buka & Ulasan pembeli di layar 390px
    await tester.scrollUntilVisible(find.text('Jam buka'), 300);
    expect(find.text('Jam buka'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Ulasan pembeli'), 300);
    expect(find.text('Ulasan pembeli'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Masih lembut dan hangat.'), 300);
    expect(find.text('Masih lembut dan hangat.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
