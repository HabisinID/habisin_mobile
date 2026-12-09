import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets/components.dart';
import '../../core/services/api_service.dart';
import 'moderation_api.dart';
import 'moderation_config.dart';
import 'moderation_parser.dart';

class AdminListingsPage extends StatefulWidget {
  const AdminListingsPage({super.key, this.isActive = true});

  final bool isActive;

  @override
  State<AdminListingsPage> createState() => _AdminListingsPageState();
}

class _AdminListingsPageState extends State<AdminListingsPage> {
  final ModerationApi _api = ModerationApi();

  static const bool _useDummy = ModerationConfig.useDummy;

  int _refreshRequestId = 0;
  bool _isLoading = false;
  bool _isSubmitting = false;
  Object? _error;
  String _query = '';
  String _filter = 'Semua';
  String _sort = 'Terbaru';
  final _searchController = TextEditingController();

  final List<Map<String, dynamic>> listings = _useDummy
      ? [
          {
            'id': 1,
            'name': 'Roti Cokelat',
            'store': 'Bakery Sejahtera',
            'price': 10000,
            'stock': 5,
            'taken_down': false,
            'active': true,
          },
          {
            'id': 2,
            'name': 'Nasi Ayam',
            'store': 'Warung Nusantara',
            'price': 15000,
            'stock': 8,
            'taken_down': false,
            'active': true,
          },
          {
            'id': 3,
            'name': 'Donat Premium',
            'store': 'Bakery Bahagia',
            'price': 8000,
            'stock': 3,
            'taken_down': true,
            'active': false,
            'takedown_reason': 'Kualitas makanan perlu diperiksa kembali.',
          },
        ]
      : [];

  bool _removed(Map<String, dynamic> item) =>
      item['taken_down'] == true || item['moderated_at'] != null;

  bool _deleted(Map<String, dynamic> item) => item['deleted_at'] != null;

  bool _active(Map<String, dynamic> item) =>
      !_removed(item) && !_deleted(item) && item['active'] == true;

  String _status(Map<String, dynamic> item) {
    if (_deleted(item)) return 'Dihapus';
    if (_removed(item)) return 'Diturunkan';
    if (_active(item)) return 'Aktif';
    return 'Nonaktif';
  }

  String _text(Map<String, dynamic> item, String key) =>
      item[key]?.toString() ?? '';

  String _name(Map<String, dynamic> item) =>
      item['name']?.toString() ?? 'Listing tanpa nama';

  int _number(dynamic value) => int.tryParse('$value') ?? 0;

  String _price(Map<String, dynamic> item) {
    final value = int.tryParse('${item['price']}');
    if (value == null) return 'Harga tidak tersedia';
    return value == 0 ? 'Gratis' : rupiah(value);
  }

  String _reason(Map<String, dynamic> item) {
    final reason = _text(item, 'moderation_reason').trim();
    return reason.isNotEmpty ? reason : _text(item, 'takedown_reason');
  }

  List<Map<String, dynamic>> get _visibleListings {
    final query = _query.trim().toLowerCase();
    final items = listings.where((item) {
      final matches = '${_name(item)} ${_text(item, 'store')}'
          .toLowerCase()
          .contains(query);
      return matches &&
          !_deleted(item) &&
          (_filter == 'Semua' || _status(item) == _filter);
    }).toList();
    items.sort((a, b) {
      switch (_sort) {
        case 'Nama A–Z':
          return _name(a).toLowerCase().compareTo(_name(b).toLowerCase());
        case 'Stok terendah':
          return _number(a['stock']).compareTo(_number(b['stock']));
        default:
          return _number(b['id']).compareTo(_number(a['id']));
      }
    });
    return items;
  }

  @override
  void initState() {
    super.initState();
    fetchListings();
  }

  @override
  void didUpdateWidget(covariant AdminListingsPage oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (!oldWidget.isActive && widget.isActive) {
      fetchListings();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> fetchListings() async {
    if (_useDummy || !mounted) return;
    // Always start a fresh GET; older responses must not overwrite it.
    final requestId = ++_refreshRequestId;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final response = await _api.getListings();
      final items = ModerationParser.parseList(response);
      if (!mounted || requestId != _refreshRequestId) return;
      setState(() {
        listings.clear();
        listings.addAll(items);
      });
    } catch (e) {
      if (!mounted || requestId != _refreshRequestId) return;
      setState(() => _error = e);
    } finally {
      if (mounted && requestId == _refreshRequestId) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _moderate(
    Map<String, dynamic> item, {
    required bool restore,
  }) async {
    if (_isSubmitting ||
        _isLoading ||
        _deleted(item) ||
        restore != _removed(item)) {
      return;
    }
    setState(() => _isSubmitting = true);
    try {
      String? reason;
      if (restore) {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text('Pulihkan ${_name(item)}?'),
            content: const Text(
              'Status moderasi akan dihapus. Listing tidak otomatis kembali aktif di katalog. Mitra perlu mengaktifkannya kembali.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Batal'),
              ),
              AppButton(
                'Pulihkan',
                onPressed: () => Navigator.pop(dialogContext, true),
              ),
            ],
          ),
        );
        if (!mounted || confirmed != true) return;
      } else {
        reason = await showModalBottomSheet<String>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          constraints: const BoxConstraints(maxWidth: 600),
          builder: (_) =>
              _TakeDownSheet(name: _name(item), store: _text(item, 'store')),
        );
        if (!mounted || reason == null) return;
      }
      final id = _number(item['id']);
      if (_useDummy) {
        setState(() {
          item['taken_down'] = !restore;
          item['active'] = false;
          item['moderated_at'] = restore
              ? null
              : DateTime.now().toIso8601String();
          item['takedown_reason'] = restore ? '' : reason;
          item['moderation_reason'] = restore ? '' : reason;
        });
      } else {
        if (restore) {
          await _api.restoreListing(id);
        } else {
          await _api.takeDownListing(id, reason!);
        }
        if (!mounted) return;
        await fetchListings();
      }
      if (!mounted) return;
      showMessage(
        context,
        restore
            ? '${_name(item)} berhasil dipulihkan.'
            : '${_name(item)} berhasil diturunkan.',
      );
    } catch (e) {
      if (mounted) showMessage(context, e.toString());
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Widget _statusBadge(Map<String, dynamic> item) {
    final c = AppColors.of(context);
    final (bg, fg) = switch (_status(item)) {
      'Aktif' => (c.primaryTint, c.success),
      'Diturunkan' => (c.errorTint, c.error),
      _ => (c.surface2, c.textMuted),
    };
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.sm,
        vertical: AppSpace.xs,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Text(
        _status(item),
        style: Theme.of(context).textTheme.labelSmall?.copyWith(color: fg),
      ),
    );
  }

  Widget _stat(String label, int count, Color color) => Card(
    child: Padding(
      padding: const EdgeInsets.all(AppSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$count',
            style: AppText.mono.copyWith(fontSize: 28, color: color),
          ),
          const SizedBox(height: AppSpace.xs),
          Text(label, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    ),
  );

  Widget _photo(Map<String, dynamic> item) {
    final c = AppColors.of(context);
    final raw = _text(item, 'image').trim();
    final url = raw.isEmpty ? null : Uri.parse(ApiService.baseUrl).resolve(raw);
    final placeholder = Icon(
      Icons.fastfood_outlined,
      color: c.textMuted,
      size: 28,
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.sm),
      child: Container(
        width: 72,
        height: 72,
        color: c.surface2,
        child: url == null || !['http', 'https'].contains(url.scheme)
            ? placeholder
            : Image.network(
                url.toString(),
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => placeholder,
              ),
      ),
    );
  }

  String _pickup(Map<String, dynamic> item) {
    final raw = _text(item, 'pickup_end');
    final date = DateTime.tryParse(raw);
    if (date == null) return raw;
    final local = date.toLocal();
    return '${local.hour.toString().padLeft(2, '0')}.${local.minute.toString().padLeft(2, '0')}';
  }

  Future<void> _showDetails(Map<String, dynamic> item) async {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: 600),
      builder: (sheetContext) => SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(child: Text('Detail listing', style: t.headlineSmall)),
                IconButton(
                  onPressed: () => Navigator.pop(sheetContext),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.lg),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _photo(item),
                const SizedBox(width: AppSpace.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_name(item), style: t.titleLarge),
                      Text(_text(item, 'store'), style: t.bodyMedium),
                      const SizedBox(height: AppSpace.sm),
                      _statusBadge(item),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.lg),
            for (final (label, value) in <(String, String)>[
              ('Harga', _price(item)),
              ('Stok', '${item['stock'] ?? '–'} porsi'),
              ('Kategori', _text(item, 'category')),
              ('Batas ambil', _pickup(item)),
              ('Alamat', _text(item, 'address')),
              ('Pemilik', _text(item, 'owner_username')),
              ('Deskripsi', _text(item, 'description')),
              ('Alasan moderasi', _reason(item)),
            ])
              if (value.trim().isNotEmpty) ...[
                const Divider(),
                const SizedBox(height: AppSpace.sm),
                Text(label, style: t.bodySmall?.copyWith(color: c.textMuted)),
                Text(value, style: t.bodyLarge),
                const SizedBox(height: AppSpace.md),
              ],
            const SizedBox(height: AppSpace.lg),
            AppButton.secondary(
              'Tutup',
              expand: true,
              onPressed: () => Navigator.pop(sheetContext),
            ),
          ],
        ),
      ),
    );
  }

  Widget _listingCard(Map<String, dynamic> item) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final removed = _removed(item);
    final reason = _reason(item);
    final pickup = _pickup(item);
    final original = int.tryParse('${item['original_price']}');
    final price = int.tryParse('${item['price']}');
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _photo(item),
                const SizedBox(width: AppSpace.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_name(item), style: t.titleMedium),
                      Text(_text(item, 'store'), style: t.bodySmall),
                      const SizedBox(height: AppSpace.xs),
                      Wrap(
                        spacing: AppSpace.sm,
                        runSpacing: AppSpace.xs,
                        children: [
                          Text(
                            _price(item),
                            style: AppText.mono.copyWith(
                              fontSize: 14,
                              color: c.primary,
                            ),
                          ),
                          if (original != null &&
                              price != null &&
                              original > price &&
                              price > 0)
                            Text(
                              rupiah(original),
                              style: t.bodySmall?.copyWith(
                                decoration: TextDecoration.lineThrough,
                              ),
                            ),
                          Text(
                            'Stok ${item['stock'] ?? '–'} porsi',
                            style: t.bodySmall,
                          ),
                        ],
                      ),
                      if (pickup.isNotEmpty)
                        Text('Ambil s.d. $pickup', style: t.bodySmall),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Detail listing',
                  onPressed: () => _showDetails(item),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
            if (removed && reason.isNotEmpty) ...[
              const SizedBox(height: AppSpace.md),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AppSpace.md),
                decoration: BoxDecoration(
                  color: c.errorTint,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Text(
                  'Alasan: $reason',
                  style: t.bodySmall?.copyWith(color: c.error),
                ),
              ),
            ],
            const SizedBox(height: AppSpace.md),
            const Divider(),
            const SizedBox(height: AppSpace.sm),
            Row(
              children: [
                _statusBadge(item),
                const Spacer(),
                SizedBox(
                  width: 128,
                  child: removed
                      ? AppButton(
                          'Pulihkan',
                          expand: true,
                          onPressed: _isSubmitting
                              ? null
                              : () => _moderate(item, restore: true),
                        )
                      : AppButton.destructive(
                          'Turunkan',
                          expand: true,
                          onPressed: _isSubmitting
                              ? null
                              : () => _moderate(item, restore: false),
                        ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    if (_isLoading) return const StateView.loading();
    if (_error != null) {
      final error = _error;
      if (error is ApiException) {
        return LoadError(error, onRetry: fetchListings);
      }
      return StateView.error(
        message: error.toString(),
        onAction: fetchListings,
      );
    }
    final visible = _visibleListings;
    final total = listings.where((item) => !_deleted(item)).length;
    return RefreshIndicator(
      onRefresh: fetchListings,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(AppSpace.lg),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text('Listing publik', style: t.headlineSmall),
                  ),
                  IconButton(
                    tooltip: 'Muat ulang',
                    onPressed: _isSubmitting ? null : fetchListings,
                    icon: const Icon(Icons.refresh),
                  ),
                ],
              ),
              Text(
                'Pantau listing makanan. Turunkan listing yang perlu dimoderasi atau pulihkan listing yang telah diturunkan.',
                style: t.bodyMedium?.copyWith(color: c.textMuted),
              ),
              const SizedBox(height: AppSpace.lg),
              Row(
                children: [
                  Expanded(
                    child: _stat(
                      'Listing aktif',
                      listings.where(_active).length,
                      c.success,
                    ),
                  ),
                  const SizedBox(width: AppSpace.md),
                  Expanded(
                    child: _stat(
                      'Diturunkan',
                      listings
                          .where((item) => !_deleted(item) && _removed(item))
                          .length,
                      c.error,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.xl),
              TextField(
                controller: _searchController,
                onChanged: (value) => setState(() => _query = value),
                decoration: InputDecoration(
                  hintText: 'Cari listing atau toko…',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Hapus pencarian',
                          icon: const Icon(Icons.close),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _query = '');
                          },
                        ),
                ),
              ),
              const SizedBox(height: AppSpace.md),
              Wrap(
                spacing: AppSpace.sm,
                runSpacing: AppSpace.xs,
                children: [
                  for (final label in [
                    'Semua',
                    'Aktif',
                    'Diturunkan',
                    'Nonaktif',
                  ])
                    AppChip(
                      label,
                      selected: _filter == label,
                      onSelected: (_) => setState(() => _filter = label),
                    ),
                ],
              ),
              const SizedBox(height: AppSpace.sm),
              Wrap(
                spacing: AppSpace.md,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    '${visible.length} dari $total listing${_useDummy ? ' · Data demo' : ''}',
                    style: t.bodySmall,
                  ),
                  DropdownButton<String>(
                    value: _sort,
                    items: [
                      for (final label in [
                        'Terbaru',
                        'Nama A–Z',
                        'Stok terendah',
                      ])
                        DropdownMenuItem(
                          value: label,
                          child: Text('Urut: $label', style: t.bodySmall),
                        ),
                    ],
                    onChanged: (value) {
                      if (value != null) setState(() => _sort = value);
                    },
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.md),
              if (visible.isEmpty)
                StateView(
                  icon: Icons.search_off,
                  title: 'Tidak ada listing yang cocok',
                  message: 'Coba kata pencarian atau filter lain.',
                  action: 'Reset filter',
                  onAction: () {
                    _searchController.clear();
                    setState(() {
                      _query = '';
                      _filter = 'Semua';
                    });
                  },
                )
              else
                for (final item in visible) ...[
                  _listingCard(item),
                  const SizedBox(height: AppSpace.md),
                ],
            ],
          ),
        ),
      ),
    );
  }
}

class _TakeDownSheet extends StatefulWidget {
  const _TakeDownSheet({required this.name, required this.store});
  final String name;
  final String store;

  @override
  State<_TakeDownSheet> createState() => _TakeDownSheetState();
}

class _TakeDownSheetState extends State<_TakeDownSheet> {
  final _controller = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _confirmed = false;
  static const _reasons = [
    'Makanan tidak layak konsumsi',
    'Informasi listing tidak sesuai',
    'Listing melanggar ketentuan platform',
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Turunkan ${widget.name}?', style: t.headlineSmall),
              const SizedBox(height: AppSpace.sm),
              Text(widget.store, style: t.bodySmall),
              const SizedBox(height: AppSpace.md),
              Container(
                padding: const EdgeInsets.all(AppSpace.md),
                decoration: BoxDecoration(
                  color: c.errorTint,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.warning_amber_rounded, color: c.error),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: Text(
                        'Listing akan disembunyikan dari katalog dan seluruh pesanan aktif akan dibatalkan.',
                        style: t.bodyMedium?.copyWith(color: c.error),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpace.lg),
              Text('Alasan cepat', style: t.titleMedium),
              const SizedBox(height: AppSpace.sm),
              Wrap(
                spacing: AppSpace.sm,
                runSpacing: AppSpace.xs,
                children: [
                  for (final reason in _reasons)
                    AppChip(
                      reason,
                      selected: _controller.text == reason,
                      onSelected: (_) =>
                          setState(() => _controller.text = reason),
                    ),
                ],
              ),
              const SizedBox(height: AppSpace.lg),
              AppInput(
                label: 'Alasan diturunkan *',
                controller: _controller,
                hint: 'Jelaskan alasan moderasi…',
                maxLines: 4,
                maxLength: 300,
                onChanged: (_) => setState(() {}),
                validator: (value) {
                  if ((value ?? '').trim().length < 20) {
                    return 'Alasan wajib minimal 20 karakter.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppSpace.sm),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _confirmed,
                onChanged: (value) =>
                    setState(() => _confirmed = value ?? false),
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text(
                  'Saya telah meninjau listing dan memahami dampak tindakan ini.',
                ),
              ),
              const SizedBox(height: AppSpace.lg),
              AppButton.destructive(
                'Turunkan listing',
                expand: true,
                onPressed: !_confirmed
                    ? null
                    : () {
                        if (_formKey.currentState!.validate()) {
                          Navigator.pop(context, _controller.text.trim());
                        }
                      },
              ),
              const SizedBox(height: AppSpace.sm),
              AppButton.secondary(
                'Batal',
                expand: true,
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
