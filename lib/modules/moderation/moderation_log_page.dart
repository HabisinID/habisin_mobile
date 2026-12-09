import 'package:flutter/material.dart';

import '../../core/services/api_service.dart';
import '../../core/theme.dart';
import '../../core/widgets/components.dart';
import 'moderation_api.dart';
import 'moderation_config.dart';
import 'moderation_parser.dart';

class ModerationLogPage extends StatefulWidget {
  const ModerationLogPage({super.key, this.isActive = true});

  final bool isActive;

  @override
  State<ModerationLogPage> createState() => _ModerationLogPageState();
}

class _ModerationLogPageState extends State<ModerationLogPage> {
  final ModerationApi _api = ModerationApi();

  static const bool _useDummy = ModerationConfig.useDummy;

  int _refreshRequestId = 0;
  bool _isLoading = false;
  bool _isSubmitting = false;
  Object? _error;
  int _nextId = 3;
  String _query = '';
  final _searchController = TextEditingController();
  String _actionFilter = 'all';
  int _days = 0;
  bool _newestFirst = true;

  static const _actions = [
    'APPROVE_PARTNER',
    'REJECT_PARTNER',
    'TAKEDOWN_LISTING',
    'RESTORE_LISTING',
  ];

  final List<Map<String, dynamic>> logs = _useDummy
      ? [
          {
            'id': 1,
            'admin_username': 'admin',
            'action_type': 'APPROVE_PARTNER',
            'target_name': 'Budi Santoso',
            'reason': 'Pendaftaran mitra disetujui',
            'created_at': '2026-12-07 10:00',
          },
          {
            'id': 2,
            'admin_username': 'admin',
            'action_type': 'TAKEDOWN_LISTING',
            'target_name': 'Roti Cokelat',
            'reason': 'Makanan tidak layak konsumsi',
            'created_at': '2026-12-07 10:30',
          },
        ]
      : [];

  Future<void> fetchLogs() async {
    if (_useDummy || !mounted) return;
    // Always start a fresh GET; older responses must not overwrite it.
    final requestId = ++_refreshRequestId;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final response = await _api.getLogs();

      final items = ModerationParser.parseList(response);

      if (!mounted || requestId != _refreshRequestId) {
        return;
      }

      setState(() {
        logs.clear();
        logs.addAll(items);
      });
    } catch (e) {
      if (!mounted || requestId != _refreshRequestId) {
        return;
      }

      setState(() {
        _error = e;
      });
    } finally {
      if (mounted && requestId == _refreshRequestId) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  String actionLabel(String action) {
    switch (action) {
      case 'APPROVE_PARTNER':
        return 'Setujui';
      case 'REJECT_PARTNER':
        return 'Tolak';
      case 'TAKEDOWN_LISTING':
        return 'Turunkan';
      case 'RESTORE_LISTING':
        return 'Pulihkan';
      default:
        return action;
    }
  }

  Future<void> showLogForm({Map<String, dynamic>? log}) async {
    if (_isSubmitting) {
      return;
    }
    final formKey = GlobalKey<FormState>();

    final existingLog = log == null ? null : Map<String, dynamic>.of(log);
    final int? selectedId = existingLog == null
        ? null
        : existingLog['id'] as int;

    String actionType = existingLog?['action_type'] ?? 'APPROVE_PARTNER';

    String targetName = existingLog?['target_name'] ?? '';
    String reason = existingLog?['reason'] ?? '';
    final originalAction = actionType;
    final originalTarget = targetName.trim();
    final originalReason = reason.trim();

    final result = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (sheetContext) {
        final t = Theme.of(sheetContext).textTheme;
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            AppSpace.lg,
            AppSpace.sm,
            AppSpace.lg,
            AppSpace.xl + MediaQuery.viewInsetsOf(sheetContext).bottom,
          ),
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  selectedId == null ? 'Tambah catatan' : 'Sunting catatan',
                  style: t.headlineSmall,
                ),
                const SizedBox(height: AppSpace.sm),
                Text(
                  selectedId == null
                      ? 'Catat keputusan moderasi di luar aplikasi.'
                      : 'Perubahan catatan tidak mengubah status mitra atau listing.',
                  style: t.bodyMedium,
                ),
                const SizedBox(height: AppSpace.xl),
                DropdownButtonFormField<String>(
                  initialValue: actionType,
                  decoration: const InputDecoration(
                    labelText: 'Jenis tindakan',
                  ),
                  isExpanded: true,
                  items: [
                    for (final action in {..._actions, actionType})
                      DropdownMenuItem(
                        value: action,
                        child: Text(actionLabel(action)),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      actionType = value;
                    }
                  },
                ),
                const SizedBox(height: AppSpace.lg),
                Text('Nama target', style: t.labelMedium),
                const SizedBox(height: AppSpace.xs),
                TextFormField(
                  initialValue: targetName,
                  maxLength: 255,
                  decoration: const InputDecoration(
                    hintText: 'Nama mitra atau listing',
                  ),
                  onChanged: (value) => targetName = value,
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Nama target wajib diisi';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: AppSpace.md),
                Text('Alasan moderasi', style: t.labelMedium),
                const SizedBox(height: AppSpace.xs),
                TextFormField(
                  initialValue: reason,
                  maxLines: 4,
                  maxLength: 300,
                  decoration: const InputDecoration(
                    hintText: 'Tuliskan alasan moderasi',
                    helperText: 'Minimal 20 karakter',
                  ),
                  onChanged: (value) => reason = value,
                  validator: (value) {
                    final text = (value ?? '').trim();
                    if (existingLog != null && text == originalReason) {
                      return null;
                    }
                    final length = text.characters.length;
                    if (length < 20) {
                      return 'Alasan minimal 20 karakter';
                    }
                    if (length > 300) {
                      return 'Alasan maksimal 300 karakter';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: AppSpace.lg),
                Row(
                  children: [
                    Expanded(
                      child: AppButton.secondary(
                        'Batal',
                        onPressed: () => Navigator.pop(sheetContext),
                      ),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: AppButton(
                        'Simpan',
                        onPressed: () {
                          if (!formKey.currentState!.validate()) {
                            return;
                          }
                          if (_isLoading || _isSubmitting) {
                            showMessage(
                              sheetContext,
                              'Data sedang dimuat ulang. Silakan coba lagi.',
                            );
                            return;
                          }
                          if (selectedId != null &&
                              !logs.any((item) => item['id'] == selectedId)) {
                            showMessage(
                              sheetContext,
                              'Catatan tidak lagi tersedia.',
                            );
                            return;
                          }
                          Navigator.pop(sheetContext, <String, dynamic>{
                            if (selectedId == null ||
                                actionType != originalAction)
                              'action_type': actionType,
                            if (selectedId == null ||
                                targetName.trim() != originalTarget)
                              'target_name': targetName.trim(),
                            if (selectedId == null ||
                                reason.trim() != originalReason)
                              'reason': reason.trim(),
                          });
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );

    if (!mounted || result == null || _isSubmitting) {
      return;
    }

    if (result.isEmpty) return;
    final currentIndex = selectedId == null
        ? -1
        : logs.indexWhere((item) => item['id'] == selectedId);
    if (_useDummy && selectedId != null && currentIndex == -1) {
      showMessage(context, 'Catatan tidak lagi tersedia.');
      return;
    }

    if (_useDummy) {
      setState(() {
        if (selectedId == null) {
          logs.insert(0, {
            'id': _nextId++,
            'admin_username': 'admin',
            'created_at': DateTime.now().toString(),
            ...result,
          });
        } else {
          logs[currentIndex].addAll(result);
        }
      });
      showMessage(
        context,
        selectedId == null ? 'Catatan ditambahkan' : 'Catatan diperbarui',
      );
      return;
    }

    setState(() {
      _isSubmitting = true;
    });

    try {
      if (selectedId == null) {
        await _api.createLog(result);
      } else {
        await _api.updateLog(selectedId, result);
      }

      if (!mounted) {
        return;
      }

      showMessage(
        context,
        selectedId == null ? 'Catatan ditambahkan' : 'Catatan diperbarui',
      );
      await fetchLogs();
    } catch (e) {
      if (!mounted) {
        return;
      }

      showMessage(context, e.toString());
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  Future<void> deleteLog(Map<String, dynamic> log) async {
    if (_isSubmitting) {
      return;
    }
    final selectedLog = Map<String, dynamic>.of(log);
    final int selectedId = selectedLog['id'] as int;
    String confirmation = '';
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Hapus catatan ini?'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Catatan untuk ${selectedLog['target_name']} akan dihapus. Status mitra atau listing tidak berubah. Tindakan ini tidak dapat dibatalkan.',
                ),
                const SizedBox(height: AppSpace.lg),
                AppInput(
                  label: 'Ketik HAPUS untuk konfirmasi',
                  hint: 'HAPUS',
                  onChanged: (value) =>
                      setDialogState(() => confirmation = value),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Batal'),
            ),
            AppButton.destructive(
              'Hapus catatan',
              onPressed: confirmation == 'HAPUS'
                  ? () => Navigator.pop(dialogContext, true)
                  : null,
            ),
          ],
        ),
      ),
    );

    if (!mounted || result != true || _isSubmitting) {
      return;
    }

    if (_isLoading) {
      showMessage(context, 'Data sedang dimuat ulang. Silakan coba lagi.');
      return;
    }
    final currentIndex = logs.indexWhere((item) => item['id'] == selectedId);
    if (currentIndex == -1) {
      showMessage(context, 'Catatan tidak lagi tersedia.');
      return;
    }

    if (_useDummy) {
      setState(() {
        logs.removeAt(currentIndex);
      });
      showMessage(context, 'Catatan dihapus');
      return;
    }

    setState(() {
      _isSubmitting = true;
    });

    try {
      await _api.deleteLog(selectedId);

      if (!mounted) {
        return;
      }

      showMessage(context, 'Catatan dihapus');
      await fetchLogs();
    } catch (e) {
      if (!mounted) {
        return;
      }

      showMessage(context, e.toString());
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  @override
  void initState() {
    super.initState();
    fetchLogs();
  }

  @override
  void didUpdateWidget(covariant ModerationLogPage oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (!oldWidget.isActive && widget.isActive) {
      fetchLogs();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  DateTime? _date(Map<String, dynamic> log) =>
      DateTime.tryParse('${log['created_at'] ?? ''}')?.toLocal();

  String _dateLabel(Map<String, dynamic> log) {
    final date = _date(log);
    if (date == null) {
      return 'Waktu tidak tersedia';
    }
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
    final hour = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');
    return '${date.day} ${months[date.month - 1]} ${date.year} · $hour.$minute';
  }

  List<int> get _visibleIndices {
    final query = _query.trim().toLowerCase();
    final cutoff = DateTime.now().subtract(Duration(days: _days));
    final indices = <int>[];
    for (var i = 0; i < logs.length; i++) {
      final log = logs[i];
      final date = _date(log);
      final matchesQuery = [
        'target_name',
        'admin_username',
        'reason',
      ].any((key) => '${log[key] ?? ''}'.toLowerCase().contains(query));
      if (matchesQuery &&
          (_actionFilter == 'all' || log['action_type'] == _actionFilter) &&
          (_days == 0 || (date != null && !date.isBefore(cutoff)))) {
        indices.add(i);
      }
    }
    indices.sort((a, b) {
      final first = _date(logs[a]);
      final second = _date(logs[b]);
      if (first == null && second == null) {
        return a.compareTo(b);
      }
      if (first == null) {
        return 1;
      }
      if (second == null) {
        return -1;
      }
      final order = first.compareTo(second);
      return _newestFirst ? -order : order;
    });
    return indices;
  }

  Widget _actionBadge(String action) {
    final c = AppColors.of(context);
    final (bg, fg) = switch (action) {
      'APPROVE_PARTNER' => (c.primaryTint, c.success),
      'REJECT_PARTNER' => (c.errorTint, c.error),
      'TAKEDOWN_LISTING' => (c.errorTint, c.error),
      'RESTORE_LISTING' => (c.primaryTint, c.primary),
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
        actionLabel(action),
        style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w700),
      ),
    );
  }

  Widget _logCard(int index) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final log = logs[index];
    final action = '${log['action_type'] ?? ''}';
    final admin = '${log['admin_username'] ?? 'Admin tidak tersedia'}';
    final initials = admin.trim().isEmpty
        ? '?'
        : admin.trim().characters.take(2).join().toUpperCase();
    final type = switch (action) {
      'APPROVE_PARTNER' || 'REJECT_PARTNER' => 'Mitra',
      'TAKEDOWN_LISTING' || 'RESTORE_LISTING' => 'Listing',
      _ => 'Moderasi',
    };
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpace.md),
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Flexible(child: _actionBadge(action)),
                const Spacer(),
                Flexible(
                  child: Text(
                    _dateLabel(log),
                    textAlign: TextAlign.end,
                    style: t.bodySmall,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.md),
            Text(
              '${log['target_name'] ?? 'Target tidak tersedia'}',
              style: t.titleMedium,
            ),
            Text(type, style: t.bodySmall),
            const SizedBox(height: AppSpace.sm),
            Text('${log['reason'] ?? ''}', style: t.bodyMedium),
            const SizedBox(height: AppSpace.md),
            const Divider(),
            const SizedBox(height: AppSpace.xs),
            Row(
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: c.primaryTint,
                  child: Text(
                    initials,
                    style: t.labelSmall?.copyWith(color: c.primary),
                  ),
                ),
                const SizedBox(width: AppSpace.sm),
                Expanded(child: Text(admin, style: t.bodySmall)),
                IconButton(
                  tooltip: 'Sunting catatan',
                  onPressed: _isSubmitting ? null : () => showLogForm(log: log),
                  icon: Icon(Icons.edit_outlined, color: c.primary),
                ),
                IconButton(
                  tooltip: 'Hapus catatan',
                  onPressed: _isSubmitting ? null : () => deleteLog(log),
                  icon: Icon(Icons.delete_outline, color: c.error),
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
    if (_isLoading) {
      return const StateView.loading();
    }
    if (_error != null) {
      final error = _error;
      if (error is ApiException) {
        return LoadError(error, onRetry: fetchLogs);
      }
      return StateView.error(message: error.toString(), onAction: fetchLogs);
    }
    final t = Theme.of(context).textTheme;
    final c = AppColors.of(context);
    final indices = _visibleIndices;
    return RefreshIndicator(
      onRefresh: fetchLogs,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpace.lg),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1000),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text('Log moderasi', style: t.headlineSmall),
                      ),
                      IconButton(
                        tooltip: 'Muat ulang',
                        onPressed: _isSubmitting ? null : fetchLogs,
                        icon: const Icon(Icons.refresh),
                      ),
                      AppButton(
                        'Catatan',
                        icon: Icons.add,
                        onPressed: _isSubmitting ? null : () => showLogForm(),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.sm),
                  Text(
                    _useDummy
                        ? 'Data demo moderasi. Tambah catatan manual untuk keputusan di luar aplikasi.'
                        : 'Tindakan moderasi tercatat otomatis oleh backend. Tambah catatan manual untuk keputusan di luar aplikasi.',
                    style: t.bodyMedium?.copyWith(color: c.textMuted),
                  ),
                  const SizedBox(height: AppSpace.xl),
                  TextField(
                    controller: _searchController,
                    onChanged: (value) => setState(() => _query = value),
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      hintText: 'Cari target, admin, atau alasan…',
                    ),
                  ),
                  const SizedBox(height: AppSpace.md),
                  Wrap(
                    spacing: AppSpace.sm,
                    runSpacing: AppSpace.xs,
                    children: [
                      AppChip(
                        'Semua',
                        selected: _actionFilter == 'all',
                        onSelected: (_) =>
                            setState(() => _actionFilter = 'all'),
                      ),
                      for (final action in _actions)
                        AppChip(
                          actionLabel(action),
                          selected: _actionFilter == action,
                          onSelected: (_) =>
                              setState(() => _actionFilter = action),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.md),
                  Wrap(
                    spacing: AppSpace.lg,
                    runSpacing: AppSpace.sm,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      DropdownButton<bool>(
                        value: _newestFirst,
                        items: const [
                          DropdownMenuItem(
                            value: true,
                            child: Text('Terbaru dulu'),
                          ),
                          DropdownMenuItem(
                            value: false,
                            child: Text('Terlama dulu'),
                          ),
                        ],
                        onChanged: (value) {
                          if (value != null) {
                            setState(() => _newestFirst = value);
                          }
                        },
                      ),
                      DropdownButton<int>(
                        value: _days,
                        items: const [
                          DropdownMenuItem(
                            value: 0,
                            child: Text('Semua waktu'),
                          ),
                          DropdownMenuItem(
                            value: 7,
                            child: Text('7 hari terakhir'),
                          ),
                          DropdownMenuItem(
                            value: 30,
                            child: Text('30 hari terakhir'),
                          ),
                        ],
                        onChanged: (value) {
                          if (value != null) {
                            setState(() => _days = value);
                          }
                        },
                      ),
                      Text(
                        '${indices.length} dari ${logs.length} catatan${_useDummy ? ' · Data demo' : ''}',
                        style: t.bodySmall,
                      ),
                    ],
                  ),
                  if (_isSubmitting) const LinearProgressIndicator(),
                  const SizedBox(height: AppSpace.md),
                  if (indices.isEmpty)
                    SizedBox(
                      height: 240,
                      child: StateView(
                        icon: Icons.history,
                        title: logs.isEmpty
                            ? 'Belum ada catatan moderasi'
                            : 'Tidak ada catatan yang cocok',
                        message: logs.isEmpty
                            ? 'Tambahkan catatan untuk memulai.'
                            : 'Coba ubah pencarian atau filter.',
                      ),
                    )
                  else
                    for (final index in indices) _logCard(index),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
