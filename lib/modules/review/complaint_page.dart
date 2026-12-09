import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/services/api_service.dart';
import '../../core/theme.dart';
import '../../core/widgets/components.dart';
import '../order/models/reservation.dart';
import '../order/order_api.dart';
import 'review_api.dart';

/// Buyer complaint form, matching the fields and rules supported by the web app.
class ComplaintPage extends StatefulWidget {
  const ComplaintPage({super.key, required this.reservationId});

  final int reservationId;

  @override
  State<ComplaintPage> createState() => _ComplaintPageState();
}

class _ComplaintPageState extends State<ComplaintPage> {
  static const _reasons = <(String, String)>[
    ('hygiene', 'Masalah kebersihan'),
    ('freshness', 'Makanan basi atau tidak segar'),
    ('mismatch', 'Makanan tidak sesuai pesanan'),
    ('other', 'Masalah lainnya'),
  ];

  final _description = TextEditingController();
  Reservation? _order;
  ReservationFeedback? _feedback;
  ComplaintRecord? _sentComplaint;
  bool _newlySubmitted = false;
  String _reason = 'hygiene';
  String? _error;
  bool _loading = true;
  bool _busy = false;
  bool _attemptedSubmit = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final order = await OrderApi.get(widget.reservationId);
      final feedback = await ReviewApi.feedback(widget.reservationId);
      if (!mounted) return;
      setState(() {
        _order = order;
        _feedback = feedback;
        _sentComplaint = feedback.complaint;
        if (feedback.complaint != null) {
          _reason = feedback.complaint!.reason;
          _description.text = feedback.complaint!.description;
        }
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  Future<void> _submit() async {
    setState(() => _attemptedSubmit = true);
    final description = _description.text.trim();
    if (description.length < 10 || !_canSubmit) return;

    setState(() => _busy = true);
    try {
      final complaint = await ReviewApi.createComplaint(
        reservationId: widget.reservationId,
        reason: _reason,
        description: description,
      );
      if (mounted) {
        setState(() {
          _sentComplaint = complaint;
          _newlySubmitted = true;
        });
      }
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  bool get _canSubmit =>
      _feedback?.canComplain == true && _sentComplaint == null;

  String _reasonLabel(String reason) => _reasons
      .firstWhere((option) => option.$1 == reason, orElse: () => _reasons.last)
      .$2;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final complete = _sentComplaint != null;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(complete ? 'Laporan terkirim' : 'Laporkan masalah'),
            if (_order != null)
              Text(
                'Pesanan ${_order!.number}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
          ],
        ),
      ),
      bottomNavigationBar: !_loading && _error == null && _canSubmit
          ? SafeArea(
              child: Container(
                color: c.surface,
                padding: const EdgeInsets.all(AppSpace.md),
                child: Row(
                  children: [
                    AppButton.secondary(
                      'Batal',
                      onPressed: () => Navigator.maybePop(context),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: AppButton(
                        'Kirim laporan',
                        loading: _busy,
                        onPressed: _busy ? null : _submit,
                      ),
                    ),
                  ],
                ),
              ),
            )
          : null,
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? StateView.error(message: _error, onAction: _load)
          : _sentComplaint != null
          ? _confirmation(c, _sentComplaint!)
          : !_canSubmit
          ? _unavailable(c)
          : _form(c),
    );
  }

  Widget _form(AppColors c) {
    final order = _order;
    return ListView(
      padding: const EdgeInsets.all(AppSpace.lg),
      children: [
        if (order != null) _orderCard(order),
        const SizedBox(height: AppSpace.lg),
        Text(
          'Apa masalah yang kamu alami?',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: AppSpace.xs),
        Text(
          'Pilih kategori dan jelaskan detailnya.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: AppSpace.lg),
        Text(
          'Kategori laporan',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: AppSpace.sm),
        for (final (reason, label) in _reasons) ...[
          _reasonOption(reason, label, c),
          const SizedBox(height: AppSpace.sm),
        ],
        const SizedBox(height: AppSpace.md),
        AppInput(
          label: 'Detail masalah',
          controller: _description,
          hint: 'Ceritakan apa yang terjadi agar kami bisa menindaklanjuti laporanmu.',
          minLines: 5,
          maxLines: 7,
          maxLength: 2000,
          maxLengthEnforcement: MaxLengthEnforcement.enforced,
          errorText: _attemptedSubmit && _description.text.trim().length < 10
              ? 'Jelaskan masalah minimal 10 karakter.'
              : null,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: AppSpace.md),
        Container(
          padding: const EdgeInsets.all(AppSpace.md),
          decoration: BoxDecoration(
            color: c.primaryTint,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.verified_user_outlined, color: c.textMuted),
              const SizedBox(width: AppSpace.sm),
              const Expanded(
                child: Text(
                  'Laporan hanya dapat dilihat oleh tim HABISIN dan akan ditinjau secara pribadi.',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.xl),
      ],
    );
  }

  Widget _orderCard(Reservation order) {
    final listing = order.listing;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (listing.image != null && listing.image!.isNotEmpty)
            Image.network(
              listing.image!,
              height: 130,
              width: double.infinity,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const SizedBox(height: 130),
            ),
          Padding(
            padding: const EdgeInsets.all(AppSpace.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'RINCIAN PESANAN',
                  style: Theme.of(context).textTheme.labelLarge
                      ?.copyWith(letterSpacing: 1.2),
                ),
                const SizedBox(height: AppSpace.sm),
                Text(
                  listing.name,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text(
                  listing.store,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const Divider(height: AppSpace.lg),
                Text('${order.quantity} porsi · Kode pesanan: ${order.code}'),
                Text('Batas pengambilan: ${_dateTime(listing.pickupEnd)} WIB'),
                const SizedBox(height: AppSpace.sm),
                Text(
                  rupiah(order.total),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _reasonOption(String reason, String label, AppColors c) {
    final selected = _reason == reason;
    return InkWell(
      onTap: () => setState(() => _reason = reason),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        constraints: const BoxConstraints(minHeight: 54),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.md,
          vertical: AppSpace.sm,
        ),
        decoration: BoxDecoration(
          color: selected ? c.primaryTint : c.surface,
          border: Border.all(
            color: selected ? c.primary : c.border,
            width: selected ? 2 : 1,
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(
              selected
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              color: selected ? c.primary : c.border,
            ),
            const SizedBox(width: AppSpace.sm),
            Expanded(
              child: Text(
                label,
                style: TextStyle(fontWeight: selected ? FontWeight.w600 : null),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _confirmation(AppColors c, ComplaintRecord complaint) => ListView(
    padding: const EdgeInsets.all(AppSpace.lg),
    children: [
      CircleAvatar(
        radius: 34,
        backgroundColor: c.primaryTint,
        child: Icon(Icons.check, color: c.success, size: 36),
      ),
      const SizedBox(height: AppSpace.lg),
      Text(
        _newlySubmitted
            ? 'Laporanmu sudah diterima'
            : switch (complaint.status) {
                ComplaintStatus.open => 'Laporan diterima',
                ComplaintStatus.reviewed => 'Laporan sedang ditinjau',
                ComplaintStatus.resolved => 'Laporan selesai ditangani',
              },
        style: Theme.of(context).textTheme.headlineSmall,
      ),
      const SizedBox(height: AppSpace.sm),
      Text(
        _newlySubmitted
            ? 'Tim HABISIN akan meninjau laporan ini. Terima kasih sudah membantu menjaga keamanan makanan.'
            : switch (complaint.status) {
                ComplaintStatus.open =>
                  'Tim HABISIN akan meninjau laporan ini.',
                ComplaintStatus.reviewed =>
                  'Tim HABISIN sedang meninjau laporan ini.',
                ComplaintStatus.resolved =>
                  'Laporan ini telah selesai ditangani oleh tim HABISIN.',
              },
        style: Theme.of(context).textTheme.bodyLarge,
      ),
      const SizedBox(height: AppSpace.lg),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _reasonLabel(complaint.reason),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: AppSpace.sm),
              Text(complaint.description),
            ],
          ),
        ),
      ),
      const SizedBox(height: AppSpace.sm),
      Text('Status: ${complaint.statusLabel}'),
      const SizedBox(height: AppSpace.lg),
      AppButton(
        'Kembali ke pesanan',
        expand: true,
        onPressed: () => Navigator.maybePop(context),
      ),
    ],
  );

  Widget _unavailable(AppColors c) => ListView(
    padding: const EdgeInsets.all(AppSpace.lg),
    children: [
      if (_order != null) _orderCard(_order!),
      const SizedBox(height: AppSpace.lg),
      Text(
        'Laporan belum tersedia',
        style: Theme.of(context).textTheme.titleLarge,
      ),
      const SizedBox(height: AppSpace.sm),
      Text(
        'Laporan hanya dapat dikirim untuk pesanan yang masih dibayar atau sudah diambil, dan satu laporan dapat dibuat untuk setiap pesanan.',
        style: TextStyle(color: c.textMuted),
      ),
      const SizedBox(height: AppSpace.lg),
      AppButton.secondary(
        'Kembali',
        onPressed: () => Navigator.maybePop(context),
      ),
    ],
  );

  String _dateTime(DateTime? date) {
    if (date == null) return '—';
    final wib = date.toUtc().add(const Duration(hours: 7));
    return '${wib.day} ${_monthName(wib.month)} ${wib.hour.toString().padLeft(2, '0')}.${wib.minute.toString().padLeft(2, '0')}';
  }

  String _monthName(int month) => const [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ][month - 1];
}
