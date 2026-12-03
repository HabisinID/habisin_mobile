/// Alfabet kode di backend: tanpa karakter mirip (B/8, S/5, O/0, …).
const codeAlphabet = 'ACDEFHJKMNPRTUVWXY3479';
final codePattern = RegExp('^[$codeAlphabet]{5}\$');

enum Outcome {
  match,
  handedOver,
  notFound,
  otherStore,
  used,
  cancelled,
  expired,
  unpaid;

  static Outcome parse(String value) => switch (value) {
        'match' => match,
        'handed_over' || 'picked_up' => handedOver,
        'not_found' => notFound,
        'other_store' => otherStore,
        'used' => used,
        'cancelled' => cancelled,
        'expired' => expired,
        'unpaid' => unpaid,
        _ => throw FormatException('Hasil verifikasi tidak dikenal: $value'),
      };
}

DateTime? _date(dynamic value) => value == null ? null : DateTime.parse(value as String);

/// Pesanan seperlunya untuk kasir (`order` pada jawaban verify).
class VerifiedOrder {
  VerifiedOrder.fromJson(Map<String, dynamic> json)
      : id = json['id'] as int,
        number = json['number'] as String,
        listingName = (json['listing'] as Map)['name'] as String,
        listingStock = (json['listing'] as Map)['stock'] as int,
        quantity = json['quantity'] as int,
        total = json['total'] as int,
        buyer = json['buyer'] as String,
        note = json['note'] as String? ?? '',
        pickupStart = DateTime.parse(json['pickup_start'] as String),
        deadline = DateTime.parse(json['deadline'] as String),
        pickedUpAt = _date(json['picked_up_at']),
        cancelledAt = _date(json['cancelled_at']),
        cancelledBy = json['cancelled_by'] as String? ?? '';

  final int id;
  final String number, listingName, buyer, note, cancelledBy;
  final int listingStock, quantity, total;
  final DateTime pickupStart, deadline;
  final DateTime? pickedUpAt, cancelledAt;
}

class VerifyResult {
  VerifyResult.fromJson(Map<String, dynamic> json)
      : outcome = Outcome.parse(json['outcome'] as String),
        message = json['message'] as String,
        code = json['code'] as String,
        waiting = json['waiting'] as int,
        order = json['order'] == null ? null : VerifiedOrder.fromJson(json['order'] as Map<String, dynamic>);

  final Outcome outcome;
  final String message, code;
  final int waiting;

  /// null untuk kode yang tidak ditemukan atau milik toko lain.
  final VerifiedOrder? order;
}

/// Satu baris "Verifikasi terakhir".
class VerificationEntry {
  VerificationEntry.fromJson(Map<String, dynamic> json)
      : code = json['code'] as String,
        accepted = json['outcome'] == 'picked_up',
        outcomeLabel = json['outcome_label'] as String? ?? '',
        createdAt = DateTime.parse(json['created_at'] as String),
        buyer = json['buyer'] as String?,
        listingName = json['listing_name'] as String?,
        quantity = json['quantity'] as int?;

  final String code, outcomeLabel;
  final bool accepted;
  final DateTime createdAt;
  final String? buyer, listingName;
  final int? quantity;
}
