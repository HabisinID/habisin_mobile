import '../../core/services/api_service.dart';

class ModerationApi {
  final ApiService _api = ApiService.instance;

  //  S U M M A R Y
  Future<dynamic> getSummary() async {
    return await _api.request(
      'GET',
      'admin/summary',
    );
  }

  // ==================================
  //  P A R T N E R   A P P R O V A L
  // ==================================
  Future<dynamic> getPartners() async {
    return await _api.request('GET', 'admin/partner-approvals');
  }

  Future<dynamic> approvePartner(int id) async {
    return await _api.request(
      'POST',
      'admin/partner-approvals/$id/approve',
      {},
    );
  }

  Future<dynamic> rejectPartner(int id, String reason) async {
    return await _api.request('POST', 'admin/partner-approvals/$id/reject', {
      'reason': reason,
    });
  }

  // ================
  //  L I S T I N G
  // ================
  Future<dynamic> getListings() async {
    return await _api.request('GET', 'admin/listings/');
  }

  Future<dynamic> takeDownListing(int id, String reason) async {
    return await _api.request('POST', 'admin/listings/$id/take-down/', {
      'reason': reason,
    });
  }

  Future<dynamic> restoreListing(int id) async {
    return await _api.request('POST', 'admin/listings/$id/restore/', {});
  }

  // ===============================
  //  M O D E R A T I O N   L O G
  // ===============================
  Future<dynamic> getLogs() async {
    return await _api.request('GET', 'admin/moderation-logs/');
  }

  Future<dynamic> getLogDetail(int id) async {
    return await _api.request('GET', 'admin/moderation-logs/$id/');
  }

  Future<dynamic> createLog(Map<String, dynamic> data) async {
    return await _api.request('POST', 'admin/moderation-logs/', data);
  }

  Future<dynamic> updateLog(int id, Map<String, dynamic> data) async {
    return await _api.request('PATCH', 'admin/moderation-logs/$id/', data);
  }

  Future<void> deleteLog(int id) async {
    await _api.request('DELETE', 'admin/moderation-logs/$id/');
  }
}
