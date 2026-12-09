import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:habisin_mobile/core/theme.dart';
import 'package:habisin_mobile/core/widgets/components.dart';
import 'package:habisin_mobile/modules/moderation/admin_summary_page.dart';
import 'package:habisin_mobile/modules/moderation/partner_approval_page.dart';
import 'package:habisin_mobile/modules/moderation/admin_listings_page.dart';
import 'package:habisin_mobile/modules/moderation/moderation_log_page.dart';

Future<void> openPage(WidgetTester tester, Widget page) async {
  tester.view.physicalSize = const Size(390, 1800);
  tester.view.devicePixelRatio = 1;

  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(body: page),
    ),
  );

  await tester.pumpAndSettle();
}

Future<void> tapWidget(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder cardOf(String name) {
  return find.ancestor(of: find.text(name), matching: find.byType(Card)).first;
}

Finder insideCard(String name, Finder matching) {
  return find.descendant(of: cardOf(name), matching: matching);
}

void main() {
  // ==========================================
  // RINGKASAN ADMIN
  // ==========================================

  group('Widget Ringkasan Admin', () {
    testWidgets('Menampilkan statistik admin', (tester) async {
      await openPage(tester, const AdminSummaryPage());

      expect(find.text('Listing tayang'), findsOneWidget);
      expect(find.text('Pesanan hari ini'), findsOneWidget);
      expect(find.text('Mitra aktif'), findsOneWidget);
      expect(find.text('Porsi diambil hari ini'), findsOneWidget);

      expect(find.text('24'), findsOneWidget);
      expect(find.text('15'), findsOneWidget);
      expect(find.text('8'), findsOneWidget);
      expect(find.text('32'), findsOneWidget);

      expect(tester.takeException(), isNull);
    });

    testWidgets('Tombol navigasi menjalankan callback', (tester) async {
      int partners = 0;
      int complaints = 0;
      int logs = 0;

      await openPage(
        tester,
        AdminSummaryPage(
          onOpenPartners: () => partners++,
          onOpenComplaints: () => complaints++,
          onOpenLogs: () => logs++,
        ),
      );

      await tapWidget(tester, find.text('Tinjau pendaftaran'));
      await tapWidget(tester, find.text('Tinjau laporan'));
      await tapWidget(tester, find.text('Buka Log'));

      expect(partners, 1);
      expect(complaints, 1);
      expect(logs, 1);
    });
  });

  // ==========================================
  // PENDAFTARAN MITRA
  // ==========================================

  group('Widget Pendaftaran Mitra', () {
    testWidgets('Membuka detail pendaftaran mitra', (tester) async {
      await openPage(tester, const PartnerApprovalPage());

      expect(find.text('Budi Santoso'), findsOneWidget);
      expect(find.text('Andi Pratama'), findsOneWidget);

      await tapWidget(tester, find.text('Budi Santoso'));

      expect(find.text('Detail pendaftaran'), findsOneWidget);
      expect(find.text('budi@example.com'), findsOneWidget);
      expect(find.text('Setujui'), findsOneWidget);
      expect(find.text('Tolak'), findsOneWidget);
    });

    testWidgets('Menyetujui pendaftaran mitra', (tester) async {
      await openPage(tester, const PartnerApprovalPage());

      await tapWidget(tester, find.text('Budi Santoso'));
      await tapWidget(tester, find.text('Setujui'));

      expect(find.text('Budi Santoso'), findsNothing);
      expect(find.text('Andi Pratama'), findsOneWidget);
      expect(find.text('Budi Santoso disetujui'), findsOneWidget);
    });

    testWidgets('Menolak pendaftaran mitra', (tester) async {
      await openPage(tester, const PartnerApprovalPage());

      await tapWidget(tester, find.text('Andi Pratama'));
      await tapWidget(tester, find.text('Tolak'));

      expect(find.text('Tolak pendaftaran Andi Pratama?'), findsOneWidget);

      await tapWidget(tester, find.text('Data belum lengkap'));

      await tapWidget(tester, find.text('Tolak pendaftaran'));

      expect(find.text('Andi Pratama'), findsNothing);
      expect(find.text('Budi Santoso'), findsOneWidget);
      expect(find.text('Andi Pratama ditolak'), findsOneWidget);
    });
  });

  // ==========================================
  // MODERASI LISTING
  // ==========================================

  group('Widget Moderasi Listing', () {
    testWidgets('Mencari listing berdasarkan nama', (tester) async {
      await openPage(tester, const AdminListingsPage());

      await tester.enterText(find.byType(TextField).first, 'Roti Cokelat');

      await tester.pumpAndSettle();

      expect(find.widgetWithText(Card, 'Roti Cokelat'), findsOneWidget);
      expect(find.text('Nasi Ayam'), findsNothing);
      expect(find.text('Donat Premium'), findsNothing);
    });

    testWidgets('Filter listing yang diturunkan', (tester) async {
      await openPage(tester, const AdminListingsPage());

      await tapWidget(tester, find.widgetWithText(AppChip, 'Diturunkan'));

      expect(find.text('Donat Premium'), findsOneWidget);
      expect(find.text('Roti Cokelat'), findsNothing);
      expect(find.text('Nasi Ayam'), findsNothing);
    });

    testWidgets('Melakukan take-down listing', (tester) async {
      await openPage(tester, const AdminListingsPage());

      await tapWidget(
        tester,
        insideCard('Roti Cokelat', find.text('Turunkan')),
      );

      expect(find.text('Turunkan Roti Cokelat?'), findsOneWidget);

      await tapWidget(tester, find.text('Makanan tidak layak konsumsi'));

      await tapWidget(tester, find.byType(CheckboxListTile));

      await tapWidget(tester, find.text('Turunkan listing'));

      expect(
        insideCard('Roti Cokelat', find.text('Diturunkan')),
        findsOneWidget,
      );

      expect(insideCard('Roti Cokelat', find.text('Pulihkan')), findsOneWidget);
    });

    testWidgets('Memulihkan listing yang diturunkan', (tester) async {
      await openPage(tester, const AdminListingsPage());

      await tapWidget(
        tester,
        insideCard('Donat Premium', find.text('Pulihkan')),
      );

      expect(find.text('Pulihkan Donat Premium?'), findsOneWidget);

      await tapWidget(
        tester,
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Pulihkan'),
        ),
      );

      expect(
        insideCard('Donat Premium', find.text('Nonaktif')),
        findsOneWidget,
      );

      expect(
        insideCard('Donat Premium', find.text('Turunkan')),
        findsOneWidget,
      );
    });
  });

  // ==========================================
  // MODERATION LOG
  // ==========================================

  group('Widget Moderation Log', () {
    testWidgets('Mencari catatan moderasi', (tester) async {
      await openPage(tester, const ModerationLogPage());

      await tester.enterText(find.byType(TextField).first, 'Budi Santoso');

      await tester.pumpAndSettle();

      expect(find.widgetWithText(Card, 'Budi Santoso'), findsOneWidget);
      expect(find.text('Roti Cokelat'), findsNothing);
    });

    testWidgets('Menambahkan catatan moderasi', (tester) async {
      await openPage(tester, const ModerationLogPage());

      await tapWidget(tester, find.text('Catatan'));

      expect(find.text('Tambah catatan'), findsOneWidget);

      final fields = find.byType(TextFormField);

      await tester.enterText(fields.at(0), 'Warung Baru');

      await tester.enterText(
        fields.at(1),
        'Pendaftaran telah diperiksa dan memenuhi syarat.',
      );

      await tapWidget(tester, find.text('Simpan'));

      expect(find.text('Warung Baru'), findsOneWidget);
      expect(find.text('Catatan ditambahkan'), findsOneWidget);
    });

    testWidgets('Mengubah catatan moderasi', (tester) async {
      await openPage(tester, const ModerationLogPage());

      await tapWidget(
        tester,
        insideCard('Budi Santoso', find.byTooltip('Sunting catatan')),
      );

      expect(find.text('Sunting catatan'), findsOneWidget);

      await tester.enterText(
        find.byType(TextFormField).at(1),
        'Pendaftaran telah diverifikasi ulang oleh admin.',
      );

      await tapWidget(tester, find.text('Simpan'));

      expect(
        find.text('Pendaftaran telah diverifikasi ulang oleh admin.'),
        findsOneWidget,
      );

      expect(find.text('Catatan diperbarui'), findsOneWidget);
    });

    testWidgets('Menghapus catatan moderasi', (tester) async {
      await openPage(tester, const ModerationLogPage());

      await tapWidget(
        tester,
        insideCard('Budi Santoso', find.byTooltip('Hapus catatan')),
      );

      expect(find.text('Hapus catatan ini?'), findsOneWidget);

      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        'HAPUS',
      );

      await tester.pumpAndSettle();

      await tapWidget(
        tester,
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Hapus catatan'),
        ),
      );

      expect(find.text('Budi Santoso'), findsNothing);
      expect(find.text('Roti Cokelat'), findsOneWidget);
      expect(find.text('Catatan dihapus'), findsOneWidget);
    });
  });
}
