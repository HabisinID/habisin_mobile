import 'dart:async';

import '../../core/services/api_service.dart';
import '../../core/state.dart';
import 'models/verification.dart';
import 'verification_api.dart';

/// Kasir (Modul 8). [data] = 5 verifikasi terakhir; hasil cek kode ada di [result].
class CashierStore extends LoadNotifier<({List<VerificationEntry> entries, int waiting})> {
  static const undoWindow = Duration(seconds: 60);

  VerifyResult? result;

  /// Pesanan terakhir yang diserahkan; Urungkan tetap tersedia walau kasir sudah mengecek kode lain.
  VerifyResult? handed;

  /// Pesan error dari aksi cek/serah/urungkan (bukan dari memuat daftar).
  String? actionError;
  bool busy = false;

  DateTime? _undoUntil;
  Timer? _undoTimer;

  /// Jumlah menunggu dari jawaban yang paling akhir tiba, entah daftar terakhir atau aksi kasir.
  int? waiting;

  /// Naik saat [clear]/[dispose]: jawaban aksi yang dimulai sebelumnya diabaikan.
  int _action = 0;

  int get undoLeft {
    final until = _undoUntil;
    if (until == null) return 0;
    return (until.difference(DateTime.now()).inMilliseconds / 1000).ceil().clamp(0, undoWindow.inSeconds);
  }

  @override
  Future<({List<VerificationEntry> entries, int waiting})> fetch() => VerificationApi.recent();

  @override
  void commit(({List<VerificationEntry> entries, int waiting}) result) {
    data = result;
    waiting = result.waiting;
  }

  Future<void> check(String code) => _run(() => VerificationApi.check(code));
  Future<void> pickup() => _run(() => VerificationApi.pickup(result!.order!.id));
  Future<void> undo() => _run(() => VerificationApi.undo(handed!.order!.id), undo: true);

  Future<void> _run(Future<VerifyResult> Function() request, {bool undo = false}) async {
    if (busy) return;
    final action = _action;
    busy = true;
    actionError = null;
    notifyListeners();
    try {
      final r = await request();
      if (action != _action) return;
      result = r;
      waiting = r.waiting;
      if (r.outcome == Outcome.handedOver || undo) _stopUndo();
      if (r.outcome == Outcome.handedOver) {
        handed = r;
        _startUndo();
      }
    } on ApiException catch (e) {
      if (action != _action) return;
      actionError = e.message;
    } finally {
      if (action == _action) {
        busy = false;
        notifyListeners();
      }
    }
    // Tidak ditunggu: halaman langsung menyesuaikan kotak kode, jadi ketikan selama memuat tidak terhapus.
    if (action == _action) load(); // Verifikasi terakhir & jumlah menunggu ikut berubah
  }

  /// Mengetik kode baru mengosongkan hasil lama, kecuali Urungkan yang masih berjalan.
  void typing() {
    if (result == null && actionError == null) return;
    actionError = null;
    if (result?.outcome != Outcome.handedOver) result = null;
    notifyListeners();
  }

  void reset() {
    result = null;
    actionError = null;
    notifyListeners();
  }

  void _startUndo() {
    // Dihitung dari jam perangkat sejak jawaban tiba, jadi tidak terpengaruh selisih jam server.
    _undoUntil = DateTime.now().add(undoWindow);
    _undoTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (undoLeft == 0) timer.cancel();
      notifyListeners();
    });
  }

  void _stopUndo() {
    _undoTimer?.cancel();
    _undoTimer = null;
    _undoUntil = null;
    handed = null;
  }

  @override
  void clear() {
    _action++;
    waiting = null;
    _stopUndo();
    result = null;
    actionError = null;
    busy = false;
    super.clear();
  }

  @override
  void dispose() {
    _action++;
    _stopUndo();
    super.dispose();
  }
}
