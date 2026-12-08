/// Model data profil toko publik dan ringkasan ulasan toko (Modul 4).
/// Sesuai response `GET /api/stores/<id>` dan `GET /api/stores/<id>/reviews`.
library;

import 'listing.dart';

/// Satu baris jam operasional harian dari field `weekly_hours` backend.
class StoreDayHours {
  final String day;
  final String? open;
  final String? close;
  final bool closed;
  final List<({String start, String end})> sessions;

  const StoreDayHours({
    required this.day,
    this.open,
    this.close,
    this.closed = false,
    this.sessions = const [],
  });

  /// Format tampilan jam, mis. "06.00 – 21.00" atau "Tutup".
  String get formatted {
    if (closed) return 'Tutup';
    if (sessions.isNotEmpty) {
      return sessions.map((s) => '${_shortClock(s.start)} – ${_shortClock(s.end)}').join(', ');
    }
    if (open == null || close == null || open!.isEmpty || close!.isEmpty) {
      return 'Tutup';
    }
    return '${_shortClock(open!)} – ${_shortClock(close!)}';
  }

  static String _shortClock(String raw) {
    // Potong "06:00:00" menjadi "06.00" agar seragam dengan format WIB di desain
    final parts = raw.split(':');
    if (parts.length >= 2) return '${parts[0]}.${parts[1]}';
    return raw;
  }
}

/// Profil lengkap toko publik dari `GET /api/stores/<id>`.
class StoreDetail {
  final int id;
  final String name;
  final String description;
  final String address;
  final String openingTime;
  final String closingTime;
  final double latitude;
  final double longitude;
  final bool isOpen;
  final String category;
  final String neighborhood;
  final String city;
  final String landmark;
  final DateTime? closedAt;
  final String? profilePicture;
  final List<StoreDayHours> weeklyHours;

  const StoreDetail({
    required this.id,
    required this.name,
    required this.description,
    required this.address,
    required this.openingTime,
    required this.closingTime,
    required this.latitude,
    required this.longitude,
    required this.isOpen,
    this.category = '',
    this.neighborhood = '',
    this.city = '',
    this.landmark = '',
    this.closedAt,
    this.profilePicture,
    this.weeklyHours = const [],
  });

  /// True jika toko ditutup permanen oleh mitra.
  bool get isPermanentlyClosed => closedAt != null;

  /// Label singkat jam buka-tutup harian default, mis. "06.00 – 21.00".
  String get defaultHoursLabel {
    if (openingTime.isEmpty || closingTime.isEmpty) return '';
    return '${StoreDayHours._shortClock(openingTime)} – ${StoreDayHours._shortClock(closingTime)}';
  }

  /// Parse JSON `StoreSerializer` dari Django DRF ke objek Dart.
  factory StoreDetail.fromJson(Map<String, dynamic> json) {
    final openDefault = json['opening_time'] as String? ?? '';
    final closeDefault = json['closing_time'] as String? ?? '';
    return StoreDetail(
      id: json['id'] as int? ?? 0,
      name: json['name'] as String? ?? 'Toko Mitra',
      description: json['description'] as String? ?? '',
      address: json['address'] as String? ?? '',
      openingTime: openDefault,
      closingTime: closeDefault,
      latitude: (json['latitude'] as num?)?.toDouble() ?? 0.0,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 0.0,
      isOpen: json['is_open'] as bool? ?? true,
      category: json['category'] as String? ?? '',
      neighborhood: json['neighborhood'] as String? ?? '',
      city: json['city'] as String? ?? '',
      landmark: json['landmark'] as String? ?? '',
      closedAt: json['closed_at'] != null ? DateTime.tryParse(json['closed_at'].toString()) : null,
      profilePicture: resolveMediaUrl(json['profile_picture'] as String?),
      weeklyHours: _parseWeeklyHours(json['weekly_hours'], openDefault, closeDefault),
    );
  }

  /// Konversi struktur `weekly_hours` (map atau list) dari backend ke urutan Senin–Minggu.
  static List<StoreDayHours> _parseWeeklyHours(dynamic raw, String openFallback, String closeFallback) {
    const dayKeys = [
      ('monday', 'Senin'),
      ('tuesday', 'Selasa'),
      ('wednesday', 'Rabu'),
      ('thursday', 'Kamis'),
      ('friday', 'Jumat'),
      ('saturday', 'Sabtu'),
      ('sunday', 'Minggu'),
    ];
    if (raw is List && raw.isNotEmpty) {
      final byDay = <int, Map<String, dynamic>>{};
      for (final entry in raw.whereType<Map<String, dynamic>>()) {
        final day = (entry['day'] as num?)?.toInt();
        if (day != null && day >= 0 && day < 7) {
          byDay[day] = entry;
        }
      }
      if (byDay.isNotEmpty) {
        return [
          for (var i = 0; i < 7; i++)
            () {
              final entry = byDay[i];
              final label = dayKeys[i].$2;
              if (entry == null) {
                return StoreDayHours(day: label, closed: true);
              }
              final enabled = entry['enabled'] as bool? ?? true;
              final rawSessions = entry['sessions'];
              final sessions = rawSessions is List
                  ? [
                      for (final s in rawSessions.whereType<Map<String, dynamic>>())
                        if (s['start'] != null && s['end'] != null)
                          (start: s['start'].toString(), end: s['end'].toString()),
                    ]
                  : <({String start, String end})>[];
              return StoreDayHours(
                day: label,
                open: sessions.isNotEmpty ? sessions.first.start : null,
                close: sessions.isNotEmpty ? sessions.last.end : null,
                closed: !enabled || sessions.isEmpty,
                sessions: sessions,
              );
            }(),
        ];
      }
    }
    if (raw is Map) {
      return [
        for (final (key, label) in dayKeys)
          if (raw[key] is Map)
            StoreDayHours(
              day: label,
              open: (raw[key] as Map)['open']?.toString() ?? (raw[key] as Map)['opening_time']?.toString(),
              close: (raw[key] as Map)['close']?.toString() ?? (raw[key] as Map)['closing_time']?.toString(),
              closed: (raw[key] as Map)['closed'] as bool? ?? false,
            )
          else
            StoreDayHours(day: label, open: openFallback, close: closeFallback),
      ];
    }
    // Jika backend tidak mengisi weekly_hours, tampilkan jam default untuk 7 hari
    if (openFallback.isNotEmpty && closeFallback.isNotEmpty) {
      return [
        for (final (_, label) in dayKeys) StoreDayHours(day: label, open: openFallback, close: closeFallback),
      ];
    }
    return const [];
  }
}

/// Satu item ulasan pembeli pada halaman profil toko.
class StoreReviewItem {
  final int id;
  final int? listingId;
  final String listingName;
  final String userName;
  final int rating;
  final String comment;
  final DateTime? createdAt;

  const StoreReviewItem({
    required this.id,
    this.listingId,
    required this.listingName,
    required this.userName,
    required this.rating,
    required this.comment,
    this.createdAt,
  });

  factory StoreReviewItem.fromJson(Map<String, dynamic> json) {
    return StoreReviewItem(
      id: json['id'] as int? ?? 0,
      listingId: json['listing_id'] as int?,
      listingName: json['listing_name'] as String? ?? '',
      userName: (json['user_name'] as String?)?.trim().isNotEmpty == true
          ? (json['user_name'] as String).trim()
          : 'Pembeli',
      rating: (json['rating'] as num?)?.toInt() ?? 0,
      comment: json['comment'] as String? ?? '',
      createdAt: json['created_at'] != null ? DateTime.tryParse(json['created_at'].toString()) : null,
    );
  }
}

/// Ringkasan rating dan daftar ulasan dari `GET /api/stores/<id>/reviews`.
class StoreReviewOverview {
  final int storeId;
  final double? averageRating;
  final int reviewCount;
  final List<StoreReviewItem> reviews;

  const StoreReviewOverview({
    required this.storeId,
    required this.averageRating,
    required this.reviewCount,
    required this.reviews,
  });

  factory StoreReviewOverview.fromJson(Map<String, dynamic> json) {
    final rawList = json['reviews'];
    return StoreReviewOverview(
      storeId: json['store_id'] as int? ?? 0,
      averageRating: (json['average_rating'] as num?)?.toDouble(),
      reviewCount: (json['review_count'] as num?)?.toInt() ?? 0,
      reviews: rawList is List
          ? rawList.whereType<Map<String, dynamic>>().map(StoreReviewItem.fromJson).toList()
          : const [],
    );
  }
}
