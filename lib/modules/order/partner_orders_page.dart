import 'package:flutter/material.dart';

import '../../core/services/api_service.dart';
import '../../core/theme.dart';
import '../../core/widgets/components.dart';
import '../verification/cashier_page.dart';
import 'models/reservation.dart';
import 'order_api.dart';
import 'order_ui.dart';

/// Pesanan masuk mitra (Modul 7, desain 13a–13d).
class PartnerOrdersPage extends StatefulWidget {
  const PartnerOrdersPage({super.key});

  @override
  State<PartnerOrdersPage> createState() => _PartnerOrdersPageState();
}

class _PartnerOrdersPageState extends State<PartnerOrdersPage> with AutoRefresh {
  static const _filters = {
    'paid': 'Perlu diambil',
    'pending': 'Menunggu bayar',
    'all': 'Semua',
    'history': 'Riwayat',
  };

  String _filter = 'paid';
  DateTimeRange? _range;
  int _pageSize = 25;
  List<Reservation>? _orders;
  int _count = 0;
  Map<String, int> _counts = const {};
  ApiException? _error;
  int _generation = 0;

  @override
  Future<void> refresh() async {
    final generation = ++_generation;
    String? iso(DateTime? d) => d?.toIso8601String().substring(0, 10);
    try {
      final page = await OrderApi.partnerOrders(
        status: _filter,
        pageSize: _pageSize,
        from: iso(_range?.start),
        to: iso(_range?.end),
      );
      if (!mounted || generation != _generation) return;
      setState(() {
        _orders = page.orders;
        _count = page.count;
        _counts = page.counts;
        _error = null;
      });
    } on ApiException catch (e) {
      if (!mounted || generation != _generation) return;
      setState(() {
        if (e.needsLogin) _orders = null;
        _error = e;
      });
    }
  }

  void _reload(VoidCallback change) {
    setState(() {
      change();
      _orders = null;
      _error = null;
      _pageSize = 25;
    });
    refresh();
  }

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 1, now.month, now.day),
      lastDate: DateTime(now.year, now.month, now.day + 30),
      initialDateRange: _range,
      helpText: 'Tanggal ambil (WIB)',
      saveText: 'Terapkan',
    );
    if (range == null || !mounted) return;
    if (range.duration.inDays > 366) {
      showMessage(context, 'Rentang tanggal maksimal 366 hari.');
      return;
    }
    _reload(() => _range = range);
  }

  Future<void> _openDetail(Reservation o) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _OrderSheet(o),
    );
    if (!mounted) return;
    if (action == 'verify') {
      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) => Scaffold(appBar: AppBar(title: const Text('Verifikasi')), body: const CashierPage()),
        ),
      );
    } else if (action == 'cancelled') {
      showMessage(context, 'Pesanan dibatalkan. Alasan dikirim ke pembeli dan stok dikembalikan.');
      await refresh();
    }
  }

  String get _rangeLabel {
    final r = _range;
    if (r == null) return 'Semua tanggal';
    String d(DateTime t) => '${t.day}/${t.month}';
    return d(r.start) == d(r.end) ? d(r.start) : '${d(r.start)} – ${d(r.end)}';
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final orders = _orders;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(AppSpace.lg, AppSpace.sm, AppSpace.lg, 0),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Pesanan masuk', style: t.titleLarge),
                    Text('${_counts['paid'] ?? 0} menunggu · ${_counts['picked_up'] ?? 0} sudah diambil',
                        style: t.bodySmall),
                  ],
                ),
              ),
              TextButton.icon(
                onPressed: _pickRange,
                icon: const Icon(Icons.calendar_today_outlined, size: 16),
                label: Text(_rangeLabel),
              ),
              if (_range != null)
                IconButton(
                  tooltip: 'Hapus filter tanggal',
                  onPressed: () => _reload(() => _range = null),
                  icon: const Icon(Icons.close, size: 18),
                ),
            ],
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg, vertical: AppSpace.sm),
          child: Row(
            children: [
              for (final MapEntry(:key, :value) in _filters.entries) ...[
                AppChip(value, selected: key == _filter, onSelected: (_) => _reload(() => _filter = key)),
                const SizedBox(width: AppSpace.sm),
              ],
            ],
          ),
        ),
        Expanded(
          child: orders == null
              ? (_error == null ? loadingView : LoadError(_error!, onRetry: refresh))
              : RefreshIndicator(onRefresh: refresh, child: _list(context, orders)),
        ),
      ],
    );
  }

  Widget _list(BuildContext context, List<Reservation> orders) {
    final t = Theme.of(context).textTheme;
    final rows = <Widget>[];
    String? day;
    for (final o in orders) {
      final label = relativeDay(o.deadline);
      if (label != day) {
        rows.add(Padding(
          padding: const EdgeInsets.fromLTRB(AppSpace.lg, AppSpace.md, AppSpace.lg, AppSpace.xs),
          child: Text(label, style: t.titleMedium),
        ));
        day = label;
      }
      rows.add(_OrderRow(o, onTap: () => _openDetail(o)));
    }
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: AppSpace.xxl),
      children: [
        if (_error != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg),
            child: ErrorBand(_error!.message),
          ),
        if (orders.isEmpty)
          const StateView(
            icon: Icons.inbox_outlined,
            title: 'Belum ada pesanan pada filter ini.',
            message: 'Ubah status atau rentang tanggal untuk melihat pesanan lain.',
          ),
        ...rows,
        // ponytail: server membatasi 100 per halaman; di atas itu persempit dengan filter tanggal.
        if (orders.length < _count && _pageSize < 100)
          Padding(
            padding: const EdgeInsets.all(AppSpace.lg),
            child: AppButton.secondary('Muat lebih banyak', expand: true, onPressed: () {
              setState(() => _pageSize += 25);
              refresh();
            }),
          ),
        if (orders.length < _count && _pageSize >= 100)
          Padding(
            padding: const EdgeInsets.all(AppSpace.lg),
            child: Text('Menampilkan ${orders.length} dari $_count pesanan. Persempit dengan filter tanggal.',
                style: t.bodySmall),
          ),
      ],
    );
  }
}

class _OrderRow extends StatelessWidget {
  const _OrderRow(this.o, {required this.onTap});

  final Reservation o;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final left = o.deadline.difference(DateTime.now());
    final urgent = o.status == OrderStatus.paid && left.inMinutes < 30;
    final time = switch (o.status) {
      OrderStatus.pickedUp => 'diambil ${clock(o.pickedUpAt ?? o.deadline)}',
      _ when !o.isActive => o.number,
      _ when left.isNegative => 'lewat',
      _ when left.inDays > 0 => '${left.inDays} hari lagi',
      _ when left.inHours > 0 => '${left.inHours} jam lagi',
      _ => '${left.inMinutes} mnt lagi',
    };
    final initials = o.buyerName.trim().split(RegExp(r'\s+')).take(2).map((w) => w.characters.firstOrNull ?? '').join();
    return Material(
      color: urgent ? c.urgencyTint : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg, vertical: AppSpace.md),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.divider))),
          child: Row(
            children: [
              SizedBox(
                width: 80,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(clock(o.deadline), style: AppText.mono.copyWith(fontWeight: FontWeight.w700)),
                    Text(time,
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: urgent ? FontWeight.w700 : null,
                            color: urgent ? c.urgencyText : c.textMuted)),
                  ],
                ),
              ),
              ExcludeSemantics(
                child: CircleAvatar(
                  radius: 18,
                  backgroundColor: c.primaryTint,
                  child: Text(initials.toUpperCase(),
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: c.primary)),
                ),
              ),
              const SizedBox(width: AppSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(o.buyerName, style: t.labelMedium),
                    Text('${o.quantity}× ${o.listing.name} · ${o.isFree ? 'Gratis' : rupiah(o.total)}',
                        style: t.bodySmall),
                    if (o.note.isNotEmpty)
                      Text('Catatan: ${o.note}', maxLines: 1, overflow: TextOverflow.ellipsis, style: t.bodySmall),
                    if (o.status != OrderStatus.paid) ...[
                      const SizedBox(height: AppSpace.xs),
                      StatusBadge(o.status),
                    ],
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: c.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}

/// Detail pesanan + pembatalan oleh mitra (alasan wajib, dikirim ke pembeli).
class _OrderSheet extends StatefulWidget {
  const _OrderSheet(this.order);

  final Reservation order;

  @override
  State<_OrderSheet> createState() => _OrderSheetState();
}

class _OrderSheetState extends State<_OrderSheet> {
  final _reason = TextEditingController();
  bool _cancelling = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await OrderApi.partnerCancel(widget.order.id, _reason.text.trim());
      if (mounted) Navigator.pop(context, 'cancelled');
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final o = widget.order;
    final canCancel = o.isActive && DateTime.now().isBefore(o.deadline);
    final cancelText = cancellationText(o);
    return Padding(
      padding: EdgeInsets.fromLTRB(
          AppSpace.lg, 0, AppSpace.lg, AppSpace.lg + MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(child: Text(o.buyerName, style: t.titleLarge)),
                  StatusBadge(o.status),
                ],
              ),
              const SizedBox(height: AppSpace.md),
              Leader('No. pesanan', o.number),
              Leader(o.listing.name, '${o.quantity} porsi'),
              Leader('Toko', o.listing.store),
              Leader('Total (simulasi)', o.isFree ? 'Gratis' : rupiah(o.total)),
              Leader('Jendela ambil', pickupWindow(o.pickupStart, o.deadline)),
              Leader('Tanggal', dayLabel(o.deadline)),
              if (o.pickedUpAt != null) Leader('Diambil', clock(o.pickedUpAt!)),
              if (o.note.isNotEmpty) ...[
                const SizedBox(height: AppSpace.sm),
                Text('Catatan pembeli', style: t.labelMedium),
                Text(o.note, style: t.bodyMedium),
              ],
              if (cancelText != null) ...[
                const SizedBox(height: AppSpace.sm),
                Text(cancelText, style: TextStyle(color: AppColors.of(context).error)),
              ],
              const SizedBox(height: AppSpace.lg),
              if (_error != null) ErrorBand(_error!),
              if (_cancelling) ...[
                Text('Alasan pembatalan (wajib)', style: t.labelMedium),
                const SizedBox(height: 6),
                TextField(
                  controller: _reason,
                  autofocus: true,
                  enabled: !_busy,
                  maxLines: 3,
                  maxLength: 500,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(helperText: 'Alasan ditampilkan ke pembeli.'),
                ),
                const SizedBox(height: AppSpace.sm),
                AppButton.destructive('Kirim pembatalan',
                    expand: true, loading: _busy, onPressed: _reason.text.trim().isEmpty ? null : _submit),
                const SizedBox(height: AppSpace.sm),
                AppButton.secondary('Kembali',
                    expand: true, onPressed: _busy ? null : () => setState(() => _cancelling = false)),
              ] else ...[
                if (o.status == OrderStatus.paid && canCancel) ...[
                  AppButton('Verifikasi kode',
                      icon: Icons.qr_code_scanner, expand: true, onPressed: () => Navigator.pop(context, 'verify')),
                  const SizedBox(height: AppSpace.sm),
                ],
                if (canCancel)
                  AppButton.secondary('Batalkan pesanan',
                      expand: true, onPressed: () => setState(() => _cancelling = true)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
