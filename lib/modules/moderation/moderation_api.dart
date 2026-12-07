import '../../core/services/api_service.dart';

class ModerationApi {
  final ApiService _api = ApiService.instance;

  // === Partner Approval ===
  Future<dynamic> getPartners() async {
    return await _api.request(
      'GET',
      'admin/partner-approvals',
    );
  }

  Future<dynamic> approvePartner(int id) async {
    return await _api.request(
      'POST',
      'admin/partner-approvals/$id/approve',
      {},
    );
  }

  Future<dynamic> rejectPartner(int id, String reason) async {
    return await _api.request(
      'POST',
      'admin/partner-approvals/$id/reject',
      {'reason': reason},
    );
  }

  // === Listing ===
  Future<dynamic> getListings() async {
    return await _api.request(
      'GET',
      'admin/listings/',
    );
  }

  Future<dynamic> takeDownListing(int id, String reason) async {
    return await _api.request(
      'POST',
      'admin/listings/$id/take-down/',
      {'reason': reason},
    );
  }

  Future<dynamic> restoreListing(int id) async {
    return await _api.request(
      'POST',
      'admin/listings/$id/restore/',
      {},
    );
  }
}