import 'package:flutter/material.dart';

import '../../core/services/api_service.dart';
import '../../core/theme.dart';
import '../../core/widgets/components.dart';
import '../order/models/reservation.dart';
import '../order/order_api.dart';
import 'review_api.dart';

/// Buyer feedback center; with a reservation ID it opens the eligible review/report form.
class ReviewPage extends StatefulWidget {
  const ReviewPage({super.key, this.reservationId});
  final int? reservationId;
  @override
  State<ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends State<ReviewPage> {
  bool _loading = true;
  String? _error;
  List<ReviewRecord> _reviews = [];
  List<ComplaintRecord> _complaints = [];
  ReservationFeedback? _feedback;
  Reservation? _order;
  int _rating = 0;
  final Set<String> _selectedTags = {};
  static const _positiveTags = [
    'Masih segar',
    'Porsi sesuai',
    'Kasir ramah',
    'Sesuai foto',
  ];
  String _reason = 'hygiene';
  final _comment = TextEditingController(),
      _description = TextEditingController();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _comment.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (widget.reservationId != null) {
        _order = await OrderApi.get(widget.reservationId!);
        _feedback = await ReviewApi.feedback(widget.reservationId!);
        if (_feedback?.review != null) {
          _rating = _feedback!.review!.rating;
          _comment.text = _feedback!.review!.comment;
        }
      }
      final mine = await ReviewApi.mine();
      if (!mounted) return;
      setState(() {
        _reviews = mine.reviews;
        _complaints = mine.complaints;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _loading = false;
        });
      }
    }
  }

  Future<void> _submit({bool complaint = false}) async {
    final id = widget.reservationId;
    if (id == null) return;
    if (complaint && _description.text.trim().length < 10) {
      showMessage(context, 'Jelaskan masalah minimal 10 karakter.');
      return;
    }
    setState(() => _busy = true);
    try {
      if (complaint) {
        await ReviewApi.createComplaint(
          reservationId: id,
          reason: _reason,
          description: _description.text.trim(),
        );
      } else {
        await ReviewApi.saveReview(
          reservationId: id,
          reviewId: _feedback?.review?.id,
          rating: _rating,
          comment: [
            if (_selectedTags.isNotEmpty) _selectedTags.join(', '),
            _comment.text.trim(),
          ].where((s) => s.isNotEmpty).join(' · '),
        );
      }
      if (!mounted) return;
      showMessage(
        context,
        complaint ? 'Komplain berhasil dikirim.' : 'Ulasan berhasil disimpan.',
      );
      await _load();
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteReview(ReviewRecord review) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus ulasan?'),
        content: const Text('Ulasan ini akan dihapus dari profil toko.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ReviewApi.deleteReview(review.id);
      await _load();
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    }
  }

  Widget _orderSummary(Reservation order) {
    final listing = order.listing;
    final date = (order.pickedUpAt ?? order.createdAt).toLocal();
    final dateLabel =
        '${date.day} ${_monthName(date.month)}, '
        '${date.hour.toString().padLeft(2, '0')}.${date.minute.toString().padLeft(2, '0')}';

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (listing.image != null && listing.image!.isNotEmpty)
          ClipRRect(
            borderRadius: BorderRadius.circular(AppSpace.sm),
            child: Image.network(
              listing.image!,
              width: 72,
              height: 72,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => _orderPlaceholder(),
            ),
          )
        else
          _orderPlaceholder(),
        const SizedBox(width: AppSpace.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: AppColors.of(context).primaryTint,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(order.status.label),
              ),
              const SizedBox(height: 4),
              Text(
                '${listing.name} · ${order.quantity} porsi',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Text(
                '${listing.store} · $dateLabel',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              Text(
                'Pesanan ${order.number}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _orderPlaceholder() => Container(
    width: 72,
    height: 72,
    decoration: BoxDecoration(
      color: AppColors.of(context).surface2,
      borderRadius: BorderRadius.circular(AppSpace.sm),
    ),
    child: Icon(Icons.restaurant, color: AppColors.of(context).textMuted),
  );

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

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final reviewEligible =
        _feedback?.review != null || _feedback?.canReview == true;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.reservationId == null ? 'Ulasan & Komplain' : 'Tulis ulasan',
        ),
      ),
      bottomNavigationBar: widget.reservationId != null && reviewEligible
          ? SafeArea(
              child: Container(
                color: c.surface,
                padding: const EdgeInsets.all(AppSpace.md),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.info_outline, color: c.textMuted),
                        const SizedBox(width: AppSpace.sm),
                        Expanded(
                          child: Text(
                            _rating == 0
                                ? 'Pilih rating dulu untuk mengirim ulasan.'
                                : 'Ulasan tampil di halaman toko.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpace.sm),
                    Row(
                      children: [
                        OutlinedButton(
                          onPressed: () => Navigator.maybePop(context),
                          child: const Text('Batal'),
                        ),
                        const SizedBox(width: AppSpace.sm),
                        Expanded(
                          child: AppButton(
                            _feedback?.review == null
                                ? 'Kirim ulasan'
                                : 'Simpan perubahan',
                            loading: _busy,
                            onPressed: _busy || _rating == 0 ? null : _submit,
                          ),
                        ),
                      ],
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
          : ListView(
              padding: const EdgeInsets.all(AppSpace.lg),
              children: [
                if (widget.reservationId != null) ...[
                  if (_order != null) _orderSummary(_order!),
                  const Divider(height: AppSpace.xxl),
                  if (_feedback?.review != null ||
                      _feedback?.canReview == true) ...[
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Rating keseluruhan *',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        Text(
                          'Pilih 1–5 bintang. Ketuk lagi untuk mengubah.',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        Row(
                          children: [
                            for (var i = 1; i <= 5; i++)
                              IconButton(
                                tooltip: 'Beri $i bintang',
                                constraints: const BoxConstraints(
                                  minWidth: 40,
                                  minHeight: 40,
                                ),
                                padding: EdgeInsets.zero,
                                onPressed: () => setState(() => _rating = i),
                                icon: Icon(
                                  i <= _rating ? Icons.star : Icons.star_border,
                                  color: i <= _rating ? c.sticker : c.border,
                                  size: 34,
                                ),
                              ),
                            Text(
                              _rating == 0
                                  ? 'Belum dipilih'
                                  : '$_rating · ${_rating == 5
                                        ? 'Sangat bagus'
                                        : _rating == 4
                                        ? 'Bagus'
                                        : 'Cukup'}',
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpace.lg),
                        Text(
                          'Yang kamu suka (opsional)',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Wrap(
                          spacing: AppSpace.sm,
                          children: [
                            for (final tag in _positiveTags)
                              ChoiceChip(
                                label: Text(tag),
                                selected: _selectedTags.contains(tag),
                                onSelected: (v) => setState(() {
                                  v
                                      ? _selectedTags.add(tag)
                                      : _selectedTags.remove(tag);
                                }),
                              ),
                          ],
                        ),
                        const SizedBox(height: AppSpace.lg),
                        Text(
                          'Ceritakan pengalamanmu (opsional)',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        TextField(
                          controller: _comment,
                          maxLength: 500,
                          minLines: 5,
                          maxLines: 7,
                          decoration: const InputDecoration(
                            hintText: 'Misal: rotinya masih lembut, kasir cepat cek kode…',
                            helperText: 'Hindari nomor HP atau data pribadi.',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        if (_feedback?.review != null)
                          TextButton(
                            onPressed: () => _deleteReview(_feedback!.review!),
                            child: const Text('Hapus ulasan'),
                          ),
                      ],
                    ),
                  ],
                  if (_feedback?.canComplain == true ||
                      _feedback?.complaint != null) ...[
                    const SizedBox(height: AppSpace.md),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpace.lg),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _feedback?.complaint == null
                                  ? 'Laporkan masalah'
                                  : 'Komplain kamu',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            if (_feedback?.complaint == null) ...[
                              DropdownButtonFormField<String>(
                                initialValue: _reason,
                                decoration: const InputDecoration(
                                  labelText: 'Kategori',
                                ),
                                items: const [
                                  DropdownMenuItem(
                                    value: 'hygiene',
                                    child: Text('Kebersihan'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'freshness',
                                    child: Text('Kesegaran makanan'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'mismatch',
                                    child: Text('Tidak sesuai pesanan'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'other',
                                    child: Text('Lainnya'),
                                  ),
                                ],
                                onChanged: (v) {
                                  if (v != null) setState(() => _reason = v);
                                },
                              ),
                              const SizedBox(height: AppSpace.md),
                              TextField(
                                controller: _description,
                                minLines: 3,
                                maxLines: 6,
                                maxLength: 2000,
                                decoration: const InputDecoration(
                                  labelText:
                                      'Ceritakan masalah (minimal 10 karakter)',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                              const SizedBox(height: AppSpace.md),
                              AppButton(
                                'Kirim komplain',
                                loading: _busy,
                                onPressed: _busy
                                    ? null
                                    : () => _submit(complaint: true),
                              ),
                            ] else
                              Text(
                                'Status: ${_feedback!.complaint!.statusLabel}',
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
                const SizedBox(height: AppSpace.xl),
                Text(
                  'Ulasan saya',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                if (_reviews.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text('Belum ada ulasan.'),
                  ),
                for (final review in _reviews)
                  Card(
                    child: ListTile(
                      title: Text(review.listingName),
                      subtitle: Text(
                        '${review.storeName} · ${'★' * review.rating}\n${review.comment}',
                      ),
                      isThreeLine: true,
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (review.reservationId != null)
                            IconButton(
                              tooltip: 'Edit ulasan',
                              icon: const Icon(Icons.edit_outlined),
                              onPressed: () => Navigator.push<void>(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ReviewPage(
                                    reservationId: review.reservationId,
                                  ),
                                ),
                              ),
                            ),
                          IconButton(
                            tooltip: 'Hapus ulasan',
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () => _deleteReview(review),
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: AppSpace.md),
                Text(
                  'Komplain saya',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                if (_complaints.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text('Belum ada komplain.'),
                  ),
                for (final complaint in _complaints)
                  Card(
                    child: ListTile(
                      title: Text(
                        'Pesanan #${complaint.reservationId} · ${complaint.storeName}',
                      ),
                      subtitle: Text(
                        '${complaint.description}\n${complaint.statusLabel}',
                      ),
                      isThreeLine: true,
                    ),
                  ),
              ],
            ),
    );
  }
}
