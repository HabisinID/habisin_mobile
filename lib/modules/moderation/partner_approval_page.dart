import 'package:flutter/material.dart';

import 'moderation_api.dart';

class PartnerApprovalPage extends StatefulWidget {
  const PartnerApprovalPage({super.key});

  @override
  State<PartnerApprovalPage> createState() => _PartnerApprovalPageState();
}

class _PartnerApprovalPageState extends State<PartnerApprovalPage> {
  final ModerationApi _api = ModerationApi();

  final bool _useDummy = true;

  bool _isLoading = false;
  bool _isSubmitting = false;

  String? _error;

  final List<Map<String, dynamic>> partners = [
    {
      'id': 1,
      'name': 'Budi Santoso',
      'username': 'budi123',
      'email': 'budi@example.com',
      'status': 'pending',
    },
    {
      'id': 2,
      'name': 'Andi Pratama',
      'username': 'andi123',
      'email': 'andi@example.com',
      'status': 'pending',
    },
  ];

  // ambil data dari backend Django, melihat variabel _useDummy
  Future<void> fetchPartners() async {
    if (_useDummy) return;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final response = await _api.getPartners();

      final List<dynamic> data = response is List
          ? response
          : response['results'];

      if (!mounted) return;

      setState(() {
        partners.clear();

        partners.addAll(data.map((item) => Map<String, dynamic>.from(item)));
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

  Future<void> approvePartner(int index) async {
    if (_isSubmitting) return;

    if (_useDummy) {
      setState(() {
        partners[index]['status'] = 'approved';
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
    });

    try {
      final int id = partners[index]['id'];

      await _api.approvePartner(id);

      if (!mounted) return;

      await fetchPartners();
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

  Future<void> rejectPartner(int index) async {
    if (_isSubmitting) return;
    String reason = '';
    final formKey = GlobalKey<FormState>();

    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Tolak Pendaftaran Mitra'),
          content: Form(
            key: formKey,
            child: TextFormField(
              onChanged: (value) => reason = value,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Alasan penolakan',
                hintText: 'Masukkan alasan penolakan...',
                border: OutlineInputBorder(),
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Alasan penolakan wajib diisi';
                }
                return null;
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext);
              },
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () {
                if (!formKey.currentState!.validate()) return;

                Navigator.pop(dialogContext, reason.trim());
              },
              child: const Text('Tolak Mitra'),
            ),
          ],
        );
      },
    );

    if (!mounted || result == null) return;

    if (_useDummy) {
      setState(() {
        partners[index]['status'] = 'rejected';
        partners[index]['reason'] = result;
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
    });

    try {
      final int id = partners[index]['id'];

      await _api.rejectPartner(id, result);

      if (!mounted) return;

      await fetchPartners();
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
    fetchPartners();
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
              onPressed: fetchPartners,
              child: const Text('Coba lagi'),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: partners.length,
      itemBuilder: (context, index) {
        final partner = partners[index];

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  partner['name'],
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                Text('@${partner['username']}'),
                Text(partner['email']),

                const SizedBox(height: 12),

                Text('Status: ${partner['status']}'),
                if (partner['status'] == 'rejected' &&
                    partner['reason'] != null)
                  Text('Alasan: ${partner['reason']}'),

                const SizedBox(height: 12),

                if (partner['status'] == 'pending')
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _isSubmitting
                              ? null
                              : () => rejectPartner(index),
                          child: const Text('Tolak'),
                        ),
                      ),

                      const SizedBox(width: 12),

                      Expanded(
                        child: FilledButton(
                          onPressed: _isSubmitting
                              ? null
                              : () => approvePartner(index),
                          child: const Text('Setujui'),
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
  }
}
