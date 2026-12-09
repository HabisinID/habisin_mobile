import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/services/api_service.dart';
import '../../core/theme.dart';
import '../../core/widgets/components.dart';
import 'complaint_page.dart';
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
  ReviewRecord? _savedReview;
  int _feedbackTab = 0;
  int? _editingReviewId;
  int? _confirmDeleteReviewId;
  bool _confirmFormDelete = false;
  int _editRating = 5;
  final _editComment = TextEditingController();
  int _rating = 0;
  String? _reviewError;
  final Set<String> _selectedTags = {};
  static const _positiveTags = [
    'Masih segar',
    'Porsi sesuai',
    'Kasir ramah',
    'Sesuai foto',
  ];
  final _comment = TextEditingController();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _comment.dispose();
    _editComment.dispose();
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
          _loadReviewDraft(_feedback!.review!);
        }
        if (!mounted) return;
        setState(() => _loading = false);
        return;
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

  Future<void> _submit() async {
    final id = widget.reservationId;
    if (id == null) return;
    setState(() {
      _busy = true;
      _reviewError = null;
    });
    try {
      final saved = await ReviewApi.saveReview(
        reservationId: id,
        reviewId: _feedback?.review?.id,
        rating: _rating,
        comment: [
          if (_selectedTags.isNotEmpty) _selectedTags.join(', '),
          _comment.text.trim(),
        ].where((s) => s.isNotEmpty).join(' · '),
      );
      if (!mounted) return;
      setState(() => _savedReview = saved);
    } on ApiException catch (e) {
      if (mounted) setState(() => _reviewError = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _loadReviewDraft(ReviewRecord review) {
    _rating = review.rating;
    final separator = review.comment.indexOf(' · ');
    final firstPart = separator < 0
        ? review.comment
        : review.comment.substring(0, separator);
    final candidateTags = firstPart.split(', ');
    final hasSavedTags =
        candidateTags.isNotEmpty && candidateTags.every(_positiveTags.contains);
    if (hasSavedTags) {
      _selectedTags
        ..clear()
        ..addAll(candidateTags);
      _comment.text = separator < 0
          ? ''
          : review.comment.substring(separator + ' · '.length);
    } else {
      _selectedTags.clear();
      _comment.text = review.comment;
    }
  }

  Future<void> _deleteReview(ReviewRecord review) async {
    setState(() => _busy = true);
    try {
      await ReviewApi.deleteReview(review.id);
      if (!mounted) return;
      setState(() => _confirmFormDelete = false);
      await _load();
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _beginEdit(ReviewRecord review) {
    if (_busy) return;
    setState(() {
      _editingReviewId = review.id;
      _confirmDeleteReviewId = null;
      _editRating = review.rating;
      _editComment.text = review.comment;
      _error = null;
    });
  }

  Future<void> _saveAccountReview(ReviewRecord review) async {
    final savingReviewId = review.id;
    setState(() => _busy = true);
    try {
      final updated = await ReviewApi.updateReview(
        reviewId: review.id,
        rating: _editRating,
        comment: _editComment.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _reviews = [
          for (final item in _reviews) item.id == updated.id ? updated : item,
        ];
        if (_editingReviewId == savingReviewId) _editingReviewId = null;
      });
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteAccountReview(ReviewRecord review) async {
    setState(() => _busy = true);
    try {
      await ReviewApi.deleteReview(review.id);
      if (!mounted) return;
      setState(() {
        _reviews = _reviews.where((item) => item.id != review.id).toList();
        _confirmDeleteReviewId = null;
        if (_editingReviewId == review.id) _editingReviewId = null;
      });
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _feedbackDate(DateTime date, {bool withTime = false}) {
    final local = date.toLocal();
    final value =
        '${local.day} ${_monthName(local.month)}${local.year == DateTime.now().year ? '' : ' ${local.year}'}';
    return withTime
        ? '$value · ${local.hour.toString().padLeft(2, '0')}.${local.minute.toString().padLeft(2, '0')}'
        : value;
  }

  String _complaintReason(String reason) => switch (reason) {
    'hygiene' => 'Masalah kebersihan',
    'freshness' => 'Makanan basi atau tidak segar',
    'mismatch' => 'Makanan tidak sesuai pesanan',
    _ => 'Masalah lainnya',
  };

  String _complaintStatus(ComplaintStatus status) => switch (status) {
    ComplaintStatus.open => 'Menunggu ditinjau',
    ComplaintStatus.reviewed => 'Sedang ditinjau',
    ComplaintStatus.resolved => 'Selesai',
  };

  Widget _accountFeedback(AppColors c) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg),
        child: Row(
          children: [
            _feedbackTabButton('Ulasan · ${_reviews.length}', 0),
            _feedbackTabButton('Laporan · ${_complaints.length}', 1),
          ],
        ),
      ),
      Divider(height: 1, color: c.divider),
      Expanded(child: _feedbackTab == 0 ? _reviewsTab(c) : _complaintsTab(c)),
    ],
  );

  Widget _feedbackTabButton(String label, int index) {
    final selected = _feedbackTab == index;
    final c = AppColors.of(context);
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _feedbackTab = index),
        child: Container(
          height: 52,
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: selected ? c.primary : Colors.transparent,
                width: 3,
              ),
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              color: selected ? c.primary : c.textMuted,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }

  Widget _reviewsTab(AppColors c) => ListView(
    padding: const EdgeInsets.all(AppSpace.lg),
    children: [
      Text(
        'Lihat dan kelola ulasan makanan yang pernah kamu bagikan.',
        style: Theme.of(context).textTheme.bodyMedium
            ?.copyWith(color: c.textMuted),
      ),
      const SizedBox(height: AppSpace.md),
      if (_reviews.isEmpty)
        _emptyReviews(c)
      else
        for (final review in _reviews) _accountReviewCard(review, c),
    ],
  );

  Widget _emptyReviews(AppColors c) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpace.xxl),
    child: Column(
      children: [
        CircleAvatar(
          radius: 42,
          backgroundColor: c.primaryTint,
          child: Icon(Icons.star_outline, color: c.primary, size: 42),
        ),
        const SizedBox(height: AppSpace.lg),
        Text(
          'Kamu belum menulis ulasan.',
          style: Theme.of(context).textTheme.titleLarge,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: AppSpace.sm),
        Text(
          'Setelah pesanan selesai diambil, ulasanmu akan muncul di sini.',
          textAlign: TextAlign.center,
          style: TextStyle(color: c.textMuted),
        ),
        const SizedBox(height: AppSpace.lg),
        AppButton.secondary(
          'Kembali',
          icon: Icons.receipt_long_outlined,
          onPressed: () => Navigator.maybePop(context),
        ),
      ],
    ),
  );

  Widget _accountReviewCard(ReviewRecord review, AppColors c) {
    final editing = _editingReviewId == review.id;
    final confirmingDelete = _confirmDeleteReviewId == review.id;
    final edited =
        review.updatedAt != null && review.updatedAt != review.createdAt;
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpace.md),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: editing || confirmingDelete
              ? (confirmingDelete ? c.error : c.primary)
              : c.divider,
          width: editing || confirmingDelete ? 2 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        review.storeName,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        '${review.listingName} · ${_feedbackDate(review.createdAt)}',
                        style: Theme.of(context).textTheme.bodyMedium
                            ?.copyWith(color: c.textMuted),
                      ),
                    ],
                  ),
                ),
                if (editing)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpace.md,
                      vertical: AppSpace.xs,
                    ),
                    decoration: BoxDecoration(
                      color: c.primaryTint,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text('Sedang diubah'),
                  ),
              ],
            ),
            const SizedBox(height: AppSpace.sm),
            if (editing) ...[
              Row(
                children: [
                  for (var value = 1; value <= 5; value++)
                    IconButton(
                      tooltip: '$value bintang',
                      onPressed: _busy
                          ? null
                          : () => setState(() => _editRating = value),
                      icon: Icon(
                        value <= _editRating ? Icons.star : Icons.star_border,
                        color: c.sticker,
                        size: 26,
                      ),
                    ),
                ],
              ),
              Text(
                '$_editRating dari 5 · ${_editRating == 5
                    ? 'Sangat bagus'
                    : _editRating == 4
                    ? 'Bagus'
                    : 'Cukup'}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: AppSpace.sm),
              AppInput(
                label: 'Komentar ulasan',
                controller: _editComment,
                enabled: !_busy,
                minLines: 3,
                maxLines: 5,
                maxLength: 1000,
                maxLengthEnforcement: MaxLengthEnforcement.enforced,
              ),
              Text(
                'Tersimpan setelah kamu ketuk Simpan.',
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: c.textMuted),
              ),
              const SizedBox(height: AppSpace.md),
              Row(
                children: [
                  Expanded(
                    child: AppButton(
                      'Simpan perubahan',
                      loading: _busy,
                      onPressed: _busy
                          ? null
                          : () => _saveAccountReview(review),
                    ),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  AppButton.secondary(
                    'Batal',
                    onPressed: _busy
                        ? null
                        : () => setState(() => _editingReviewId = null),
                  ),
                ],
              ),
            ] else ...[
              Row(
                children: [
                  for (var value = 1; value <= 5; value++)
                    Icon(
                      value <= review.rating ? Icons.star : Icons.star_border,
                      color: value <= review.rating ? c.sticker : c.border,
                      size: 20,
                    ),
                  const SizedBox(width: AppSpace.sm),
                  Text(
                    '${review.rating}/5',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.sm),
              Text(
                review.comment.isEmpty
                    ? 'Kamu tidak menambahkan komentar.'
                    : review.comment,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const Divider(height: AppSpace.lg),
              if (confirmingDelete)
                Container(
                  padding: const EdgeInsets.all(AppSpace.md),
                  decoration: BoxDecoration(
                    color: c.errorTint,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Hapus ulasan ini?',
                        style: TextStyle(
                          color: c.error,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: AppSpace.xs),
                      const Text(
                        'Ulasan hilang dari halaman toko dan rating toko dihitung ulang. Tidak bisa dikembalikan.',
                      ),
                      const SizedBox(height: AppSpace.md),
                      Row(
                        children: [
                          Expanded(
                            child: AppButton.destructive(
                              _busy ? 'Menghapus…' : 'Ya, hapus ulasan',
                              onPressed: _busy
                                  ? null
                                  : () => _deleteAccountReview(review),
                            ),
                          ),
                          const SizedBox(width: AppSpace.sm),
                          AppButton.secondary(
                            'Batal',
                            onPressed: _busy
                                ? null
                                : () => setState(
                                    () => _confirmDeleteReviewId = null,
                                  ),
                          ),
                        ],
                      ),
                    ],
                  ),
                )
              else
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${edited ? 'Diubah' : 'Dikirim'} ${_feedbackDate(edited ? review.updatedAt! : review.createdAt, withTime: true)}',
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: c.textMuted),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: _busy ? null : () => _beginEdit(review),
                      icon: const Icon(Icons.edit_outlined),
                      label: const Text('Ubah'),
                    ),
                    TextButton.icon(
                      onPressed: _busy
                          ? null
                          : () => setState(
                              () => _confirmDeleteReviewId = review.id,
                            ),
                      icon: Icon(Icons.delete_outline, color: c.error),
                      label: Text('Hapus', style: TextStyle(color: c.error)),
                    ),
                  ],
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _complaintsTab(AppColors c) => ListView(
    padding: const EdgeInsets.all(AppSpace.lg),
    children: [
      Text(
        'Laporan masalah makanan dan perkembangan penanganannya.',
        style: Theme.of(context).textTheme.bodyMedium
            ?.copyWith(color: c.textMuted),
      ),
      const SizedBox(height: AppSpace.md),
      if (_complaints.isEmpty)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.lg),
            child: Text(
              'Kamu belum mengirim komplain.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        )
      else
        for (final complaint in _complaints)
          _accountComplaintCard(complaint, c),
    ],
  );

  Widget _accountComplaintCard(ComplaintRecord complaint, AppColors c) {
    final (statusColor, statusBackground) = switch (complaint.status) {
      ComplaintStatus.open => (c.urgencyText, c.urgencyTint),
      ComplaintStatus.reviewed => (c.primary, c.primaryTint),
      ComplaintStatus.resolved => (c.success, c.surface2),
    };
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpace.md),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _complaintReason(complaint.reason),
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        complaint.storeName,
                        style: Theme.of(context).textTheme.bodyMedium
                            ?.copyWith(color: c.textMuted),
                      ),
                      Text(
                        '${_feedbackDate(complaint.createdAt)} · Pesanan #${complaint.reservationId}',
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: c.textMuted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpace.sm),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpace.md,
                    vertical: AppSpace.xs,
                  ),
                  decoration: BoxDecoration(
                    color: statusBackground,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    _complaintStatus(complaint.status),
                    style: TextStyle(
                      color: statusColor,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.md),
            Text(
              complaint.description,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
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
                  horizontal: AppSpace.md,
                  vertical: AppSpace.xs,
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

  Widget _reviewConfirmation(AppColors c, ReviewRecord review) => ListView(
    padding: const EdgeInsets.all(AppSpace.lg),
    children: [
      CircleAvatar(
        radius: 34,
        backgroundColor: c.primaryTint,
        child: Icon(Icons.check, color: c.success, size: 36),
      ),
      const SizedBox(height: AppSpace.lg),
      Text(
        'Terima kasih atas ulasanmu!',
        style: Theme.of(context).textTheme.headlineSmall,
      ),
      const SizedBox(height: AppSpace.sm),
      Text(
        'Ulasanmu membantu pembeli lain memilih makanan dan membantu toko meningkatkan layanannya.',
        style: Theme.of(context).textTheme.bodyLarge,
      ),
      const SizedBox(height: AppSpace.lg),
      if (_order != null) _orderSummary(_order!),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                review.listingName,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: AppSpace.sm),
              Row(
                children: [
                  for (var value = 1; value <= 5; value++)
                    Icon(
                      value <= review.rating ? Icons.star : Icons.star_border,
                      color: value <= review.rating ? c.sticker : c.border,
                      size: 20,
                    ),
                ],
              ),
              if (review.comment.isNotEmpty) ...[
                const SizedBox(height: AppSpace.sm),
                Text(review.comment),
              ],
            ],
          ),
        ),
      ),
      const SizedBox(height: AppSpace.lg),
      AppButton(
        'Kembali ke pesanan',
        expand: true,
        onPressed: () => Navigator.maybePop(context),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final reviewEligible =
        _feedback?.review != null || _feedback?.canReview == true;
    return Scaffold(
      appBar: AppBar(
        title: widget.reservationId == null
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Ulasan & laporan'),
                  Text(
                    'Akun · ${_reviews.length} ulasan',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              )
            : Text(
                _savedReview != null
                    ? 'Ulasan tersimpan'
                    : _feedback?.review != null
                    ? 'Edit ulasan'
                    : _feedback?.canReview == true
                    ? 'Tulis ulasan'
                    : 'Ulasan & laporan',
              ),
      ),
      bottomNavigationBar:
          widget.reservationId != null && reviewEligible && _savedReview == null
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
                                : 'Ulasanmu tampil di halaman ${_order?.listing.store ?? 'toko'} dan membantu pembeli lain.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpace.sm),
                    Row(
                      children: [
                        AppButton.secondary(
                          'Batal',
                          onPressed: () => Navigator.maybePop(context),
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
          : widget.reservationId == null
          ? _accountFeedback(c)
          : _savedReview != null
          ? _reviewConfirmation(c, _savedReview!)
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
                                onPressed: () => setState(() {
                                  _rating = i;
                                  _reviewError = null;
                                }),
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
                                  _reviewError = null;
                                }),
                              ),
                          ],
                        ),
                        const SizedBox(height: AppSpace.lg),
                        AppInput(
                          label: 'Ceritakan pengalamanmu (opsional)',
                          controller: _comment,
                          enabled: !_busy,
                          hint: 'Misal: rotinya masih lembut, kasir cepat cek kode…',
                          help: 'Hindari nomor HP atau data pribadi.',
                          minLines: 5,
                          maxLines: 7,
                          maxLength: 500,
                          maxLengthEnforcement: MaxLengthEnforcement.enforced,
                          onChanged: (_) => setState(() => _reviewError = null),
                        ),
                        if (_reviewError != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: AppSpace.sm),
                            child: Text(
                              _reviewError!,
                              style: TextStyle(color: c.error),
                            ),
                          ),
                        if (_feedback?.review != null) ...[
                          if (_confirmFormDelete)
                            Container(
                              padding: const EdgeInsets.all(AppSpace.md),
                              decoration: BoxDecoration(
                                color: c.errorTint,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Hapus ulasan untuk produk ini?',
                                    style: TextStyle(
                                      color: c.error,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: AppSpace.sm),
                                  const Text(
                                    'Ulasan di halaman toko akan dihapus dan rating toko dihitung ulang. Tindakan ini tidak dapat dibatalkan.',
                                  ),
                                  const SizedBox(height: AppSpace.md),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: AppButton.destructive(
                                          _busy ? 'Menghapus…' : 'Ya, hapus',
                                          onPressed: _busy
                                              ? null
                                              : () => _deleteReview(
                                                  _feedback!.review!,
                                                ),
                                        ),
                                      ),
                                      const SizedBox(width: AppSpace.sm),
                                      AppButton.secondary(
                                        'Batal',
                                        onPressed: _busy
                                            ? null
                                            : () => setState(
                                                () =>
                                                    _confirmFormDelete = false,
                                              ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            )
                          else
                            TextButton(
                              onPressed: () =>
                                  setState(() => _confirmFormDelete = true),
                              child: const Text('Hapus ulasan'),
                            ),
                        ],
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
                              'Laporkan masalah',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            Text(
                              _feedback?.complaint == null
                                  ? 'Makanan tidak layak atau ada masalah dengan pesanan?'
                                  : 'Laporanmu ${_feedback!.complaint!.statusLabel.toLowerCase()}.',
                            ),
                            const SizedBox(height: AppSpace.sm),
                            AppButton.secondary(
                              _feedback?.complaint == null
                                  ? 'Laporkan masalah'
                                  : 'Lihat laporan',
                              icon: Icons.flag_outlined,
                              onPressed: () async {
                                await Navigator.push<void>(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => ComplaintPage(
                                      reservationId: widget.reservationId!,
                                    ),
                                  ),
                                );
                                if (!mounted) return;
                                try {
                                  final feedback = await ReviewApi.feedback(
                                    widget.reservationId!,
                                  );
                                  if (!mounted) return;
                                  setState(() => _feedback = feedback);
                                } on ApiException catch (e) {
                                  if (!context.mounted) return;
                                  showMessage(context, e.message);
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ],
            ),
    );
  }
}
