import 'package:flutter/material.dart';

import 'moderation_api.dart';

class AdminListingsPage extends StatefulWidget {
  const AdminListingsPage({super.key});

  @override
  State<AdminListingsPage> createState() => _AdminListingsPageState();
}

class _AdminListingsPageState extends State<AdminListingsPage> {
  final ModerationApi _api = ModerationApi();

  final bool _useDummy = true;

  bool _isLoading = false;
  bool _isSubmitting = false;
  String? _error;

  final List<Map<String, dynamic>> listings = [
    {
      'id': 1,
      'name': 'Roti Cokelat',
      'store': 'Bakery Sejahtera',
      'price': 10000,
      'stock': 5,
      'taken_down': false,
    },
    {
      'id': 2,
      'name': 'Nasi Ayam',
      'store': 'Warung Nusantara',
      'price': 15000,
      'stock': 8,
      'taken_down': false,
    },
    {
      'id': 3,
      'name': 'Donat Premium',
      'store': 'Bakery Bahagia',
      'price': 8000,
      'stock': 3,
      'taken_down': true,
    },
  ];

  // ambil data dari backend Django, melihat variabel _useDummy
  Future<void> fetchListings() async {
    if (_useDummy) return;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final response = await _api.getListings();

      final List<dynamic> data = response is List
          ? response
          : response['results'];

      final items = data
          .map((item) => Map<String, dynamic>.from(item))
          .toList();

      if (!mounted) return;

      setState(() {
        listings.clear();
        listings.addAll(items);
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

  Future<void> takeDownListing(int index) async {
    if (_isSubmitting) return;
    String reason = '';
    final formKey = GlobalKey<FormState>();

    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Take-down Listing'),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Tindakan ini akan menonaktifkan listing '
                  'dan membatalkan seluruh pesanan aktif.',
                ),
                const SizedBox(height: 16),
                TextFormField(
                  onChanged: (value) => reason = value,
                  maxLines: 3,
                  maxLength: 500,
                  decoration: const InputDecoration(
                    labelText: 'Alasan take-down',
                    hintText: 'Masukkan alasan...',
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Alasan take-down wajib diisi';
                    }
                    return null;
                  },
                ),
              ],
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

                Navigator.pop(dialogContext, reason.trim());
              },
              child: const Text('Take-down'),
            ),
          ],
        );
      },
    );

    if (!mounted || result == null || _isSubmitting) return;

    if (_useDummy) {
      setState(() {
        listings[index]['taken_down'] = true;
        listings[index]['takedown_reason'] = result;
        listings[index]['active'] = false;
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
    });

    try {
      final int id = listings[index]['id'];

      await _api.takeDownListing(id, result);

      if (!mounted) return;

      await fetchListings();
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

  Future<void> restoreListing(int index) async {
    if (_isSubmitting) return;
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Restore Listing'),
          content: const Text(
            'Apakah kamu yakin ingin memulihkan listing ini? '
            'Listing tidak otomatis kembali aktif di katalog.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Restore'),
            ),
          ],
        );
      },
    );

    if (!mounted || result != true || _isSubmitting) return;

    if (_useDummy) {
      setState(() {
        listings[index]['taken_down'] = false;
        listings[index]['takedown_reason'] = '';
        listings[index]['active'] = false;
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
    });

    try {
      final int id = listings[index]['id'];

      await _api.restoreListing(id);

      if (!mounted) return;

      await fetchListings();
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
    fetchListings();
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
              onPressed: _isSubmitting ? null : fetchListings,
              child: const Text('Coba lagi'),
            ),
          ],
        ),
      );
    }

    if (listings.isEmpty) {
      return const Center(child: Text('Tidak ada listing'));
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: listings.length,
      itemBuilder: (context, index) {
        final listing = listings[index];
        final bool takenDown =
            listing['taken_down'] == true || listing['moderated_at'] != null;

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  listing['name'],
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text('Toko: ${listing['store']}'),
                Text('Harga: Rp${listing['price']}'),
                Text('Stok: ${listing['stock']}'),

                const SizedBox(height: 12),

                Text(
                  takenDown ? 'Status: Diturunkan' : 'Status: Tidak dimoderasi',
                ),

                if (takenDown &&
                    listings[index]['takedown_reason'] != null &&
                    listings[index]['takedown_reason'] != '')
                  Text('Alasan: ${listing['takedown_reason']}'),

                const SizedBox(height: 12),

                SizedBox(
                  width: double.infinity,
                  child: takenDown
                      ? FilledButton(
                          onPressed: _isSubmitting
                              ? null
                              : () => restoreListing(index),
                          child: const Text('Restore'),
                        )
                      : OutlinedButton(
                          onPressed: _isSubmitting
                              ? null
                              : () => takeDownListing(index),
                          child: const Text('Take-down'),
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
