import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:habisin_mobile/core/services/api_service.dart';
import 'package:habisin_mobile/core/theme.dart';
import 'package:habisin_mobile/modules/review/review_api.dart';
import 'package:habisin_mobile/modules/review/complaint_page.dart';
import 'package:habisin_mobile/modules/review/review_page.dart';

void main() {
  final api = ApiService.instance;
  final requests = <http.Request>[];

  setUp(() {
    requests.clear();
    api.client = MockClient((request) async {
      requests.add(request);
      final path = request.url.path.split('/api/').last;
      if (path == 'auth/csrf') {
        return http.Response(
          jsonEncode({'csrfToken': 'test-csrf'}),
          200,
          headers: {'set-cookie': 'csrftoken=test-csrf; Path=/'},
        );
      }
      return switch ('${request.method} $path') {
        'GET reservations/34' => http.Response(
          jsonEncode({
            'id': 34,
            'listing': {
              'id': 12,
              'name': 'Roti Sisir',
              'store': 'Toko Roti',
              'category': 'Roti',
              'description': '',
              'address': '',
              'price': 8000,
              'original_price': 20000,
              'stock': 2,
              'image': null,
              'latitude': 0,
              'longitude': 0,
              'active': true,
              'store_id': 4,
            },
            'quantity': 2,
            'total': 16000,
            'code': '1234',
            'note': '',
            'status': 'picked_up',
            'created_at': '2026-12-06T10:00:00Z',
            'pay_before': '2026-12-06T10:00:00Z',
            'cancel_until': '2026-12-06T10:00:00Z',
            'picked_up_at': '2026-12-06T12:00:00Z',
          }),
          200,
        ),
        'GET reservations/34/feedback' => http.Response(
          jsonEncode({
            'can_review': true,
            'review': null,
            'can_complain': true,
            'complaint': null,
          }),
          200,
        ),
        'GET reviews/mine' => http.Response(
          jsonEncode({'reviews': [], 'complaints': []}),
          200,
        ),
        'POST reviews' => http.Response(
          jsonEncode({
            'id': 7,
            'reservation_id': 34,
            'listing_id': 12,
            'listing_name': 'Roti Sisir',
            'store_name': 'Toko Roti',
            'rating': 5,
            'comment': 'Enak sekali',
            'created_at': '2026-12-06T10:00:00Z',
          }),
          201,
        ),
        'POST complaints' => http.Response(
          jsonEncode({
            'id': 8,
            'reason': 'hygiene',
            'description': 'Kemasan terlihat kurang bersih.',
            'status': 'open',
            'created_at': '2026-12-06T10:00:00Z',
          }),
          201,
        ),
        _ => http.Response('{}', 200),
      };
    });
  });

  test('feedback and mine responses parse', () async {
    final feedback = await ReviewApi.feedback(34);
    final mine = await ReviewApi.mine();
    expect(feedback.canReview, isTrue);
    expect(feedback.canComplain, isTrue);
    expect(mine.reviews, isEmpty);
    expect(mine.complaints, isEmpty);
  });

  test('review creation sends reservation, rating, and comment', () async {
    final review = await ReviewApi.saveReview(
      reservationId: 34,
      rating: 5,
      comment: 'Enak sekali',
    );
    expect(review.listingName, 'Roti Sisir');
    final request = requests.last;
    expect(request.method, 'POST');
    expect(request.url.path, endsWith('/api/reviews'));
    expect(jsonDecode(request.body), {
      'reservation_id': 34,
      'rating': 5,
      'comment': 'Enak sekali',
    });
    expect(request.headers['x-csrftoken'], 'test-csrf');
  });

  testWidgets('buyer can submit a review from an eligible order', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const ReviewPage(reservationId: 34),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Rating keseluruhan *'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Enak sekali');
    await tester.tap(find.byTooltip('Beri 5 bintang'));
    await tester.pumpAndSettle();
    expect(find.textContaining('5 · Sangat bagus'), findsOneWidget);
    await tester.tap(find.text('Kirim ulasan'));
    await tester.pumpAndSettle();
    expect(
      requests.any(
        (r) => r.method == 'POST' && r.url.path.endsWith('/api/reviews'),
      ),
      isTrue,
    );
    expect(find.text('Terima kasih atas ulasanmu!'), findsOneWidget);
  });

  testWidgets('buyer complaint requires enough detail before sending', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const ComplaintPage(reservationId: 34),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Kategori laporan'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Detail masalah'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    final fields = find.byType(TextField);
    await tester.enterText(fields.last, 'Kurang');
    final submit = find.text('Kirim laporan');
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('Jelaskan masalah minimal 10 karakter.'), findsOneWidget);
    expect(
      requests.any(
        (r) => r.method == 'POST' && r.url.path.endsWith('/api/complaints'),
      ),
      isFalse,
    );
  });
}
