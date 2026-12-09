import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:habisin_mobile/core/services/api_service.dart';
import 'package:habisin_mobile/core/session.dart';
import 'package:habisin_mobile/core/theme.dart';
import 'package:habisin_mobile/core/widgets/component_gallery.dart';
import 'package:habisin_mobile/core/widgets/components.dart';
import 'package:habisin_mobile/main.dart';

import 'package:habisin_mobile/modules/moderation/admin_summary_page.dart';
import 'package:habisin_mobile/modules/moderation/partner_approval_page.dart';
import 'package:habisin_mobile/modules/moderation/admin_listings_page.dart';
import 'package:habisin_mobile/modules/moderation/moderation_log_page.dart';
import 'package:habisin_mobile/modules/review/admin_complaints_page.dart';

Finder _tab(String label) => find.descendant(
  of: find.byKey(const Key('bottom-nav')),
  matching: find.text(label),
);

Future<void> _visitTabs(
  WidgetTester tester,
  Map<String, String> tabToTitle,
) async {
  for (final MapEntry(key: tab, value: title) in tabToTitle.entries) {
    await tester.tap(_tab(tab));
    await tester.pumpAndSettle();
    expect(find.text(title), findsOneWidget, reason: tab);
  }
}

Future<void> _openAndBack(
  WidgetTester tester,
  Finder opener,
  String title,
) async {
  await tester.tap(opener);
  await tester.pumpAndSettle();
  expect(find.text(title), findsWidgets, reason: title);
  await tester.tap(find.byType(BackButton));
  await tester.pumpAndSettle();
  expect(find.byKey(const Key('bottom-nav')), findsOneWidget);
}

void main() {
  setUp(() async {
    currentRole.value = Role.pembeli;
    themeMode.value = ThemeMode.light;
    SharedPreferences.setMockInitialValues({});
    await ApiService.instance.clearSession();
    ApiService.instance.client = MockClient((_) async => http.Response('{"detail":"x"}', 403));
  });

  testWidgets('pembeli: tab, toggle peta/daftar, halaman ulasan', (tester) async {
    // Pembeli harus login agar menu 'Ulasan & Komplain saya' tampil di tab Akun.
    ApiService.instance.client = MockClient((req) async {
      if (req.url.path.endsWith('/api/auth/me')) {
        return http.Response(
          '{"id":1,"username":"pembeli1","name":"Budi Pembeli","email":"budi@habisin.id","role":"buyer","profile_picture":null}',
          200,
        );
      }
      return http.Response('{"detail":"x"}', 403);
    });
    await tester.pumpWidget(const HabisinApp());
    await tester.pumpAndSettle();
    expect(find.text('Peta Sebaran Makanan'), findsOneWidget);
    await tester.tap(find.text('Daftar'));
    await tester.pumpAndSettle();
    expect(find.text('Katalog & Pencarian'), findsOneWidget);

    await _visitTabs(tester, {'Pesanan': 'Pesanan saya', 'Akun': 'Kelola Akun'});
    final ulasanMenu = find.text('Ulasan & Komplain saya');
    await tester.scrollUntilVisible(ulasanMenu, 100, scrollable: find.byType(Scrollable).last);
    await _openAndBack(tester, ulasanMenu, 'Ulasan & laporan');
  });

  testWidgets('mitra: kelima tab dan profil toko', (tester) async {
    currentRole.value = Role.mitra;
    await tester.pumpWidget(const HabisinApp());
    await _visitTabs(tester, {
      'Listing': 'Kelola Listing',
      'Verifikasi': 'Verifikasi kode',
      'Pesanan': 'Pesanan masuk',
      'Dasbor': 'PERFORMA PENJUALAN',
      'Akun': 'Masuk ke HABISIN',
    });
    await _openAndBack(tester, find.text('Profil Toko'), 'Profil Toko');
  });

  testWidgets('admin: kelima tab dan akun dari avatar', (tester) async {
    currentRole.value = Role.admin;
    await tester.pumpWidget(const HabisinApp());

    final pages = <String, Type>{
      'Pendaftaran': PartnerApprovalPage,
      'Listing': AdminListingsPage,
      'Laporan': AdminComplaintsPage,
      'Log': ModerationLogPage,
      'Ringkasan': AdminSummaryPage,
    };

    for (final entry in pages.entries) {
      await tester.tap(_tab(entry.key));
      await tester.pumpAndSettle();

      expect(
        find.byType(entry.value),
        findsOneWidget,
        reason: entry.key,
      );
    }

    await _openAndBack(tester, find.byTooltip('Akun'), 'Akun');
  });

  test('rupiah() memakai titik ribuan', () {
    expect(rupiah(0), 'Rp0');
    expect(rupiah(8000), 'Rp8.000');
    expect(rupiah(1250000), 'Rp1.250.000');
  });

  for (final (name, theme) in [
    ('terang', AppTheme.light),
    ('gelap', AppTheme.dark),
  ]) {
    testWidgets(
      'galeri komponen render tanpa overflow di layar ponsel 390 (tema $name)',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(theme: theme, home: const ComponentGallery()),
        );
        // Gulir ke bawah agar semua komponen ikut di-render.
        await tester.drag(find.byType(ListView), const Offset(0, -3000));
        await tester.pump();
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('pilihan tema di Akun mengganti palet aplikasi', (tester) async {
    await tester.pumpWidget(const HabisinApp());
    Color bg() =>
        tester.widget<Scaffold>(find.byType(Scaffold).first).backgroundColor ??
        Theme.of(tester.element(find.byType(Scaffold).first))
            .scaffoldBackgroundColor;
    expect(bg(), AppColors.light.bg);

    await tester.tap(_tab('Akun'));
    await tester.pumpAndSettle();
    final gelap = find.text('Gelap');
    await tester.scrollUntilVisible(
      gelap,
      100,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.ensureVisible(gelap);
    await tester.pumpAndSettle();
    await tester.tap(gelap);
    await tester.pumpAndSettle();
    expect(bg(), AppColors.dark.bg);
  });

  testWidgets('login sebagai mitra mengganti bottom navigation', (tester) async {
    ApiService.instance.client = MockClient((req) async {
      if (req.url.path.endsWith('/api/auth/csrf')) {
        return http.Response('{"csrfToken":"tok123"}', 200);
      }
      if (req.url.path.endsWith('/api/auth/login')) {
        return http.Response(
          '{"id":2,"username":"mitra1","name":"Toko Mitra","email":"mitra@habisin.id","role":"partner","profile_picture":null}',
          200,
        );
      }
      return http.Response('{"detail":"x"}', 403);
    });
    await tester.pumpWidget(const HabisinApp());
    await tester.tap(_tab('Akun'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Masuk'));
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'mitra1');
    await tester.enterText(fields.at(1), 'rahasia123');
    await tester.tap(find.widgetWithText(FilledButton, 'Masuk'));
    await tester.pumpAndSettle();

    expect(_tab('Dasbor'), findsOneWidget);
    expect(_tab('Jelajahi'), findsNothing);
  });
}
