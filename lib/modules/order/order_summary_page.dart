import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/services/api_service.dart';
import '../../core/theme.dart';
import '../../core/widgets/components.dart';
import '../auth/auth_store.dart';
import '../catalog/models/listing.dart';
import '../verification/ticket_page.dart';
import 'models/reservation.dart';
import 'order_api.dart';
import 'order_store.dart';
import 'order_ui.dart';
import 'payment_page.dart';

/// Ringkasan pesanan (Modul 7, desain 3a): pilih porsi, tulis catatan, lalu bayar/klaim.
/// Dipakai untuk pesanan baru maupun mengubah pesanan yang belum dibayar.
class OrderSummaryPage extends StatefulWidget {
  const OrderSummaryPage.create(Listing this.listing, {super.key}) : order = null;
  const OrderSummaryPage.edit(Reservation this.order, {super.key}) : listing = null;

  final Listing? listing;
  final Reservation? order;

  @override
  State<OrderSummaryPage> createState() => _OrderSummaryPageState();
}

class _OrderSummaryPageState extends State<OrderSummaryPage> {
  /// null = belum dibuat di server; stok baru ditahan saat tombol bayar ditekan.
  late Reservation? _order = widget.order;
  late Listing _listing = widget.listing ?? widget.order!.listing;
  late int _quantity = widget.order?.quantity ?? 1;
  late final _note = TextEditingController(text: widget.order?.note);

  int? _max; // null = masih memuat
  int _freeLeft = 0;
  String _blocked = '';
  ApiException? _loadError;
  String? _error;
  String? _notice;
  bool _busy = false;
  String? _distance; // null = lokasi pembeli belum/tidak diketahui

  bool get _free => _listing.price == 0;

  /// Server menolak catatan di atas 140 karakter; tombol dikunci dan error tampil di kolomnya.
  // Sama dengan hitungan AppInput, supaya tombol dan pesan error di kolom tidak pernah berbeda pendapat.
  bool get _noteValid => _note.text.characters.length <= Reservation.noteMaxLength;
  bool get _dirty => _order == null || _quantity != _order!.quantity || _note.text.trim() != _order!.note;

  @override
  void initState() {
    super.initState();
    _load();
    buyerLocation().then((here) {
      if (here != null && mounted) setState(() => _distance = distanceLabel(_listing, here));
    });
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final user = context.read<AuthStore>().user;
    if (user != null && !user.isBuyer) return;
    setState(() => _loadError = null);
    try {
      final policy = await OrderApi.policy(_listing.id);
      final fresh = _order == null ? null : await OrderApi.get(_order!.id);
      if (!mounted) return;
      setState(() {
        if (fresh == null) {
          _freeLeft = policy.remainingFree;
          _max = policy.maxQuantity;
          _blocked = policy.maxQuantity > 0
              ? ''
              : policy.reason.isNotEmpty
              ? policy.reason
              : 'Stok makanan ini sudah habis.';
        } else {
          // Porsi yang sudah dipegang pesanan ini tetap boleh dipakai.
          _freeLeft = policy.remainingFree + fresh.quantity;
          // Yang tidak diubah di sini ikut server; yang diubah dipertahankan tetapi tetap dalam batas baru.
          final old = _order!;
          final keepQuantity = _quantity != old.quantity;
          final keepNote = _note.text.trim() != old.note;
          _adopt(fresh);
          if (!keepQuantity) _quantity = fresh.quantity;
          if (!keepNote) _note.text = fresh.note;
          if (_quantity > _max!) _quantity = _max!;
        }
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _loadError = e);
    }
  }

  void _adopt(Reservation order) {
    _order = order;
    _listing = order.listing;
    var max = order.listing.stock + order.quantity;
    if (max > Reservation.maxQuantity) max = Reservation.maxQuantity;
    if (_free && max > _freeLeft) max = _freeLeft;
    _max = max < order.quantity ? order.quantity : max;
    if (order.status != OrderStatus.pending) {
      _blocked = 'Pesanan ini berstatus ${order.status.label.toLowerCase()} dan tidak dapat diubah lagi.';
    }
  }

  /// Buat pesanan, atau simpan perubahan bila sudah ada.
  Future<Reservation> _save() async {
    final order = _order;
    final note = _note.text.trim();
    if (order == null) return OrderApi.create(_listing.id, _quantity, note);
    if (!_dirty) return order;
    return OrderApi.update(order.id, quantity: _quantity, note: note);
  }

  Future<void> _run(Future<void> Function(Reservation order) then) async {
    setState(() {
      _busy = true;
      _error = _notice = null;
    });
    var saved = false;
    try {
      final order = await _save();
      saved = true;
      if (!mounted) return;
      context.read<OrderStore>().upsert(order);
      setState(() => _adopt(order));
      await then(order);
    } on ApiException catch (e) {
      if (mounted) await _handleFailure(e, saved: saved);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _handleFailure(ApiException e, {required bool saved}) async {
    var message = e.message;
    if (e.isOffline && !saved && _order == null) {
      // POST mungkin sudah sampai ke server; cegah pesanan ganda.
      message = 'Koneksi terputus. Cek tab Pesanan sebelum mencoba lagi, pesananmu mungkin sudah dibuat.';
    }
    if (e.status == 400 && !saved) {
      // Stok bisa berubah selagi halaman terbuka: sesuaikan jumlahnya dan beri tahu.
      final chosen = _quantity;
      await _load();
      if (!mounted) return;
      final max = _max ?? 0;
      if (_loadError == null && max > 0 && chosen > max) {
        setState(() {
          _quantity = max;
          _notice = 'Tersedia $max porsi. Jumlah pesanan sudah kami sesuaikan dari $chosen porsi.';
        });
        return;
      }
    }
    if (mounted) setState(() => _error = message);
  }

  void _pay() => _run((order) async {
    if (order.isFree) {
      final paid = await OrderApi.pay(order.id);
      if (!mounted) return;
      context.read<OrderStore>().upsert(paid);
      openTicket(context, paid);
      return;
    }
    await Navigator.push<void>(context, MaterialPageRoute(builder: (_) => PaymentPage(order)));
    if (mounted) await _load(); // pesanan bisa kedaluwarsa selagi di halaman bayar
  });

  void _saveOnly() => _run((_) async => showMessage(context, 'Perubahan pesanan disimpan.'));

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthStore>();
    if (auth.user != null && !auth.user!.isBuyer) {
      return Scaffold(
        appBar: AppBar(title: const Text('Ringkasan pesanan')),
        body: StateView(
          icon: Icons.lock_outline,
          title: 'Khusus akun pembeli',
          message: 'Pemesanan makanan surplus hanya tersedia untuk akun pembeli.',
          action: 'Kembali',
          onAction: () => Navigator.pop(context),
        ),
      );
    }
    final ready = _max != null && _loadError == null;
    return Scaffold(
      appBar: AppBar(title: const Text('Ringkasan pesanan')),
      body: _loadError != null
          ? LoadError(_loadError!, onRetry: _load)
          : ready
          ? _body(context)
          : const StateView.loading(),
      bottomNavigationBar: ready ? _cta(context) : null,
    );
  }

  Widget _cta(BuildContext context) {
    final c = AppColors.of(context);
    final enabled = _blocked.isEmpty && _noteValid;
    return StickyBar(
      children: [
        AppButton(
          _free ? 'Klaim gratis' : 'Bayar ${rupiah(_listing.price * _quantity)}',
          expand: true,
          loading: _busy,
          onPressed: enabled ? _pay : null,
        ),
        if (_order != null && enabled && _dirty) ...[
          const SizedBox(height: AppSpace.sm),
          AppButton.secondary('Simpan perubahan', expand: true, onPressed: _busy ? null : _saveOnly),
        ],
        const SizedBox(height: AppSpace.sm),
        Text(
          'Mode demo · tidak ada uang yang ditarik',
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: c.warning),
        ),
      ],
    );
  }

  Widget _body(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final l = _listing;
    final max = _max!;
    final locked = _busy || _blocked.isNotEmpty;
    final saved = (l.originalPrice - l.price) * _quantity;
    final end = l.pickupEnd;
    final muted = t.bodySmall;

    final form = <Widget>[
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.sm),
            child: Container(
              width: 72,
              height: 72,
              color: c.surface2,
              child: (l.image ?? '').isEmpty
                  ? Icon(Icons.fastfood_outlined, color: c.textMuted)
                  : Image.network(
                      l.image!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Icon(Icons.fastfood_outlined, color: c.textMuted),
                    ),
            ),
          ),
          const SizedBox(width: AppSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l.name, style: t.titleMedium),
                Text(_distance == null ? l.store : '${l.store} · $_distance dari lokasimu', style: muted),
                const SizedBox(height: AppSpace.xs),
                Wrap(
                  spacing: AppSpace.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(_free ? 'Gratis' : rupiah(l.price), style: AppText.mono),
                    if (!_free && l.discountPercent > 0) ...[
                      Text(
                        rupiah(l.originalPrice),
                        style: AppText.mono.copyWith(
                          fontSize: 12,
                          fontWeight: FontWeight.w400,
                          color: c.textMuted,
                          decoration: TextDecoration.lineThrough,
                        ),
                      ),
                      Text(
                        'Hemat ${l.discountPercent}%',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: c.primary),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
      const Divider(height: AppSpace.xxl),
      if (_error != null) ErrorBand(_error!),
      if (_blocked.isNotEmpty) ErrorBand(_blocked),
      if (_notice != null)
        Container(
          margin: const EdgeInsets.only(bottom: AppSpace.md),
          padding: const EdgeInsets.all(AppSpace.md),
          decoration: BoxDecoration(
            color: c.urgencyTint,
            border: Border(left: BorderSide(color: c.urgency, width: 4)),
          ),
          child: Text(_notice!, style: t.labelMedium),
        ),
      Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Jumlah porsi', style: t.titleMedium),
                Text(
                  _free
                      ? 'Maks. 2 porsi gratis per hari'
                      : _quantity >= max && max < Reservation.maxQuantity
                      ? '$max porsi tersedia · batas atas tercapai'
                      : 'Maks. ${Reservation.maxQuantity} per pesanan',
                  style: muted,
                ),
              ],
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: c.surface,
              border: Border.all(color: c.border),
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Kurangi porsi',
                  onPressed: locked || _quantity <= 1 ? null : () => setState(() => _quantity--),
                  icon: const Icon(Icons.remove),
                ),
                SizedBox(
                  width: 32,
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      '$_quantity',
                      key: const Key('quantity'),
                      textAlign: TextAlign.center,
                      style: AppText.mono.copyWith(fontSize: 20, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Tambah porsi',
                  onPressed: locked || _quantity >= max ? null : () => setState(() => _quantity++),
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: AppSpace.xl),
      AppInput(
        label: 'Catatan untuk toko (opsional)',
        controller: _note,
        enabled: !locked,
        maxLines: 3,
        maxLength: Reservation.noteMaxLength,
        onChanged: (_) => setState(() {}),
        hint: 'Misalnya: datang sekitar jam 7 malam',
        help: 'Dibaca kasir saat kamu datang.',
      ),
      const SizedBox(height: AppSpace.lg),
      if (end != null)
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.schedule, size: 20, color: c.primary),
            const SizedBox(width: AppSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Ambil sebelum ${clock(end)} · ${relativeDay(end)}', style: t.titleMedium),
                  Text('${l.store}, ${l.address}', style: muted),
                  if ((l.storeSummary?.landmark ?? '').isNotEmpty)
                    Text('Patokan: ${l.storeSummary!.landmark}', style: muted),
                  Text(
                    'Bisa dibatalkan sampai ${clock(end.subtract(const Duration(minutes: 30)))} '
                    '(30 menit sebelum batas ambil). Porsi dikembalikan ke toko.',
                    style: muted,
                  ),
                ],
              ),
            ),
          ],
        ),
    ];
    final receipt = <Widget>[
      const SizedBox(height: AppSpace.xl),
      Container(
        padding: const EdgeInsets.all(AppSpace.lg),
        color: c.surface2,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Overline('Rincian${_order == null ? '' : ' · ${_order!.number}'}'),
            const SizedBox(height: AppSpace.sm),
            Leader('${l.name} × $_quantity', rupiah(l.price * _quantity)),
            if (!_free && saved > 0) ...[
              Leader('Harga normal', rupiah(l.originalPrice * _quantity)),
              Leader('Hemat', '-${rupiah(saved)}', valueColor: c.primary),
            ],
            Divider(height: AppSpace.lg, color: c.text),
            Leader('Total', rupiah(l.price * _quantity), strong: true),
          ],
        ),
      ),
    ];
    // Tablet: rincian di kolom kanan, seperti struk di samping form (desain desktop 3a).
    return ResponsiveColumns(left: form, right: receipt);
  }
}
