import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:habisin_mobile/core/services/api_service.dart';
import 'package:habisin_mobile/core/session.dart';
import 'package:habisin_mobile/core/state.dart';
import 'package:habisin_mobile/core/theme.dart';
import 'package:habisin_mobile/modules/auth/auth_page.dart';
import 'package:habisin_mobile/modules/auth/auth_store.dart';
import 'package:habisin_mobile/modules/auth/login_page.dart';
import 'package:habisin_mobile/modules/auth/models/user.dart';
import 'package:habisin_mobile/modules/order/order_api.dart';
import 'package:habisin_mobile/modules/store/models/partner_store.dart';
import 'package:habisin_mobile/modules/store/store_form_page.dart';
import 'package:habisin_mobile/modules/store/store_page.dart';

Map<String, dynamic> _userJson({
  int id = 1,
  String username = 'rozan',
  String name = 'Rozan Laudzai',
  String email = 'rozan@habisin.id',
  String role = 'buyer',
  String? profilePicture = '/media/profiles/rozan.jpg',
}) =>
    {
      'id': id,
      'username': username,
      'name': name,
      'email': email,
      'role': role,
      'profile_picture': profilePicture,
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
      'description': 'Roti hangat dipanggang setiap pagi.',
      'address': 'Jl. Margonda Raya No. 358, Pondok Cina',
      'opening_time': '08:00:00',
      'closing_time': '21:00:00',
      'latitude': -6.3698,
      'longitude': 106.82025,
      'is_open': isOpen,
      'category': 'Roti & kue',
      'neighborhood': 'Pondok Cina',
      'city': 'Depok',
      'landmark': 'Seberang Stasiun Pondok Cina',
      'weekly_hours': [
        for (var d = 0; d < 7; d++)
          {
            'day': d,
            'enabled': true,
            'sessions': [
              {'start': '08:00', 'end': '21:00'},
            ],
          },
      ],
      'closed_at': closedAt,
    };

Future<void> _pumpWithProviders(
  WidgetTester tester,
  Widget child, {
  ThemeData? theme,
  Size size = const Size(390, 844),
  User? signedInUser,
}) async {
  tester.view.physicalSize = size;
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
            theme: theme ?? AppTheme.light,
            home: child,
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

  group('Modul 1 — Autentikasi & Manajemen Pengguna', () {
    test('User model round-trip JSON, inisial, dan role mapping', () {
      final buyer = User.fromJson(_userJson(role: 'buyer', name: 'Rani Aprilia'));
      expect(buyer.appRole, Role.pembeli);
      expect(buyer.roleLabel, 'Pembeli');
      expect(buyer.initials, 'RA');
      expect(buyer.profilePicture, startsWith('https://'));

      final roundTrip = User.fromJson(jsonDecode(jsonEncode(buyer.toJson())) as Map<String, dynamic>);
      expect(roundTrip.username, 'rozan');
      expect(roundTrip.name, 'Rani Aprilia');

      expect(User.fromJson(_userJson(role: 'partner')).appRole, Role.mitra);
      expect(User.fromJson(_userJson(role: 'admin')).appRole, Role.admin);
    });

    test('ApiService menyimpan cookie (termasuk Expires berkoma) & memulihkan sesi', () async {
      ApiService.instance.client = MockClient((req) async {
        if (req.url.path.endsWith('/api/auth/csrf')) {
          return http.Response(
            '{"csrfToken":"csrf_abc"}',
            200,
            headers: {
              'set-cookie': 'csrftoken=csrf_abc; expires=Wed, 09 Jun 2027 10:18:14 GMT; Path=/, sessionid=sess_xyz; expires=Wed, 09 Jun 2027 10:18:14 GMT; HttpOnly; Path=/',
            },
          );
        }
        expect(req.headers['Cookie'], contains('sessionid=sess_xyz'));
        expect(req.headers['X-CSRFToken'], 'csrf_abc');
        return http.Response(jsonEncode(_userJson(role: 'partner')), 200);
      });

      await ApiService.instance.ensureCsrfToken();
      await ApiService.instance.clearSession();

      // Simulasikan session tersimpan lalu restoreSession() pada AuthStore
      SharedPreferences.setMockInitialValues({
        'habisin-session-cookies': jsonEncode({'csrftoken': 'csrf_abc', 'sessionid': 'sess_xyz'}),
      });
      final auth = AuthStore();
      await auth.restoreSession();
      expect(auth.isAuthenticated, isTrue);
      expect(auth.user?.role, 'partner');
      expect(currentRole.value, Role.mitra);
    });

    testWidgets('AuthPage login gagal tampilkan ErrorBand lalu login berhasil menyinkronkan peran', (tester) async {
      var attempts = 0;
      ApiService.instance.client = MockClient((req) async {
        if (req.url.path.endsWith('/api/auth/csrf')) {
          return http.Response('{"csrfToken":"tok1"}', 200);
        }
        if (req.url.path.endsWith('/api/auth/login')) {
          attempts++;
          if (attempts == 1) {
            return http.Response('{"detail":"Username atau password salah."}', 400);
          }
          expect(req.headers['X-CSRFToken'], 'tok1');
          return http.Response(jsonEncode(_userJson(role: 'partner', username: 'mitra_roti')), 200);
        }
        return http.Response('{}', 404);
      });

      await _pumpWithProviders(tester, const AuthPage());
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'mitra_roti');
      await tester.enterText(fields.at(1), 'salah');
      await tester.tap(find.widgetWithText(FilledButton, 'Masuk'));
      await tester.pumpAndSettle();
      expect(find.text('Username atau password salah.'), findsOneWidget);

      await tester.enterText(fields.at(1), 'benar123');
      await tester.tap(find.widgetWithText(FilledButton, 'Masuk'));
      await tester.pumpAndSettle();
      expect(currentRole.value, Role.mitra);
    });

    testWidgets('AuthPage registrasi cek ketersediaan username (debounced) dan kirim role partner', (tester) async {
      Map<String, dynamic>? registeredPayload;
      ApiService.instance.client = MockClient((req) async {
        if (req.url.path.endsWith('/api/auth/csrf')) {
          return http.Response('{"csrfToken":"tok2"}', 200);
        }
        if (req.url.path.endsWith('/api/auth/username')) {
          final q = req.url.queryParameters['username'];
          return http.Response(jsonEncode({'valid': true, 'available': q != 'taken_user'}), 200);
        }
        if (req.url.path.endsWith('/api/auth/register')) {
          registeredPayload = jsonDecode(req.body) as Map<String, dynamic>;
          return http.Response(jsonEncode(_userJson(role: 'partner', username: 'new_mitra')), 201);
        }
        return http.Response('{}', 404);
      });

      await _pumpWithProviders(tester, const AuthPage(register: true));
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'Toko Baru');
      await tester.enterText(fields.at(1), 'taken_user');
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pumpAndSettle();
      expect(find.text('Username sudah digunakan.'), findsOneWidget);

      await tester.enterText(fields.at(1), 'new_mitra');
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pumpAndSettle();
      expect(find.text('Username tersedia ✓'), findsOneWidget);

      await tester.enterText(fields.at(2), 'mitra@habisin.id');
      await tester.enterText(fields.at(3), 'Rahasia123');
      await tester.enterText(fields.at(4), 'Rahasia123');
      await tester.ensureVisible(find.text('Mitra'));
      await tester.tap(find.text('Mitra'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.widgetWithText(FilledButton, 'Buat akun'));
      await tester.tap(find.widgetWithText(FilledButton, 'Buat akun'));
      await tester.pumpAndSettle();

      expect(registeredPayload?['role'], 'partner');
      expect(registeredPayload?['username'], 'new_mitra');
      expect(currentRole.value, Role.mitra);
    });

    testWidgets('Profil: edit profil, ganti password, hapus akun, dan logout', (tester) async {
      final calls = <String>[];
      ApiService.instance.client = MockClient((req) async {
        final path = req.url.path.split('/api/').last;
        calls.add('${req.method} $path');
        if (path == 'auth/csrf') return http.Response('{"csrfToken":"t"}', 200);
        if (path == 'auth/me' && req.method == 'PATCH') {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode(_userJson(name: body['name'] as String, email: body['email'] as String)),
            200,
          );
        }
        if (path == 'auth/password' && req.method == 'POST') {
          return http.Response('{"detail":"Password berhasil diubah."}', 200);
        }
        if (path == 'auth/me' && req.method == 'DELETE') {
          return http.Response('', 204);
        }
        if (path == 'auth/logout' && req.method == 'POST') {
          return http.Response('{"detail":"Berhasil keluar."}', 200);
        }
        return http.Response(jsonEncode(_userJson()), 200);
      });

      await _pumpWithProviders(
        tester,
        const Scaffold(body: LoginPage()),
        signedInUser: User.fromJson(_userJson()),
      );
      expect(find.text('Rozan Laudzai'), findsOneWidget);

      // Edit Profil
      await tester.tap(find.text('Edit Profil'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, 'Rozan Baru');
      await tester.tap(find.widgetWithText(FilledButton, 'Simpan perubahan'));
      await tester.pumpAndSettle();
      expect(find.text('Rozan Baru'), findsOneWidget);

      // Logout
      await tester.scrollUntilVisible(find.text('Keluar'), 200);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Keluar'));
      await tester.pumpAndSettle();
      expect(calls, contains('POST auth/logout'));
      expect(find.text('Masuk ke HABISIN'), findsOneWidget);
    });

    testWidgets('Profil: ganti password dan hapus akun', (tester) async {
      final calls = <String>[];
      ApiService.instance.client = MockClient((req) async {
        final path = req.url.path.split('/api/').last;
        calls.add('${req.method} $path');
        if (path == 'auth/csrf') return http.Response('{"csrfToken":"t"}', 200);
        if (path == 'auth/password' && req.method == 'POST') {
          return http.Response('{"detail":"Password berhasil diubah."}', 200);
        }
        if (path == 'auth/me' && req.method == 'DELETE') {
          return http.Response('', 204);
        }
        return http.Response(jsonEncode(_userJson()), 200);
      });

      await _pumpWithProviders(
        tester,
        const Scaffold(body: LoginPage()),
        signedInUser: User.fromJson(_userJson()),
      );

      // Ganti Password
      await tester.tap(find.text('Ganti Password'));
      await tester.pumpAndSettle();
      final pwFields = find.byType(TextFormField);
      await tester.enterText(pwFields.at(0), 'Lama1234');
      await tester.enterText(pwFields.at(1), 'Baru1234');
      await tester.enterText(pwFields.at(2), 'Baru1234');
      await tester.tap(find.widgetWithText(FilledButton, 'Simpan password baru'));
      await tester.pumpAndSettle();
      expect(calls, contains('POST auth/password'));

      // Hapus Akun
      await tester.tap(find.text('Hapus Akun'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, 'Baru1234');
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Hapus akun permanen'));
      await tester.pumpAndSettle();
      expect(calls, contains('DELETE auth/me'));
      expect(find.text('Masuk ke HABISIN'), findsOneWidget);
    });

    for (final (name, theme) in [('terang', AppTheme.light), ('gelap', AppTheme.dark)]) {
      testWidgets('AuthPage dan LoginPage tanpa overflow di 390px (tema $name)', (tester) async {
        ApiService.instance.client = MockClient((_) async => http.Response('{}', 403));
        await _pumpWithProviders(tester, const AuthPage(register: true), theme: theme);
        expect(tester.takeException(), isNull);

        await _pumpWithProviders(
          tester,
          const Scaffold(body: LoginPage()),
          theme: theme,
          signedInUser: User.fromJson(_userJson(role: 'partner')),
        );
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('Modul 2 — Onboarding Mitra & Geocoding Toko', () {
    test('PartnerStore round-trip JSON dan default schedule fallback', () {
      final store = PartnerStore.fromJson(_storeJson());
      expect(store.statusLabel, 'Aktif');
      expect(store.effectiveSchedule().length, 7);

      final roundTrip = PartnerStore.fromJson(jsonDecode(jsonEncode(store.toJson())) as Map<String, dynamic>);
      expect(roundTrip.name, 'Toko Roti Margonda');
      expect(roundTrip.weeklyHours.length, 7);
    });

    testWidgets('StorePage menampilkan status menunggu persetujuan admin saat 403', (tester) async {
      ApiService.instance.client = MockClient((req) async {
        if (req.url.path.endsWith('/api/partner/stores')) {
          return http.Response('{"detail":"Akun mitra belum disetujui admin."}', 403);
        }
        return http.Response('{}', 404);
      });

      await _pumpWithProviders(tester, const StorePage());
      expect(find.text('Menunggu persetujuan admin'), findsOneWidget);
      expect(find.text('Muat ulang status'), findsOneWidget);
    });

    testWidgets('StorePage onboarding toko baru dengan Nominatim geocoding dan konfirmasi pin', (tester) async {
      final stores = <Map<String, dynamic>>[];
      Map<String, dynamic>? createdPayload;

      ApiService.instance.client = MockClient((req) async {
        final path = req.url.path.split('/api/').last;
        if (path == 'auth/csrf') return http.Response('{"csrfToken":"tok_store"}', 200);
        if (path == 'partner/stores' && req.method == 'GET') {
          return http.Response(jsonEncode({'stores': stores}), 200);
        }
        if (path == 'partner/geocode' && req.method == 'POST') {
          return http.Response(
            jsonEncode({
              'results': [
                {
                  'display_name': 'Jl. Margonda Raya No. 358, Depok',
                  'latitude': -6.3698,
                  'longitude': 106.82025,
                },
              ],
              'geocode_token': 'signed-geo-token',
            }),
            200,
          );
        }
        if (path == 'partner/stores' && req.method == 'POST') {
          createdPayload = jsonDecode(req.body) as Map<String, dynamic>;
          final created = _storeJson(id: 99, name: createdPayload!['name'] as String);
          stores.add(created);
          return http.Response(jsonEncode(created), 201);
        }
        return http.Response('{}', 404);
      });

      await _pumpWithProviders(tester, const StorePage());
      expect(find.text('Belum ada toko terdaftar'), findsOneWidget);

      await tester.tap(find.text('Daftarkan toko'));
      await tester.pumpAndSettle();

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'Roti Kukus Beji');
      await tester.enterText(fields.at(1), 'Roti kukus hangat setiap sore.');
      await tester.tap(find.text('Roti & kue'));
      await tester.pumpAndSettle();

      await tester.enterText(fields.at(2), 'Jl. Margonda Raya No. 358, Depok');
      await tester.ensureVisible(find.text('Cari lokasi alamat'));
      await tester.tap(find.text('Cari lokasi alamat'));
      await tester.pumpAndSettle();

      expect(find.text('Jl. Margonda Raya No. 358, Depok'), findsWidgets);
      final confirmBox = find.byType(CheckboxListTile);
      await tester.ensureVisible(confirmBox);
      await tester.tap(confirmBox);
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.widgetWithText(FilledButton, 'Daftarkan toko'));
      await tester.tap(find.widgetWithText(FilledButton, 'Daftarkan toko'));
      await tester.pumpAndSettle();

      expect(createdPayload?['geocode_token'], 'signed-geo-token');
      expect(createdPayload?['location_confirmed'], isTrue);
      expect(createdPayload?['category'], 'Roti & kue');
      expect((createdPayload?['weekly_hours'] as List).length, 7);
      expect(find.text('Roti Kukus Beji'), findsOneWidget);
    });

    testWidgets('StorePage tutup sementara, tutup permanen, dan hapus toko', (tester) async {
      final stores = <Map<String, dynamic>>[_storeJson(id: 10, name: 'Toko Roti Margonda')];

      ApiService.instance.client = MockClient((req) async {
        final path = req.url.path.split('/api/').last;
        if (path == 'auth/csrf') return http.Response('{"csrfToken":"tok"}', 200);
        if (path == 'partner/stores' && req.method == 'GET') {
          return http.Response(jsonEncode({'stores': stores}), 200);
        }
        if (path == 'partner/stores/10' && req.method == 'PATCH') {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          stores[0] = _storeJson(id: 10, name: 'Toko Roti Margonda', isOpen: body['is_open'] as bool);
          return http.Response(jsonEncode(stores[0]), 200);
        }
        if (path == 'partner/stores/11/close' && req.method == 'POST') {
          final closed = _storeJson(
            id: 11,
            name: 'Kedai Kedua',
            isOpen: false,
            closedAt: '2026-12-07T12:00:00Z',
          );
          stores[0] = closed;
          return http.Response(jsonEncode(closed), 200);
        }
        if (path == 'partner/stores/10' && req.method == 'DELETE') {
          stores.clear();
          return http.Response('', 204);
        }
        return http.Response('{}', 404);
      });

      await _pumpWithProviders(tester, const StorePage());
      expect(find.text('Toko Roti Margonda'), findsOneWidget);
      expect(find.text('Aktif'), findsOneWidget);

      // Tutup sementara
      await tester.scrollUntilVisible(find.text('Tutup toko sementara'), 200);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tutup toko sementara'));
      await tester.pumpAndSettle();
      expect(find.text('Ditutup sementara'), findsOneWidget);

      // Tunggu snackbar hilang lalu gulir sampai tombol Hapus toko terlihat jelas di atas tepi bawah
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Hapus toko'), 200);
      await tester.drag(find.byType(ListView), const Offset(0, -120));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hapus toko'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextFormField)),
        'Toko Roti Margonda',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.widgetWithText(FilledButton, 'Hapus toko')));
      await tester.pumpAndSettle();
      expect(find.text('Belum ada toko terdaftar'), findsOneWidget);
    });

    testWidgets('StorePage tutup toko permanen dengan konfirmasi nama', (tester) async {
      final stores = <Map<String, dynamic>>[_storeJson(id: 11, name: 'Kedai Kedua')];
      ApiService.instance.client = MockClient((req) async {
        final path = req.url.path.split('/api/').last;
        if (path == 'auth/csrf') return http.Response('{"csrfToken":"tok"}', 200);
        if (path == 'partner/stores' && req.method == 'GET') {
          return http.Response(jsonEncode({'stores': stores}), 200);
        }
        if (path == 'partner/stores/11/close' && req.method == 'POST') {
          final closed = _storeJson(
            id: 11,
            name: 'Kedai Kedua',
            isOpen: false,
            closedAt: '2026-12-07T12:00:00Z',
          );
          stores[0] = closed;
          return http.Response(jsonEncode(closed), 200);
        }
        return http.Response('{}', 404);
      });

      await _pumpWithProviders(tester, const StorePage());
      await tester.scrollUntilVisible(find.text('Tutup toko permanen'), 200);
      await tester.drag(find.byType(ListView), const Offset(0, -120));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tutup toko permanen'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextFormField)),
        'Kedai Kedua',
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: find.byType(AlertDialog), matching: find.widgetWithText(FilledButton, 'Tutup permanen')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Ditutup permanen'), findsOneWidget);
    });

    testWidgets('Edit toko tanpa mengubah alamat tidak meminta ulang geocode_token', (tester) async {
      Map<String, dynamic>? patchedPayload;
      final existing = PartnerStore.fromJson(_storeJson(id: 10, name: 'Toko Lama'));

      ApiService.instance.client = MockClient((req) async {
        final path = req.url.path.split('/api/').last;
        if (path == 'auth/csrf') return http.Response('{"csrfToken":"tok"}', 200);
        if (path == 'partner/stores/10' && req.method == 'PATCH') {
          patchedPayload = jsonDecode(req.body) as Map<String, dynamic>;
          return http.Response(jsonEncode(_storeJson(id: 10, name: patchedPayload!['name'] as String)), 200);
        }
        return http.Response('{}', 404);
      });

      await _pumpWithProviders(tester, StoreFormPage(store: existing));
      await tester.enterText(find.byType(TextFormField).first, 'Toko Baru');
      await tester.ensureVisible(find.widgetWithText(FilledButton, 'Simpan perubahan'));
      await tester.tap(find.widgetWithText(FilledButton, 'Simpan perubahan'));
      await tester.pumpAndSettle();

      expect(patchedPayload?['name'], 'Toko Baru');
      expect(patchedPayload?.containsKey('geocode_token'), isFalse);
    });

    for (final (name, theme) in [('terang', AppTheme.light), ('gelap', AppTheme.dark)]) {
      testWidgets('StorePage dan StoreFormPage tanpa overflow di 390px (tema $name)', (tester) async {
        ApiService.instance.client = MockClient((req) async {
          if (req.url.path.endsWith('/api/partner/stores')) {
            return http.Response(jsonEncode({'stores': [_storeJson()]}), 200);
          }
          return http.Response('{}', 404);
        });

        await _pumpWithProviders(tester, const StorePage(), theme: theme);
        expect(tester.takeException(), isNull);

        await _pumpWithProviders(
          tester,
          StoreFormPage(store: PartnerStore.fromJson(_storeJson())),
          theme: theme,
        );
        expect(tester.takeException(), isNull);
      });
    }
  });
}
