import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/services/api_service.dart';
import '../../core/theme.dart';
import '../../core/widgets/components.dart';
import '../verification/ticket_page.dart';
import 'models/reservation.dart';
import 'order_api.dart';
import 'order_store.dart';
import 'order_ui.dart';

/// Simulasi pembayaran (Modul 7, desain 5a–5c). Tidak ada transaksi uang sungguhan.
class PaymentPage extends StatefulWidget {
  const PaymentPage(this.order, {super.key});

  final Reservation order;

  @override
  State<PaymentPage> createState() => _PaymentPageState();
}

class _PaymentPageState extends State<PaymentPage> {
  late final Timer _tick;
  bool _paying = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  Future<void> _pay() async {
    setState(() {
      _paying = true;
      _error = null;
    });
    // Diambil sebelum menunggu: hasil bayar tetap masuk ke daftar walau halaman ini sudah ditutup.
    final store = context.read<OrderStore>();
    final account = store.account;
    try {
      final paid = await OrderApi.pay(widget.order.id);
      if (store.account == account) store.upsert(paid);
      if (!mounted) return;
      openTicket(context, paid);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _paying = false;
          _error = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final o = widget.order;
    final l = o.listing;
    final left = o.payBefore.difference(DateTime.now());
    final late = left.isNegative;
    // Jawaban bayar sempat hilang: bisa jadi sudah dibayar, jadi tetap boleh cek ke server.
    final unsure = late && _error != null;
    final countdown = '${left.inMinutes}:${(left.inSeconds % 60).toString().padLeft(2, '0')}';

    return Scaffold(
      appBar: AppBar(title: const Text('Pembayaran')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpace.lg),
        children: [
          Text(
            unsure
                ? 'Waktu bayar sudah habis. Cek dulu apakah pembayaranmu sempat diterima.'
                : late
                    ? 'Waktu bayar sudah habis. Porsi dikembalikan ke toko; silakan pesan lagi.'
                : '${o.quantity} porsi ditahan sampai ${clock(o.payBefore)} · sisa $countdown',
            style: t.bodyMedium?.copyWith(color: late ? c.error : c.textMuted),
          ),
          const SizedBox(height: AppSpace.md),
          Container(
            padding: const EdgeInsets.all(AppSpace.md),
            decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.sm)),
            child: Row(
              children: [
                Icon(Icons.info_outline, size: 18, color: c.warning),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: Text('Mode demo · tidak ada uang yang ditarik',
                      style: TextStyle(fontWeight: FontWeight.w600, color: c.warning)),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.lg),
          if (_error != null) ErrorBand(_error!),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Overline('Rekap pesanan'),
                  const SizedBox(height: AppSpace.md),
                  Text(l.store, style: t.titleMedium),
                  Text(l.address, style: t.bodyMedium?.copyWith(color: c.textMuted)),
                  const SizedBox(height: AppSpace.md),
                  Text('Ambil ${relativeDay(o.deadline).toLowerCase()}', style: t.bodySmall),
                  Text(pickupWindow(o.pickupStart, o.deadline),
                      style: AppText.mono.copyWith(fontSize: 24, fontWeight: FontWeight.w700)),
                  const SizedBox(height: AppSpace.md),
                  Leader(l.name, '${o.quantity} porsi'),
                  Leader('Harga per porsi', rupiah(l.price)),
                  if (o.saved > 0) ...[
                    Leader('Harga normal', rupiah(o.normalTotal), valueColor: c.textMuted),
                    Leader('Hemat ${l.discountPercent}%', rupiah(o.saved), valueColor: c.primary),
                  ],
                  const Divider(height: AppSpace.lg),
                  Leader('Total', rupiah(o.total), strong: true),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: StickyBar(children: [
        AppButton(
          _paying
              ? 'Memproses…'
              : unsure
                  ? 'Cek status pembayaran'
                  : _error == null
                      ? 'Simulasikan pembayaran berhasil'
                      : 'Coba lagi',
          expand: true,
          loading: _paying,
          // OrderApi.pay membuka tiket bila server sudah mencatatnya dibayar; selain itu pesan server yang tampil.
          onPressed: late && !unsure ? null : _pay,
        ),
        const SizedBox(height: AppSpace.sm),
        Text('Tiket langsung muncul setelah simulasi. Kamu bisa batalkan sampai ${clock(o.cancelUntil)}.',
            style: t.bodySmall),
      ]),
    );
  }
}
