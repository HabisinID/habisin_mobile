import 'dart:async';

import '../../core/services/api_service.dart';
import '../../core/state.dart';
import 'models/verification.dart';
import 'verification_api.dart';

/// Kasir (Modul 8). [data] = 5 verifikasi terakhir; hasil cek kode ada di [result].
class CashierStore extends LoadNotifier<({List<VerificationEntry> entries, int waiting})> {
  static const undoWindow = Duration(seconds: 60);

  VerifyResult? result;

  /// Pesan error dari aksi cek/serah/urungkan (bukan dari memuat daftar).
  String? actionError;
  bool busy = false;

  DateTime? _undoUntil;
  Timer? _undoTimer;

  int? get waiting => result?.waiting ?? data?.waiting;

  int get undoLeft {
    final until = _undoUntil;
    if (until == null) return 0;
    return (until.difference(DateTime.now()).inMilliseconds / 1000).ceil().clamp(0, undoWindow.inSeconds);
  }

  @override
  Future<({List<VerificationEntry> entries, int waiting})> fetch() async {
    try {
      return await VerificationApi.recent();
    } on ApiException catch (e) {
      if (e.needsLogin) data = null;
      rethrow;
    }
  }

  Future<void> check(String code) => _run(() => VerificationApi.check(code));
  Future<void> pickup() => _run(() => VerificationApi.pickup(result!.order!.id));
  Future<void> undo() => _run(() => VerificationApi.undo(result!.order!.id));

  Future<void> _run(Future<VerifyResult> Function() request) async {
    if (busy) return;
    busy = true;
    actionError = null;
    notifyListeners();
    try {
      result = await request();
      _stopUndo();
      if (result!.outcome == Outcome.handedOver) _startUndo();
    } on ApiException catch (e) {
      actionError = e.message;
    } finally {
      busy = false;
      notifyListeners();
    }
    await load(); // Verifikasi terakhir & jumlah menunggu ikut berubah
  }

  /// Mengetik kode baru mengosongkan hasil lama, kecuali Urungkan yang masih berjalan.
  void typing() {
    if (result == null && actionError == null) return;
    actionError = null;
    if (result?.outcome != Outcome.handedOver) result = null;
    notifyListeners();
  }

  void reset() {
    _stopUndo();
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
  }

  @override
  void clear() {
    _stopUndo();
    result = null;
    actionError = null;
    busy = false;
    super.clear();
  }

  @override
  void dispose() {
    _stopUndo();
    super.dispose();
  }
}
