import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/routes.dart';
import '../../core/theme.dart';
import '../../core/widgets/components.dart';
import '../auth/auth_store.dart';
import '../order/order_ui.dart';
import '../store/partner_store_notifier.dart';
import 'cashier_store.dart';
import 'models/verification.dart';
import 'scan_page.dart';

/// Verifikasi kode kasir (Modul 8, desain 8a–8h). Datanya di [CashierStore];
/// halaman ini hanya memegang kotak kode (controller & fokus).
class CashierPage extends StatefulWidget {
  const CashierPage({super.key});

  @override
  State<CashierPage> createState() => _CashierPageState();
}

class _CashierPageState extends State<CashierPage> with AutoRefresh {
  final _code = TextEditingController();
  final _focus = FocusNode();

  /// Karakter terakhir yang ditolak kotak kode; null = tidak ada peringatan.
  String? _rejected;

  /// Bertambah tiap kali kotak kode perlu digetarkan (karakter atau kode ditolak).
  int _shakes = 0;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
  }

  void _onFocus() => setState(() {});

  @override
  void dispose() {
    _focus.removeListener(_onFocus);
    _focus.dispose();
    _code.dispose();
    super.dispose();
  }

  @override
  Future<void> refresh() => context.read<CashierStore>().load();

  /// Jalankan aksi kasir, lalu sesuaikan kotak kode dengan hasilnya.
  Future<void> _run(Future<void> Function(CashierStore store) action) async {
    final store = context.read<CashierStore>();
    await action(store);
    final result = store.result;
    if (!mounted || store.actionError != null || result == null) return;
    // Diserahkan: kotak kosong untuk kode berikutnya. Selain itu kode tetap terlihat.
    _setCode(result.outcome == Outcome.handedOver ? '' : result.code);
    if (result.outcome != Outcome.match && result.outcome != Outcome.handedOver) setState(() => _shakes++);
    HapticFeedback.mediumImpact();
  }

  void _check(String code) {
    _focus.unfocus();
    _run((s) => s.check(code));
  }

  void _onChanged(String value) {
    context.read<CashierStore>().typing();
    if (value.length == 5) _check(value);
  }

  /// Isi kotak dari aplikasi (bukan ketikan). Peringatan karakter ditolak hanya hilang bila kodenya berganti:
  /// hasil cek untuk kode yang sama tidak boleh menghapusnya sebelum terbaca.
  void _setCode(String text) => setState(() {
        if (_code.text != text) _rejected = null;
        _code.text = text;
      });

  void _clear() {
    context.read<CashierStore>().reset();
    setState(() {
      _code.clear();
      _rejected = null;
    });
    _focus.requestFocus();
  }

  Future<void> _scan() async {
    _focus.unfocus();
    final code = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => const ScanPage()));
    if (code == null || !mounted) return;
    _setCode(code);
    _check(code);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final auth = context.watch<AuthStore>();
    final store = context.watch<CashierStore>();
    final partnerStores = context.watch<PartnerStoreNotifier>();
    final recent = store.data?.entries;
    final loadError = store.error;
    final result = store.result;
    final busy = store.busy;
    final waiting = store.waiting;
    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Verifikasi kode', style: t.titleLarge),
        Text('${clock(DateTime.now())} WIB${waiting == null ? '' : ' · $waiting belum diambil'}', style: t.bodySmall),
      ],
    );
    if (auth.user != null && !auth.user!.isPartner) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(AppSpace.lg, AppSpace.sm, AppSpace.lg, AppSpace.xxxl),
        children: [
          header,
          const SizedBox(height: AppSpace.lg),
          const StateView(
            icon: Icons.lock_outline,
            title: 'Akses ditolak',
            message: 'Verifikasi kode hanya tersedia untuk akun mitra.',
          ),
        ],
      );
    }
    if (recent == null && loadError != null && loadError.needsLogin) {
      return RefreshIndicator(
        onRefresh: refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(AppSpace.lg, AppSpace.sm, AppSpace.lg, AppSpace.xxxl),
          children: [
            header,
            const SizedBox(height: AppSpace.lg),
            LoadError(loadError, onRetry: refresh),
          ],
        ),
      );
    }
    final handed = store.handed;
    final input = <Widget>[
      header,
      const SizedBox(height: AppSpace.md),
      if (partnerStores.data != null && partnerStores.stores.isEmpty) ...[
        Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Belum ada toko terdaftar', style: t.titleSmall),
                const SizedBox(height: AppSpace.xs),
                Text(
                  'Daftarkan toko di Profil Toko agar pesanan pembeli dan kode ambil bisa masuk.',
                  style: t.bodySmall,
                ),
                const SizedBox(height: AppSpace.sm),
                AppButton.secondary(
                  'Daftarkan toko',
                  onPressed: () => Navigator.pushNamed(context, AppRoutes.store),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpace.md),
      ],
      if (loadError != null && recent != null) ErrorBand(loadError.message),
      Shake(
        trigger: _shakes == 0 ? null : _shakes,
        child: _CodePanel(
          controller: _code,
          focusNode: _focus,
          enabled: !busy,
          outcome: result?.outcome,
          onChanged: _onChanged,
          onRejected: (chars) => setState(() {
            _rejected = chars.isEmpty ? null : chars;
            if (chars.isNotEmpty) _shakes++;
          }),
        ),
      ),
      if (_rejected != null)
        Padding(
          padding: const EdgeInsets.only(top: AppSpace.sm),
          child: Semantics(
            liveRegion: true,
            child: Text(
              '"$_rejected" tidak dipakai di kode HABISIN. Kode hanya berisi huruf dan angka berikut: '
              '${codeAlphabet.split('').join(' ')}.',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.of(context).error),
            ),
          ),
        ),
      const SizedBox(height: AppSpace.md),
      AppButton.secondary(
        'Pindai QR (kamera)',
        icon: Icons.qr_code_scanner,
        expand: true,
        onPressed: busy ? null : _scan,
      ),
      const SizedBox(height: AppSpace.lg),
      if (busy) const LinearProgressIndicator(minHeight: 3),
      if (store.actionError != null) ...[
        ErrorBand(store.actionError!),
        if (_code.text.length == 5 && result == null)
          AppButton.secondary('Cek lagi', expand: true, onPressed: busy ? null : () => _check(_code.text)),
      ],
      // Hasil baru masuk dengan fade + geser sedikit dari bawah.
      AnimatedSwitcher(
        duration: motion(context),
        // Panel yang sedang memudar tidak boleh menerima ketukan (mis. "Tandai diambil" dua kali).
        layoutBuilder: (current, previous) => Stack(
          alignment: Alignment.center,
          children: [
            for (final child in previous) IgnorePointer(child: child),
            ?current,
          ],
        ),
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween(begin: const Offset(0, 0.05), end: Offset.zero).animate(animation),
            child: child,
          ),
        ),
        child: result != null
            ? _ResultPanel(
                result,
                key: ValueKey((result.outcome, result.code)),
                busy: busy,
                undoLeft: store.undoLeft,
                onPickup: () => _run((s) => s.pickup()),
                onUndo: () => _run((s) => s.undo()),
                onClear: _clear,
              )
            : !busy && store.actionError == null
            ? Text(
                'Menunggu kode. Minta pembeli membuka tiketnya di HABISIN.',
                key: const ValueKey('waiting'),
                style: t.bodyMedium?.copyWith(color: AppColors.of(context).textMuted),
              )
            : const SizedBox.shrink(),
      ),
      if (handed != null && store.undoLeft > 0 && result?.outcome != Outcome.handedOver)
        Padding(
          padding: const EdgeInsets.only(top: AppSpace.md),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${TicketStrip.formatCode(handed.code)} diserahkan ke ${handed.order?.buyer ?? 'pembeli'}',
                  style: t.bodySmall,
                ),
              ),
              AppButton.secondary(
                'Urungkan · ${store.undoLeft} dtk',
                icon: Icons.undo,
                onPressed: busy ? null : () => _run((s) => s.undo()),
              ),
            ],
          ),
        ),
    ];
    final history = <Widget>[
      const SizedBox(height: AppSpace.xl),
      const Overline('Verifikasi terakhir'),
      const SizedBox(height: AppSpace.sm),
      // Riwayat gagal dimuat tidak boleh menutup kotak kode: kasir tetap bisa melayani.
      if (recent == null)
        loadError == null ? loadingView : LoadError(loadError, onRetry: refresh)
      else if (recent.isEmpty)
        Text('Belum ada verifikasi.', style: t.bodySmall),
      for (final e in recent ?? const <VerificationEntry>[]) _RecentRow(e),
    ];
    return RefreshIndicator(
      onRefresh: refresh,
      // Tablet: kotak kode & hasil di kiri, Verifikasi terakhir di kanan.
      child: ResponsiveColumns(
        left: input,
        right: history,
        padding: const EdgeInsets.fromLTRB(AppSpace.lg, AppSpace.sm, AppSpace.lg, AppSpace.xxxl),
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
    required this.onRejected,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool enabled;
  final Outcome? outcome;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onRejected;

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
          child: Text(
            i < text.length ? text[i] : '',
            style: AppText.code.copyWith(fontSize: 28, letterSpacing: 0, color: AppColors.light.text),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(AppSpace.lg),
      decoration: BoxDecoration(color: c.inverseSurface, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Kode ambil dari pembeli',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: c.onInverse),
          ),
          Text(
            '5 karakter, otomatis dicek setelah karakter ke-5.',
            style: TextStyle(fontSize: 12, color: c.onInverse.withValues(alpha: 0.8)),
          ),
          const SizedBox(height: AppSpace.md),
          Stack(
            children: [
              ExcludeSemantics(
                child: Row(
                  children: [
                    box(0),
                    box(1),
                    box(2),
                    Text(
                      '·',
                      style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: c.onInverse),
                    ),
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
                    inputFormatters: [CodeFormatter(onRejected: onRejected)],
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
/// [onRejected] dipanggil dengan karakter yang dibuang (mis. "B"), agar kasir tahu kenapa ketikannya
/// tidak masuk; '' (peringatan hilang) hanya bila kodenya berubah tanpa ada yang ditolak.
class CodeFormatter extends TextInputFormatter {
  const CodeFormatter({this.onRejected});

  final ValueChanged<String>? onRejected;

  // Spasi, titik tengah, dan tanda hubung boleh disalin dari tiket ("H7K · 49"); dibuang tanpa peringatan.
  static final _separators = RegExp(r'[\s·\-.]');

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final old = oldValue.text;
    final typed = newValue.text.toUpperCase().replaceAll(_separators, '');
    var text = typed.split('').where(codeAlphabet.contains).join();
    // Per karakter yang terlihat (bukan unit UTF-16), supaya emoji yang ditolak tampil utuh.
    final rejected = typed.characters.where((ch) => !codeAlphabet.contains(ch)).toSet().join(' ');
    if (old.length == 5 && text.length > 5 && text.startsWith(old)) text = text.substring(5);
    if (text.length > 5) text = text.substring(0, 5);
    if (rejected.isNotEmpty || text != old) onRejected?.call(rejected);
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

class _ResultPanel extends StatelessWidget {
  const _ResultPanel(
    this.result, {
    super.key,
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
        c.success,
      ),
      Outcome.notFound => ('Tidak ditemukan', Icons.cancel_outlined, c.error),
      Outcome.otherStore => ('Milik toko lain', Icons.storefront_outlined, c.error),
      Outcome.used => (
        o?.pickedUpAt == null ? 'Sudah dipakai' : 'Sudah dipakai pukul ${clock(o!.pickedUpAt!)}',
        Icons.warning_amber,
        c.warning,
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
                  child: Text(
                    title,
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: color),
                  ),
                ),
                Text(
                  TicketStrip.formatCode(result.code),
                  style: AppText.mono.copyWith(fontSize: 13, fontWeight: FontWeight.w700, color: color),
                ),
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
                Leader('Dibatalkan oleh', switch (o.cancelledBy) {
                  'partner' => 'mitra',
                  'admin' => 'admin',
                  _ => 'pembeli',
                }),
                if (o.cancelledAt != null) Leader('Pukul', clock(o.cancelledAt!)),
                Leader('Stok listing sekarang', '${o.listingStock} porsi'),
              ],
              Leader('No. pesanan', o.number),
              if (o.note.isNotEmpty) ...[
                const SizedBox(height: AppSpace.xs),
                Text(
                  'Catatan: ${o.note}',
                  style: TextStyle(fontWeight: FontWeight.w600, color: c.text),
                ),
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
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppButton.secondary(
                    undoLeft > 0 ? 'Urungkan · $undoLeft dtk' : 'Batas urungkan lewat',
                    icon: Icons.undo,
                    onPressed: undoLeft > 0 && !busy ? onUndo : null,
                  ),
                  const SizedBox(height: AppSpace.sm),
                  // Bilah sisa waktu urungkan berkurang halus, bukan melompat tiap detik.
                  TweenAnimationBuilder<double>(
                    tween: Tween(end: undoLeft / CashierStore.undoWindow.inSeconds),
                    duration: motion(context, 1000),
                    builder: (_, value, _) => LinearProgressIndicator(value: value, minHeight: 3),
                  ),
                ],
              )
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
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.divider)),
      ),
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
                Text(
                  e.buyer ?? TicketStrip.formatCode(e.code),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                Text(e.listingName == null ? e.outcomeLabel : '${e.listingName} × ${e.quantity}', style: t.bodySmall),
              ],
            ),
          ),
          Text(
            e.accepted ? 'Diambil' : 'Ditolak',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: e.accepted ? c.success : c.error),
          ),
        ],
      ),
    );
  }
}
