import 'package:flutter/material.dart';

import '../../core/services/api_service.dart';
import '../../core/theme.dart';
import '../../core/widgets/components.dart';
import 'review_api.dart';

class StoreReviewsPage extends StatefulWidget {
  const StoreReviewsPage({
    super.key,
    required this.storeId,
    required this.storeName,
  });
  final int storeId;
  final String storeName;
  @override
  State<StoreReviewsPage> createState() => _StoreReviewsPageState();
}

class _StoreReviewsPageState extends State<StoreReviewsPage> {
  StoreReviews? _data;
  String? _error;
  String _sort = 'newest';
  int _limit = 3;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final value = await ReviewApi.storeReviews(widget.storeId);
      if (mounted) {
        setState(() {
          _data = value;
          _error = null;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final c = AppColors.of(context);
    final reviews = [...?data?.reviews]
      ..sort(
        (a, b) => switch (_sort) {
          'high' => b.rating.compareTo(a.rating),
          'low' => a.rating.compareTo(b.rating),
          _ => b.createdAt.compareTo(a.createdAt),
        },
      );
    final shown = reviews.take(_limit).toList();
    final counts = [
      for (var star = 1; star <= 5; star++)
        reviews.where((r) => r.rating == star).length,
    ];

    return Scaffold(
      appBar: AppBar(title: Text(widget.storeName)),
      body: _error != null
          ? StateView.error(message: _error, onAction: _load)
          : data == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.lg,
                AppSpace.md,
                AppSpace.lg,
                AppSpace.xxl,
              ),
              children: [
                Text(
                  'Ulasan pembeli',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: AppSpace.md),
                _ratingSummary(data, counts, c),
                const SizedBox(height: AppSpace.md),
                Wrap(
                  spacing: AppSpace.sm,
                  children: [
                    _sortChip('newest', 'Terbaru'),
                    _sortChip('high', 'Tertinggi'),
                    _sortChip('low', 'Terendah'),
                  ],
                ),
                const SizedBox(height: AppSpace.md),
                if (shown.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: AppSpace.lg),
                    child: Text('Belum ada ulasan untuk toko ini.'),
                  ),
                for (final review in shown) _reviewTile(review, c),
                if (_limit < reviews.length)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => setState(() => _limit += 3),
                      icon: const Icon(Icons.keyboard_arrow_down),
                      label: Text(
                        'Lihat ${reviews.length - _limit} ulasan lainnya',
                      ),
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _ratingSummary(StoreReviews data, List<int> counts, AppColors c) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    data.averageRating
                            ?.toStringAsFixed(1)
                            .replaceAll('.', ',') ??
                        '—',
                    style: Theme.of(context).textTheme.displaySmall
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  Row(
                    children: [
                      for (var star = 1; star <= 5; star++)
                        Icon(
                          Icons.star,
                          size: 17,
                          color:
                              data.averageRating != null &&
                                  star <= data.averageRating!.round()
                              ? c.sticker
                              : c.divider,
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.xs),
                  Text(
                    'dari ${data.reviewCount} ulasan',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpace.md),
            Expanded(
              flex: 2,
              child: Column(
                children: [
                  for (var star = 5; star >= 1; star--)
                    _ratingRow(star, counts[star - 1], data.reviewCount, c),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _ratingRow(int star, int count, int total, AppColors c) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        SizedBox(
          width: 14,
          child: Text('$star', style: Theme.of(context).textTheme.labelSmall),
        ),
        Icon(Icons.star_outline, size: 14, color: c.textMuted),
        const SizedBox(width: AppSpace.xs),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              minHeight: 7,
              value: total == 0 ? 0 : count / total,
              color: c.primary,
              backgroundColor: c.divider,
            ),
          ),
        ),
        SizedBox(
          width: 30,
          child: Text(
            '$count',
            textAlign: TextAlign.end,
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: c.textMuted),
          ),
        ),
      ],
    ),
  );

  Widget _sortChip(String value, String label) => ChoiceChip(
    label: Text(label),
    selected: _sort == value,
    onSelected: (_) => setState(() {
      _sort = value;
      _limit = 3;
    }),
  );

  Widget _reviewTile(PublicReview review, AppColors c) {
    final initials = review.userName.trim().isEmpty
        ? '?'
        : review.userName
              .trim()
              .split(RegExp(r'\s+'))
              .take(2)
              .map((s) => s[0].toUpperCase())
              .join();
    final date = review.createdAt.toLocal();
    return Container(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.md),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.divider)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: c.primaryTint,
            child: Text(
              initials,
              style: TextStyle(color: c.primary, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(width: AppSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: AppSpace.sm,
                  children: [
                    Text(
                      review.userName,
                      style: Theme.of(context).textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var i = 1; i <= 5; i++)
                          Icon(
                            i <= review.rating ? Icons.star : Icons.star_border,
                            size: 15,
                            color: c.sticker,
                          ),
                      ],
                    ),
                    Text(
                      '· ${date.day} ${_month(date.month)} · ${review.listingName}',
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: c.textMuted),
                    ),
                  ],
                ),
                if (review.comment.isNotEmpty) ...[
                  const SizedBox(height: AppSpace.sm),
                  Text(
                    review.comment,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _month(int month) => const [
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
