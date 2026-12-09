import 'package:flutter/material.dart';

import '../../core/services/api_service.dart';
import '../../core/theme.dart';
import '../../core/widgets/components.dart';
import 'review_api.dart';

class AdminComplaintsPage extends StatefulWidget {
  const AdminComplaintsPage({super.key});
  @override
  State<AdminComplaintsPage> createState() => _AdminComplaintsPageState();
}

class _AdminComplaintsPageState extends State<AdminComplaintsPage> {
  String _status = 'open';
  bool _loading = true;
  String? _error;
  int _page = 1, _count = 0;
  List<Map<String, dynamic>> _rows = [];
  Map<String, int> _counts = {};
  final _search = TextEditingController();
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({int page = 1}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await ReviewApi.adminComplaints(
        status: _status,
        query: _search.text.trim(),
        page: page,
      );
      if (mounted) {
        setState(() {
          _rows = result.results;
          _counts = result.counts;
          _page = result.page;
          _count = result.count;
          _loading = false;
        });
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _loading = false;
        });
      }
    }
  }

  Future<void> _setStatus(Map<String, dynamic> row, String next) async {
    try {
      await ReviewApi.setComplaintStatus(row['id'] as int, next);
      await _load(page: _page);
    } on ApiException catch (e) {
      if (mounted) {
        showMessage(context, e.message);
      }
    }
  }

  Future<void> _takeDown(Map<String, dynamic> row) async {
    final reason = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Turunkan listing'),
        content: TextField(
          controller: reason,
          minLines: 2,
          maxLines: 4,
          decoration: const InputDecoration(labelText: 'Alasan wajib'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, reason.text.trim()),
            child: const Text('Turunkan'),
          ),
        ],
      ),
    );
    reason.dispose();
    if (text == null || text.isEmpty) {
      if (text != null && mounted) {
        showMessage(context, 'Alasan harus diisi.');
      }
      return;
    }
    try {
      await ReviewApi.moderateListing(row['listing_id'] as int, text);
      await ReviewApi.setComplaintStatus(row['id'] as int, 'resolved');
      if (mounted) {
        showMessage(context, 'Listing diturunkan dan komplain diselesaikan.');
      }
      await _load(page: _page);
    } on ApiException catch (e) {
      if (mounted) {
        showMessage(context, e.message);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    const statuses = [
      ('open', 'Menunggu'),
      ('reviewed', 'Ditinjau'),
      ('resolved', 'Selesai'),
    ];
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.lg,
            AppSpace.md,
            AppSpace.lg,
            AppSpace.sm,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Laporan komplain', style: t.headlineSmall),
              TextField(
                controller: _search,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _load(),
                decoration: InputDecoration(
                  hintText: 'Cari toko, produk, pembeli…',
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.search),
                    onPressed: () => _load(),
                  ),
                ),
              ),
              const SizedBox(height: AppSpace.sm),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final (key, label) in statuses)
                      Padding(
                        padding: const EdgeInsets.only(right: AppSpace.sm),
                        child: ChoiceChip(
                          label: Text('$label · ${_counts[key] ?? 0}'),
                          selected: _status == key,
                          onSelected: (_) {
                            setState(() => _status = key);
                            _load();
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
              ? StateView.error(
                  message: _error,
                  onAction: () => _load(page: _page),
                )
              : RefreshIndicator(
                  onRefresh: () => _load(page: _page),
                  child: ListView(
                    padding: const EdgeInsets.all(AppSpace.md),
                    children: [
                      if (_rows.isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(AppSpace.xl),
                          child: StateView(
                            icon: Icons.inbox_outlined,
                            title: 'Tidak ada komplain di antrean ini.',
                          ),
                        ),
                      for (final row in _rows) _complaintCard(row, t),
                      if (_count > 25)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            IconButton(
                              onPressed: _page > 1
                                  ? () => _load(page: _page - 1)
                                  : null,
                              icon: const Icon(Icons.chevron_left),
                            ),
                            Text('Halaman $_page · $_count laporan'),
                            IconButton(
                              onPressed: _page * 25 < _count
                                  ? () => _load(page: _page + 1)
                                  : null,
                              icon: const Icon(Icons.chevron_right),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }

  Widget _complaintCard(Map<String, dynamic> row, TextTheme t) {
    final status = row['status'] as String? ?? 'open';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${row['listing_name'] ?? 'Listing'} · ${row['store_name'] ?? 'Toko'}',
                    style: t.titleMedium,
                  ),
                ),
                Chip(label: Text(row['status_label'] as String? ?? status)),
              ],
            ),
            Text(
              'Dari ${row['buyer_name'] ?? row['buyer_username'] ?? 'Pembeli'} · Pesanan #${row['reservation_id'] ?? ''}',
              style: t.bodySmall,
            ),
            const SizedBox(height: AppSpace.sm),
            Text(
              '${row['reason_label'] ?? row['reason'] ?? ''}: ${row['description'] ?? ''}',
            ),
            const SizedBox(height: AppSpace.sm),
            Wrap(
              spacing: AppSpace.sm,
              children: [
                if (status == 'open')
                  OutlinedButton(
                    onPressed: () => _setStatus(row, 'reviewed'),
                    child: const Text('Tandai ditinjau'),
                  ),
                if (status != 'resolved')
                  FilledButton(
                    onPressed: () => _setStatus(row, 'resolved'),
                    child: const Text('Tandai selesai'),
                  ),
                if (row['listing_active'] == true)
                  TextButton.icon(
                    onPressed: () => _takeDown(row),
                    icon: const Icon(Icons.remove_circle_outline),
                    label: const Text('Turunkan listing'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
