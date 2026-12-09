import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:habisin_mobile/core/services/api_service.dart';
import 'package:habisin_mobile/core/theme.dart';
import 'package:habisin_mobile/modules/dashboard/admin_dashboard_api.dart';
import 'package:habisin_mobile/modules/dashboard/admin_dashboard_page.dart';
import 'package:habisin_mobile/modules/dashboard/dashboard_api.dart';
import 'package:habisin_mobile/modules/dashboard/partner_dashboard_page.dart';

final _partnerPayload = {
  'sales': {
    'sold_portions': 12,
    'simulated_total': 96000,
    'free_portions': 3,
    'picked_up_series': [
      {'day': '2026-12-01', 'portions': 2},
      {'day': '2026-12-02', 'portions': 0},
      {'day': '2026-12-03', 'portions': 4},
    ],
  },
};

final _adminPayload = {
  'listings_live': 14,
  'orders_today': 8,
  'partners_active': 6,
  'pickup_portions_today': 11,
  'complaints_unresolved': 2,
  'complaints_new': 1,
  'complaints_reviewed': 1,
  'complaint_preview': [
    {
      'id': 9,
      'listing_name': 'Nasi kotak basi',
      'store_name': 'Dapur Pagi',
      'reason_label': 'Makanan tidak layak',
      'created_at': '2026-12-08T10:00:00Z',
    },
  ],
  'partner_approvals_pending': 3,
  'partner_approval_preview': [
    {
      'id': 17,
      'name': 'Sari',
      'store_name': 'Roti Sari',
      'category': 'Roti & kue',
      'neighborhood': 'Beji',
      'requested_at': '2026-12-08T10:00:00Z',
    },
  ],
  'recent_activity': [
    {
      'id': 4,
      'target_name': 'Donat cokelat',
      'store_name': 'Toko Manis',
      'action': 'take_down',
      'reason': 'Informasi listing tidak sesuai.',
      'created_at': '2026-12-08T10:00:00Z',
      'actor_name': 'Admin HABISIN',
    },
  ],
};

void main() {
  late http.Client originalClient;

  setUp(() {
    originalClient = ApiService.instance.client;
  });

  tearDown(() {
    ApiService.instance.client.close();
    ApiService.instance.client = originalClient;
  });

  void mockResponse(int status, Object? body) {
    ApiService.instance.client = MockClient(
      (_) async => http.Response(
        jsonEncode(body),
        status,
        headers: {'content-type': 'application/json'},
      ),
    );
  }

  Future<void> pumpPage(WidgetTester tester, Widget page) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(body: page),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('partner dashboard', () {
    test('loads and parses partner sales API response', () async {
      String? requestedPath;
      ApiService.instance.client = MockClient((request) async {
        requestedPath = request.url.path;
        expect(request.url.queryParameters['period'], 'week');
        return http.Response(jsonEncode(_partnerPayload), 200);
      });

      final sales = await DashboardApi.load('week');

      expect(requestedPath, endsWith('/api/partner/dashboard'));
      expect(sales.soldPortions, 12);
      expect(sales.simulatedTotal, 96000);
      expect(sales.freePortions, 3);
      expect(sales.series, hasLength(3));
      expect(sales.series.last.portions, 4);
    });

    test(
      'rejects non-object and malformed partner responses as API errors',
      () async {
        for (final body in [
          null,
          <dynamic>[],
          {
            'sales': {
              'picked_up_series': [
                {'day': 'not-a-date', 'portions': 1},
              ],
            },
          },
        ]) {
          mockResponse(200, body);
          await expectLater(
            DashboardApi.load('week'),
            throwsA(isA<ApiException>()),
          );
        }
      },
    );

    testWidgets('renders summary metrics and chart from API', (tester) async {
      mockResponse(200, _partnerPayload);

      await pumpPage(tester, const PartnerDashboardPage());

      expect(find.text('PERFORMA PENJUALAN'), findsOneWidget);
      expect(find.text('12'), findsOneWidget);
      expect(find.text('Rp96.000'), findsOneWidget);
      expect(find.text('Porsi donasi diambil  3'), findsOneWidget);
      expect(find.byKey(const Key('partner-seven-day-chart')), findsOneWidget);
      expect(find.text('Belum ada data grafik.'), findsNothing);
    });

    testWidgets('period selection requests the selected period', (
      tester,
    ) async {
      final requestedPeriods = <String>[];
      ApiService.instance.client = MockClient((request) async {
        requestedPeriods.add(request.url.queryParameters['period']!);
        return http.Response(jsonEncode(_partnerPayload), 200);
      });

      await pumpPage(tester, const PartnerDashboardPage());
      await tester.tap(find.text('30 hari'));
      await tester.pumpAndSettle();

      expect(requestedPeriods, ['week', 'month']);
      expect(find.text('Ringkasan 30 hari'), findsOneWidget);
    });

    testWidgets('shows an API error and retries successfully', (tester) async {
      var failed = true;
      ApiService.instance.client = MockClient(
        (_) async => http.Response(
          jsonEncode(failed ? {'detail': 'Akses ditolak.'} : _partnerPayload),
          failed ? 500 : 200,
          headers: {'content-type': 'application/json'},
        ),
      );

      await pumpPage(tester, const PartnerDashboardPage());
      expect(find.textContaining('Akses ditolak.'), findsOneWidget);

      failed = false;
      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();

      expect(find.text('Porsi terjual'), findsOneWidget);
      expect(find.text('12'), findsOneWidget);
    });

    testWidgets('older request cannot replace metrics after switching back', (
      tester,
    ) async {
      final replies = <Completer<http.Response>>[];
      ApiService.instance.client = MockClient((_) {
        final reply = Completer<http.Response>();
        replies.add(reply);
        return reply.future;
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: PartnerDashboardPage()),
        ),
      );
      await tester.pump();
      expect(replies, hasLength(1));

      await tester.tap(find.text('30 hari'));
      await tester.pump();
      await tester.tap(find.text('7 hari'));
      await tester.pump();
      expect(replies, hasLength(3));

      final latestPayload = {
        'sales': {
          ...(_partnerPayload['sales'] as Map<String, dynamic>),
          'sold_portions': 30,
        },
      };
      replies[2].complete(http.Response(jsonEncode(latestPayload), 200));
      await tester.pumpAndSettle();
      expect(find.text('30'), findsOneWidget);

      replies[1].complete(http.Response(jsonEncode(_partnerPayload), 200));
      replies[0].complete(http.Response(jsonEncode(_partnerPayload), 200));
      await tester.pumpAndSettle();
      expect(find.text('30'), findsOneWidget);
      expect(find.text('12'), findsNothing);
    });
  });

  group('admin dashboard', () {
    test('loads and parses admin summary API response', () async {
      String? requestedPath;
      ApiService.instance.client = MockClient((request) async {
        requestedPath = request.url.path;
        return http.Response(jsonEncode(_adminPayload), 200);
      });

      final summary = await AdminDashboardApi.load();

      expect(requestedPath, endsWith('/api/admin/summary'));
      expect(summary.liveListings, 14);
      expect(summary.ordersToday, 8);
      expect(summary.activePartners, 6);
      expect(summary.pickedUpPortionsToday, 11);
      expect(summary.openComplaints, 2);
      expect(summary.complaintPreview.single.listingName, 'Nasi kotak basi');
      expect(summary.pendingApprovals, 3);
      expect(summary.approvalPreview.single.storeName, 'Roti Sari');
      expect(summary.recentActivity.single.targetName, 'Donat cokelat');
    });

    test('rejects non-object admin response as an API error', () async {
      mockResponse(200, ['unexpected']);

      await expectLater(AdminDashboardApi.load(), throwsA(isA<ApiException>()));
    });

    testWidgets('renders app metrics, complaint and approval previews', (
      tester,
    ) async {
      mockResponse(200, _adminPayload);

      await pumpPage(tester, const AdminDashboardPage());

      expect(find.text('Laporan komplain terbuka'), findsOneWidget);
      expect(find.text('Nasi kotak basi'), findsOneWidget);
      expect(find.text('Pendaftaran mitra menunggu'), findsOneWidget);
      expect(find.text('Roti Sari'), findsOneWidget);
      expect(find.text('Listing tayang'), findsOneWidget);
      expect(find.text('Pesanan hari ini'), findsOneWidget);
      expect(find.text('Mitra aktif'), findsOneWidget);
      expect(find.text('Porsi terselamatkan hari ini'), findsOneWidget);
      expect(find.text('Aktivitas moderasi terbaru'), findsOneWidget);
      expect(find.text('Donat cokelat'), findsOneWidget);
      expect(find.text('14'), findsOneWidget);
      expect(find.text('11'), findsOneWidget);
    });

    testWidgets('shows empty states when summary collections are empty', (
      tester,
    ) async {
      mockResponse(200, {
        ..._adminPayload,
        'complaint_preview': [],
        'partner_approval_preview': [],
        'recent_activity': [],
      });

      await pumpPage(tester, const AdminDashboardPage());

      expect(find.text('Tidak ada laporan komplain terbuka.'), findsOneWidget);
      expect(
        find.text('Tidak ada pendaftaran mitra yang menunggu.'),
        findsOneWidget,
      );
      expect(find.text('Belum ada aktivitas moderasi.'), findsOneWidget);
    });
  });
}
