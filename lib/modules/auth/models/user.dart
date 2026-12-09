import '../../../core/session.dart';
import '../../catalog/models/listing.dart';

/// Model pengguna dari `GET /api/auth/me`, `POST /api/auth/login`, dan `POST /api/auth/register`.
class User {
  const User({
    required this.id,
    required this.username,
    required this.name,
    required this.email,
    required this.role,
    this.profilePicture,
  });

  final int id;
  final String username;
  final String name;
  final String email;
  final String role;
  final String? profilePicture;

  bool get isBuyer => role == 'buyer';
  bool get isPartner => role == 'partner';
  bool get isAdmin => role == 'admin';

  Role get appRole => switch (role) {
        'partner' => Role.mitra,
        'admin' => Role.admin,
        _ => Role.pembeli,
      };

  String get roleLabel => switch (role) {
        'partner' => 'Mitra',
        'admin' => 'Admin',
        _ => 'Pembeli',
      };

  String get displayName => name.trim().isNotEmpty ? name.trim() : username;

  String get initials {
    final parts = displayName.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return 'HB';
    if (parts.length == 1) {
      final word = parts.first;
      return word.length >= 2 ? word.substring(0, 2).toUpperCase() : word.toUpperCase();
    }
    return '${parts.first[0]}${parts[1][0]}'.toUpperCase();
  }

  factory User.fromJson(Map<String, dynamic> json) {
    return User(
      id: (json['id'] as num?)?.toInt() ?? 0,
      username: json['username'] as String? ?? '',
      name: json['name'] as String? ?? '',
      email: json['email'] as String? ?? '',
      role: json['role'] as String? ?? 'buyer',
      profilePicture: resolveMediaUrl(json['profile_picture'] as String?),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'username': username,
        'name': name,
        'email': email,
        'role': role,
        'profile_picture': profilePicture,
      };
}

/// Hasil pengecekan ketersediaan username dari `GET /api/auth/username?username=...`.
class UsernameAvailability {
  const UsernameAvailability({required this.available, required this.valid});

  final bool available;
  final bool valid;

  factory UsernameAvailability.fromJson(Map<String, dynamic> json) {
    return UsernameAvailability(
      available: json['available'] as bool? ?? false,
      valid: json['valid'] as bool? ?? false,
    );
  }
}
