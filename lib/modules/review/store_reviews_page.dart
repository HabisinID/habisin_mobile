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
  int _limit = 4;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final value = await ReviewApi.storeReviews(widget.storeId);
      if (mounted){
        setState(() {
          _data = value;
          _error = null;
        });}
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final reviews = [...?data?.reviews]
      ..sort(
        (a, b) => switch (_sort) {
          'high' => b.rating.compareTo(a.rating),
          'low' => a.rating.compareTo(b.rating),
          _ => b.createdAt.compareTo(a.createdAt),
        },
      );
    final shown = reviews.take(_limit).toList();
    return Scaffold(
      appBar: AppBar(title: Text('${widget.storeName} · Ulasan')),
      body: _error != null
          ? StateView.error(message: _error, onAction: _load)
          : data == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(AppSpace.lg),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpace.lg),
                    child: Row(
                      children: [
                        const Icon(Icons.star, color: Colors.amber, size: 34),
                        const SizedBox(width: AppSpace.md),
                        Text(
                          data.averageRating?.toStringAsFixed(1) ?? '—',
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                        const SizedBox(width: AppSpace.sm),
                        Text('${data.reviewCount} ulasan'),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpace.md),
                DropdownButtonFormField<String>(
                  initialValue: _sort,
                  decoration: const InputDecoration(labelText: 'Urutkan'),
                  items: const [
                    DropdownMenuItem(value: 'newest', child: Text('Terbaru')),
                    DropdownMenuItem(
                      value: 'high',
                      child: Text('Rating tertinggi'),
                    ),
                    DropdownMenuItem(
                      value: 'low',
                      child: Text('Rating terendah'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) {
                      setState(() {
                        _sort = v;
                        _limit = 4;
                      });
                    }
                  },
                ),
                if (shown.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(AppSpace.lg),
                    child: Text('Belum ada ulasan untuk toko ini.'),
                  ),
                for (final review in shown)
                  Card(
                    child: ListTile(
                      title: Text(
                        '${review.listingName} · ${'★' * review.rating}',
                        maxLines: 2,
                      ),
                      subtitle: Text(
                        '${review.userName} · ${review.createdAt.toLocal().toString().split(' ').first}\n${review.comment}',
                      ),
                      isThreeLine: true,
                    ),
                  ),
                if (_limit < reviews.length)
                  Center(
                    child: TextButton(
                      onPressed: () => setState(() => _limit += 4),
                      child: const Text('Lihat ulasan lainnya'),
                    ),
                  ),
              ],
            ),
    );
  }
}
