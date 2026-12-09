import '../../core/services/api_service.dart';

class PickupDay {
  const PickupDay({required this.day, required this.portions});
  final DateTime day;
  final int portions;
  factory PickupDay.fromJson(Map<String, dynamic> json) => PickupDay(
    day: DateTime.parse(json['day'] as String),
    portions: json['portions'] as int? ?? 0,
  );
}

class PartnerSales {
  const PartnerSales({
    required this.soldPortions,
    required this.simulatedTotal,
    required this.freePortions,
    required this.series,
  });
  final int soldPortions, simulatedTotal, freePortions;
  final List<PickupDay> series;
  factory PartnerSales.fromJson(Map<String, dynamic> json) => PartnerSales(
    soldPortions: json['sold_portions'] as int? ?? 0,
    simulatedTotal: json['simulated_total'] as int? ?? 0,
    freePortions: json['free_portions'] as int? ?? 0,
    series: [
      for (final item in json['picked_up_series'] as List? ?? const [])
        PickupDay.fromJson(item as Map<String, dynamic>),
    ],
  );
}

class DashboardApi {
  static Future<PartnerSales> load(String period) async {
    final response = await ApiService.instance.request(
      'GET',
      'partner/dashboard?period=$period',
    );
    if (response is! Map<String, dynamic> ||
        response['sales'] is! Map<String, dynamic>) {
      throw const ApiException(
        'Format data dasbor mitra dari server tidak sesuai.',
      );
    }
    try {
      return PartnerSales.fromJson(response['sales'] as Map<String, dynamic>);
    } on FormatException catch (_) {
      throw const ApiException(
        'Format data dasbor mitra dari server tidak sesuai.',
      );
    } on TypeError catch (_) {
      throw const ApiException(
        'Format data dasbor mitra dari server tidak sesuai.',
      );
    }
  }
}
