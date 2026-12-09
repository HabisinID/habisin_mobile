import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/services/api_service.dart';
import '../../core/theme.dart';
import '../../core/widgets/components.dart';
import '../order/models/reservation.dart';
import '../order/order_store.dart';
import '../order/order_ui.dart';
import '../review/review_page.dart';

/// Buka tiket setelah bayar; tombol kembali langsung ke beranda, bukan ke halaman bayar.
void openTicket(BuildContext context, Reservation order) => Navigator.pushAndRemoveUntil(
  context,
  MaterialPageRoute<void>(builder: (_) => TicketPage(order)),
  (route) => route.isFirst,
);

/// Tiket digital pembeli (Modul 8, desain 6a–6g).
class TicketPage extends StatefulWidget {
  const TicketPage(this.order, {super.key});

  final Reservation order;

  @override
  State<TicketPage> createState() => _TicketPageState();
}

class _TicketPageState extends State<TicketPage> with AutoRefresh {
  /// Salinan terakhir yang diketahui; dipakai bila pesanan belum ada di [OrderStore].
  late Reservation _last = widget.order;
  bool _offline = false;
  bool _confirming = false;
  bool _busy = false;
  String? _error;

  Reservation get _order => context.read<OrderStore>().byId(widget.order.id) ?? _last;

  @override
  void initState() {
    super.initState();
    // Menyegarkan daftar sekaligus menyimpan tiket yang baru dibayar ke perangkat.
    context.read<OrderStore>().load();
  }

  // Menangkap "Tandai sudah diambil" dari kasir selagi tiket terbuka.
  @override
  Future<void> refresh() async {
    try {
      final fresh = await context.read<OrderStore>().refreshOne(widget.order.id);
      if (!mounted) return;
      setState(() {
        if (fresh != null) _last = fresh;
        _offline = false;
        _error = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _offline = e.isOffline;
        _error = e.isOffline ? null : e.message;
      });
    }
  }

  Future<void> _cancel() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // Optimistic: daftar Pesanan saya ikut berubah seketika.
      final cancelled = await context.read<OrderStore>().cancel(_order);
      if (!mounted) return;
      setState(() {
        _last = cancelled;
        _confirming = false;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openRoute() async {
    final l = _order.listing;
    final url = Uri.https('www.google.com', '/maps/dir/', {'api': '1', 'destination': '${l.latitude},${l.longitude}'});
    var opened = false;
    try {
      opened = await launchUrl(url, mode: LaunchMode.externalApplication);
    } catch (_) {
      // Tidak ada aplikasi yang bisa membuka tautan.
    }
    if (!opened && mounted) showMessage(context, 'Aplikasi peta tidak dapat dibuka.');
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    context.watch<OrderStore>();
    final o = _order;
    final l = o.listing;
    final now = DateTime.now();
    final left = o.deadline.difference(now);
    final paid = o.status == OrderStatus.paid;
    final urgent = paid && left.inMinutes < 30;
    final cancelText = cancellationText(o);

    final badge = switch (o.status) {
      OrderStatus.paid when urgent => 'Aktif · segera ambil',
      OrderStatus.paid => o.isFree ? 'Aktif · gratis' : 'Aktif · sudah dibayar',
      final s => s.label,
    };
    final heading = switch (o.status) {
      OrderStatus.pickedUp => 'Diambil pukul ${clock(o.pickedUpAt ?? now)}',
      OrderStatus.cancelled => 'Pesanan dibatalkan',
      OrderStatus.expired => 'Pesanan kedaluwarsa',
      _ => 'Ambil sebelum ${clock(o.deadline)}',
    };
    final summary = switch (o.status) {
      OrderStatus.pickedUp =>
        'Diserahkan kasir ${l.store}. Terima kasih sudah menyelamatkan ${o.quantity} porsi dari terbuang.',
      OrderStatus.cancelled => '${o.quantity} porsi sudah kembali ke ${l.store}.',
      OrderStatus.expired =>
        o.paidAt == null
            ? 'Pesanan tidak dibayar tepat waktu. ${o.quantity} porsi sudah kembali ke ${l.store}.'
            : 'Pesanan tidak diambil. ${o.quantity} porsi sudah kembali ke ${l.store}.',
      _ => 'Pesanan disimpan kasir sampai ${clock(o.deadline)}. Lewat dari itu, porsi kembali ke toko.',
    };

    final status = <Widget>[
      if (_offline)
        Container(
          margin: const EdgeInsets.only(bottom: AppSpace.md),
          padding: const EdgeInsets.all(AppSpace.md),
          decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.sm)),
          child: Row(
            children: [
              Icon(Icons.wifi_off, size: 18, color: c.textMuted),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: Text(
                  'Kamu sedang offline. Tiket tersimpan di perangkat dan tetap bisa dipakai.',
                  style: t.labelMedium,
                ),
              ),
            ],
          ),
        ),
      if (_error != null) ErrorBand(_error!),
      Text('Pesanan ${o.number}', style: t.bodySmall),
      const SizedBox(height: AppSpace.sm),
      Align(
        alignment: Alignment.centerLeft,
        child: StatusBadge(o.status, label: badge),
      ),
      const SizedBox(height: AppSpace.sm),
      Text(heading, style: t.headlineSmall?.copyWith(fontSize: 26, fontWeight: FontWeight.w800)),
      if (paid) ...[
        const SizedBox(height: AppSpace.sm),
        Align(alignment: Alignment.centerLeft, child: Countdown.fromDuration(left)),
        const SizedBox(height: AppSpace.md),
        LinearProgressIndicator(
          // Sumbu 3 px: penuh = 4 jam sebelum batas ambil.
          value: (left.inSeconds / const Duration(hours: 4).inSeconds).clamp(0.0, 1.0),
          minHeight: 3,
          color: urgent ? c.urgency : c.primary,
        ),
      ],
      const SizedBox(height: AppSpace.lg),
      if (paid || o.status == OrderStatus.pickedUp) ...[
        _Timeline(o, now: now, urgent: urgent),
        const SizedBox(height: AppSpace.md),
      ],
      Text(summary, style: t.bodySmall),
      if (cancelText != null) ...[
        const SizedBox(height: AppSpace.sm),
        Text(
          cancelText,
          style: TextStyle(color: c.error, fontWeight: FontWeight.w600),
        ),
      ],
      const SizedBox(height: AppSpace.lg),
    ];
    // Kunci per status: QR berganti ke "Sudah dipakai" dengan cross-fade, bukan meloncat.
    final receipt = AnimatedSwitcher(
      duration: motion(context, 400),
      child: _Receipt(o, key: ValueKey(o.status)),
    );
    final rest = <Widget>[
      const SizedBox(height: AppSpace.xl),
      const Overline('Lokasi ambil'),
      const SizedBox(height: AppSpace.xs),
      Text(l.store, style: t.titleMedium),
      Text(l.address, style: t.bodyMedium),
      if ((l.storeSummary?.landmark ?? '').isNotEmpty) Text('Patokan: ${l.storeSummary!.landmark}', style: t.bodySmall),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: _openRoute,
          icon: const Icon(Icons.near_me_outlined),
          label: const Text('Buka rute · aplikasi peta'),
        ),
      ),
      if (paid) ...[const Divider(height: AppSpace.xxl), _cancelSection(context, o, now)],
      if (paid || o.status == OrderStatus.pickedUp) ...[
        const Divider(height: AppSpace.xxl),
        Text(o.status == OrderStatus.pickedUp ? 'Bagaimana makanannya?' : 'Ada masalah dengan pesanan? ', style: t.titleLarge),
        const SizedBox(height: AppSpace.sm),
        AppButton('Ulas / laporkan masalah', expand: true, onPressed: () => Navigator.push<void>(
          context, MaterialPageRoute(builder: (_) => ReviewPage(reservationId: o.id)),
        )),
      ],
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Tiket')),
      body: SafeArea(
        top: false,
        child: RefreshIndicator(
          onRefresh: refresh,
          // Ponsel: status → struk → lokasi. Tablet: struk di kiri, sisanya di kanan (desain desktop).
          child: ResponsiveColumns(
            narrow: [...status, receipt, ...rest],
            left: [receipt],
            right: [...status, ...rest],
            rightWidth: 420,
          ),
        ),
      ),
    );
  }

  Widget _cancelSection(BuildContext context, Reservation o, DateTime now) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    if (!o.canCancel(now)) {
      return Text(
        'Pembatalan ditutup pukul ${clock(o.cancelUntil)} (30 menit sebelum batas ambil).',
        style: t.bodySmall,
      );
    }
    if (!_confirming) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: c.error),
            onPressed: _offline ? null : () => setState(() => _confirming = true),
            icon: const Icon(Icons.cancel_outlined),
            label: const Text('Batalkan pesanan'),
          ),
          Text('Bisa dibatalkan sampai ${clock(o.cancelUntil)} · 30 menit sebelum batas ambil.', style: t.bodySmall),
        ],
      );
    }
    // Konfirmasi inline, bukan modal (desain 6b).
    return Container(
      padding: const EdgeInsets.all(AppSpace.lg),
      decoration: BoxDecoration(color: c.errorTint, borderRadius: BorderRadius.circular(AppRadius.md)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Batalkan pesanan? ${o.quantity} porsi akan dikembalikan ke toko.', style: t.titleMedium),
          Text(
            'Kode ${TicketStrip.formatCode(o.code)} tidak bisa dipakai lagi setelah dibatalkan.',
            style: t.bodySmall,
          ),
          const SizedBox(height: AppSpace.md),
          Row(
            children: [
              Expanded(
                child: AppButton.secondary(
                  'Tidak jadi',
                  expand: true,
                  onPressed: _busy ? null : () => setState(() => _confirming = false),
                ),
              ),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: AppButton.destructive('Ya, batalkan', expand: true, loading: _busy, onPressed: _cancel),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Linimasa: dibayar → toko buka → batas batal → batas ambil (→ diambil).
class _Timeline extends StatelessWidget {
  const _Timeline(this.o, {required this.now, required this.urgent});

  final Reservation o;
  final DateTime now;
  final bool urgent;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final steps = [
      if (o.paidAt != null) (label: 'Dibayar', at: o.paidAt!),
      (label: 'Toko mulai melayani', at: o.pickupStart),
      (label: urgent ? 'Batal ditutup' : 'Batas batal', at: o.cancelUntil),
      (label: 'Batas ambil', at: o.deadline),
      if (o.pickedUpAt != null) (label: 'Diambil', at: o.pickedUpAt!),
    ]..sort((a, b) => a.at.compareTo(b.at));

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final s in steps)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(right: AppSpace.xs),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(height: 3, color: s.at.isAfter(now) ? c.divider : c.primary),
                  const SizedBox(height: AppSpace.xs),
                  Text(clock(s.at), style: AppText.mono.copyWith(fontSize: 12, fontWeight: FontWeight.w700)),
                  Text(s.label, style: TextStyle(fontSize: 11, color: c.textMuted)),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Struk ambil. Seperti kertas, selalu putih di kedua tema agar QR tetap terbaca.
class _Receipt extends StatelessWidget {
  const _Receipt(this.o, {super.key});

  final Reservation o;

  @override
  Widget build(BuildContext context) {
    const c = AppColors.light;
    final l = o.listing;
    final paid = o.status == OrderStatus.paid;
    final used = o.status == OrderStatus.pickedUp;
    final note = switch (o.status) {
      OrderStatus.paid => 'Tunjukkan kode atau QR ini ke kasir. Kasir mengetik 5 karakternya.',
      OrderStatus.pickedUp => 'Kode sudah dipakai dan tidak bisa digunakan lagi.',
      OrderStatus.expired => 'Kode kedaluwarsa dan tidak bisa digunakan lagi.',
      OrderStatus.cancelled => 'Kode dibatalkan dan tidak bisa digunakan lagi.',
      OrderStatus.pending => 'Kode berlaku setelah pesanan dibayar.',
    };
    final muted = TextStyle(fontSize: 12, color: c.textMuted);

    return Container(
      padding: const EdgeInsets.all(AppSpace.lg),
      decoration: BoxDecoration(color: c.inverseSurface, borderRadius: BorderRadius.circular(16)),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: paid || used ? c.surface : c.surface2, borderRadius: BorderRadius.circular(4)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Overline('HABISIN · Struk ambil', color: c.textMuted),
            const SizedBox(height: AppSpace.sm),
            Text(
              l.store,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: c.text),
            ),
            Text(l.address, style: muted),
            const SizedBox(height: AppSpace.md),
            Overline('Kode ambil', color: c.textMuted),
            const SizedBox(height: AppSpace.sm),
            Wrap(
              spacing: AppSpace.lg,
              runSpacing: AppSpace.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (paid)
                  QrImageView(
                    data: o.code,
                    size: 144,
                    padding: EdgeInsets.zero,
                    backgroundColor: c.surface,
                    semanticsLabel: 'QR kode ambil ${TicketStrip.formatCode(o.code)}',
                  )
                else
                  Container(
                    width: 144,
                    height: 144,
                    decoration: BoxDecoration(
                      color: c.surface2,
                      border: Border.all(color: c.divider),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(used ? Icons.check : Icons.block, color: c.textMuted),
                        const SizedBox(height: AppSpace.sm),
                        Text(used ? 'Sudah dipakai' : 'Tidak berlaku', style: muted),
                      ],
                    ),
                  ),
                Text(
                  TicketStrip.formatCode(o.code),
                  key: const Key('ticket-code'),
                  style: AppText.code.copyWith(
                    fontSize: 24,
                    letterSpacing: 0,
                    color: paid ? c.text : c.textMuted,
                    decoration: paid ? null : TextDecoration.lineThrough,
                    decorationColor: c.textMuted,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.sm),
            Text(note, style: muted),
            Divider(height: AppSpace.xl, color: c.border),
            Overline('Ambil · ${relativeDay(o.deadline)}', color: c.textMuted),
            Text(
              pickupWindow(o.pickupStart, o.deadline),
              style: AppText.mono.copyWith(fontSize: 24, fontWeight: FontWeight.w700, color: c.text),
            ),
            const SizedBox(height: AppSpace.sm),
            Leader(l.name, '${o.quantity} porsi', color: c.text),
            Leader(
              o.paidAt == null ? 'Total' : 'Dibayar (simulasi)',
              o.isFree ? 'Gratis' : rupiah(o.total),
              color: c.text,
            ),
            if (o.saved > 0) Leader('Hemat', rupiah(o.saved), color: c.text),
            Leader('No. pesanan', o.number, color: c.text),
            if (o.note.isNotEmpty) ...[const SizedBox(height: AppSpace.sm), Text('Catatan: ${o.note}', style: muted)],
            if (o.paidAt != null) ...[
              const SizedBox(height: AppSpace.sm),
              Text('Dibayar ${clock(o.paidAt!)} WIB', style: muted),
            ],
          ],
        ),
      ),
    );
  }
}
