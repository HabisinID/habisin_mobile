import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:habisin_mobile/core/services/api_service.dart';
import 'package:habisin_mobile/core/state.dart';
import 'package:habisin_mobile/core/theme.dart';
import 'package:habisin_mobile/core/widgets/components.dart';
import 'package:habisin_mobile/modules/catalog/models/listing.dart';
import 'package:habisin_mobile/modules/order/models/reservation.dart';
import 'package:habisin_mobile/modules/order/order_api.dart';
import 'package:habisin_mobile/modules/order/order_list_page.dart';
import 'package:habisin_mobile/modules/order/order_store.dart';
import 'package:habisin_mobile/modules/order/order_summary_page.dart';
import 'package:habisin_mobile/modules/order/order_ui.dart';
import 'package:habisin_mobile/modules/order/partner_orders_page.dart';
import 'package:habisin_mobile/modules/verification/cashier_page.dart';
import 'package:habisin_mobile/modules/verification/ticket_page.dart';

String _in(Duration d) => DateTime.now().add(d).toUtc().toIso8601String();

Map<String, dynamic> _listing({int price = 8000, int stock = 5}) => {
      'id': 12,
      'name': 'Roti Sisir Mentega Spesial Panjang',
      'store': 'Toko Roti Margonda',
      'address': 'Jl. Margonda Raya No. 358, Pondok Cina',
      'price': price,
      'original_price': 20000,
      'stock': stock,
      'latitude': -6.37,
      'longitude': 106.83,
      'pickup_start': _in(const Duration(hours: -1)),
      'pickup_end': _in(const Duration(hours: 3)),
    };

Map<String, dynamic> _order({int id = 34, String status = 'pending', int quantity = 1, int price = 8000, String note = ''}) => {
      'id': id,
      'listing': _listing(price: price),
      'quantity': quantity,
      'total': quantity * price,
      'code': 'H7K49',
      'note': note,
      'status': status,
      'created_at': _in(Duration.zero),
      'pay_before': _in(const Duration(minutes: 5)),
      'cancel_until': _in(const Duration(hours: 2, minutes: 30)),
      'paid_at': status == 'pending' ? null : _in(Duration.zero),
      'picked_up_at': status == 'picked_up' ? _in(Duration.zero) : null,
      'cancelled_at': null,
      'cancelled_by': status == 'cancelled' ? 'partner' : '',
      'cancellation_note': status == 'cancelled' ? 'Roti habis' : '',
      'buyer_name': 'Rani Aprilia',
    };

Map<String, dynamic> _verify(String outcome, {bool order = true}) => {
      'outcome': outcome,
      'message': 'Pesan $outcome',
      'code': 'H7K49',
      'waiting': 3,
      'order': order
          ? {
              'id': 34,
              'number': 'HBS-34',
              'listing': {'id': 12, 'name': 'Roti Sisir', 'stock': 5},
              'quantity': 2,
              'total': 16000,
              'buyer': 'Rani A.',
              'note': '',
              'pickup_start': _in(const Duration(hours: -1)),
              'deadline': _in(const Duration(hours: 3)),
              'picked_up_at': outcome == 'handed_over' ? _in(Duration.zero) : null,
              'cancelled_at': null,
              'cancelled_by': '',
            }
          : null,
    };

/// Request yang diterima backend tiruan, mis. "POST reservations {...}".
final _log = <String>[];

void _backend((int, Object?) Function(String route, Map<String, dynamic> body) handler) {
  _log.clear();
  ApiService.instance.client = MockClient((req) async {
    final route = '${req.method} ${req.url.path.split('/api/').last}';
    _log.add('$route ${req.body}'.trim());
    final (status, body) = handler(route, req.body.isEmpty ? {} : jsonDecode(req.body) as Map<String, dynamic>);
    return http.Response.bytes(body == null ? [] : utf8.encode(jsonEncode(body)), status);
  });
}

const _policy = {'remaining_free_portions': 2, 'max_quantity': 4, 'reason': ''};

Future<void> _pump(WidgetTester tester, Widget page, {ThemeData? theme, Size size = const Size(390, 844)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(AppProviders(
      child: MaterialApp(theme: theme ?? AppTheme.light, home: Scaffold(body: SafeArea(child: page)))));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('waktu selalu WIB', () {
    final t = DateTime.utc(2026, 9, 30, 17, 5);
    expect(clock(t), '00.05');
    expect(dayLabel(t), 'Kamis, 1 Okt');
  });

  test('jarak toko dari lokasi pembeli', () {
    final toko = Listing.fromJson(_listing()); // -6.37, 106.83
    expect(distanceLabel(toko, const LatLng(-6.37, 106.83)), '0 m');
    expect(distanceLabel(toko, const LatLng(-6.374, 106.83)), '440 m');
    expect(distanceLabel(toko, const LatLng(-6.38, 106.83)), '1,1 km');
  });

  test('Reservation bolak-balik JSON (dipakai tiket offline)', () {
    final json = _order(status: 'picked_up', note: 'tanpa plastik');
    final again = Reservation.fromJson(
        jsonDecode(jsonEncode(Reservation.fromJson(json).toJson())) as Map<String, dynamic>);
    expect(again.status, OrderStatus.pickedUp);
    expect(again.note, 'tanpa plastik');
    expect(again.deadline, Reservation.fromJson(json).deadline);
  });

  test('pembatalan ditutup saat cancel_until', () {
    final o = Reservation.fromJson(_order(status: 'paid'));
    expect(o.canCancel(o.cancelUntil.subtract(const Duration(seconds: 1))), isTrue);
    expect(o.canCancel(o.cancelUntil), isFalse);
  });

  test('CodeFormatter: kapital, saring karakter, dan mulai kode baru saat penuh', () {
    String f(String old, String now) => const CodeFormatter()
        .formatEditUpdate(TextEditingValue(text: old), TextEditingValue(text: now))
        .text;
    expect(f('', 'h7k · 49'), 'H7K49');
    expect(f('', 'B8O0'), '');
    expect(f('H7K49', 'H7K49a'), 'A');
    expect(f('H7K49', 'H7K4'), 'H7K4');
    final rejected = <String>[];
    CodeFormatter(onRejected: rejected.add)
        .formatEditUpdate(TextEditingValue.empty, const TextEditingValue(text: 'h7k · 4b'));
    expect(rejected, ['B']);
    CodeFormatter(onRejected: rejected.add)
        .formatEditUpdate(TextEditingValue.empty, const TextEditingValue(text: 'H7K'));
    expect(rejected.last, '');
    CodeFormatter(onRejected: rejected.add)
        .formatEditUpdate(TextEditingValue.empty, const TextEditingValue(text: 'H😀'));
    expect(rejected.last, '😀'); // utuh, bukan setengah pasangan surrogate
    rejected.clear();
    CodeFormatter(onRejected: rejected.add)
        .formatEditUpdate(const TextEditingValue(text: 'H7'), const TextEditingValue(text: 'H7 '));
    expect(rejected, isEmpty); // spasi tidak mengubah kode: peringatan lama tetap
  });

  test('alasan batal mitra wajib dan jelas', () {
    expect(reasonError('  '), 'Alasan wajib diisi.');
    expect(reasonError('ok'), isNotNull);
    expect(reasonError('😀😀😀'), isNotNull); // 3 karakter walau 6 unit UTF-16
    expect(reasonError('Roti habis'), isNull);
  });

  test('bayar ulang setelah jawaban hilang memakai status terbaru', () async {
    _backend((route, _) => route.endsWith('/pay') ? (409, {'detail': 'x'}) : (200, _order(status: 'paid')));
    expect((await OrderApi.pay(34)).status, OrderStatus.paid);
    _backend((route, _) => route.endsWith('/pay') ? (409, {'detail': 'x'}) : (200, _order(status: 'expired')));
    await expectLater(OrderApi.pay(34), throwsA(isA<ApiException>()));
  });

  test('tiket tersimpan dihapus saat sesi berakhir', () async {
    _backend((_, _) => (200, [_order(status: 'paid'), _order(id: 35)]));
    await OrderApi.list();
    expect((await TicketCache.load()).single.id, 34);
    _backend((_, _) => (403, {'detail': 'Authentication credentials were not provided.'}));
    await expectLater(OrderApi.list(), throwsA(isA<ApiException>()));
    expect(await TicketCache.load(), isEmpty);
  });

  test('logout saat daftar sedang dimuat: tiket akun lama tidak tersimpan lagi', () async {
    final reply = Completer<http.Response>();
    ApiService.instance.client = MockClient((_) => reply.future);
    final pending = OrderApi.list();
    await TicketCache.clear();
    reply.complete(http.Response(jsonEncode([_order(status: 'paid')]), 200));
    await pending;
    expect(await TicketCache.load(), isEmpty);
  });

  testWidgets('pesan → bayar → tiket', (tester) async {
    var order = _order();
    _backend((route, body) {
      switch (route) {
        case 'POST reservations':
          order = _order(quantity: body['quantity'] as int, note: body['note'] as String);
          return (201, order);
        case 'POST reservations/34/pay':
          return (200, order = _order(status: 'paid', quantity: order['quantity'] as int));
        case 'GET reservations':
          return (200, [order]);
        case 'GET reservations/34':
          return (200, order);
        default:
          return (200, _policy);
      }
    });
    await _pump(tester, OrderSummaryPage.create(Listing.fromJson(_listing())));
    await tester.tap(find.byTooltip('Tambah porsi'));
    await tester.enterText(find.byType(TextField), '  jam 7 ');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bayar Rp16.000'));
    await tester.pumpAndSettle();
    expect(_log, contains('POST reservations {"listing_id":12,"quantity":2,"note":"jam 7"}'));

    await tester.tap(find.text('Simulasikan pembayaran berhasil'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ticket-code')), findsOneWidget);
    expect(find.text('H7K · 49'), findsOneWidget);
    expect(await TicketCache.load(), hasLength(1));
  });

  testWidgets('klaim gratis langsung ke tiket tanpa halaman bayar', (tester) async {
    final paid = _order(status: 'paid', price: 0);
    _backend((route, _) => switch (route) {
          'POST reservations' => (201, _order(price: 0)),
          'GET reservations' => (200, [paid]),
          'POST reservations/34/pay' || 'GET reservations/34' => (200, paid),
          _ => (200, _policy),
        });
    await _pump(tester, OrderSummaryPage.create(Listing.fromJson(_listing(price: 0))));
    await tester.tap(find.text('Klaim gratis'));
    await tester.pumpAndSettle();
    expect(find.text('Aktif · gratis'), findsOneWidget);
  });

  testWidgets('stok berkurang di tengah jalan: jumlah disesuaikan, tidak diam-diam', (tester) async {
    var policy = _policy;
    _backend((route, _) {
      if (route != 'POST reservations') return (200, policy);
      policy = {..._policy, 'max_quantity': 1};
      return (400, {'detail': 'Stok tidak cukup atau waktu pengambilan sudah berakhir.'});
    });
    await _pump(tester, OrderSummaryPage.create(Listing.fromJson(_listing())));
    await tester.tap(find.byTooltip('Tambah porsi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bayar Rp16.000'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Tersedia 1 porsi'), findsOneWidget);
    expect(find.text('Bayar Rp8.000'), findsOneWidget);
  });

  testWidgets('catatan lebih dari 140 karakter: error di kolom dan tombol bayar terkunci', (tester) async {
    _backend((_, _) => (200, _policy));
    await _pump(tester, OrderSummaryPage.create(Listing.fromJson(_listing())));
    await tester.enterText(find.byType(TextField), 'a' * 141);
    await tester.pumpAndSettle();
    expect(find.text('Maksimal 140 karakter.'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Bayar Rp8.000')).onPressed, isNull);
    await tester.enterText(find.byType(TextField), 'a' * 140);
    await tester.pumpAndSettle();
    expect(find.text('Maksimal 140 karakter.'), findsNothing);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Bayar Rp8.000')).onPressed, isNotNull);
  });

  testWidgets('kasir: karakter yang tidak dipakai di kode diberi tahu', (tester) async {
    _backend((_, _) => (200, {'results': [], 'waiting': 0}));
    await _pump(tester, const CashierPage());
    await tester.enterText(find.byKey(const Key('code-input')), 'H7B');
    await tester.pumpAndSettle();
    expect(find.textContaining('"B" tidak dipakai di kode HABISIN'), findsOneWidget);
    expect(_log.where((r) => r.startsWith('POST')), isEmpty);
  });

  testWidgets('tablet: tiket dua kolom, ponsel satu kolom', (tester) async {
    _backend((route, _) => (200, route == 'GET reservations' ? [] : _order(status: 'paid')));
    double? receiptLeft() => tester.getTopLeft(find.text('HABISIN · STRUK AMBIL')).dx;
    double? headingLeft() => tester.getTopLeft(find.text('Pesanan HBS-34')).dx;
    await _pump(tester, TicketPage(Reservation.fromJson(_order(status: 'paid'))));
    expect(receiptLeft()! > headingLeft()!, isTrue, reason: 'ponsel: struk menjorok di dalam panel, satu kolom');
    await tester.pumpWidget(const SizedBox());
    await _pump(tester, TicketPage(Reservation.fromJson(_order(status: 'paid'))), size: const Size(1024, 768));
    expect(headingLeft()! > receiptLeft()! + 300, isTrue, reason: 'tablet: status di kolom kanan struk');
  });

  testWidgets('reduce motion: kotak kode tidak bergetar', (tester) async {
    _backend((route, _) => route.startsWith('POST')
        ? (200, _verify('not_found', order: false))
        : (200, {'results': [], 'waiting': 0}));
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await _pump(tester, const CashierPage());
    await tester.enterText(find.byKey(const Key('code-input')), 'H7K49');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final shifted = tester.widgetList<Transform>(
        find.descendant(of: find.byType(Shake), matching: find.byType(Transform)));
    expect(shifted.every((t) => t.transform.getTranslation().x == 0), isTrue);
    await tester.pumpAndSettle();
    expect(find.text('Tidak ditemukan'), findsOneWidget);
  });

  testWidgets('kasir: peringatan karakter ditolak tetap terbaca setelah kode dicek', (tester) async {
    _backend((route, _) => route == 'POST partner/verify/check'
        ? (200, _verify('match'))
        : (200, {'results': [], 'waiting': 0}));
    await _pump(tester, const CashierPage());
    await tester.enterText(find.byKey(const Key('code-input')), 'H7KB49');
    await tester.pumpAndSettle();
    expect(_log, contains('POST partner/verify/check {"code":"H7K49"}'));
    expect(find.textContaining('"B" tidak dipakai di kode HABISIN'), findsOneWidget);
  });

  testWidgets('ubah pesanan pending mengirim PATCH', (tester) async {
    _backend((route, body) => switch (route) {
          'PATCH reservations/34' => (200, _order(quantity: body['quantity'] as int)),
          'GET reservations/34' => (200, _order()),
          _ => (200, _policy),
        });
    await _pump(tester, OrderSummaryPage.edit(Reservation.fromJson(_order())));
    await tester.tap(find.byTooltip('Tambah porsi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Simpan perubahan'));
    await tester.pumpAndSettle();
    expect(_log, contains('PATCH reservations/34 {"quantity":2,"note":""}'));
    expect(find.text('Simpan perubahan'), findsNothing);
  });

  testWidgets('daftar pesanan: batalkan lalu hapus dari riwayat', (tester) async {
    var orders = [_order(status: 'paid')];
    _backend((route, _) {
      if (route.endsWith('/cancel')) orders = [_order(status: 'cancelled')];
      if (route.startsWith('DELETE')) {
        orders = [];
        return (204, null);
      }
      return (200, route == 'GET reservations' ? orders : orders.first);
    });
    await _pump(tester, const OrderListPage());
    expect(find.text('H7K · 49'), findsOneWidget);
    await tester.tap(find.text('Batalkan pesanan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ya, batalkan'));
    await tester.pumpAndSettle();
    expect(find.text('Aktif · 0'), findsOneWidget);

    await tester.tap(find.text('Riwayat · 1'));
    await tester.pumpAndSettle();
    expect(find.text('Dibatalkan mitra: Roti habis'), findsOneWidget);
    await tester.tap(find.byTooltip('Hapus dari riwayat'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hapus'));
    await tester.pumpAndSettle();
    expect(find.text('Riwayat · 0'), findsOneWidget);
  });

  testWidgets('optimistic: batal langsung terlihat, dikembalikan bila server menolak', (tester) async {
    final answer = Completer<(int, Object?)>();
    var hold = false;
    ApiService.instance.client = MockClient((req) async {
      final route = '${req.method} ${req.url.path.split('/api/').last}';
      if (route.endsWith('/cancel')) {
        hold = true;
        final (status, body) = await answer.future;
        return http.Response(jsonEncode(body), status);
      }
      return http.Response(jsonEncode([_order(status: 'paid')]), 200);
    });
    await _pump(tester, const OrderListPage());
    await tester.tap(find.text('Batalkan pesanan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ya, batalkan'));
    await tester.pump();
    expect(hold, isTrue, reason: 'server belum menjawab');
    expect(find.text('Aktif · 0'), findsOneWidget); // sudah berubah sebelum jawaban datang

    answer.complete((409, {'detail': 'Pembatalan ditutup pukul 20.00.'}));
    await tester.pumpAndSettle();
    expect(find.text('Aktif · 1'), findsOneWidget);
    expect(find.text('Gagal: Pembatalan ditutup pukul 20.00.'), findsOneWidget);
  });

  test('OrderStore: bacaan yang dimulai sebelum pembatalan tidak menimpanya', () async {
    final read = Completer<void>();
    ApiService.instance.client = MockClient((req) async {
      if (req.url.path.endsWith('/cancel')) return http.Response(jsonEncode(_order(status: 'cancelled')), 200);
      if (req.url.path.endsWith('/34')) await read.future; // pembacaan lambat
      return http.Response(jsonEncode(req.url.path.endsWith('/34') ? _order(status: 'paid') : [_order(status: 'paid')]), 200);
    });
    final store = OrderStore();
    await store.load();
    final slow = store.refreshOne(34);
    await store.cancel(store.byId(34)!);
    read.complete();
    expect(await slow, isNull);
    expect(store.byId(34)!.status, OrderStatus.cancelled);
  });

  test('OrderStore: batal yang gagal hanya mengembalikan pesanannya sendiri', () async {
    final first = Completer<void>();
    ApiService.instance.client = MockClient((req) async {
      if (req.url.path.endsWith('34/cancel')) {
        await first.future;
        return http.Response(jsonEncode({'detail': 'Pembatalan ditutup.'}), 409);
      }
      if (req.url.path.endsWith('35/cancel')) return http.Response(jsonEncode(_order(id: 35, status: 'cancelled')), 200);
      return http.Response(jsonEncode([_order(status: 'paid'), _order(id: 35, status: 'paid')]), 200);
    });
    final store = OrderStore();
    await store.load();
    final failing = store.cancel(store.byId(34)!);
    await store.cancel(store.byId(35)!);
    first.complete();
    await expectLater(failing, throwsA(isA<ApiException>()));
    expect(store.byId(34)!.status, OrderStatus.paid);
    expect(store.byId(35)!.status, OrderStatus.cancelled);
  });

  test('OrderStore: perubahan lokal saat memuat tidak meninggalkan loading menyala', () async {
    final list = Completer<void>();
    ApiService.instance.client = MockClient((req) async {
      if (req.method == 'GET') await list.future;
      return http.Response(jsonEncode([_order(status: 'paid')]), 200);
    });
    final store = OrderStore()..data = [Reservation.fromJson(_order(status: 'paid'))];
    final loading = store.load();
    await Future<void>.delayed(Duration.zero);
    expect(store.loading, isTrue);
    store.upsert(Reservation.fromJson(_order(status: 'cancelled')));
    list.complete();
    await loading;
    expect(store.loading, isFalse);
  });

  test('OrderStore: batal gagal tidak menimpa daftar yang dimuat setelah pratinjau', () async {
    final cancel = Completer<void>();
    var status = 'paid';
    ApiService.instance.client = MockClient((req) async {
      if (req.url.path.endsWith('/cancel')) {
        await cancel.future;
        return http.Response(jsonEncode({'detail': 'Gagal.'}), 409);
      }
      return http.Response(jsonEncode([_order(status: status)]), 200);
    });
    final store = OrderStore();
    await store.load();
    final cancelling = store.cancel(store.byId(34)!);
    status = 'picked_up'; // kasir menyerahkan pesanan selagi batal diproses
    await store.load();
    cancel.complete();
    await expectLater(cancelling, throwsA(isA<ApiException>()));
    expect(store.byId(34)!.status, OrderStatus.pickedUp);
  });

  test('OrderStore: jawaban batal yang terlambat tidak memunculkan pesanan yang sudah dihapus', () async {
    final cancel = Completer<void>();
    ApiService.instance.client = MockClient((req) async {
      if (req.url.path.endsWith('/cancel')) {
        await cancel.future;
        return http.Response(jsonEncode(_order(status: 'cancelled')), 200);
      }
      if (req.method == 'DELETE') return http.Response('', 204);
      return http.Response(jsonEncode([_order(status: 'paid')]), 200);
    });
    final store = OrderStore();
    await store.load();
    final cancelling = store.cancel(store.byId(34)!);
    await store.remove(store.byId(34)!);
    cancel.complete();
    await cancelling;
    expect(store.byId(34), isNull);
  });

  test('OrderStore: daftar yang dimuat selagi menghapus tidak memunculkannya lagi', () async {
    final delete = Completer<void>();
    ApiService.instance.client = MockClient((req) async {
      if (req.method == 'DELETE') {
        await delete.future;
        return http.Response('', 204);
      }
      return http.Response(jsonEncode([_order(status: 'cancelled')]), 200);
    });
    final store = OrderStore();
    await store.load();
    final removing = store.remove(store.byId(34)!);
    await store.load(); // server belum menghapus: daftar masih memuat pesanan 34
    delete.complete();
    await removing;
    expect(store.byId(34), isNull);
  });

  testWidgets('belum login: ajakan masuk; offline: tiket tersimpan tetap tampil', (tester) async {
    _backend((_, _) => (403, {'detail': 'Authentication credentials were not provided.'}));
    await _pump(tester, const OrderListPage());
    expect(find.text('Masuk dulu, ya'), findsOneWidget);

    await TicketCache.save([Reservation.fromJson(_order(status: 'paid'))]);
    ApiService.instance.client = MockClient((_) async => throw http.ClientException('putus'));
    await tester.pumpWidget(const SizedBox());
    await _pump(tester, const OrderListPage());
    expect(find.text('H7K · 49'), findsOneWidget);
    expect(find.textContaining('offline'), findsOneWidget);
  });

  testWidgets('tiket menyegarkan diri: kode tidak berlaku setelah diambil', (tester) async {
    var status = 'paid';
    _backend((route, _) => (200, route == 'GET reservations' ? [] : _order(status: status)));
    await _pump(tester, TicketPage(Reservation.fromJson(_order(status: 'paid'))));
    status = 'picked_up';
    await tester.pump(const Duration(seconds: 15));
    await tester.pumpAndSettle();
    expect(find.text('Selesai diambil'), findsOneWidget);
    expect(find.text('Sudah dipakai'), findsOneWidget);
  });

  testWidgets('kasir: kode cocok → diambil → urungkan', (tester) async {
    _backend((route, _) => switch (route) {
          'POST partner/verify/check' || 'POST partner/verify/34/undo' => (200, _verify('match')),
          'POST partner/verify/34/pickup' => (200, _verify('handed_over')),
          _ => (200, {'results': [], 'waiting': 3}),
        });
    await _pump(tester, const CashierPage());
    await tester.enterText(find.byKey(const Key('code-input')), 'h7k49');
    await tester.pumpAndSettle();
    expect(_log, contains('POST partner/verify/check {"code":"H7K49"}'));
    expect(find.text('Kode cocok'), findsOneWidget);

    await tester.tap(find.text('Tandai diambil'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Urungkan ·'), findsOneWidget);
    await tester.tap(find.textContaining('Urungkan ·'));
    await tester.pumpAndSettle();
    expect(find.text('Kode cocok'), findsOneWidget);
  });

  testWidgets('kasir: cek kode lain tidak menghapus Urungkan pesanan sebelumnya', (tester) async {
    _backend((route, body) => switch (route) {
          'POST partner/verify/check' => (200, body['code'] == 'H7K49' ? _verify('match') : _verify('not_found', order: false)),
          'POST partner/verify/34/pickup' => (200, _verify('handed_over')),
          'POST partner/verify/34/undo' => (200, _verify('match')),
          _ => (200, {'results': [], 'waiting': 3}),
        });
    await _pump(tester, const CashierPage());
    await tester.enterText(find.byKey(const Key('code-input')), 'H7K49');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tandai diambil'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('code-input')), 'ACDEF');
    await tester.pumpAndSettle();
    expect(find.text('Tidak ditemukan'), findsOneWidget);
    await tester.tap(find.textContaining('Urungkan ·'));
    await tester.pumpAndSettle();
    expect(_log, contains('POST partner/verify/34/undo'));
  });

  test('403 dari request basi tidak mengosongkan tiket sesi baru', () async {
    final reply = Completer<http.Response>();
    ApiService.instance.client = MockClient((_) => reply.future);
    final stale = OrderApi.list();
    await TicketCache.clear(); // ganti akun selagi request lama berjalan
    await TicketCache.save([Reservation.fromJson(_order(status: 'paid'))]);
    reply.complete(http.Response(jsonEncode({'detail': 'Authentication credentials were not provided.'}), 403));
    await expectLater(stale, throwsA(isA<ApiException>()));
    expect(await TicketCache.load(), hasLength(1));
  });

  test('pesanan mitra lewat 100 diambil dari halaman berikutnya', () async {
    final pages = <String?>[];
    ApiService.instance.client = MockClient((req) async {
      final page = req.url.queryParameters['page'];
      pages.add(page);
      return http.Response(
          jsonEncode({
            'results': [for (var i = 0; i < (page == null ? 100 : 1); i++) _order(id: i)],
            'count': 101,
            'counts': {'paid': 101},
          }),
          200);
    });
    final result = await OrderApi.partnerOrders(status: 'paid', limit: 125);
    expect(result.orders, hasLength(101));
    expect(pages, [null, '2']);
  });

  testWidgets('kasir: setelah serah, cek kode berikutnya yang gagal bisa diulang', (tester) async {
    _backend((route, body) => switch (route) {
          'POST partner/verify/check' when body['code'] == 'H7K49' => (200, _verify('match')),
          'POST partner/verify/check' => (500, {'detail': 'Server sibuk.'}),
          'POST partner/verify/34/pickup' => (200, _verify('handed_over')),
          _ => (200, {'results': [], 'waiting': 3}),
        });
    await _pump(tester, const CashierPage());
    await tester.enterText(find.byKey(const Key('code-input')), 'H7K49');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tandai diambil'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('code-input')), 'ACDEF');
    await tester.pumpAndSettle();
    expect(find.text('Cek lagi'), findsOneWidget);
    expect(find.textContaining('Urungkan ·'), findsOneWidget);
  });

  testWidgets('kasir: 409 saat menandai menampilkan status terbaru', (tester) async {
    _backend((route, _) => switch (route) {
          'POST partner/verify/check' => (200, _verify('match')),
          'POST partner/verify/34/pickup' => (409, _verify('cancelled')),
          _ => (200, {'results': [], 'waiting': 3}),
        });
    await _pump(tester, const CashierPage());
    await tester.enterText(find.byKey(const Key('code-input')), 'H7K49');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tandai diambil'));
    await tester.pumpAndSettle();
    expect(find.text('Pesanan sudah dibatalkan'), findsOneWidget);
    expect(find.text('Tandai diambil'), findsNothing);
  });

  testWidgets('kasir: setiap penolakan tidak menawarkan serah', (tester) async {
    for (final (outcome, title) in [
      ('not_found', 'Tidak ditemukan'),
      ('other_store', 'Milik toko lain'),
      ('used', 'Sudah dipakai'),
      ('expired', 'Kode kedaluwarsa'),
      ('unpaid', 'Belum dibayar'),
    ]) {
      _backend((route, _) => route.startsWith('POST')
          ? (200, _verify(outcome, order: outcome != 'not_found' && outcome != 'other_store'))
          : (200, {'results': [], 'waiting': 0}));
      await tester.pumpWidget(const SizedBox());
      await _pump(tester, const CashierPage());
      await tester.enterText(find.byKey(const Key('code-input')), 'H7K49');
      await tester.pumpAndSettle();
      expect(find.text(title), findsOneWidget, reason: outcome);
      expect(find.text('Tandai diambil'), findsNothing, reason: outcome);
    }
  });

  testWidgets('mitra membatalkan pesanan dengan alasan wajib', (tester) async {
    _backend((route, _) => route.startsWith('POST')
        ? (200, _order(status: 'cancelled'))
        : (200, {'results': [_order(status: 'paid')], 'count': 1, 'counts': {'paid': 1}}));
    await _pump(tester, const PartnerOrdersPage());
    await tester.tap(find.text('Rani Aprilia'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Batalkan pesanan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kirim pembatalan'));
    await tester.pumpAndSettle();
    expect(find.text('Alasan wajib diisi.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'ok');
    await tester.pumpAndSettle();
    expect(find.text('Tulis alasan yang jelas, minimal 5 karakter.'), findsOneWidget);
    await tester.tap(find.text('Kirim pembatalan'));
    await tester.pumpAndSettle();
    expect(_log.any((r) => r.startsWith('POST')), isFalse);
    await tester.enterText(find.byType(TextField), 'Roti habis');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kirim pembatalan'));
    await tester.pumpAndSettle();
    expect(_log, contains('POST partner/reservations/34/cancel {"reason":"Roti habis"}'));
  });

  for (final (name, theme, size) in [
    ('ponsel terang', AppTheme.light, const Size(390, 844)),
    ('ponsel gelap', AppTheme.dark, const Size(390, 844)),
    ('tablet terang', AppTheme.light, const Size(1024, 768)),
    ('tablet gelap', AppTheme.dark, const Size(1024, 768)),
  ]) {
    testWidgets('semua layar tanpa overflow ($name)', (tester) async {
      final orders = [
        for (final (i, s) in ['pending', 'paid', 'picked_up', 'cancelled', 'expired'].indexed) _order(id: i + 1, status: s)
      ];
      _backend((route, _) => switch (route) {
            'GET reservations' => (200, orders),
            'GET partner/orders' => (200, {'results': orders, 'count': 5, 'counts': {'paid': 1}}),
            'GET partner/verify/recent' => (200, {'results': [], 'waiting': 3}),
            'POST partner/verify/check' => (200, _verify('match')),
            _ when route.startsWith('GET listings') => (200, _policy),
            _ => (200, orders[int.parse(route.split('/').last) - 1]),
          });
      for (final (i, page) in [
        const OrderListPage(),
        OrderSummaryPage.edit(Reservation.fromJson(orders[0])),
        for (final o in orders.skip(1)) TicketPage(Reservation.fromJson(o)),
        const PartnerOrdersPage(),
        const CashierPage(),
      ].indexed) {
        await tester.pumpWidget(const SizedBox());
        await _pump(tester, page, theme: theme, size: size);
        if (page is CashierPage) {
          await tester.enterText(find.byKey(const Key('code-input')), 'H7K49');
          await tester.pumpAndSettle();
        }
        if (const bool.fromEnvironment('SHOTS')) {
          await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/${name.replaceAll(' ', '-')}-$i.png'));
        }
        expect(tester.takeException(), isNull, reason: '$page');
      }
    });
  }
}
