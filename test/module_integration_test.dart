import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:habisin_mobile/core/routes.dart';
import 'package:habisin_mobile/core/services/api_service.dart';
import 'package:habisin_mobile/core/session.dart';
import 'package:habisin_mobile/core/state.dart';
import 'package:habisin_mobile/core/theme.dart';
import 'package:habisin_mobile/core/widgets/components.dart';
import 'package:habisin_mobile/main.dart';
import 'package:habisin_mobile/modules/auth/auth_store.dart';
import 'package:habisin_mobile/modules/auth/models/user.dart';
import 'package:habisin_mobile/modules/catalog/models/listing.dart';
import 'package:habisin_mobile/modules/catalog/models/store_detail.dart';
import 'package:habisin_mobile/modules/listing/partner_listing_store.dart';
import 'package:habisin_mobile/modules/listing/partner_listings_page.dart';
import 'package:habisin_mobile/modules/order/order_api.dart';
import 'package:habisin_mobile/modules/order/order_summary_page.dart';
import 'package:habisin_mobile/modules/order/partner_orders_page.dart';
import 'package:habisin_mobile/modules/store/partner_store_notifier.dart';
import 'package:habisin_mobile/modules/verification/cashier_page.dart';

Map<String, dynamic> _userJson({
  int id = 1,
  String username = 'mitra1',
  String name = 'Toko Mitra',
  String role = 'partner',
}) =>
    {
      'id': id,
      'username': username,
      'name': name,
      'email': '$username@habisin.id',
      'role': role,
      'profile_picture': null,
    };

Map<String, dynamic> _storeJson({
  int id = 10,
  String name = 'Toko Roti Margonda',
  bool isOpen = true,
  String? closedAt,
}) =>
    {
      'id': id,
      'name': name,
      'description': 'Roti hangat setiap pagi.',
      'address': 'Jl. Margonda Raya No. 358',
      'opening_time': '08:00:00',
      'closing_time': '21:00:00',
      'latitude': -6.3698,
      'longitude': 106.82025,
      'is_open': isOpen,
      'category': 'Roti & kue',
      'neighborhood': 'Pondok Cina',
      'city': 'Depok',
      'landmark': '',
      'weekly_hours': const [],
      'closed_at': closedAt,
    };

Map<String, dynamic> _listingJson({
  int id = 1,
  int storeId = 10,
  String storeName = 'Toko Roti Margonda',
  String name = 'Roti Sisir',
  int stock = 4,
  bool active = true,
}) =>
    {
      'id': id,
      'name': name,
      'store': storeName,
      'store_id': storeId,
      'category': 'Roti & kue',
      'description': 'Segar dari oven.',
      'address': 'Jl. Margonda Raya No. 358',
      'price': 8000,
      'original_price': 20000,
      'stock': stock,
      'image': 'https://example.com/roti.jpg',
      'latitude': -6.3698,
      'longitude': 106.82025,
      'pickup_start': DateTime.now().toUtc().toIso8601String(),
      'pickup_end': DateTime.now().add(const Duration(hours: 3)).toUtc().toIso8601String(),
      'prepared_at': DateTime.now().toUtc().toIso8601String(),
      'active': active,
      'taken_down': false,
    };

Future<void> _pumpAppPage(
  WidgetTester tester,
  Widget child, {
  User? signedInUser,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    AppProviders(
      child: Builder(
        builder: (context) {
          if (signedInUser != null) {
            final auth = context.read<AuthStore>();
            if (auth.user == null) {
              auth.commit(signedInUser);
            }
          }
          return MaterialApp(
            theme: AppTheme.light,
            routes: AppRoutes.routes,
            home: Scaffold(body: SafeArea(child: child)),
          );
        },
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() async {
    currentRole.value = Role.pembeli;
    themeMode.value = ThemeMode.light;
    SharedPreferences.setMockInitialValues({});
    await ApiService.instance.clearSession();
    await TicketCache.clear();
  });

  test('ApiService.fetchPartnerListings melempar ApiException 403 tanpa fallback ke listing publik', () async {
    final requested = <String>[];
    ApiService.instance.client = MockClient((req) async {
      requested.add(req.url.path);
      return http.Response('{"detail":"Authentication credentials were not provided."}', 403);
    });

    await expectLater(
      ApiService.instance.fetchPartnerListings(),
      throwsA(isA<ApiException>().having((e) => e.needsLogin, 'needsLogin', isTrue)),
    );
    expect(requested, ['/api/partner/listings']);
  });

  test('ApiService.request memulihkan cookie sesi dari SharedPreferences sebelum mengirim request', () async {
    SharedPreferences.setMockInitialValues({
      'habisin-session-cookies': jsonEncode({'csrftoken': 'tok_saved', 'sessionid': 'sess_saved'}),
    });
    String? seenCookie;
    ApiService.instance.client = MockClient((req) async {
      seenCookie = req.headers['Cookie'];
      return http.Response('[]', 200);
    });

    // Simulasikan restoreSession() yang dimulai saat bootstrap lalu langsung disusul request()
    unawaited(ApiService.instance.restoreSession());
    await ApiService.instance.request('GET', 'reservations');
    expect(seenCookie, contains('sessionid=sess_saved'));
  });

  test('StoreDetail.fromJson mem-parse jadwal weekly_hours format List dari Modul 2', () {
    final detail = StoreDetail.fromJson({
      ..._storeJson(),
      'weekly_hours': [
        {
          'day': 0,
          'enabled': true,
          'sessions': [
            {'start': '08:00', 'end': '12:00'},
            {'start': '14:00', 'end': '21:00'},
          ],
        },
        for (var d = 1; d < 6; d++)
          {
            'day': d,
            'enabled': true,
            'sessions': [
              {'start': '09:00', 'end': '20:00'},
            ],
          },
        {
          'day': 6,
          'enabled': false,
          'sessions': const [],
        },
      ],
    });

    expect(detail.weeklyHours, hasLength(7));
    expect(detail.weeklyHours.first.formatted, '08.00 – 12.00, 14.00 – 21.00');
    expect(detail.weeklyHours[1].formatted, '09.00 – 20.00');
    expect(detail.weeklyHours.last.formatted, 'Tutup');
  });

  group('Modul 3 — Integrasi Autentikasi (M1) & Toko Mitra (M2)', () {
    testWidgets('PartnerListingsPage: belum login tampilkan ajakan Masuk dan tombol Tambah nonaktif', (tester) async {
      ApiService.instance.client = MockClient((req) async {
        return http.Response('{"detail":"Authentication credentials were not provided."}', 403);
      });

      await _pumpAppPage(tester, const PartnerListingsPage());
      expect(find.text('Masuk dulu, ya'), findsOneWidget);
      final addBtn = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Tambah'));
      expect(addBtn.onPressed, isNull);
    });

    testWidgets('PartnerListingsPage: akun pembeli ditolak tanpa memanggil endpoint mitra', (tester) async {
      final calls = <String>[];
      ApiService.instance.client = MockClient((req) async {
        calls.add(req.url.path);
        return http.Response('[]', 200);
      });

      await _pumpAppPage(
        tester,
        const PartnerListingsPage(),
        signedInUser: User.fromJson(_userJson(role: 'buyer', username: 'pembeli1')),
      );
      expect(find.text('Akses ditolak'), findsOneWidget);
      expect(find.text('Pengelolaan listing hanya tersedia untuk akun mitra.'), findsOneWidget);
      expect(calls, isEmpty);
    });

    testWidgets('PartnerListingsPage: mitra belum disetujui tampilkan Menunggu persetujuan admin', (tester) async {
      ApiService.instance.client = MockClient((req) async {
        return http.Response('{"detail":"Akun mitra belum disetujui admin."}', 403);
      });

      await _pumpAppPage(
        tester,
        const PartnerListingsPage(),
        signedInUser: User.fromJson(_userJson(role: 'partner')),
      );
      expect(find.text('Menunggu persetujuan admin'), findsOneWidget);
      expect(find.text('Muat ulang status'), findsOneWidget);
    });

    testWidgets('PartnerListingsPage: mitra tanpa toko diarahkan untuk mendaftarkan toko (Modul 2)', (tester) async {
      ApiService.instance.client = MockClient((req) async {
        if (req.url.path.endsWith('/api/partner/listings')) return http.Response('[]', 200);
        if (req.url.path.endsWith('/api/partner/stores')) return http.Response('{"stores":[]}', 200);
        return http.Response('{}', 404);
      });

      await _pumpAppPage(
        tester,
        const PartnerListingsPage(),
        signedInUser: User.fromJson(_userJson(role: 'partner')),
      );
      expect(find.text('Daftarkan toko dulu'), findsOneWidget);
      expect(find.text('Daftarkan toko'), findsOneWidget);
      final addBtn = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Tambah'));
      expect(addBtn.onPressed, isNull);
    });

    testWidgets('PartnerListingsPage: membuat listing mengirim store_id dari Modul 2 dan prepared_at', (tester) async {
      Map<String, dynamic>? createdPayload;
      final listings = <Map<String, dynamic>>[];

      ApiService.instance.client = MockClient((req) async {
        final path = req.url.path.split('/api/').last;
        if (path == 'auth/csrf') return http.Response('{"csrfToken":"tok"}', 200);
        if (path == 'partner/stores') {
          return http.Response(
            jsonEncode({
              'stores': [
                _storeJson(id: 10, name: 'Toko Roti Margonda'),
                _storeJson(id: 20, name: 'Cabang Beji'),
              ],
            }),
            200,
          );
        }
        if (path == 'partner/listings' && req.method == 'GET') {
          return http.Response(jsonEncode(listings), 200);
        }
        if (path == 'partner/listings' && req.method == 'POST') {
          createdPayload = jsonDecode(req.body) as Map<String, dynamic>;
          final item = _listingJson(
            id: 99,
            storeId: createdPayload!['store_id'] as int,
            storeName: 'Cabang Beji',
            name: createdPayload!['name'] as String,
          );
          listings.add(item);
          return http.Response(jsonEncode(item), 201);
        }
        return http.Response('{}', 404);
      });

      await _pumpAppPage(
        tester,
        const PartnerListingsPage(),
        signedInUser: User.fromJson(_userJson(role: 'partner')),
      );
      expect(find.text('Belum ada produk makanan surplus'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Tambah'));
      await tester.pumpAndSettle();

      // Pilih toko cabang kedua (id: 20) — chip toko M3 inklusif, default toko pertama terpilih
      await tester.tap(find.text('Toko Roti Margonda').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cabang Beji').last);
      await tester.pumpAndSettle();

      // Beralih ke mode URL foto karena default form M3 adalah mode Upload foto
      final useUrlBtn = find.text('Gunakan URL');
      await tester.ensureVisible(useUrlBtn);
      await tester.tap(useUrlBtn);
      await tester.pumpAndSettle();

      // Isi kolom lewat label AppInput agar tidak bergantung urutan widget
      Future<void> fill(String label, String value) async {
        final input = find.ancestor(
          of: find.text(label),
          matching: find.byType(AppInput),
        );
        await tester.ensureVisible(input);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.descendant(of: input, matching: find.byType(TextFormField)),
          value,
        );
      }

      await fill('URL foto makanan', 'https://example.com/croissant.jpg');
      await fill('Nama makanan', 'Croissant Cokelat');
      await fill('Harga normal (Rp)', '24000');
      await fill('Harga sekarang (Rp)', '12000');
      await fill('Deskripsi makanan (opsional)', 'Sisa panggang sore');

      final submitBtn = find.widgetWithText(AppButton, 'Tayangkan listing');
      await tester.ensureVisible(submitBtn);
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();

      expect(createdPayload?['store_id'], 20);
      expect(createdPayload?['prepared_at'], isNotEmpty);
      expect(find.text('Croissant Cokelat'), findsOneWidget);
    });

    test('PartnerListingStore menyimpan undo_token dari sold-out dan mengirimkannya saat undo', () async {
      final calls = <(String, String?)>[];
      ApiService.instance.client = MockClient((req) async {
        final path = req.url.path.split('/api/').last;
        if (path == 'auth/csrf') return http.Response('{"csrfToken":"tok"}', 200);
        if (path == 'partner/listings') {
          return http.Response(jsonEncode([_listingJson(id: 5, stock: 3)]), 200);
        }
        if (path == 'partner/listings/5/sold-out') {
          calls.add(('sold-out', null));
          return http.Response(
            jsonEncode({'listing': _listingJson(id: 5, stock: 0), 'undo_token': 'uuid-undo-123'}),
            200,
          );
        }
        if (path == 'partner/listings/5/undo-sold-out') {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          calls.add(('undo-sold-out', body['token'] as String?));
          return http.Response(jsonEncode(_listingJson(id: 5, stock: 3)), 200);
        }
        return http.Response('{}', 404);
      });

      final store = PartnerListingStore();
      await store.load();
      await store.toggleSoldOut(store.listings.first);
      await store.toggleSoldOut(Listing.fromJson(_listingJson(id: 5, stock: 0)));

      expect(calls, [('sold-out', null), ('undo-sold-out', 'uuid-undo-123')]);
    });
  });

  group('Modul 7 & 8 — Auth & Multi-Toko', () {
    testWidgets('CashierPage: belum login sembunyikan kotak kode & scanner dan tampilkan Masuk dulu, ya', (tester) async {
      ApiService.instance.client = MockClient((_) async {
        return http.Response('{"detail":"Authentication credentials were not provided."}', 403);
      });

      await _pumpAppPage(tester, const CashierPage());
      expect(find.text('Masuk dulu, ya'), findsOneWidget);
      expect(find.byKey(const Key('code-input')), findsNothing);
      expect(find.text('Pindai QR (kamera)'), findsNothing);
    });

    testWidgets('CashierPage: mitra belum disetujui tampilkan Menunggu persetujuan admin', (tester) async {
      ApiService.instance.client = MockClient((_) async {
        return http.Response('{"detail":"Akun mitra belum disetujui admin."}', 403);
      });

      await _pumpAppPage(
        tester,
        const CashierPage(),
        signedInUser: User.fromJson(_userJson(role: 'partner')),
      );
      expect(find.text('Menunggu persetujuan admin'), findsOneWidget);
      expect(find.byKey(const Key('code-input')), findsNothing);
    });

    testWidgets('OrderSummaryPage: akun mitra melihat pesan Khusus akun pembeli', (tester) async {
      final calls = <String>[];
      ApiService.instance.client = MockClient((req) async {
        calls.add(req.url.path);
        return http.Response('{}', 200);
      });

      await _pumpAppPage(
        tester,
        OrderSummaryPage.create(Listing.fromJson(_listingJson())),
        signedInUser: User.fromJson(_userJson(role: 'partner')),
      );
      expect(find.text('Khusus akun pembeli'), findsOneWidget);
      expect(calls, isEmpty);
    });

    testWidgets('PartnerOrdersPage: mendukung filter per toko bila mitra memiliki > 1 toko', (tester) async {
      final queries = <String?>[];
      ApiService.instance.client = MockClient((req) async {
        if (req.url.path.endsWith('/api/partner/stores')) {
          return http.Response(
            jsonEncode({
              'stores': [
                _storeJson(id: 10, name: 'Toko Satu'),
                _storeJson(id: 20, name: 'Toko Dua'),
              ],
            }),
            200,
          );
        }
        if (req.url.path.endsWith('/api/partner/orders')) {
          queries.add(req.url.queryParameters['store_id']);
          return http.Response(jsonEncode({'results': [], 'count': 0, 'counts': {}}), 200);
        }
        return http.Response('{}', 404);
      });

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        AppProviders(
          child: Builder(
            builder: (context) {
              final auth = context.read<AuthStore>();
              if (auth.user == null) {
                auth.commit(User.fromJson(_userJson(role: 'partner')));
                context.read<PartnerStoreNotifier>().load();
              }
              return MaterialApp(theme: AppTheme.light, home: const Scaffold(body: PartnerOrdersPage()));
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Semua toko'), findsOneWidget);
      expect(find.text('Toko Dua'), findsOneWidget);
      await tester.ensureVisible(find.text('Toko Dua'));
      await tester.tap(find.text('Toko Dua'));
      await tester.pumpAndSettle();
      expect(queries.last, '20');
    });

    testWidgets('HomeShell: login sebagai pembeli di Akun lalu kembali ke Pesanan langsung memuat pesanan', (tester) async {
      var loggedIn = false;
      ApiService.instance.client = MockClient((req) async {
        final path = req.url.path.split('/api/').last;
        if (path == 'auth/csrf') return http.Response('{"csrfToken":"tok"}', 200);
        if (path == 'auth/login') {
          loggedIn = true;
          return http.Response(jsonEncode(_userJson(role: 'buyer', username: 'pembeli1', name: 'Budi')), 200);
        }
        if (path == 'reservations') {
          if (!loggedIn) {
            return http.Response('{"detail":"Authentication credentials were not provided."}', 403);
          }
          return http.Response('[]', 200);
        }
        if (path == 'listings') return http.Response('[]', 200);
        return http.Response('{"detail":"x"}', 403);
      });

      await tester.pumpWidget(const HabisinApp());
      await tester.pumpAndSettle();

      await tester.tap(find.descendant(of: find.byKey(const Key('bottom-nav')), matching: find.text('Pesanan')));
      await tester.pumpAndSettle();
      expect(find.text('Masuk dulu, ya'), findsOneWidget);

      await tester.tap(find.descendant(of: find.byKey(const Key('bottom-nav')), matching: find.text('Akun')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Masuk'));
      await tester.pumpAndSettle();

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'pembeli1');
      await tester.enterText(fields.at(1), 'rahasia123');
      await tester.tap(find.widgetWithText(FilledButton, 'Masuk'));
      await tester.pumpAndSettle();

      await tester.tap(find.descendant(of: find.byKey(const Key('bottom-nav')), matching: find.text('Pesanan')));
      await tester.pumpAndSettle();
      expect(find.text('Belum ada pesanan aktif.'), findsOneWidget);
    });
  });
}
