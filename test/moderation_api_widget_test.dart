import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:habisin_mobile/core/theme.dart';
import 'package:habisin_mobile/core/services/api_service.dart';
import 'package:habisin_mobile/modules/moderation/moderation_config.dart';
import 'package:habisin_mobile/modules/moderation/admin_summary_page.dart';
import 'package:habisin_mobile/modules/moderation/partner_approval_page.dart';
import 'package:habisin_mobile/modules/moderation/admin_listings_page.dart';
import 'package:habisin_mobile/modules/moderation/moderation_log_page.dart';

http.Response jsonResponse(Object? data, {int status = 200}) {
  return http.Response(
    jsonEncode(data),
    status,
    headers: {'content-type': 'application/json'},
  );
}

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

void main() {
  final service = ApiService.instance;

  late http.Client originalClient;

  setUp(() {
    originalClient = service.client;
  });

  tearDown(() {
    service.client.close();
    service.client = originalClient;
  });

  group('Moderation Widget API', () {
    testWidgets('Dashboard menampilkan data API', (tester) async {
      final requestedPaths = <String>[];

      service.client = MockClient((request) async {
        requestedPaths.add(request.url.path);

        switch (request.url.path) {
          case '/api/admin/summary':
            return jsonResponse({
              'listings_live': 99,
              'orders_today': 51,
              'partners_active': 12,
              'partner_approvals_pending': 0,
              'complaints_open': 0,
              'pickup_portions_today': 72,
              'complaint_preview': [],
              'partner_approval_preview': [],
            });

          case '/api/admin/moderation-logs/':
            return jsonResponse([]);

          default:
            return jsonResponse({}, status: 404);
        }
      });

      await openPage(tester, const AdminSummaryPage());

      expect(find.text('99'), findsOneWidget);
      expect(find.text('51'), findsOneWidget);
      expect(find.text('72'), findsOneWidget);
      expect(find.text('DATA DEMO'), findsNothing);

      expect(
        requestedPaths,
        containsAll(['/api/admin/summary', '/api/admin/moderation-logs/']),
      );
    });

    testWidgets('Pendaftaran menampilkan data API', (tester) async {
      service.client = MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/api/admin/partner-approvals');

        return jsonResponse([
          {
            'id': 101,
            'name': 'Mitra API',
            'username': 'mitra_api',
            'email': 'mitra@example.com',
            'status': 'pending',
            'requested_at': '2026-12-09T01:00:00Z',
            'store': null,
          },
        ]);
      });

      await openPage(tester, const PartnerApprovalPage());

      expect(find.text('Mitra API'), findsOneWidget);
      expect(find.text('Budi Santoso'), findsNothing);
      expect(find.text('Andi Pratama'), findsNothing);
    });

    testWidgets('Listing menampilkan data API', (tester) async {
      service.client = MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/api/admin/listings/');

        return jsonResponse([
          {
            'id': 101,
            'name': 'Nasi API',
            'store': 'Toko API',
            'price': 12000,
            'stock': 7,
            'active': true,
            'taken_down': false,
          },
        ]);
      });

      await openPage(tester, const AdminListingsPage());

      expect(find.text('Nasi API'), findsOneWidget);
      expect(find.text('Toko API'), findsOneWidget);
      expect(find.text('Roti Cokelat'), findsNothing);
      expect(find.text('Donat Premium'), findsNothing);
    });

    testWidgets('Log menampilkan data API', (tester) async {
      service.client = MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/api/admin/moderation-logs/');

        return jsonResponse([
          {
            'id': 101,
            'admin_username': 'admin_api',
            'action_type': 'APPROVE_PARTNER',
            'target_name': 'Mitra dari API',
            'reason': 'Pendaftaran telah diverifikasi.',
            'created_at': '2026-12-09T01:00:00Z',
          },
        ]);
      });

      await openPage(tester, const ModerationLogPage());

      expect(find.text('Mitra dari API'), findsOneWidget);
      expect(find.text('admin_api'), findsOneWidget);
      expect(find.text('Budi Santoso'), findsNothing);
    });

    testWidgets('Log memuat ulang ketika tab kembali aktif', (tester) async {
      int requestCount = 0;

      service.client = MockClient((request) async {
        expect(request.url.path, '/api/admin/moderation-logs/');

        requestCount++;

        return jsonResponse([
          {
            'id': requestCount,
            'admin_username': 'admin',
            'action_type': 'APPROVE_PARTNER',
            'target_name': 'Catatan API $requestCount',
            'reason': 'Pengujian refresh data.',
            'created_at': '2026-12-09T01:00:00Z',
          },
        ]);
      });

      await openPage(tester, const ModerationLogPage(isActive: false));

      expect(find.text('Catatan API 1'), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: ModerationLogPage(isActive: true)),
        ),
      );

      await tester.pumpAndSettle();

      expect(requestCount, 2);
      expect(find.text('Catatan API 2'), findsOneWidget);
      expect(find.text('Catatan API 1'), findsNothing);
    });
  }, skip: ModerationConfig.useDummy);
}
