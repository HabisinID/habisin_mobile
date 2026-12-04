import '../../catalog/models/listing.dart';

enum OrderStatus {
  pending('Menunggu pembayaran'),
  paid('Aktif'),
  pickedUp('Selesai diambil'),
  cancelled('Dibatalkan'),
  expired('Kedaluwarsa');

  const OrderStatus(this.label);
  final String label;

  String get wire => this == pickedUp ? 'picked_up' : name;
  static OrderStatus parse(String value) => values.firstWhere((s) => s.wire == value);
}

/// Pesanan (ReservationSerializer). Pada data mitra [code] kosong dan [buyerName] terisi.
class Reservation {
  // Harus sama dengan Reservation di backend.
  static const maxQuantity = 4;
  static const noteMaxLength = 140;

  Reservation({
    required this.id,
    required this.listing,
    required this.quantity,
    required this.total,
    required this.code,
    required this.note,
    required this.status,
    required this.createdAt,
    required this.payBefore,
    required this.cancelUntil,
    this.paidAt,
    this.pickedUpAt,
    this.cancelledAt,
    this.cancelledBy = '',
    this.cancellationNote = '',
    this.buyerName = '',
  });

  final int id;
  final Listing listing;
  final int quantity;
  final int total;
  final String code;
  final String note;
  final OrderStatus status;
  final DateTime createdAt, payBefore, cancelUntil;
  final DateTime? paidAt, pickedUpAt, cancelledAt;
  final String cancelledBy, cancellationNote, buyerName;

  String get number => 'HBS-$id';
  bool get isActive => status == OrderStatus.pending || status == OrderStatus.paid;
  bool get isFree => total == 0;

  /// Backend mengisi pickup_end dengan batas ambil saat pesanan dibuat.
  DateTime get deadline => listing.pickupEnd!;
  DateTime get pickupStart => listing.pickupStart ?? createdAt;
  int get normalTotal => listing.originalPrice * quantity;
  int get saved => normalTotal > total ? normalTotal - total : 0;

  /// Salinan dengan status lain, untuk optimistic update sebelum server menjawab.
  Reservation withStatus(OrderStatus status) => Reservation.fromJson({...toJson(), 'status': status.wire});

  bool canCancel(DateTime now) => switch (status) {
        OrderStatus.pending => true,
        OrderStatus.paid => now.isBefore(cancelUntil),
        _ => false,
      };

  factory Reservation.fromJson(Map<String, dynamic> json) {
    DateTime? date(String key) => json[key] == null ? null : DateTime.parse(json[key] as String);
    return Reservation(
      id: json['id'] as int,
      listing: Listing.fromJson(json['listing'] as Map<String, dynamic>),
      quantity: json['quantity'] as int,
      total: json['total'] as int,
      code: json['code'] as String? ?? '',
      note: json['note'] as String? ?? '',
      status: OrderStatus.parse(json['status'] as String),
      createdAt: date('created_at')!,
      payBefore: date('pay_before')!,
      cancelUntil: date('cancel_until')!,
      paidAt: date('paid_at'),
      pickedUpAt: date('picked_up_at'),
      cancelledAt: date('cancelled_at'),
      cancelledBy: json['cancelled_by'] as String? ?? '',
      cancellationNote: json['cancellation_note'] as String? ?? '',
      buyerName: json['buyer_name'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'listing': listing.toJson(),
        'quantity': quantity,
        'total': total,
        'code': code,
        'note': note,
        'status': status.wire,
        'created_at': createdAt.toIso8601String(),
        'pay_before': payBefore.toIso8601String(),
        'cancel_until': cancelUntil.toIso8601String(),
        'paid_at': paidAt?.toIso8601String(),
        'picked_up_at': pickedUpAt?.toIso8601String(),
        'cancelled_at': cancelledAt?.toIso8601String(),
        'cancelled_by': cancelledBy,
        'cancellation_note': cancellationNote,
        'buyer_name': buyerName,
      };
}

/// Jawaban `GET /listings/<id>/reservation-policy`.
class ReservationPolicy {
  const ReservationPolicy({required this.maxQuantity, required this.remainingFree, required this.reason});

  final int maxQuantity;
  final int remainingFree;
  final String reason;

  factory ReservationPolicy.fromJson(Map<String, dynamic> json) => ReservationPolicy(
        maxQuantity: json['max_quantity'] as int,
        remainingFree: json['remaining_free_portions'] as int,
        reason: json['reason'] as String? ?? '',
      );
}
