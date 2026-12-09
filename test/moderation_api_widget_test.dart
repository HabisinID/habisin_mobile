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

http.Response csrfResponse() {
  return http.Response(
    jsonEncode({'csrfToken': 'test-csrf-token'}),
    200,
    headers: {
      'content-type': 'application/json',
      'set-cookie': 'csrftoken=test-csrf-token; Path=/',
    },
  );
}

Future<void> tapWidget(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder insideCard(String name, Finder matching) {
  return find.descendant(
    of: find.widgetWithText(Card, name),
    matching: matching,
  );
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

  group('Partner Approval Widget API', () {
    for (final approve in [true, false]) {
      testWidgets(
        approve ? 'Approve mitra melalui API' : 'Reject mitra melalui API',
        (tester) async {
          bool reviewed = false;
          int getCount = 0;
          int postCount = 0;

          service.client = MockClient((request) async {
            final path = request.url.path;

            if (path == '/api/auth/csrf') {
              return csrfResponse();
            }

            if (path == '/api/admin/partner-approvals' &&
                request.method == 'GET') {
              getCount++;

              return jsonResponse(
                reviewed
                    ? []
                    : [
                        {
                          'id': 101,
                          'name': 'Mitra API',
                          'username': 'mitra_api',
                          'email': 'mitra@example.com',
                          'status': 'pending',
                          'requested_at': '2026-12-09T01:00:00Z',
                          'store': null,
                        },
                      ],
              );
            }

            expect(request.method, 'POST');
            expect(
              path,
              '/api/admin/partner-approvals/101/'
              '${approve ? 'approve' : 'reject'}',
            );

            if (!approve) {
              final body = jsonDecode(request.body);

              expect(
                body['reason'],
                'Informasi pendaftaran belum lengkap, '
                'mohon periksa dan lengkapi kembali.',
              );
            }

            postCount++;
            reviewed = true;

            return jsonResponse({
              'id': 101,
              'status': approve ? 'approved' : 'rejected',
            });
          });

          await openPage(tester, const PartnerApprovalPage());

          await tapWidget(tester, find.text('Mitra API'));

          if (approve) {
            await tapWidget(tester, find.text('Setujui'));
          } else {
            await tapWidget(tester, find.text('Tolak'));
            await tapWidget(tester, find.text('Data belum lengkap'));
            await tapWidget(tester, find.text('Tolak pendaftaran'));
          }

          expect(postCount, 1);
          expect(getCount, 2);
          expect(reviewed, isTrue);

          expect(find.text('Mitra API'), findsNothing);
          expect(find.text('Antrean kosong'), findsOneWidget);
        },
      );
    }
  }, skip: ModerationConfig.useDummy);

  group('Listing Moderation Widget API', () {
    for (final restore in [false, true]) {
      testWidgets(
        restore
            ? 'Restore listing melalui API'
            : 'Take-down listing melalui API',
        (tester) async {
          bool takenDown = restore;
          bool active = !restore;

          int getCount = 0;
          int postCount = 0;

          service.client = MockClient((request) async {
            final path = request.url.path;

            if (path == '/api/auth/csrf') {
              return csrfResponse();
            }

            if (path == '/api/admin/listings/' && request.method == 'GET') {
              getCount++;

              return jsonResponse([
                {
                  'id': 101,
                  'name': 'Nasi API',
                  'store': 'Toko API',
                  'price': 12000,
                  'stock': 7,
                  'active': active,
                  'taken_down': takenDown,
                  'moderated_at': takenDown ? '2026-12-09T01:00:00Z' : null,
                  'takedown_reason': takenDown
                      ? 'Makanan tidak layak konsumsi'
                      : '',
                },
              ]);
            }

            expect(request.method, 'POST');

            expect(
              path,
              '/api/admin/listings/101/'
              '${restore ? 'restore' : 'take-down'}/',
            );

            if (!restore) {
              final body = jsonDecode(request.body);

              expect(body['reason'], 'Makanan tidak layak konsumsi');
            }

            postCount++;
            takenDown = !restore;
            active = false;

            return jsonResponse({
              'id': 101,
              'taken_down': takenDown,
              'active': active,
            });
          });

          await openPage(tester, const AdminListingsPage());

          if (restore) {
            await tapWidget(
              tester,
              insideCard('Nasi API', find.text('Pulihkan')),
            );

            await tapWidget(
              tester,
              find.descendant(
                of: find.byType(AlertDialog),
                matching: find.text('Pulihkan'),
              ),
            );

            expect(
              insideCard('Nasi API', find.text('Nonaktif')),
              findsOneWidget,
            );

            expect(
              insideCard('Nasi API', find.text('Turunkan')),
              findsOneWidget,
            );
          } else {
            await tapWidget(
              tester,
              insideCard('Nasi API', find.text('Turunkan')),
            );

            await tapWidget(tester, find.text('Makanan tidak layak konsumsi'));

            await tapWidget(tester, find.byType(CheckboxListTile));

            await tapWidget(tester, find.text('Turunkan listing'));

            expect(
              insideCard('Nasi API', find.text('Diturunkan')),
              findsOneWidget,
            );

            expect(
              insideCard('Nasi API', find.text('Pulihkan')),
              findsOneWidget,
            );
          }

          expect(postCount, 1);
          expect(getCount, 2);
          expect(takenDown, !restore);
          expect(active, isFalse);
        },
      );
    }
  }, skip: ModerationConfig.useDummy);

  group('Moderation Log Widget API', () {
    for (final operation in ['create', 'update', 'delete']) {
      testWidgets('$operation moderation log melalui API', (tester) async {
        final records = <Map<String, dynamic>>[
          {
            'id': 101,
            'admin_username': 'admin_api',
            'action_type': 'APPROVE_PARTNER',
            'target_name': 'Mitra API',
            'reason': 'Pendaftaran telah diverifikasi.',
            'created_at': '2026-12-09T01:00:00Z',
          },
        ];

        int getCount = 0;
        int mutationCount = 0;

        const newReason = 'Pendaftaran telah diverifikasi ulang oleh admin.';

        service.client = MockClient((request) async {
          final path = request.url.path;

          if (path == '/api/auth/csrf') {
            return csrfResponse();
          }

          if (request.method == 'GET' &&
              path == '/api/admin/moderation-logs/') {
            getCount++;
            return jsonResponse(records);
          }

          mutationCount++;

          switch (operation) {
            case 'create':
              expect(request.method, 'POST');
              expect(path, '/api/admin/moderation-logs/');

              final body = jsonDecode(request.body);

              expect(body['target_name'], 'Warung Baru API');
              expect(body['reason'], newReason);
              expect(body['action_type'], 'APPROVE_PARTNER');

              final record = <String, dynamic>{
                ...Map<String, dynamic>.from(body),
                'id': 102,
                'admin_username': 'admin_api',
                'created_at': '2026-12-09T02:00:00Z',
              };

              records.add(record);

              return jsonResponse(record, status: 201);

            case 'update':
              expect(request.method, 'PATCH');
              expect(path, '/api/admin/moderation-logs/101/');

              final body = jsonDecode(request.body);

              expect(body['reason'], newReason);

              records.first.addAll(Map<String, dynamic>.from(body));

              return jsonResponse(records.first);

            case 'delete':
              expect(request.method, 'DELETE');
              expect(path, '/api/admin/moderation-logs/101/');

              records.clear();

              return http.Response('', 204);

            default:
              throw StateError('Operasi tidak dikenal');
          }
        });

        await openPage(tester, const ModerationLogPage());

        expect(find.text('Mitra API'), findsOneWidget);

        switch (operation) {
          case 'create':
            await tapWidget(tester, find.text('Catatan'));

            final fields = find.byType(TextFormField);

            await tester.enterText(fields.at(0), 'Warung Baru API');

            await tester.enterText(fields.at(1), newReason);

            await tapWidget(tester, find.text('Simpan'));

            expect(find.text('Warung Baru API'), findsOneWidget);
            expect(find.text('Mitra API'), findsOneWidget);
            expect(records.length, 2);

            break;

          case 'update':
            await tapWidget(
              tester,
              insideCard('Mitra API', find.byTooltip('Sunting catatan')),
            );

            await tester.enterText(find.byType(TextFormField).at(1), newReason);

            await tapWidget(tester, find.text('Simpan'));

            expect(find.text(newReason), findsOneWidget);

            expect(find.text('Pendaftaran telah diverifikasi.'), findsNothing);

            break;

          case 'delete':
            await tapWidget(
              tester,
              insideCard('Mitra API', find.byTooltip('Hapus catatan')),
            );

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

            expect(find.text('Mitra API'), findsNothing);

            expect(find.text('Belum ada catatan moderasi'), findsOneWidget);

            expect(records, isEmpty);

            break;
        }

        expect(mutationCount, 1);
        expect(getCount, 2);
      });
    }
  }, skip: ModerationConfig.useDummy);
}
