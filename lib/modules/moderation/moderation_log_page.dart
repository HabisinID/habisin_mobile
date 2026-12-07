import 'package:flutter/material.dart';

import 'moderation_api.dart';

class ModerationLogPage extends StatefulWidget {
  const ModerationLogPage({super.key});

  @override
  State<ModerationLogPage> createState() => _ModerationLogPageState();
}

class _ModerationLogPageState extends State<ModerationLogPage> {
  final ModerationApi _api = ModerationApi();

  final bool _useDummy = true;

  bool _isLoading = false;
  bool _isSubmitting = false;
  String? _error;
  int _nextId = 3;

  final List<Map<String, dynamic>> logs = [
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
  ];

  // ambil data dari backend Django, melihat variabel _useDummy
  Future<void> fetchLogs() async {
    if (_useDummy) return;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final response = await _api.getLogs();

      final List<dynamic> data = response is List
          ? response
          : response['results'];

      final items = data
          .map((item) => Map<String, dynamic>.from(item))
          .toList();

      if (!mounted) return;

      setState(() {
        logs.clear();
        logs.addAll(items);
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _error = e.toString();
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  String actionLabel(String action) {
    switch (action) {
      case 'APPROVE_PARTNER':
        return 'Persetujuan Mitra';
      case 'REJECT_PARTNER':
        return 'Penolakan Mitra';
      case 'TAKEDOWN_LISTING':
        return 'Take-down Listing';
      case 'RESTORE_LISTING':
        return 'Restore Listing';
      default:
        return action;
    }
  }

  Future<void> showLogForm({int? index}) async {
    if (_isSubmitting) return;
    final formKey = GlobalKey<FormState>();

    final existingLog = index == null ? null : logs[index];

    String actionType = existingLog?['action_type'] ?? 'APPROVE_PARTNER';

    String targetName = existingLog?['target_name'] ?? '';
    String reason = existingLog?['reason'] ?? '';

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(index == null ? 'Tambah Log' : 'Edit Log'),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: actionType,
                    decoration: const InputDecoration(
                      labelText: 'Jenis tindakan',
                      border: OutlineInputBorder(),
                    ),
                    isExpanded: true,
                    items: [
                      for (final action in {
                        'APPROVE_PARTNER',
                        'REJECT_PARTNER',
                        'TAKEDOWN_LISTING',
                        'RESTORE_LISTING',
                        actionType,
                      })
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

                  const SizedBox(height: 16),

                  TextFormField(
                    initialValue: targetName,
                    maxLength: 255,
                    decoration: const InputDecoration(
                      labelText: 'Nama target',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (value) => targetName = value,
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Nama target wajib diisi';
                      }
                      return null;
                    },
                  ),

                  const SizedBox(height: 16),

                  TextFormField(
                    initialValue: reason,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Alasan moderasi',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (value) => reason = value,
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Alasan moderasi wajib diisi';
                      }
                      return null;
                    },
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () {
                if (!formKey.currentState!.validate()) return;

                Navigator.pop(dialogContext, {
                  'action_type': actionType,
                  'target_name': targetName.trim(),
                  'reason': reason.trim(),
                });
              },
              child: const Text('Simpan'),
            ),
          ],
        );
      },
    );

    if (!mounted || result == null || _isSubmitting) return;

    if (_useDummy) {
      setState(() {
        if (index == null) {
          logs.insert(0, {
            'id': _nextId++,
            'admin_username': 'admin',
            'created_at': DateTime.now().toString(),
            ...result,
          });
        } else {
          logs[index].addAll(result);
        }
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
    });

    try {
      if (index == null) {
        await _api.createLog(result);
      } else {
        final int id = logs[index]['id'];

        await _api.updateLog(id, result);
      }

      if (!mounted) return;

      await fetchLogs();
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  Future<void> deleteLog(int index) async {
    if (_isSubmitting) return;
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Hapus Log'),
          content: const Text(
            'Apakah kamu yakin ingin menghapus catatan moderasi ini?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Hapus'),
            ),
          ],
        );
      },
    );

    if (!mounted || result != true || _isSubmitting) return;

    if (_useDummy) {
      setState(() {
        logs.removeAt(index);
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
    });

    try {
      final int id = logs[index]['id'];

      await _api.deleteLog(id);

      if (!mounted) return;

      await fetchLogs();
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.toString())));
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
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(_error!),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _isSubmitting ? null : fetchLogs,
              child: const Text('Coba lagi'),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _isSubmitting ? null : () => showLogForm(),
              icon: const Icon(Icons.add),
              label: const Text('Tambah Log'),
            ),
          ),
        ),

        Expanded(
          child: logs.isEmpty
              ? const Center(child: Text('Belum ada catatan moderasi'))
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: logs.length,
                  itemBuilder: (context, index) {
                    final log = logs[index];

                    return Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              actionLabel(log['action_type']),
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),

                            const SizedBox(height: 8),

                            Text('Target: ${log['target_name']}'),
                            Text('Admin: ${log['admin_username']}'),
                            Text('Alasan: ${log['reason']}'),
                            Text('Waktu: ${log['created_at']}'),

                            const SizedBox(height: 12),

                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                IconButton(
                                  tooltip: 'Edit',
                                  onPressed: _isSubmitting
                                      ? null
                                      : () => showLogForm(index: index),
                                  icon: const Icon(Icons.edit),
                                ),
                                IconButton(
                                  tooltip: 'Hapus',
                                  onPressed: _isSubmitting
                                      ? null
                                      : () => deleteLog(index),
                                  icon: const Icon(Icons.delete_outline),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
