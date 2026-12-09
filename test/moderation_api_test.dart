import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:habisin_mobile/core/services/api_service.dart';
import 'package:habisin_mobile/modules/moderation/moderation_api.dart';

http.Response jsonResponse(Object? data, {int status = 200}) {
  return http.Response(
    jsonEncode(data),
    status,
    headers: {'content-type': 'application/json'},
  );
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

void main() {
  final service = ApiService.instance;

  late http.Client originalClient;
  late ModerationApi api;

  setUp(() {
    originalClient = service.client;
    api = ModerationApi();
  });

  tearDown(() {
    service.client.close();
    service.client = originalClient;
  });

  group('Admin Summary API', () {
    test('Berhasil mengambil ringkasan admin', () async {
      service.client = MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/api/admin/summary');

        return http.Response(
          jsonEncode({
            'listings_live': 24,
            'orders_today': 15,
            'partners_active': 8,
            'partner_approvals_pending': 2,
            'complaints_open': 3,
            'pickup_portions_today': 32,
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final result = await api.getSummary();

      expect(result['listings_live'], 24);
      expect(result['orders_today'], 15);
      expect(result['partners_active'], 8);
      expect(result['partner_approvals_pending'], 2);
      expect(result['complaints_open'], 3);
      expect(result['pickup_portions_today'], 32);
    });

    test('Menangani akses admin yang ditolak', () async {
      service.client = MockClient((request) async {
        return http.Response(jsonEncode({'detail': 'Permission denied'}), 403);
      });

      await expectLater(
        api.getSummary(),
        throwsA(
          isA<ApiException>()
              .having((e) => e.status, 'status', 403)
              .having((e) => e.needsLogin, 'needsLogin', true),
        ),
      );
    });

    test('Menangani server error', () async {
      service.client = MockClient((request) async {
        return http.Response(
          jsonEncode({'detail': 'Internal server error'}),
          500,
        );
      });

      await expectLater(
        api.getSummary(),
        throwsA(isA<ApiException>().having((e) => e.status, 'status', 500)),
      );
    });
  });

  group('Partner Approval API', () {
    test('Berhasil mengambil daftar pendaftaran mitra', () async {
      service.client = MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/api/admin/partner-approvals');

        return http.Response(
          jsonEncode([
            {'id': 1, 'name': 'Budi Santoso', 'status': 'PENDING'},
          ]),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final result = await api.getPartners();

      expect(result, isA<List>());
      expect(result.length, 1);
      expect(result[0]['id'], 1);
      expect(result[0]['name'], 'Budi Santoso');
    });

    test('Berhasil menyetujui pendaftaran mitra', () async {
      service.client = MockClient((request) async {
        if (request.url.path == '/api/auth/csrf') {
          return http.Response(
            jsonEncode({'csrfToken': 'test-csrf-token'}),
            200,
            headers: {
              'content-type': 'application/json',
              'set-cookie': 'csrftoken=test-csrf-token; Path=/',
            },
          );
        }

        expect(request.method, 'POST');
        expect(request.url.path, '/api/admin/partner-approvals/1/approve');

        return http.Response(
          jsonEncode({'status': 'APPROVED'}),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final result = await api.approvePartner(1);

      expect(result['status'], 'APPROVED');
    });

    test('Berhasil menolak pendaftaran mitra', () async {
      service.client = MockClient((request) async {
        if (request.url.path == '/api/auth/csrf') {
          return http.Response(
            jsonEncode({'csrfToken': 'test-csrf-token'}),
            200,
            headers: {
              'content-type': 'application/json',
              'set-cookie': 'csrftoken=test-csrf-token; Path=/',
            },
          );
        }

        expect(request.method, 'POST');
        expect(request.url.path, '/api/admin/partner-approvals/1/reject');

        final body = jsonDecode(request.body);

        expect(body['reason'], 'Dokumen tidak lengkap');

        return http.Response(
          jsonEncode({'status': 'REJECTED'}),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final result = await api.rejectPartner(1, 'Dokumen tidak lengkap');

      expect(result['status'], 'REJECTED');
    });
  });

  group('Listing Moderation API', () {
    test('Berhasil mengambil daftar listing', () async {
      service.client = MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/api/admin/listings/');

        return jsonResponse([
          {
            'id': 1,
            'name': 'Nasi Goreng',
            'price': 15000,
            'stock': 10,
            'active': true,
            'taken_down': false,
          },
        ]);
      });

      final result = await api.getListings();

      expect(result, isA<List>());
      expect(result.length, 1);
      expect(result[0]['name'], 'Nasi Goreng');
      expect(result[0]['active'], true);
      expect(result[0]['taken_down'], false);
    });

    test('Berhasil mengambil daftar listing kosong', () async {
      service.client = MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/api/admin/listings/');

        return jsonResponse([]);
      });

      final result = await api.getListings();

      expect(result, isEmpty);
    });

    test('Berhasil melakukan take-down listing', () async {
      service.client = MockClient((request) async {
        if (request.url.path == '/api/auth/csrf') {
          return csrfResponse();
        }

        expect(request.method, 'POST');
        expect(request.url.path, '/api/admin/listings/1/take-down/');

        final body = jsonDecode(request.body);
        expect(body['reason'], 'Makanan tidak layak konsumsi');

        return jsonResponse({
          'id': 1,
          'active': false,
          'taken_down': true,
          'takedown_reason': 'Makanan tidak layak konsumsi',
        });
      });

      final result = await api.takeDownListing(
        1,
        'Makanan tidak layak konsumsi',
      );

      expect(result['taken_down'], true);
      expect(result['active'], false);
    });

    test('Berhasil memulihkan listing', () async {
      service.client = MockClient((request) async {
        if (request.url.path == '/api/auth/csrf') {
          return csrfResponse();
        }

        expect(request.method, 'POST');
        expect(request.url.path, '/api/admin/listings/1/restore/');

        return jsonResponse({
          'id': 1,
          'active': false,
          'taken_down': false,
          'takedown_reason': '',
        });
      });

      final result = await api.restoreListing(1);

      expect(result['taken_down'], false);
      expect(result['active'], false);
    });

    test('Menangani take-down dengan alasan tidak valid', () async {
      service.client = MockClient((request) async {
        if (request.url.path == '/api/auth/csrf') {
          return csrfResponse();
        }

        expect(request.method, 'POST');
        expect(request.url.path, '/api/admin/listings/1/take-down/');

        expect(jsonDecode(request.body)['reason'], '');

        return jsonResponse({
          'reason': ['Alasan wajib diisi'],
        }, status: 400);
      });

      await expectLater(
        api.takeDownListing(1, ''),
        throwsA(isA<ApiException>().having((e) => e.status, 'status', 400)),
      );
    });
  });

  group('Moderation Log API', () {
    final sampleLog = {
      'id': 1,
      'admin_username': 'admin',
      'action_type': 'TAKEDOWN_LISTING',
      'target_name': 'Nasi Goreng',
      'reason': 'Makanan tidak layak konsumsi',
      'created_at': '2026-12-09T10:00:00Z',
    };

    test('Berhasil mengambil daftar moderation log', () async {
      service.client = MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/api/admin/moderation-logs/');

        return jsonResponse([sampleLog]);
      });

      final result = await api.getLogs();

      expect(result, isA<List>());
      expect(result.length, 1);
      expect(result[0]['id'], 1);
      expect(result[0]['action_type'], 'TAKEDOWN_LISTING');
    });

    test('Berhasil mengambil moderation log kosong', () async {
      service.client = MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/api/admin/moderation-logs/');

        return jsonResponse([]);
      });

      final result = await api.getLogs();

      expect(result, isEmpty);
    });

    test('Berhasil mengambil detail moderation log', () async {
      service.client = MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/api/admin/moderation-logs/1/');

        return jsonResponse(sampleLog);
      });

      final result = await api.getLogDetail(1);

      expect(result['id'], 1);
      expect(result['admin_username'], 'admin');
      expect(result['target_name'], 'Nasi Goreng');
    });

    test('Berhasil membuat moderation log', () async {
      final data = {
        'action_type': 'TAKEDOWN_LISTING',
        'target_name': 'Nasi Goreng',
        'reason': 'Makanan tidak layak konsumsi',
      };

      service.client = MockClient((request) async {
        if (request.url.path == '/api/auth/csrf') {
          return csrfResponse();
        }

        expect(request.method, 'POST');
        expect(request.url.path, '/api/admin/moderation-logs/');

        expect(jsonDecode(request.body), equals(data));

        return jsonResponse(sampleLog, status: 201);
      });

      final result = await api.createLog(data);

      expect(result['id'], 1);
      expect(result['target_name'], 'Nasi Goreng');
      expect(result['reason'], data['reason']);
    });

    test('Berhasil mengubah moderation log', () async {
      final data = {'reason': 'Pelanggaran standar kualitas'};

      service.client = MockClient((request) async {
        if (request.url.path == '/api/auth/csrf') {
          return csrfResponse();
        }

        expect(request.method, 'PATCH');
        expect(request.url.path, '/api/admin/moderation-logs/1/');

        expect(jsonDecode(request.body), equals(data));

        return jsonResponse({...sampleLog, ...data});
      });

      final result = await api.updateLog(1, data);

      expect(result['id'], 1);
      expect(result['reason'], 'Pelanggaran standar kualitas');
    });

    test('Berhasil menghapus moderation log', () async {
      service.client = MockClient((request) async {
        if (request.url.path == '/api/auth/csrf') {
          return csrfResponse();
        }

        expect(request.method, 'DELETE');
        expect(request.url.path, '/api/admin/moderation-logs/1/');

        return http.Response('', 204);
      });

      await expectLater(api.deleteLog(1), completes);
    });

    test('Menangani moderation log yang tidak ditemukan', () async {
      service.client = MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/api/admin/moderation-logs/999/');

        return jsonResponse({'detail': 'Not found'}, status: 404);
      });

      await expectLater(
        api.getLogDetail(999),
        throwsA(isA<ApiException>().having((e) => e.status, 'status', 404)),
      );
    });
  });
}
