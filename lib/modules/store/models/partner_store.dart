import '../../catalog/models/listing.dart';

/// Kategori toko sesuai validasi backend `StoreSerializer.validate_category`.
const List<String> storeCategories = [
  'Roti & kue',
  'Nasi & lauk',
  'Minuman',
  'Camilan',
  'Katering',
  'Lainnya',
];

/// Satu sesi jam buka dalam sehari (`HH:MM`–`HH:MM`).
class StoreSession {
  const StoreSession({required this.start, required this.end});

  final String start;
  final String end;

  String get formatted => '${start.replaceAll(':', '.')}–${end.replaceAll(':', '.')}';

  factory StoreSession.fromJson(Map<String, dynamic> json) {
    return StoreSession(
      start: _shortTime(json['start']?.toString() ?? '08:00'),
      end: _shortTime(json['end']?.toString() ?? '21:00'),
    );
  }

  Map<String, dynamic> toJson() => {'start': start, 'end': end};

  static String _shortTime(String raw) {
    final parts = raw.split(':');
    if (parts.length >= 2) {
      return '${parts[0].padLeft(2, '0')}:${parts[1].padLeft(2, '0')}';
    }
    return raw;
  }
}

/// Jadwal satu hari (0 = Senin .. 6 = Minggu) sesuai `store_schedule.py`.
class StoreDaySchedule {
  const StoreDaySchedule({
    required this.day,
    required this.enabled,
    required this.sessions,
  });

  static const List<String> weekdayNames = [
    'Senin',
    'Selasa',
    'Rabu',
    'Kamis',
    'Jumat',
    'Sabtu',
    'Minggu',
  ];

  final int day;
  final bool enabled;
  final List<StoreSession> sessions;

  String get dayName => (day >= 0 && day < weekdayNames.length) ? weekdayNames[day] : 'Hari $day';

  String get formatted {
    if (!enabled || sessions.isEmpty) return 'Tutup';
    return '${sessions.map((s) => s.formatted).join(', ')} WIB';
  }

  StoreDaySchedule copyWith({bool? enabled, List<StoreSession>? sessions}) {
    return StoreDaySchedule(
      day: day,
      enabled: enabled ?? this.enabled,
      sessions: sessions ?? this.sessions,
    );
  }

  factory StoreDaySchedule.fromJson(Map<String, dynamic> json) {
    final rawSessions = json['sessions'];
    return StoreDaySchedule(
      day: (json['day'] as num?)?.toInt() ?? 0,
      enabled: json['enabled'] as bool? ?? false,
      sessions: rawSessions is List
          ? rawSessions.whereType<Map<String, dynamic>>().map(StoreSession.fromJson).toList()
          : const [],
    );
  }

  Map<String, dynamic> toJson() => {
        'day': day,
        'enabled': enabled,
        'sessions': [for (final s in sessions) s.toJson()],
      };
}

/// Model toko milik mitra dari `GET /api/partner/stores` dan `StoreSerializer`.
class PartnerStore {
  const PartnerStore({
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
    this.city = 'Depok',
    this.landmark = '',
    this.weeklyHours = const [],
    this.closedAt,
    this.createdAt,
    this.updatedAt,
    this.profilePicture,
  });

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
  final List<StoreDaySchedule> weeklyHours;
  final DateTime? closedAt;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final String? profilePicture;

  bool get isPermanentlyClosed => closedAt != null;

  String get statusLabel {
    if (isPermanentlyClosed) return 'Ditutup permanen';
    return isOpen ? 'Aktif' : 'Ditutup sementara';
  }

  String get openingShort => StoreSession._shortTime(openingTime.isEmpty ? '08:00' : openingTime);
  String get closingShort => StoreSession._shortTime(closingTime.isEmpty ? '21:00' : closingTime);

  String get defaultHoursLabel =>
      '${openingShort.replaceAll(':', '.')}–${closingShort.replaceAll(':', '.')} WIB';

  /// Kembalikan jadwal 7 hari lengkap (Senin–Minggu), mengisi default dari jam buka/tutup bila kosong.
  List<StoreDaySchedule> effectiveSchedule() {
    if (weeklyHours.length == 7) {
      return [...weeklyHours]..sort((a, b) => a.day.compareTo(b.day));
    }
    return [
      for (var day = 0; day < 7; day++)
        StoreDaySchedule(
          day: day,
          enabled: true,
          sessions: [StoreSession(start: openingShort, end: closingShort)],
        ),
    ];
  }

  factory PartnerStore.fromJson(Map<String, dynamic> json) {
    final rawWeekly = json['weekly_hours'];
    final parsedWeekly = rawWeekly is List
        ? rawWeekly.whereType<Map<String, dynamic>>().map(StoreDaySchedule.fromJson).toList()
        : <StoreDaySchedule>[];
    return PartnerStore(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name'] as String? ?? '',
      description: json['description'] as String? ?? '',
      address: json['address'] as String? ?? '',
      openingTime: json['opening_time'] as String? ?? '08:00:00',
      closingTime: json['closing_time'] as String? ?? '21:00:00',
      latitude: (json['latitude'] as num?)?.toDouble() ?? -6.3698,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 106.82025,
      isOpen: json['is_open'] as bool? ?? true,
      category: json['category'] as String? ?? '',
      neighborhood: json['neighborhood'] as String? ?? '',
      city: json['city'] as String? ?? 'Depok',
      landmark: json['landmark'] as String? ?? '',
      weeklyHours: parsedWeekly,
      closedAt: json['closed_at'] != null ? DateTime.tryParse(json['closed_at'].toString()) : null,
      createdAt: json['created_at'] != null ? DateTime.tryParse(json['created_at'].toString()) : null,
      updatedAt: json['updated_at'] != null ? DateTime.tryParse(json['updated_at'].toString()) : null,
      profilePicture: resolveMediaUrl(json['profile_picture'] as String?),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'description': description,
        'address': address,
        'opening_time': openingTime,
        'closing_time': closingTime,
        'latitude': latitude,
        'longitude': longitude,
        'is_open': isOpen,
        'category': category,
        'neighborhood': neighborhood,
        'city': city,
        'landmark': landmark,
        'weekly_hours': [for (final d in weeklyHours) d.toJson()],
        'closed_at': closedAt?.toIso8601String(),
        'created_at': createdAt?.toIso8601String(),
        'updated_at': updatedAt?.toIso8601String(),
        'profile_picture': profilePicture,
      };
}

/// Satu kandidat hasil geocoding Nominatim dari `POST /api/partner/geocode`.
class GeocodeCandidate {
  const GeocodeCandidate({
    required this.displayName,
    required this.latitude,
    required this.longitude,
  });

  final String displayName;
  final double latitude;
  final double longitude;

  factory GeocodeCandidate.fromJson(Map<String, dynamic> json) {
    return GeocodeCandidate(
      displayName: json['display_name'] as String? ?? '',
      latitude: (json['latitude'] as num?)?.toDouble() ?? 0.0,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

/// Respons lengkap geocoding dari backend (hasil + token bertanda tangan).
class GeocodeResponse {
  const GeocodeResponse({required this.results, this.geocodeToken});

  final List<GeocodeCandidate> results;
  final String? geocodeToken;

  factory GeocodeResponse.fromJson(Map<String, dynamic> json) {
    final raw = json['results'];
    return GeocodeResponse(
      results: raw is List
          ? raw.whereType<Map<String, dynamic>>().map(GeocodeCandidate.fromJson).toList()
          : const [],
      geocodeToken: json['geocode_token'] as String?,
    );
  }
}
