import '../../core/services/api_service.dart';

enum ComplaintStatus { open, reviewed, resolved }

class ReviewRecord {
  const ReviewRecord({
    required this.id,
    this.reservationId,
    required this.listingId,
    required this.listingName,
    required this.storeName,
    required this.rating,
    required this.comment,
    required this.createdAt,
    this.updatedAt,
  });
  final int id, listingId, rating;
  final int? reservationId;
  final String listingName, storeName, comment;
  final DateTime createdAt;
  final DateTime? updatedAt;
  factory ReviewRecord.fromJson(Map<String, dynamic> j) => ReviewRecord(
    id: j['id'] as int,
    reservationId: j['reservation_id'] as int?,
    listingId: j['listing_id'] as int? ?? 0,
    listingName: j['listing_name'] as String? ?? '',
    storeName: j['store_name'] as String? ?? '',
    rating: j['rating'] as int,
    comment: j['comment'] as String? ?? '',
    createdAt: DateTime.parse(j['created_at'] as String),
    updatedAt: j['updated_at'] == null
        ? null
        : DateTime.parse(j['updated_at'] as String),
  );
}

class ComplaintRecord {
  const ComplaintRecord({
    required this.id,
    required this.reservationId,
    required this.storeName,
    required this.reason,
    required this.description,
    required this.status,
    required this.createdAt,
  });
  final int id, reservationId;
  final String storeName, reason, description;
  final ComplaintStatus status;
  final DateTime createdAt;
  factory ComplaintRecord.fromJson(Map<String, dynamic> j) => ComplaintRecord(
    id: j['id'] as int,
    reservationId: j['reservation_id'] as int? ?? 0,
    storeName: j['store_name'] as String? ?? '',
    reason: j['reason'] as String? ?? '',
    description: j['description'] as String? ?? '',
    status: ComplaintStatus.values.firstWhere(
      (s) => s.name == j['status'],
      orElse: () => ComplaintStatus.open,
    ),
    createdAt: DateTime.parse(j['created_at'] as String),
  );
  String get statusLabel => switch (status) {
    ComplaintStatus.open => 'Menunggu ditinjau',
    ComplaintStatus.reviewed => 'Sedang ditinjau',
    ComplaintStatus.resolved => 'Selesai ditangani',
  };
}

class ReservationFeedback {
  const ReservationFeedback({
    required this.canReview,
    this.review,
    required this.canComplain,
    this.complaint,
  });
  final bool canReview, canComplain;
  final ReviewRecord? review;
  final ComplaintRecord? complaint;
  factory ReservationFeedback.fromJson(Map<String, dynamic> j) =>
      ReservationFeedback(
        canReview: j['can_review'] as bool? ?? false,
        review: j['review'] == null
            ? null
            : ReviewRecord.fromJson(j['review'] as Map<String, dynamic>),
        canComplain: j['can_complain'] as bool? ?? false,
        complaint: j['complaint'] == null
            ? null
            : ComplaintRecord.fromJson(j['complaint'] as Map<String, dynamic>),
      );
}

class ReviewApi {
  static final _api = ApiService.instance;
  static Future<ReservationFeedback> feedback(int reservationId) async =>
      ReservationFeedback.fromJson(
        await _api.request('GET', 'reservations/$reservationId/feedback')
            as Map<String, dynamic>,
      );
  static Future<
    ({List<ReviewRecord> reviews, List<ComplaintRecord> complaints})
  >
  mine() async {
    final j = await _api.request('GET', 'reviews/mine') as Map<String, dynamic>;
    return (
      reviews: [
        for (final x in j['reviews'] as List)
          ReviewRecord.fromJson(x as Map<String, dynamic>),
      ],
      complaints: [
        for (final x in j['complaints'] as List)
          ComplaintRecord.fromJson(x as Map<String, dynamic>),
      ],
    );
  }

  static Future<ReviewRecord> saveReview({
    required int reservationId,
    required int rating,
    required String comment,
    int? reviewId,
  }) async => ReviewRecord.fromJson(
    await _api.request(
      reviewId == null ? 'POST' : 'PATCH',
      reviewId == null ? 'reviews' : 'reviews/$reviewId',
      reviewId == null
          ? {
              'reservation_id': reservationId,
              'rating': rating,
              'comment': comment,
            }
          : {'rating': rating, 'comment': comment},
    ) as Map<String, dynamic>,
  );
  static Future<void> deleteReview(int id) async {
    await _api.request('DELETE', 'reviews/$id');
  }

  static Future<ReviewRecord> updateReview({
    required int reviewId,
    required int rating,
    required String comment,
  }) async => ReviewRecord.fromJson(
    await _api.request('PATCH', 'reviews/$reviewId', {
      'rating': rating,
      'comment': comment,
    }) as Map<String, dynamic>,
  );

  static Future<StoreReviews> storeReviews(int storeId) async =>
      StoreReviews.fromJson(
        await _api.request('GET', 'stores/$storeId/reviews')
            as Map<String, dynamic>,
      );
  static Future<ComplaintRecord> createComplaint({
    required int reservationId,
    required String reason,
    required String description,
  }) async => ComplaintRecord.fromJson(
    await _api.request('POST', 'complaints', {
      'reservation_id': reservationId,
      'reason': reason,
      'description': description,
    }) as Map<String, dynamic>,
  );
  static Future<
    ({
      List<Map<String, dynamic>> results,
      int count,
      int page,
      Map<String, int> counts,
    })
  >
  adminComplaints({
    String status = 'open',
    String query = '',
    int page = 1,
  }) async {
    final q = Uri(
      queryParameters: {
        'status': status,
        if (query.isNotEmpty) 'q': query,
        'page': '$page',
        'page_size': '25',
      },
    ).query;
    final j = await _api.request(
      'GET',
      'admin/complaints?$q',
    ) as Map<String, dynamic>;
    return (
      results: [
        for (final x in j['results'] as List)
          Map<String, dynamic>.from(x as Map),
      ],
      count: j['count'] as int,
      page: j['page'] as int,
      counts: (j['counts'] as Map).map((k, v) => MapEntry('$k', v as int)),
    );
  }

  static Future<Map<String, dynamic>> setComplaintStatus(
    int id,
    String status,
  ) async => Map<String, dynamic>.from(
    await _api.request('PATCH', 'admin/complaints/$id', {'status': status})
        as Map,
  );
  static Future<void> moderateListing(int id, String reason) async =>
      _api.request('POST', 'admin/listings/$id/moderate', {
        'action': 'take_down',
        'reason': reason,
      });
}

class StoreReviews {
  const StoreReviews({
    required this.storeId,
    this.averageRating,
    required this.reviewCount,
    required this.reviews,
  });
  final int storeId, reviewCount;
  final double? averageRating;
  final List<PublicReview> reviews;
  factory StoreReviews.fromJson(Map<String, dynamic> j) => StoreReviews(
    storeId: j['store_id'] as int,
    averageRating: (j['average_rating'] as num?)?.toDouble(),
    reviewCount: j['review_count'] as int? ?? 0,
    reviews: [
      for (final x in j['reviews'] as List)
        PublicReview.fromJson(x as Map<String, dynamic>),
    ],
  );
}

class PublicReview {
  const PublicReview({
    required this.listingName,
    required this.userName,
    required this.rating,
    required this.comment,
    required this.createdAt,
  });
  final String listingName, userName, comment;
  final int rating;
  final DateTime createdAt;
  factory PublicReview.fromJson(Map<String, dynamic> j) => PublicReview(
    listingName: j['listing_name'] as String? ?? '',
    userName: j['user_name'] as String? ?? 'Pembeli',
    rating: j['rating'] as int,
    comment: j['comment'] as String? ?? '',
    createdAt: DateTime.parse(j['created_at'] as String),
  );
}
