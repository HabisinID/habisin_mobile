import '../../core/services/api_service.dart';
import 'models/verification.dart';

/// Endpoint kasir Modul 8. Kontraknya ada di `backend/README.md`.
class VerificationApi {
  static Future<VerifyResult> _post(String path, [Map<String, dynamic>? data]) async {
    try {
      return VerifyResult.fromJson(
          await ApiService.instance.request('POST', 'partner/verify/$path', data) as Map<String, dynamic>);
    } on ApiException catch (e) {
      // 409 dari pickup tetap berisi hasil verifikasi (mis. pesanan keburu dibatalkan).
      if (e.body case {'outcome': String _} && final Map<String, dynamic> body) return VerifyResult.fromJson(body);
      rethrow;
    }
  }

  static Future<VerifyResult> check(String code) => _post('check', {'code': code});
  static Future<VerifyResult> pickup(int id) => _post('$id/pickup');
  static Future<VerifyResult> undo(int id) => _post('$id/undo');

  static Future<({List<VerificationEntry> entries, int waiting})> recent() async {
    final json = await ApiService.instance.request('GET', 'partner/verify/recent') as Map<String, dynamic>;
    return (
      entries: [for (final e in json['results'] as List) VerificationEntry.fromJson(e as Map<String, dynamic>)],
      waiting: json['waiting'] as int,
    );
  }
}
