import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

import 'package:habisin_mobile/core/services/api_service.dart';
import 'package:habisin_mobile/core/theme.dart';
import 'package:habisin_mobile/modules/auth/auth_store.dart';
import 'package:habisin_mobile/modules/catalog/models/listing.dart';
import 'package:habisin_mobile/modules/catalog/models/store_detail.dart';
import 'package:habisin_mobile/modules/listing/partner_listing_form_page.dart';
import 'package:habisin_mobile/modules/listing/partner_listing_store.dart';
import 'package:habisin_mobile/modules/listing/partner_listings_page.dart';
import 'package:habisin_mobile/modules/store/partner_store_notifier.dart';

final _partnerListingsJson = [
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
    'stock': 4,
    'image': null,
    'latitude': -6.3698,
    'longitude': 106.82025,
    'pickup_end': '2026-12-06T20:30:00+07:00',
    'active': true,
    'taken_down': false,
  },
  {
    'id': 2,
    'name': 'Donat Gula Halus',
    'store': 'Toko Roti Margonda',
    'store_id': 10,
    'category': 'Roti & kue',
    'description': 'Isi 3.',
    'address': 'Jl. Margonda Raya No. 358',
    'price': 6000,
    'original_price': 15000,
    'stock': 0,
    'image': null,
    'latitude': -6.3698,
    'longitude': 106.82025,
    'pickup_end': '2026-12-06T20:00:00+07:00',
    'active': true,
    'taken_down': false,
  },
  {
    'id': 3,
    'name': 'Bolu Pandan Nonaktif',
    'store': 'Toko Roti Margonda',
    'store_id': 10,
    'category': 'Roti & kue',
    'description': 'Sementara nonaktif.',
    'address': 'Jl. Margonda Raya No. 358',
    'price': 10000,
    'original_price': 22000,
    'stock': 3,
    'image': null,
    'latitude': -6.3698,
    'longitude': 106.82025,
    'pickup_end': '2026-12-06T21:00:00+07:00',
    'active': false,
    'taken_down': false,
  },
];

void main() {
  setUp(() {
    ApiService.instance.client = MockClient((req) async {
      final path = req.url.path;
      if (path.endsWith('/api/partner/listings') && req.method == 'GET') {
        return http.Response(jsonEncode(_partnerListingsJson), 200);
      }
      if (path.endsWith('/api/partner/stores') && req.method == 'GET') {
        return http.Response(
          jsonEncode({
            'stores': [
              {
                'id': 10,
                'name': 'Toko Roti Margonda',
                'address': 'Jl. Margonda Raya No. 358',
                'latitude': -6.3698,
                'longitude': 106.82025,
                'is_open': true,
              },
              {
                'id': 20,
                'name': 'Cabang Kukusan',
                'address': 'Jl. Kukusan Raya No. 7',
                'latitude': -6.365,
                'longitude': 106.818,
                'is_open': true,
              },
            ],
          }),
          200,
        );
      }
      if (path.endsWith('/api/auth/csrf')) {
        return http.Response('{"csrfToken":"test-token"}', 200);
      }
      return http.Response('{"detail":"ok"}', 200);
    });
  });

  test(
    'PartnerListingStore memfilter status Tayang, Habis, Nonaktif, dan Semua',
    () {
      final store = PartnerListingStore();
      store.data = _partnerListingsJson.map(Listing.fromJson).toList();

      expect(store.countBy(PartnerListingFilter.all), 3);
      expect(store.countBy(PartnerListingFilter.live), 1);
      expect(store.countBy(PartnerListingFilter.soldOut), 1);
      expect(store.countBy(PartnerListingFilter.inactive), 1);

      store.setFilter(PartnerListingFilter.live);
      expect(store.filteredItems.map((e) => e.id).toList(), [1]);

      store.setFilter(PartnerListingFilter.soldOut);
      expect(store.filteredItems.map((e) => e.id).toList(), [2]);

      store.setFilter(PartnerListingFilter.inactive);
      expect(store.filteredItems.map((e) => e.id).toList(), [3]);

      // Filter multi-toko berdasarkan store_id
      store.stores = [
        const StoreDetail(
          id: 10,
          name: 'Toko Roti Margonda',
          description: '',
          address: 'Jl. Margonda',
          openingTime: '06:00',
          closingTime: '21:00',
          latitude: -6.3698,
          longitude: 106.82025,
          isOpen: true,
        ),
        const StoreDetail(
          id: 20,
          name: 'Cabang Kukusan',
          description: '',
          address: 'Jl. Kukusan',
          openingTime: '06:00',
          closingTime: '21:00',
          latitude: -6.365,
          longitude: 106.818,
          isOpen: true,
        ),
      ];
      store.setFilter(PartnerListingFilter.all);
      store.setStoreFilter(20);
      expect(store.filteredItems, isEmpty);
      store.setStoreFilter(10);
      expect(store.filteredItems.length, 3);
    },
  );

  test('PartnerListingStore.createForStores mengirim POST terpisah untuk tiap toko terpilih', () async {
    final postedStoreIds = <int>[];
    ApiService.instance.client = MockClient((req) async {
      if (req.url.path.endsWith('/api/auth/csrf')) {
        return http.Response('{"csrfToken":"t"}', 200);
      }
      if (req.url.path.endsWith('/api/partner/listings') &&
          req.method == 'POST') {
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        postedStoreIds.add(body['store_id'] as int);
        return http.Response(jsonEncode(_partnerListingsJson.first), 201);
      }
      if (req.url.path.endsWith('/api/partner/listings') &&
          req.method == 'GET') {
        return http.Response(jsonEncode(_partnerListingsJson), 200);
      }
      return http.Response('{"stores":[]}', 200);
    });

    final store = PartnerListingStore();
    await store.createForStores(
      [10, 20],
      {'name': 'Roti Sisir', 'price': 8000},
    );
    expect(postedStoreIds, [10, 20]);
  });

  for (final (label, size, theme) in [
    ('ponsel 390 terang', const Size(390, 844), AppTheme.light),
    ('ponsel 390 gelap', const Size(390, 844), AppTheme.dark),
    ('lebar 1000 grid', const Size(1000, 800), AppTheme.light),
  ]) {
    testWidgets('PartnerListingsPage render tanpa overflow di layar $label', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => AuthStore()),
            ChangeNotifierProvider(create: (_) => PartnerStoreNotifier()),
            ChangeNotifierProvider(create: (_) => PartnerListingStore()),
          ],
          child: MaterialApp(theme: theme, home: const PartnerListingsPage()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Kelola Listing'), findsOneWidget);
      expect(find.text('Roti Sisir Mentega'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final (label, size) in [
    ('ponsel 390', const Size(390, 844)),
    ('lebar 1000', const Size(1000, 800)),
  ]) {
    testWidgets(
      'PartnerListingFormPage render tanpa overflow & validasi kosong di layar $label',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          ChangeNotifierProvider(
            create: (_) => PartnerListingStore(),
            child: MaterialApp(
              theme: AppTheme.light,
              home: PartnerListingFormPage(
                copySource: Listing.fromJson(_partnerListingsJson.first),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Tambah listing'), findsOneWidget);
        expect(find.text('Tayangkan listing'), findsOneWidget);

        // Tekan Tayangkan saat kosong -> validasi form harus muncul
        await tester.tap(find.text('Tayangkan listing'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Nama makanan wajib diisi.'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Nama makanan wajib diisi.'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
