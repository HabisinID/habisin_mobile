import 'package:flutter/material.dart';

import '../../core/services/api_service.dart';
import '../../core/theme.dart';
import '../../core/widgets/components.dart';
import 'moderation_api.dart';
import 'moderation_config.dart';
import 'moderation_parser.dart';

class PartnerApprovalPage extends StatefulWidget {
  const PartnerApprovalPage({super.key, this.isActive = true});

  final bool isActive;

  @override
  State<PartnerApprovalPage> createState() => _PartnerApprovalPageState();
}

class _PartnerApprovalPageState extends State<PartnerApprovalPage> {
  final ModerationApi _api = ModerationApi();
  static const bool _useDummy = ModerationConfig.useDummy;
  int _refreshRequestId = 0;
  bool _isLoading = false;
  bool _isSubmitting = false;
  Object? _error;
  int? _selectedId;

  final List<Map<String, dynamic>> partners = _useDummy
      ? [
          {
            'id': 1,
            'name': 'Budi Santoso',
            'username': 'budi123',
            'email': 'budi@example.com',
            'status': 'pending',
            'requested_at': DateTime.now()
                .subtract(const Duration(hours: 21))
                .toIso8601String(),
          },
          {
            'id': 2,
            'name': 'Andi Pratama',
            'username': 'andi123',
            'email': 'andi@example.com',
            'status': 'pending',
            'requested_at': DateTime.now()
                .subtract(const Duration(hours: 11))
                .toIso8601String(),
          },
        ]
      : [];

  DateTime? _requested(Map<String, dynamic> partner) =>
      DateTime.tryParse('${partner['requested_at'] ?? ''}');

  List<Map<String, dynamic>> get _pending {
    final result = partners.where((p) => p['status'] == 'pending').toList();
    result.sort((a, b) {
      final first = _requested(a);
      final second = _requested(b);
      if (first == null) return second == null ? 0 : 1;
      if (second == null) return -1;
      return first.compareTo(second);
    });
    return result;
  }

  Map<String, dynamic> _store(Map<String, dynamic> partner) {
    final value = partner['store'];
    return value is Map ? Map<String, dynamic>.from(value) : {};
  }

  String _name(Map<String, dynamic> partner) {
    for (final value in [
      _store(partner)['name'],
      partner['name'],
      partner['username'],
    ]) {
      if (value != null && value.toString().trim().isNotEmpty) {
        return value.toString();
      }
    }
    return 'Mitra';
  }

  String _initials(String name) => name
      .trim()
      .split(RegExp(r'\s+'))
      .take(2)
      .map((part) => part.isEmpty ? '' : part.characters.first.toUpperCase())
      .join();

  String _waiting(Map<String, dynamic> partner) {
    final requested = _requested(partner);
    if (requested == null) return 'Waktu tunggu tidak tersedia';
    final minutes = DateTime.now().difference(requested).inMinutes;
    if (minutes < 1) return 'Baru mendaftar';
    if (minutes >= 1440) {
      return 'Menunggu ${minutes ~/ 1440} hari ${minutes % 1440 ~/ 60} jam';
    }
    if (minutes >= 60) return 'Menunggu ${minutes ~/ 60} jam';
    return 'Menunggu $minutes mnt';
  }

  String _date(Map<String, dynamic> partner) {
    final date = _requested(partner)?.toUtc().add(const Duration(hours: 7));
    if (date == null) return '—';
    const months = [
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
    ];
    String two(int value) => value.toString().padLeft(2, '0');
    return '${date.day} ${months[date.month - 1]} ${date.year}, ${two(date.hour)}.${two(date.minute)} WIB';
  }

  @override
  void initState() {
    super.initState();
    fetchPartners();
  }

  @override
  void didUpdateWidget(covariant PartnerApprovalPage oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (!oldWidget.isActive && widget.isActive) {
      fetchPartners();
    }
  }

  Future<void> fetchPartners() async {
    if (_useDummy || !mounted) return;
    // Always start a fresh GET; older responses must not overwrite it.
    final requestId = ++_refreshRequestId;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final response = await _api.getPartners();
      final data = ModerationParser.parseList(response);
      if (!mounted || requestId != _refreshRequestId) return;
      setState(() {
        partners.clear();
        partners.addAll(data);
        if (!_pending.any((p) => p['id'] == _selectedId)) _selectedId = null;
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

  Future<void> _review(Map<String, dynamic> partner, {String? reason}) async {
    if (_isSubmitting || partner['status'] != 'pending') return;
    final id = partner['id'] as int;
    final name = _name(partner);
    final approved = reason == null;
    setState(() => _isSubmitting = true);
    try {
      if (!_useDummy) {
        if (reason == null) {
          await _api.approvePartner(id);
        } else {
          await _api.rejectPartner(id, reason);
        }
      }
      if (!mounted) return;
      setState(() {
        partner['status'] = approved ? 'approved' : 'rejected';
        if (reason != null) partner['reason'] = reason;
        _selectedId = null;
      });
      showMessage(context, '$name ${approved ? 'disetujui' : 'ditolak'}');
      if (!_useDummy) await fetchPartners();
    } catch (e) {
      if (!mounted) return;
      showMessage(context, e.toString());
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> rejectPartner(Map<String, dynamic> partner) async {
    if (_isSubmitting) return;
    final reason = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _RejectPartnerSheet(name: _name(partner)),
    );
    if (!mounted || reason == null) return;
    await _review(partner, reason: reason);
  }

  Widget _avatar(Map<String, dynamic> partner, {double radius = 22}) {
    final c = AppColors.of(context);
    return CircleAvatar(
      radius: radius,
      backgroundColor: c.primaryTint,
      foregroundColor: c.primary,
      child: Text(
        _initials(_name(partner)),
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
    );
  }

  Widget _waitLabel(Map<String, dynamic> partner) {
    final c = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.sm,
        vertical: AppSpace.xs,
      ),
      decoration: BoxDecoration(
        color: c.urgencyTint,
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Text(
        _waiting(partner),
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: c.urgencyText),
      ),
    );
  }

  Widget _queueCard(Map<String, dynamic> partner, bool selected) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final store = _store(partner);
    final subtitle = [
      store['category'],
      store['neighborhood'],
    ].where((v) => v != null && v.toString().trim().isNotEmpty).join(' · ');
    return Card(
      shape: RoundedRectangleBorder(
        side: BorderSide(color: selected ? c.primary : c.divider),
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: _isSubmitting
            ? null
            : () => setState(() => _selectedId = partner['id'] as int),
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.lg),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _avatar(partner),
              const SizedBox(width: AppSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_name(partner), style: t.titleMedium),
                    Text(
                      subtitle.isEmpty
                          ? '@${partner['username'] ?? '—'}'
                          : subtitle,
                      style: t.bodySmall,
                    ),
                    const SizedBox(height: AppSpace.sm),
                    Text(_date(partner), style: t.bodySmall),
                    const SizedBox(height: AppSpace.sm),
                    _waitLabel(partner),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: c.textMuted),
            ],
          ),
        ),
      ),
    );
  }

  Widget _queue(
    List<Map<String, dynamic>> pending,
    Map<String, dynamic>? selected,
  ) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    return RefreshIndicator(
      onRefresh: fetchPartners,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpace.lg),
        children: [
          SectionHeader(
            'Pendaftaran mitra',
            action: _useDummy ? null : 'Muat ulang',
            onAction: _isSubmitting ? null : fetchPartners,
          ),
          const SizedBox(height: AppSpace.xs),
          Text('Tinjau dalam 1×24 jam · urut terlama dulu', style: t.bodySmall),
          const SizedBox(height: AppSpace.xl),
          Row(
            children: [
              Expanded(child: Text('Menunggu ditinjau', style: t.titleMedium)),
              Text(
                '${pending.length}',
                style: AppText.mono.copyWith(fontSize: 28, color: c.warning),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.md),
          if (pending.isEmpty)
            const StateView(
              icon: Icons.check_circle_outline,
              title: 'Antrean kosong',
              message: 'Semua pendaftaran sudah ditinjau.',
            ),
          for (final partner in pending) ...[
            _queueCard(partner, selected?['id'] == partner['id']),
            const SizedBox(height: AppSpace.md),
          ],
          if (_useDummy) Text('Data demo', style: t.bodySmall),
        ],
      ),
    );
  }

  Widget _field(String label, dynamic value) {
    final t = Theme.of(context).textTheme;
    final text = value?.toString().trim() ?? '';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: t.bodySmall),
          const SizedBox(height: AppSpace.xs),
          Text(text.isEmpty ? 'Tidak tersedia' : text, style: t.bodyMedium),
        ],
      ),
    );
  }

  Widget _detail(
    Map<String, dynamic> partner,
    List<Map<String, dynamic>> pending, {
    required bool wide,
  }) {
    final t = Theme.of(context).textTheme;
    final store = _store(partner);
    final hours = [
      store['opening_time'],
      store['closing_time'],
    ].where((v) => v != null && v.toString().isNotEmpty).join(' – ');
    final position = pending.indexWhere((p) => p['id'] == partner['id']) + 1;
    return ListView(
      padding: const EdgeInsets.all(AppSpace.lg),
      children: [
        Row(
          children: [
            if (!wide)
              IconButton(
                tooltip: 'Kembali ke antrean',
                onPressed: _isSubmitting
                    ? null
                    : () => setState(() => _selectedId = null),
                icon: const Icon(Icons.arrow_back),
              ),
            Expanded(child: Text('Detail pendaftaran', style: t.titleLarge)),
          ],
        ),
        const SizedBox(height: AppSpace.sm),
        Wrap(
          spacing: AppSpace.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('$position dari ${pending.length}', style: t.bodySmall),
            _waitLabel(partner),
          ],
        ),
        const SizedBox(height: AppSpace.lg),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _avatar(partner, radius: 26),
                    const SizedBox(width: AppSpace.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_name(partner), style: t.titleLarge),
                          Text(
                            'Didaftarkan ${_date(partner)}',
                            style: t.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.lg),
                const Divider(),
                _field('Pemilik', partner['name']),
                const Divider(),
                _field(
                  'Username',
                  partner['username'] == null
                      ? null
                      : '@${partner['username']}',
                ),
                const Divider(),
                _field('Email', partner['email']),
                if (store.isNotEmpty) ...[
                  const Divider(),
                  _field('Kategori', store['category']),
                  const Divider(),
                  _field('Alamat', store['address']),
                  const Divider(),
                  _field('Jam buka', hours),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpace.xl),
        const SectionHeader('Dokumen & lokasi'),
        const SizedBox(height: AppSpace.sm),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Dokumen belum tersedia melalui API.', style: t.bodySmall),
                if (store['latitude'] != null && store['longitude'] != null)
                  _field(
                    'Koordinat toko',
                    '${store['latitude']}, ${store['longitude']}',
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpace.xl),
        AppButton(
          'Setujui',
          expand: true,
          icon: Icons.check,
          onPressed: _isSubmitting ? null : () => _review(partner),
        ),
        const SizedBox(height: AppSpace.sm),
        AppButton.destructive(
          'Tolak',
          expand: true,
          icon: Icons.close,
          onPressed: _isSubmitting ? null : () => rejectPartner(partner),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const StateView.loading();
    if (_error != null) {
      final error = _error;
      if (error is ApiException) {
        return LoadError(error, onRetry: fetchPartners);
      }
      return StateView.error(
        message: error.toString(),
        onAction: fetchPartners,
      );
    }
    final pending = _pending;
    Map<String, dynamic>? selected;
    for (final partner in pending) {
      if (partner['id'] == _selectedId) {
        selected = partner;
        break;
      }
    }
    final selection = selected;
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= wideBreakpoint;
        if (!wide) {
          return selection == null
              ? _queue(pending, null)
              : _detail(selection, pending, wide: false);
        }
        final current = selection ?? (pending.isEmpty ? null : pending.first);
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1200),
            child: Row(
              children: [
                Expanded(child: _queue(pending, current)),
                const VerticalDivider(width: 1),
                Expanded(
                  child: current == null
                      ? const StateView(
                          icon: Icons.how_to_reg_outlined,
                          title: 'Tidak ada pendaftaran untuk ditinjau',
                        )
                      : _detail(current, pending, wide: true),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _RejectPartnerSheet extends StatefulWidget {
  const _RejectPartnerSheet({required this.name});
  final String name;

  @override
  State<_RejectPartnerSheet> createState() => _RejectPartnerSheetState();
}

class _RejectPartnerSheetState extends State<_RejectPartnerSheet> {
  final _controller = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  static const _reasons = [
    'Foto etalase kurang jelas, mohon unggah ulang foto yang lebih terang.',
    'Alamat toko belum lengkap, mohon lengkapi alamat pendaftaran.',
    'Informasi pendaftaran belum lengkap, mohon periksa dan lengkapi kembali.',
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = AppColors.of(context);
    final length = _controller.text.trim().characters.length;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          AppSpace.lg,
          AppSpace.sm,
          AppSpace.lg,
          AppSpace.lg + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Tolak pendaftaran ${widget.name}?',
                    style: t.titleLarge,
                  ),
                  const SizedBox(height: AppSpace.sm),
                  Text(
                    'Tulis alasan yang jelas agar mitra tahu apa yang harus diperbaiki.',
                    style: t.bodyMedium,
                  ),
                  const SizedBox(height: AppSpace.lg),
                  Text('Alasan cepat', style: t.labelMedium),
                  const SizedBox(height: AppSpace.sm),
                  Wrap(
                    spacing: AppSpace.sm,
                    runSpacing: AppSpace.xs,
                    children: [
                      for (final (index, label) in [
                        'Foto kurang jelas',
                        'Alamat belum lengkap',
                        'Data belum lengkap',
                      ].indexed)
                        AppChip(
                          label,
                          selected: _controller.text == _reasons[index],
                          onSelected: (_) {
                            setState(() => _controller.text = _reasons[index]);
                            _formKey.currentState?.validate();
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.lg),
                  AppInput(
                    label: 'Alasan penolakan *',
                    controller: _controller,
                    hint: 'Contoh: Foto etalase terlalu gelap, mohon unggah ulang.',
                    maxLines: 4,
                    onChanged: (_) => setState(() {}),
                    validator: (value) {
                      if ((value ?? '').trim().characters.length < 20) {
                        return 'Tulis minimal 20 karakter agar mitra tahu yang harus diperbaiki.';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: AppSpace.xs),
                  Row(
                    children: [
                      Expanded(
                        child: Text('Minimal 20 karakter', style: t.bodySmall),
                      ),
                      Text(
                        '$length/20',
                        style: t.bodySmall?.copyWith(
                          color: length >= 20 ? c.success : c.textMuted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.xl),
                  AppButton.destructive(
                    'Tolak pendaftaran',
                    expand: true,
                    onPressed: length < 20
                        ? null
                        : () {
                            if (!_formKey.currentState!.validate()) return;
                            Navigator.pop(context, _controller.text.trim());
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
        ),
      ),
    );
  }
}
