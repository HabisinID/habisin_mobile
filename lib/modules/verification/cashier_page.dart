import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/services/api_service.dart';
import '../../core/theme.dart';
import '../../core/widgets/components.dart';
import '../order/order_ui.dart';
import 'models/verification.dart';
import 'scan_page.dart';
import 'verification_api.dart';

/// Verifikasi kode kasir (Modul 8, desain 8a–8h).
class CashierPage extends StatefulWidget {
  const CashierPage({super.key});

  @override
  State<CashierPage> createState() => _CashierPageState();
}

class _CashierPageState extends State<CashierPage> with AutoRefresh {
  static const _undoSeconds = 60;

  final _code = TextEditingController();
  final _focus = FocusNode();
  Timer? _undoTimer;
  DateTime? _undoUntil;

  VerifyResult? _result;
  /// Pesanan terakhir yang diserahkan; Urungkan tetap tersedia walau kasir sudah mengecek kode lain.
  VerifyResult? _handed;
  List<VerificationEntry>? _recent;
  int? _waiting;
  ApiException? _loadError;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
  }

  void _onFocus() => setState(() {});

  @override
  void dispose() {
    _undoTimer?.cancel();
    _focus.removeListener(_onFocus);
    _focus.dispose();
    _code.dispose();
    super.dispose();
  }

  @override
  Future<void> refresh() async {
    try {
      final data = await VerificationApi.recent();
      if (!mounted) return;
      setState(() {
        _recent = data.entries;
        _waiting = data.waiting;
        _loadError = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _loadError = e);
    }
  }

  int get _undoLeft {
    final until = _undoUntil;
    if (until == null) return 0;
    return (until.difference(DateTime.now()).inMilliseconds / 1000).ceil().clamp(0, _undoSeconds);
  }

  void _startUndo() {
    _undoTimer?.cancel();
    // Dihitung dari jam perangkat sejak jawaban tiba, jadi tidak terpengaruh selisih jam server.
    _undoUntil = DateTime.now().add(const Duration(seconds: _undoSeconds));
    _undoTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_undoLeft == 0) timer.cancel();
      setState(() {});
    });
  }

  Future<void> _run(Future<VerifyResult> Function() request, {bool undo = false}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await request();
      if (!mounted) return;
      setState(() {
        _result = result;
        _waiting = result.waiting;
        if (result.outcome == Outcome.handedOver) {
          _code.clear(); // kotak siap untuk kode berikutnya
          _handed = result;
          _startUndo();
        } else {
          if (undo) {
            _undoTimer?.cancel();
            _handed = _undoUntil = null;
          }
          _code.text = result.code;
        }
      });
      HapticFeedback.mediumImpact();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted) await refresh();
  }

  void _check(String code) {
    _focus.unfocus();
    _run(() => VerificationApi.check(code));
  }

  void _onChanged(String value) {
    // Kode baru mengosongkan hasil lama, kecuali Urungkan yang masih berjalan.
    setState(() {
      _error = null;
      if (_result?.outcome != Outcome.handedOver) _result = null;
    });
    if (value.length == 5) _check(value);
  }

  void _undo() => _run(() => VerificationApi.undo(_handed!.order!.id), undo: true);

  void _clear() {
    setState(() {
      _code.clear();
      _result = null;
      _error = null;
    });
    _focus.requestFocus();
  }

  Future<void> _scan() async {
    _focus.unfocus();
    final code = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => const ScanPage()));
    if (code == null || !mounted) return;
    _code.text = code;
    _check(code);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Verifikasi kode', style: t.titleLarge),
        Text('${clock(DateTime.now())} WIB${_waiting == null ? '' : ' · $_waiting belum diambil'}', style: t.bodySmall),
      ],
    );
    final loadError = _loadError;
    final recent = _recent;
    final handed = _handed;
    return RefreshIndicator(
      onRefresh: refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(AppSpace.lg, AppSpace.sm, AppSpace.lg, AppSpace.xxxl),
        children: [
          header,
          const SizedBox(height: AppSpace.md),
          if (loadError != null && recent != null) ErrorBand(loadError.message),
          _CodePanel(
            controller: _code,
            focusNode: _focus,
            enabled: !_busy,
            outcome: _result?.outcome,
            onChanged: _onChanged,
          ),
          const SizedBox(height: AppSpace.md),
          AppButton.secondary('Pindai QR (kamera)',
              icon: Icons.qr_code_scanner, expand: true, onPressed: _busy ? null : _scan),
          const SizedBox(height: AppSpace.lg),
          if (_busy) const LinearProgressIndicator(minHeight: 3),
          if (_error != null) ...[
            ErrorBand(_error!),
            if (_code.text.length == 5 && _result == null)
              AppButton.secondary('Cek lagi', expand: true, onPressed: _busy ? null : () => _check(_code.text)),
          ],
          if (_result != null)
            _ResultPanel(
              _result!,
              busy: _busy,
              undoLeft: _undoLeft,
              onPickup: () => _run(() => VerificationApi.pickup(_result!.order!.id)),
              onUndo: _undo,
              onClear: _clear,
            )
          else if (!_busy && _error == null)
            Text('Menunggu kode. Minta pembeli membuka tiketnya di HABISIN.',
                style: t.bodyMedium?.copyWith(color: AppColors.of(context).textMuted)),
          if (handed != null && _undoLeft > 0 && _result?.outcome != Outcome.handedOver)
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.md),
              child: Row(
                children: [
                  Expanded(
                    child: Text('${TicketStrip.formatCode(handed.code)} diserahkan ke ${handed.order?.buyer ?? 'pembeli'}',
                        style: t.bodySmall),
                  ),
                  AppButton.secondary('Urungkan · $_undoLeft dtk', icon: Icons.undo, onPressed: _busy ? null : _undo),
                ],
              ),
            ),
          const SizedBox(height: AppSpace.xl),
          const Overline('Verifikasi terakhir'),
          const SizedBox(height: AppSpace.sm),
          // Riwayat gagal dimuat tidak boleh menutup kotak kode: kasir tetap bisa melayani.
          if (recent == null)
            loadError == null ? loadingView : LoadError(loadError, onRetry: refresh)
          else if (recent.isEmpty)
            Text('Belum ada verifikasi.', style: t.bodySmall),
          for (final e in recent ?? const <VerificationEntry>[]) _RecentRow(e),
        ],
      ),
    );
  }
}

/// Panel gelap berisi 5 kotak kode. Satu TextField transparan menampung semua karakter.
class _CodePanel extends StatelessWidget {
  const _CodePanel({
    required this.controller,
    required this.focusNode,
    required this.enabled,
    required this.outcome,
    required this.onChanged,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool enabled;
  final Outcome? outcome;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final text = controller.text;
    final rejected = outcome != null && outcome != Outcome.match && outcome != Outcome.handedOver;

    Widget box(int i) {
      final active = focusNode.hasFocus && i == text.length.clamp(0, 4);
      return Expanded(
        child: Container(
          height: 56,
          margin: const EdgeInsets.symmetric(horizontal: 3),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            // Kotak putih di kedua tema, seperti desain.
            color: AppColors.light.surface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              width: 3,
              color: rejected && text.length == 5
                  ? AppColors.light.error
                  : active
                      ? c.sticker
                      : AppColors.light.divider,
            ),
          ),
          child: Text(i < text.length ? text[i] : '',
              style: AppText.code.copyWith(fontSize: 28, letterSpacing: 0, color: AppColors.light.text)),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(AppSpace.lg),
      decoration: BoxDecoration(color: c.inverseSurface, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Kode ambil dari pembeli',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: c.onInverse)),
          Text('5 karakter, otomatis dicek setelah karakter ke-5.',
              style: TextStyle(fontSize: 12, color: c.onInverse.withValues(alpha: 0.8))),
          const SizedBox(height: AppSpace.md),
          Stack(
            children: [
              ExcludeSemantics(
                child: Row(
                  children: [
                    box(0),
                    box(1),
                    box(2),
                    Text('·', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: c.onInverse)),
                    box(3),
                    box(4),
                  ],
                ),
              ),
              Positioned.fill(
                child: Semantics(
                  label: 'Kode ambil, 5 karakter',
                  child: TextField(
                    key: const Key('code-input'),
                    controller: controller,
                    focusNode: focusNode,
                    enabled: enabled,
                    onChanged: onChanged,
                    showCursor: false,
                    enableInteractiveSelection: false,
                    autocorrect: false,
                    enableSuggestions: false,
                    textCapitalization: TextCapitalization.characters,
                    keyboardType: TextInputType.visiblePassword, // keyboard tanpa prediksi kata
                    inputFormatters: const [CodeFormatter()],
                    style: const TextStyle(color: Colors.transparent),
                    decoration: const InputDecoration(
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Kapital, hanya karakter alfabet kode, maksimal 5. Mengetik di kotak penuh memulai kode baru.
class CodeFormatter extends TextInputFormatter {
  const CodeFormatter();

  static String _clean(String s) => s.toUpperCase().split('').where(codeAlphabet.contains).join();

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final old = oldValue.text;
    var text = _clean(newValue.text);
    if (old.length == 5 && text.length > 5 && text.startsWith(old)) text = text.substring(5);
    if (text.length > 5) text = text.substring(0, 5);
    return TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
  }
}

class _ResultPanel extends StatelessWidget {
  const _ResultPanel(
    this.result, {
    required this.busy,
    required this.undoLeft,
    required this.onPickup,
    required this.onUndo,
    required this.onClear,
  });

  final VerifyResult result;
  final bool busy;
  final int undoLeft;
  final VoidCallback onPickup, onUndo, onClear;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final o = result.order;
    // Merah: tidak sah di toko ini. Cokelat: sah, tetapi tidak bisa dilayani.
    final (title, icon, color) = switch (result.outcome) {
      Outcome.match => ('Kode cocok', Icons.check_circle_outline, c.success),
      Outcome.handedOver => (
          'Diserahkan pukul ${clock(o?.pickedUpAt ?? DateTime.now())}',
          Icons.check_circle_outline,
          c.success
        ),
      Outcome.notFound => ('Tidak ditemukan', Icons.cancel_outlined, c.error),
      Outcome.otherStore => ('Milik toko lain', Icons.storefront_outlined, c.error),
      Outcome.used => (
          o?.pickedUpAt == null ? 'Sudah dipakai' : 'Sudah dipakai pukul ${clock(o!.pickedUpAt!)}',
          Icons.warning_amber,
          c.warning
        ),
      Outcome.cancelled => ('Pesanan sudah dibatalkan', Icons.block, c.warning),
      Outcome.expired => ('Kode kedaluwarsa', Icons.timer_off_outlined, c.warning),
      Outcome.unpaid => ('Belum dibayar', Icons.schedule, c.warning),
    };
    final handed = result.outcome == Outcome.handedOver;

    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        padding: const EdgeInsets.all(AppSpace.lg),
        decoration: BoxDecoration(
          color: handed ? c.primaryTint : c.surface,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: handed ? null : Border.all(color: color, width: 2),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: color),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: Text(title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: color)),
                ),
                Text(TicketStrip.formatCode(result.code),
                    style: AppText.mono.copyWith(fontSize: 13, fontWeight: FontWeight.w700, color: color)),
              ],
            ),
            const SizedBox(height: AppSpace.sm),
            if (handed && o != null) Text('${o.listingName} × ${o.quantity} untuk ${o.buyer}.'),
            Text(result.message, style: TextStyle(color: c.text)),
            if (o != null && !handed) ...[
              const SizedBox(height: AppSpace.md),
              Leader(o.listingName, '${o.quantity} porsi'),
              Leader('Pembeli', o.buyer),
              Leader('Jendela ambil', pickupWindow(o.pickupStart, o.deadline)),
              if (result.outcome == Outcome.match)
                Leader('Dibayar (simulasi)', o.total == 0 ? 'Gratis' : rupiah(o.total)),
              if (result.outcome == Outcome.cancelled) ...[
                Leader('Dibatalkan oleh', switch (o.cancelledBy) { 'partner' => 'mitra', 'admin' => 'admin', _ => 'pembeli' }),
                if (o.cancelledAt != null) Leader('Pukul', clock(o.cancelledAt!)),
                Leader('Stok listing sekarang', '${o.listingStock} porsi'),
              ],
              Leader('No. pesanan', o.number),
              if (o.note.isNotEmpty) ...[
                const SizedBox(height: AppSpace.xs),
                Text('Catatan: ${o.note}', style: TextStyle(fontWeight: FontWeight.w600, color: c.text)),
              ],
            ],
            const SizedBox(height: AppSpace.md),
            if (result.outcome == Outcome.match)
              Row(
                children: [
                  AppButton.secondary('Kode lain', onPressed: busy ? null : onClear),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(
                    child: AppButton('Tandai diambil', expand: true, loading: busy, onPressed: onPickup),
                  ),
                ],
              )
            else if (handed)
              AppButton.secondary(undoLeft > 0 ? 'Urungkan · $undoLeft dtk' : 'Batas urungkan lewat',
                  icon: Icons.undo, onPressed: undoLeft > 0 && !busy ? onUndo : null)
            else
              AppButton.secondary('Kosongkan kotak', expand: true, onPressed: busy ? null : onClear),
          ],
        ),
      ),
    );
  }
}

class _RecentRow extends StatelessWidget {
  const _RecentRow(this.e);

  final VerificationEntry e;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.divider))),
      child: Row(
        children: [
          SizedBox(
            width: 56,
            child: Text(clock(e.createdAt), style: AppText.mono.copyWith(fontSize: 13, fontWeight: FontWeight.w700)),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(e.buyer ?? TicketStrip.formatCode(e.code),
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                Text(e.listingName == null ? e.outcomeLabel : '${e.listingName} × ${e.quantity}', style: t.bodySmall),
              ],
            ),
          ),
          Text(e.accepted ? 'Diambil' : 'Ditolak',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: e.accepted ? c.success : c.error)),
        ],
      ),
    );
  }
}
