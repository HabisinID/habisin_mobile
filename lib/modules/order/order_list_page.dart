import 'package:flutter/material.dart';

import '../../core/routes.dart';
import '../../core/services/api_service.dart';
import '../../core/theme.dart';
import '../../core/widgets/components.dart';
import '../verification/ticket_page.dart';
import 'models/reservation.dart';
import 'order_api.dart';
import 'order_summary_page.dart';
import 'order_ui.dart';

/// Pesanan saya (Modul 7, desain 7a–7d): tab Aktif dan Riwayat.
class OrderListPage extends StatefulWidget {
  const OrderListPage({super.key});

  @override
  State<OrderListPage> createState() => _OrderListPageState();
}

class _OrderListPageState extends State<OrderListPage> with AutoRefresh {
  List<Reservation>? _orders;
  ApiException? _error;
  bool _offline = false;
  bool _history = false;
  final _busy = <int>{};
  int _generation = 0;

  @override
  Future<void> refresh() async {
    final generation = ++_generation;
    try {
      final orders = await OrderApi.list();
      if (!mounted || generation != _generation) return;
      setState(() {
        _orders = orders;
        _error = null;
        _offline = false;
      });
    } on ApiException catch (e) {
      final saved = e.isOffline && _orders == null ? await TicketCache.load() : const <Reservation>[];
      if (!mounted || generation != _generation) return;
      setState(() {
        if (e.needsLogin) _orders = null;
        if (saved.isNotEmpty) _orders = saved;
        _offline = e.isOffline && _orders != null;
        _error = e;
      });
    }
  }

  Future<void> _change(Reservation order, Future<void> Function() request, String done) async {
    _generation++; // abaikan pembacaan yang dimulai sebelum perubahan ini
    setState(() => _busy.add(order.id));
    try {
      try {
        await request();
        if (mounted) showMessage(context, done);
      } on ApiException catch (e) {
        if (mounted) showMessage(context, e.message);
      }
      if (mounted) await refresh();
    } finally {
      if (mounted) setState(() => _busy.remove(order.id));
    }
  }

  Future<bool> _confirm(String title, String message, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Tidak jadi')),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: AppColors.of(ctx).error),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _cancel(Reservation o) async {
    if (await _confirm('Batalkan pesanan ini?', '${o.quantity} porsi dikembalikan ke ${o.listing.store}.',
        'Ya, batalkan')) {
      await _change(o, () => OrderApi.cancel(o.id), 'Pesanan dibatalkan.');
    }
  }

  Future<void> _remove(Reservation o) async {
    if (await _confirm('Hapus dari riwayat?', 'Pesanan ${o.number} tidak akan tampil lagi.', 'Hapus')) {
      await _change(o, () => OrderApi.remove(o.id), 'Pesanan dihapus dari riwayat.');
    }
  }

  void _open(Reservation o) => Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) => o.status == OrderStatus.pending ? OrderSummaryPage.edit(o) : TicketPage(o),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = AppColors.of(context);
    final orders = _orders;
    final active = [...?orders?.where((o) => o.isActive)]..sort((a, b) => a.deadline.compareTo(b.deadline));
    final history = [...?orders?.where((o) => !o.isActive)];
    final shown = _history ? history : active;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(AppSpace.lg, AppSpace.sm, AppSpace.lg, AppSpace.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Pesanan saya', style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
              Text('Tiket aktif tersimpan di perangkat, tetap bisa dibuka tanpa internet.', style: t.bodySmall),
            ],
          ),
        ),
        if (orders != null)
          Row(
            children: [
              _tab(context, 'Aktif · ${active.length}', !_history, () => setState(() => _history = false)),
              _tab(context, 'Riwayat · ${history.length}', _history, () => setState(() => _history = true)),
            ],
          ),
        Expanded(
          child: orders == null
              ? (_error == null ? loadingView : LoadError(_error!, onRetry: refresh))
              : RefreshIndicator(
                  onRefresh: refresh,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(AppSpace.lg),
                    children: [
                      if (_error != null)
                        ErrorBand(_offline
                            ? 'Kamu sedang offline. Data di bawah mungkin belum yang terbaru.'
                            : _error!.message),
                      if (shown.isEmpty)
                        StateView(
                          icon: Icons.receipt_long_outlined,
                          title: _history ? 'Riwayat masih kosong.' : 'Belum ada pesanan aktif.',
                          message: 'Cari makanan di dekatmu lewat tab Jelajahi.',
                        ),
                      for (final o in shown) ...[
                        if (_history)
                          _HistoryCard(o, busy: _busy.contains(o.id), onOpen: () => _open(o), onRemove: () => _remove(o))
                        else
                          _ActiveCard(o, busy: _busy.contains(o.id), onOpen: () => _open(o), onCancel: () => _cancel(o)),
                        const SizedBox(height: AppSpace.md),
                      ],
                      if (!_history) ...[
                        Text('Pesanan yang selesai diambil, dibatalkan, atau kedaluwarsa pindah ke Riwayat.',
                            style: t.bodySmall),
                        const SizedBox(height: AppSpace.xl),
                        const Overline('Arti status'),
                        const SizedBox(height: AppSpace.sm),
                        for (final (status, text) in const [
                          (OrderStatus.paid, 'Sudah dibayar. Bisa dibatalkan sampai 30 menit sebelum batas.'),
                          (OrderStatus.pickedUp, 'Kasir sudah memverifikasi kodemu.'),
                          (OrderStatus.cancelled, 'Porsi dikembalikan ke toko.'),
                          (OrderStatus.expired, 'Tidak diambil sampai batas ambil.'),
                        ])
                          Padding(
                            padding: const EdgeInsets.only(bottom: AppSpace.sm),
                            child: Row(
                              children: [
                                SizedBox(width: 116, child: StatusBadge(status)),
                                const SizedBox(width: AppSpace.md),
                                Expanded(child: Text(text, style: TextStyle(fontSize: 12, color: c.textMuted))),
                              ],
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
        ),
      ],
    );
  }

  Widget _tab(BuildContext context, String label, bool selected, VoidCallback onTap) {
    final c = AppColors.of(context);
    return Expanded(
      child: Semantics(
        selected: selected,
        button: true,
        child: InkWell(
          onTap: onTap,
          child: Container(
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(color: selected ? c.primary : c.divider, width: selected ? 2 : 1),
              ),
            ),
            child: Text(label,
                style: TextStyle(
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? c.primary : c.textMuted)),
          ),
        ),
      ),
    );
  }
}

/// Kartu gelap pesanan aktif dengan jam ambil, kode, dan sumbu sisa waktu.
class _ActiveCard extends StatelessWidget {
  const _ActiveCard(this.o, {required this.busy, required this.onOpen, required this.onCancel});

  final Reservation o;
  final bool busy;
  final VoidCallback onOpen, onCancel;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final muted = c.onInverse.withValues(alpha: 0.8);
    final now = DateTime.now();
    final paid = o.status == OrderStatus.paid;
    final left = o.deadline.difference(now);
    final span = o.deadline.difference(o.pickupStart).inSeconds;

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: c.inverseSurface, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(AppSpace.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: Overline('Ambil ${relativeDay(o.deadline)}', color: muted)),
                    StatusBadge(o.status),
                  ],
                ),
                Text(pickupWindow(o.pickupStart, o.deadline),
                    style: AppText.mono.copyWith(fontSize: 30, fontWeight: FontWeight.w700, color: c.onInverse)),
                const SizedBox(height: AppSpace.sm),
                Text(o.listing.store,
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: c.onInverse)),
                Text('${o.listing.name} · ${o.quantity} porsi · ${o.isFree ? 'Gratis' : rupiah(o.total)}',
                    style: TextStyle(fontSize: 14, color: muted)),
                Divider(height: AppSpace.xl, color: c.onInverse.withValues(alpha: 0.2)),
                Row(
                  children: [
                    Expanded(
                      child: paid
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Overline('Kode · tunjukkan ke kasir', color: muted),
                                FittedBox(
                                  child: Text(TicketStrip.formatCode(o.code),
                                      style: AppText.code.copyWith(fontSize: 28, color: c.inverseAccent)),
                                ),
                              ],
                            )
                          : Text('Bayar sebelum ${clock(o.payBefore)}',
                              style: TextStyle(fontWeight: FontWeight.w700, color: c.inverseAccent)),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    TextButton(
                      style: TextButton.styleFrom(
                        foregroundColor: c.onInverse,
                        backgroundColor: c.onInverse.withValues(alpha: 0.12),
                        padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.sm)),
                      ),
                      onPressed: busy ? null : onOpen,
                      child: Text(paid ? 'Buka tiket ›' : 'Lanjutkan ›'),
                    ),
                  ],
                ),
                if (o.canCancel(now))
                  TextButton(
                    style: TextButton.styleFrom(foregroundColor: muted, padding: EdgeInsets.zero),
                    onPressed: busy ? null : onCancel,
                    child: Text(busy ? 'Memproses…' : 'Batalkan pesanan'),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpace.md),
                    child: Text('Pembatalan ditutup ${clock(o.cancelUntil)}',
                        style: TextStyle(fontSize: 12, color: muted)),
                  ),
              ],
            ),
          ),
          LinearProgressIndicator(
            value: span <= 0 ? 0 : (left.inSeconds / span).clamp(0.0, 1.0),
            minHeight: 3,
            color: left.inMinutes < 30 ? c.urgency : c.inverseAccent,
            backgroundColor: c.onInverse.withValues(alpha: 0.15),
          ),
        ],
      ),
    );
  }
}

class _HistoryCard extends StatelessWidget {
  const _HistoryCard(this.o, {required this.busy, required this.onOpen, required this.onRemove});

  final Reservation o;
  final bool busy;
  final VoidCallback onOpen, onRemove;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final (label, at, color) = switch (o.status) {
      OrderStatus.pickedUp => ('diambil', o.pickedUpAt ?? o.deadline, c.success),
      OrderStatus.cancelled when o.cancelledAt != null => ('dibatalkan', o.cancelledAt!, c.error),
      // Pembatalan oleh pembeli tidak mencatat jam; tampilkan waktu pesannya.
      OrderStatus.cancelled => ('dipesan', o.createdAt, c.error),
      _ => ('batas ambil', o.deadline, c.border),
    };
    final note = cancellationText(o);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Container(
          decoration: BoxDecoration(border: Border(left: BorderSide(color: color, width: 4))),
          padding: const EdgeInsets.fromLTRB(AppSpace.lg, AppSpace.md, AppSpace.sm, AppSpace.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: Overline('${dayLabel(at)} · $label')),
                  StatusBadge(o.status),
                  const SizedBox(width: AppSpace.sm),
                ],
              ),
              Text(clock(at), style: AppText.mono.copyWith(fontSize: 22, fontWeight: FontWeight.w700)),
              Text(o.listing.store, style: t.titleMedium),
              Text('${o.listing.name} · ${o.quantity} porsi · ${o.isFree ? 'Gratis' : rupiah(o.total)}',
                  style: t.bodySmall),
              if (note != null) Text(note, style: TextStyle(fontSize: 12, color: c.error)),
              Row(
                children: [
                  Expanded(
                    child: Text(o.number, style: AppText.mono.copyWith(fontSize: 12, color: c.textMuted)),
                  ),
                  if (o.status == OrderStatus.pickedUp)
                    TextButton.icon(
                      onPressed: () => Navigator.pushNamed(context, AppRoutes.review),
                      icon: const Icon(Icons.star_outline, size: 18),
                      label: const Text('Ulas / Lapor'),
                    ),
                  IconButton(
                    tooltip: 'Hapus dari riwayat',
                    onPressed: busy ? null : onRemove,
                    icon: Icon(Icons.delete_outline, color: c.textMuted),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
