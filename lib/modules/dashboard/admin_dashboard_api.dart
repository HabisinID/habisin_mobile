import '../../core/services/api_service.dart';

class AdminDashboardSummary {
  const AdminDashboardSummary({
    required this.liveListings,
    required this.ordersToday,
    required this.activePartners,
    required this.pickedUpPortionsToday,
    required this.openComplaints,
    required this.newComplaints,
    required this.reviewedComplaints,
    required this.complaintPreview,
    required this.pendingApprovals,
    required this.approvalPreview,
    required this.recentActivity,
  });

  final int liveListings;
  final int ordersToday;
  final int activePartners;
  final int pickedUpPortionsToday;
  final int openComplaints;
  final int newComplaints;
  final int reviewedComplaints;
  final List<AdminComplaintPreview> complaintPreview;
  final int pendingApprovals;
  final List<AdminApprovalPreview> approvalPreview;
  final List<AdminModerationActivity> recentActivity;

  factory AdminDashboardSummary.fromJson(Map<String, dynamic> json) =>
      AdminDashboardSummary(
        liveListings: _int(json['listings_live']),
        ordersToday: _int(json['orders_today']),
        activePartners: _int(json['partners_active']),
        pickedUpPortionsToday: _int(json['pickup_portions_today']),
        openComplaints: _int(
          json['complaints_unresolved'] ?? json['complaints_open'],
        ),
        newComplaints: _int(json['complaints_new'] ?? json['complaints_open']),
        reviewedComplaints: _int(json['complaints_reviewed']),
        complaintPreview: [
          for (final value in _maps(json['complaint_preview']))
            AdminComplaintPreview.fromJson(value),
        ],
        pendingApprovals: _int(json['partner_approvals_pending']),
        approvalPreview: [
          for (final value in _maps(json['partner_approval_preview']))
            AdminApprovalPreview.fromJson(value),
        ],
        recentActivity: [
          for (final value in _maps(json['recent_activity']))
            AdminModerationActivity.fromJson(value),
        ],
      );
}

class AdminComplaintPreview {
  const AdminComplaintPreview({
    required this.id,
    required this.listingName,
    required this.storeName,
    required this.reason,
    required this.createdAt,
  });

  final int id;
  final String listingName;
  final String storeName;
  final String reason;
  final DateTime createdAt;

  factory AdminComplaintPreview.fromJson(Map<String, dynamic> json) =>
      AdminComplaintPreview(
        id: _int(json['id']),
        listingName: _string(json['listing_name'], fallback: 'Listing'),
        storeName: _string(json['store_name'], fallback: 'Toko'),
        reason: _string(json['reason_label']),
        createdAt: _date(json['created_at']),
      );
}

class AdminApprovalPreview {
  const AdminApprovalPreview({
    required this.id,
    required this.name,
    required this.storeName,
    required this.category,
    required this.neighborhood,
    required this.requestedAt,
  });

  final int id;
  final String name;
  final String? storeName;
  final String? category;
  final String? neighborhood;
  final DateTime requestedAt;

  factory AdminApprovalPreview.fromJson(Map<String, dynamic> json) =>
      AdminApprovalPreview(
        id: _int(json['id']),
        name: _string(json['name'], fallback: 'Pendaftar'),
        storeName: _optionalString(json['store_name']),
        category: _optionalString(json['category']),
        neighborhood: _optionalString(json['neighborhood']),
        requestedAt: _date(json['requested_at']),
      );
}

class AdminModerationActivity {
  const AdminModerationActivity({
    required this.id,
    required this.targetName,
    required this.storeName,
    required this.action,
    required this.reason,
    required this.createdAt,
    required this.actorName,
  });

  final int id;
  final String targetName;
  final String storeName;
  final String action;
  final String reason;
  final DateTime createdAt;
  final String actorName;

  factory AdminModerationActivity.fromJson(Map<String, dynamic> json) =>
      AdminModerationActivity(
        id: _int(json['id']),
        targetName: _string(json['target_name'], fallback: 'Listing'),
        storeName: _string(json['store_name'], fallback: 'Toko'),
        action: _string(json['action']),
        reason: _string(json['reason']),
        createdAt: _date(json['created_at']),
        actorName: _string(json['actor_name'], fallback: 'Admin'),
      );
}

class AdminDashboardApi {
  static Future<AdminDashboardSummary> load() async {
    final response = await ApiService.instance.request('GET', 'admin/summary');
    if (response is! Map<String, dynamic>) {
      throw const ApiException(
        'Format ringkasan admin dari server tidak sesuai.',
      );
    }
    try {
      return AdminDashboardSummary.fromJson(response);
    } on FormatException catch (_) {
      throw const ApiException(
        'Format ringkasan admin dari server tidak sesuai.',
      );
    } on TypeError catch (_) {
      throw const ApiException(
        'Format ringkasan admin dari server tidak sesuai.',
      );
    }
  }
}

int _int(Object? value) => value is num ? value.toInt() : 0;

String _string(Object? value, {String fallback = ''}) =>
    value is String ? value : fallback;

String? _optionalString(Object? value) =>
    value is String && value.isNotEmpty ? value : null;

DateTime _date(Object? value) =>
    DateTime.tryParse(value is String ? value : '') ?? DateTime.now().toUtc();

List<Map<String, dynamic>> _maps(Object? value) => [
  if (value is List)
    for (final item in value)
      if (item is Map<String, dynamic>) item,
];
