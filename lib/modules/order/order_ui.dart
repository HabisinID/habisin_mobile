/// Bagian UI kecil yang dipakai bersama oleh Modul 7 dan 8.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../core/routes.dart';
import '../../core/services/api_service.dart';
import '../../core/theme.dart';
import '../../core/widgets/components.dart';
import '../catalog/models/listing.dart';
import 'models/reservation.dart';

/// Waktu selalu ditulis dalam WIB, sama seperti web dan struk toko.
DateTime wib(DateTime t) => t.toUtc().add(const Duration(hours: 7));

const _days = ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'];
const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];
String _two(int n) => n.toString().padLeft(2, '0');

/// "19.30"
String clock(DateTime t) => '${_two(wib(t).hour)}.${_two(wib(t).minute)}';

/// "Rabu, 30 Sep"
String dayLabel(DateTime t) => '${_days[wib(t).weekday - 1]}, ${wib(t).day} ${_months[wib(t).month - 1]}';

/// "Hari ini" atau "Rabu, 30 Sep"
String relativeDay(DateTime t) => dayLabel(t) == dayLabel(DateTime.now()) ? 'Hari ini' : dayLabel(t);

/// "19.30 – 20.30". Jendela yang dimulai di hari lain hanya menampilkan batasnya.
String pickupWindow(DateTime start, DateTime end) =>
    dayLabel(start) == dayLabel(end) ? '${clock(start)} – ${clock(end)}' : 's.d. ${clock(end)}';

/// Lokasi pembeli, atau null bila GPS mati / izin ditolak / platform tidak mendukung.
/// Akurasi rendah cukup untuk jarak ke toko dan lebih cepat serta hemat baterai.
Future<LatLng?> buyerLocation() async {
  try {
    if (!await Geolocator.isLocationServiceEnabled()) return null;
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
    if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) return null;
    final p = await Geolocator.getLastKnownPosition() ??
        await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(accuracy: LocationAccuracy.low, timeLimit: Duration(seconds: 10)),
        );
    return LatLng(p.latitude, p.longitude);
  } catch (_) {
    return null; // timeout atau plugin tidak tersedia: jarak tidak ditampilkan
  }
}

/// Jarak toko dari [from]: "450 m" bila dekat, "1,2 km" bila lebih jauh.
String distanceLabel(Listing listing, LatLng from) {
  final m = const Distance()(from, LatLng(listing.latitude, listing.longitude));
  return m < 1000 ? '${(m / 10).round() * 10} m' : '${(m / 1000).toStringAsFixed(1).replaceAll('.', ',')} km';
}

void showMessage(BuildContext context, String message) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(message)));

/// Memuat data saat tab terlihat / app dibuka lagi, lalu berkala selama terlihat.
/// Tab tersembunyi di IndexedStack dan halaman yang tertutup route lain tidak melakukan polling.
mixin AutoRefresh<T extends StatefulWidget> on State<T> {
  Timer? _poll;
  late final AppLifecycleListener _lifecycle;
  bool _foreground = true;
  bool _shown = false;

  Duration get refreshEvery => const Duration(seconds: 15);
  Future<void> refresh();

  /// Spinner hanya saat terlihat; animasi di tab tersembunyi IndexedStack tetap berjalan.
  Widget get loadingView => _shown ? const StateView.loading() : const SizedBox.shrink();

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onStateChange: (s) {
      final foreground = s == AppLifecycleState.resumed;
      if (foreground == _foreground) return;
      _foreground = foreground;
      _schedule();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final shown = Visibility.of(context) && (ModalRoute.isCurrentOf(context) ?? true);
    if (shown == _shown) return;
    _shown = shown;
    _schedule();
  }

  void _schedule() {
    _poll?.cancel();
    _poll = null;
    if (!_shown || !_foreground) return;
    refresh();
    _poll = Timer.periodic(refreshEvery, (_) => refresh());
  }

  @override
  void dispose() {
    _poll?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }
}

/// Gagal memuat: ajakan masuk bila server menolak sesi, selain itu coba lagi.
class LoadError extends StatelessWidget {
  const LoadError(this.error, {super.key, required this.onRetry});

  final ApiException error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    if (!error.needsLogin) return StateView.error(message: error.message, onAction: onRetry);
    // Pesan bawaan DRF untuk "belum login" berbahasa Inggris; pesan lain (mis. mitra belum disetujui) dipakai apa adanya.
    final anonymous = error.message.startsWith('Authentication credentials');
    return StateView(
      icon: Icons.lock_outline,
      title: anonymous ? 'Masuk dulu, ya' : 'Akses ditolak',
      message: anonymous ? 'Halaman ini butuh akun HABISIN.' : error.message,
      action: 'Masuk',
      onAction: () async {
        await Navigator.pushNamed(context, AppRoutes.login);
        onRetry();
      },
    );
  }
}

/// Pita pesan error inline.
class ErrorBand extends StatelessWidget {
  const ErrorBand(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: AppSpace.md),
        padding: const EdgeInsets.all(AppSpace.md),
        decoration: BoxDecoration(color: c.errorTint, borderRadius: BorderRadius.circular(AppRadius.sm)),
        child: Text(message, style: TextStyle(color: c.error, fontWeight: FontWeight.w600)),
      ),
    );
  }
}

/// Label kecil mono huruf kapital, mis. "KODE AMBIL".
class Overline extends StatelessWidget {
  const Overline(this.text, {super.key, this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Text(
        text.toUpperCase(),
        style: AppText.mono.copyWith(fontSize: 12, letterSpacing: 0.5, color: color ?? AppColors.of(context).textMuted),
      );
}

/// Baris struk dengan titik-titik: "Harga normal . . . . Rp40.000".
class Leader extends StatelessWidget {
  const Leader(this.label, this.value, {super.key, this.strong = false, this.color, this.valueColor});

  final String label;
  final String value;
  final bool strong;
  final Color? color;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final fg = color ?? AppColors.of(context).text;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: LayoutBuilder(
        builder: (context, box) => Row(
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: box.maxWidth * 0.5),
              child: Text(label,
                  style: TextStyle(fontSize: strong ? 16 : 14, fontWeight: strong ? FontWeight.w700 : null, color: fg)),
            ),
            const SizedBox(width: AppSpace.sm),
            Expanded(child: CustomPaint(size: const Size.fromHeight(2), painter: _Dots(fg.withValues(alpha: 0.35)))),
            const SizedBox(width: AppSpace.sm),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: box.maxWidth * 0.4),
              child: Text(value,
                  textAlign: TextAlign.end,
                  style: AppText.mono
                      .copyWith(fontSize: strong ? 16 : 14, fontWeight: FontWeight.w700, color: valueColor ?? fg)),
            ),
          ],
        ),
      ),
    );
  }
}

class _Dots extends CustomPainter {
  const _Dots(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    for (var x = 1.0; x < size.width; x += 6) {
      canvas.drawCircle(Offset(x, size.height / 2 + 4), 1, paint);
    }
  }

  @override
  bool shouldRepaint(_Dots old) => old.color != color;
}

/// Badge status: kuning = aktif, selebihnya latar redup dengan warna teks status.
class StatusBadge extends StatelessWidget {
  const StatusBadge(this.status, {super.key, this.label});

  final OrderStatus status;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final (bg, fg) = switch (status) {
      OrderStatus.paid => (c.sticker, c.onSticker),
      OrderStatus.pending => (c.urgencyTint, c.urgencyText),
      OrderStatus.pickedUp => (c.surface2, c.success),
      OrderStatus.cancelled => (c.errorTint, c.error),
      OrderStatus.expired => (c.surface2, c.textMuted),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xs),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(AppRadius.sm)),
      child: Text(label ?? status.label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: fg)),
    );
  }
}

/// Alasan pembatalan dari mitra/admin, ditampilkan ke pembeli.
String? cancellationText(Reservation o) {
  if (o.status != OrderStatus.cancelled || o.cancellationNote.isEmpty) return null;
  final by = switch (o.cancelledBy) { 'partner' => 'mitra', 'admin' => 'admin', _ => 'pembeli' };
  return 'Dibatalkan $by: ${o.cancellationNote}';
}

/// Bar aksi lengket di bawah layar.
class StickyBar extends StatelessWidget {
  const StickyBar({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(color: AppColors.of(context).surface, boxShadow: AppShadow.e1),
        padding: const EdgeInsets.all(AppSpace.lg),
        child: SafeArea(top: false, child: Column(mainAxisSize: MainAxisSize.min, children: children)),
      );
}
