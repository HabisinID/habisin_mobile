import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/services/api_service.dart';
import '../../core/theme.dart';
import '../../core/widgets/components.dart';
import '../catalog/models/listing.dart';
import '../catalog/models/store_detail.dart';
import 'partner_listing_store.dart';

/// Halaman Penuh Tambah & Ubah Listing Mitra (Modul 3, design.pen ob72c & 17b).
/// Memakai `Form` + `GlobalKey<FormState>` (gaya Tutorial PBP 7–9) dengan validasi sinkron DRF.
class PartnerListingFormPage extends StatefulWidget {
  const PartnerListingFormPage({
    super.key,
    this.editing,
    this.copySource,
  });

  /// null = mode Tambah listing baru; terisi = mode Ubah listing (17b).
  final Listing? editing;

  /// Listing terakhir mitra untuk shortcut "Salin dari listing kemarin" (ob72c).
  final Listing? copySource;

  @override
  State<PartnerListingFormPage> createState() => _PartnerListingFormPageState();
}

class _PartnerListingFormPageState extends State<PartnerListingFormPage> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _nameCtrl;
  late final TextEditingController _imageCtrl;
  late final TextEditingController _originalPriceCtrl;
  late final TextEditingController _priceCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _packagingCtrl;
  late final TextEditingController _storageCtrl;
  late final TextEditingController _allergensCtrl;
  late final TextEditingController _buyerNotesCtrl;

  int? _selectedStoreId;
  String _category = 'Makanan berat';
  bool _isDonation = false;
  int _stock = 5;
  TimeOfDay _pickupEndTime = const TimeOfDay(hour: 21, minute: 0);
  bool _submitting = false;
  String? _serverError;

  // Kategori sinkron dengan PartnerListingSerializer di backend Django
  static const List<String> _categories = [
    'Makanan berat',
    'Roti & kue',
    'Camilan',
    'Sehat',
    'Minuman',
    'Katering',
    'Lainnya',
  ];

  static const List<TimeOfDay> _quickTimes = [
    TimeOfDay(hour: 19, minute: 0),
    TimeOfDay(hour: 20, minute: 0),
    TimeOfDay(hour: 21, minute: 0),
  ];

  bool get _isEditing => widget.editing != null;

  @override
  void initState() {
    super.initState();
    final item = widget.editing;
    _nameCtrl = TextEditingController(text: item?.name ?? '');
    _imageCtrl = TextEditingController(text: item?.image ?? '');
    _originalPriceCtrl = TextEditingController(
      text: item != null && item.originalPrice > 0 ? '${item.originalPrice}' : '',
    );
    _priceCtrl = TextEditingController(
      text: item != null && item.price > 0 ? '${item.price}' : '',
    );
    _descCtrl = TextEditingController(text: item?.description ?? '');
    _packagingCtrl = TextEditingController(text: item?.packaging ?? '');
    _storageCtrl = TextEditingController(text: item?.storageNotes ?? '');
    _allergensCtrl = TextEditingController(text: item?.allergens ?? '');
    _buyerNotesCtrl = TextEditingController(text: item?.buyerNotes ?? '');

    final partnerStores = context.read<PartnerListingStore>().stores;
    if (item != null) {
      _selectedStoreId = item.storeId > 0 ? item.storeId : null;
      _category = _categories.contains(item.category) ? item.category : 'Lainnya';
      _isDonation = item.isDonation;
      _stock = item.stock;
      if (item.pickupEnd != null) {
        final local = item.pickupEnd!.toLocal();
        _pickupEndTime = TimeOfDay(hour: local.hour, minute: local.minute);
      }
    } else if (partnerStores.isNotEmpty) {
      // Otomatis pilih toko aktif pertama milik mitra
      final openStore = partnerStores.where((s) => s.isOpen && !s.isPermanentlyClosed).firstOrNull;
      _selectedStoreId = (openStore ?? partnerStores.first).id;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _imageCtrl.dispose();
    _originalPriceCtrl.dispose();
    _priceCtrl.dispose();
    _descCtrl.dispose();
    _packagingCtrl.dispose();
    _storageCtrl.dispose();
    _allergensCtrl.dispose();
    _buyerNotesCtrl.dispose();
    super.dispose();
  }

  /// Salin field utama dari listing sebelumnya agar mitra bisa posting < 60 detik (ob72c).
  void _copyFromPrevious() {
    final src = widget.copySource;
    if (src == null) return;
    setState(() {
      _nameCtrl.text = src.name;
      _imageCtrl.text = src.image ?? '';
      _category = _categories.contains(src.category) ? src.category : 'Lainnya';
      _isDonation = src.isDonation;
      _originalPriceCtrl.text = src.originalPrice > 0 ? '${src.originalPrice}' : '';
      _priceCtrl.text = src.price > 0 ? '${src.price}' : '';
      _stock = src.stock > 0 ? src.stock : 5;
      _descCtrl.text = src.description;
      _packagingCtrl.text = src.packaging;
      _storageCtrl.text = src.storageNotes;
      _allergensCtrl.text = src.allergens;
      _buyerNotesCtrl.text = src.buyerNotes;
      if (src.storeId > 0) _selectedStoreId = src.storeId;
    });
    showMessage(context, 'Data disalin dari "${src.name}". Silakan sesuaikan stok & jam ambil.');
  }

  /// Hitung persentase penghematan secara live saat mitra mengetik harga.
  int? get _liveSavingsPercent {
    if (_isDonation) return null;
    final normal = int.tryParse(_originalPriceCtrl.text.trim()) ?? 0;
    final now = int.tryParse(_priceCtrl.text.trim()) ?? 0;
    if (normal > 0 && now > 0 && now < normal) {
      return ((1 - (now / normal)) * 100).round();
    }
    return null;
  }

  String _formatTime(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}.${t.minute.toString().padLeft(2, '0')}';

  /// Bangun DateTime batas ambil yang selalu berada di masa depan (sesuai validasi DRF).
  DateTime _resolvePickupEnd() {
    final now = DateTime.now();
    var end = DateTime(now.year, now.month, now.day, _pickupEndTime.hour, _pickupEndTime.minute);
    if (!end.isAfter(now.add(const Duration(minutes: 5)))) {
      end = end.add(const Duration(days: 1)); // Geser ke besok jika jam hari ini sudah lewat
    }
    return end;
  }

  /// Validasi form lalu kirim POST (baru) atau PATCH (edit) melalui PartnerListingStore.
  Future<void> _submit() async {
    setState(() => _serverError = null);
    if (!_formKey.currentState!.validate()) return;

    final now = DateTime.now();
    final pickupEnd = _resolvePickupEnd();
    final normalPrice = int.tryParse(_originalPriceCtrl.text.trim()) ?? 0;
    final sellPrice = _isDonation ? 0 : (int.tryParse(_priceCtrl.text.trim()) ?? 0);

    final payload = <String, dynamic>{
      if (_selectedStoreId != null) 'store_id': _selectedStoreId,
      'name': _nameCtrl.text.trim(),
      'category': _category,
      'description': _descCtrl.text.trim(),
      'original_price': normalPrice,
      'price': sellPrice,
      'stock': _stock,
      'image': _imageCtrl.text.trim(),
      'image_source': 'url',
      'pickup_start': now.toUtc().toIso8601String(),
      'pickup_end': pickupEnd.toUtc().toIso8601String(),
      'prepared_at': now.subtract(const Duration(hours: 1)).toUtc().toIso8601String(),
      'packaging': _packagingCtrl.text.trim(),
      'storage_notes': _storageCtrl.text.trim(),
      'allergens': _allergensCtrl.text.trim(),
      'buyer_notes': _buyerNotesCtrl.text.trim(),
    };

    setState(() => _submitting = true);
    try {
      final store = context.read<PartnerListingStore>();
      if (_isEditing) {
        await store.update(widget.editing!.id, payload);
      } else {
        await store.create(payload);
      }
      if (!mounted) return;
      showMessage(
        context,
        _isEditing ? 'Perubahan listing berhasil disimpan.' : 'Listing berhasil ditayangkan.',
      );
      Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _serverError = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _serverError = 'Gagal menyimpan listing. Periksa koneksi lalu coba lagi.');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  /// Konfirmasi & hapus listing permanen pada mode edit (17b).
  Future<void> _confirmDelete() async {
    final item = widget.editing;
    if (item == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus listing ini?'),
        content: Text('"${item.name}" akan dihapus permanen dari inventaris toko.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.of(ctx).error),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => _submitting = true);
    try {
      await context.read<PartnerListingStore>().remove(item.id);
      if (!mounted) return;
      showMessage(context, '"${item.name}" berhasil dihapus.');
      Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _serverError = e.message;
        _submitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final stores = context.watch<PartnerListingStore>().stores;

    final mainFields = <Widget>[
      if (_serverError != null) ...[
        ErrorBand(_serverError!),
        const SizedBox(height: AppSpace.md),
      ],
      if (!_isEditing && widget.copySource != null) ...[
        AppButton.secondary(
          'Salin dari "${widget.copySource!.name}"',
          icon: Icons.copy_outlined,
          expand: true,
          onPressed: _copyFromPrevious,
        ),
        const SizedBox(height: AppSpace.lg),
      ],
      // Pemilih cabang toko (wajib sesuai PartnerListingSerializer bila mitra punya toko)
      if (stores.isNotEmpty) ...[
        _buildStoreSelector(context, stores),
        const SizedBox(height: AppSpace.lg),
      ],
      _buildPhotoSection(context),
      const SizedBox(height: AppSpace.lg),
      AppInput(
        label: 'Nama makanan',
        controller: _nameCtrl,
        hint: 'Mis. Roti Sisir Mentega',
        maxLength: 60,
        validator: (v) {
          if (v == null || v.trim().isEmpty) return 'Nama makanan wajib diisi.';
          if (v.trim().length > 60) return 'Nama makanan maksimal 60 karakter.';
          return null;
        },
      ),
      const SizedBox(height: AppSpace.lg),
      _buildCategorySection(context),
      const SizedBox(height: AppSpace.lg),
      _buildPricingSection(context),
    ];

    final scheduleAndDetails = <Widget>[
      _buildStockAndPickupSection(context),
      const SizedBox(height: AppSpace.lg),
      AppInput(
        label: 'Deskripsi makanan (opsional)',
        controller: _descCtrl,
        hint: 'Ceritakan isi porsi atau kondisi makanan',
        maxLines: 3,
      ),
      const SizedBox(height: AppSpace.md),
      AppInput(
        label: 'Kemasan (opsional)',
        controller: _packagingCtrl,
        hint: 'Mis. Plastik tertutup, label tanggal',
      ),
      const SizedBox(height: AppSpace.md),
      AppInput(
        label: 'Penyimpanan (opsional)',
        controller: _storageCtrl,
        hint: 'Mis. Etalase tertutup, suhu ruang',
      ),
      const SizedBox(height: AppSpace.md),
      AppInput(
        label: 'Alergen (opsional)',
        controller: _allergensCtrl,
        hint: 'Mis. Gandum, susu, kacang',
      ),
      const SizedBox(height: AppSpace.md),
      AppInput(
        label: 'Catatan untuk pembeli (opsional)',
        controller: _buyerNotesCtrl,
        hint: 'Mis. Bawa kantong sendiri, ambil di kasir depan',
        maxLength: 140,
      ),
      if (_isEditing) ...[
        const SizedBox(height: AppSpace.xl),
        AppButton.destructive(
          'Hapus listing',
          icon: Icons.delete_outline,
          expand: true,
          onPressed: _submitting ? null : _confirmDelete,
        ),
      ],
    ];

    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        title: Text(_isEditing ? 'Ubah listing' : 'Tambah listing'),
      ),
      bottomNavigationBar: _buildStickyBar(context),
      body: Form(
        key: _formKey,
        child: ResponsiveColumns(
          left: mainFields,
          right: scheduleAndDetails,
          // Beri jarak AppSpace.lg antara kolom kiri dan kanan saat ditumpuk 1 kolom di HP
          narrow: [...mainFields, const SizedBox(height: AppSpace.lg), ...scheduleAndDetails],
          rightWidth: 380,
        ),
      ),
    );
  }

  /// Pemilih cabang toko tujuan listing (`store_id`), sinkron dengan fitur multi-toko backend DRF.
  Widget _buildStoreSelector(BuildContext context, List<StoreDetail> stores) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Toko tujuan listing', style: t.titleSmall),
        const SizedBox(height: AppSpace.xs),
        DropdownButtonFormField<int>(
          initialValue: stores.any((s) => s.id == _selectedStoreId) ? _selectedStoreId : null,
          isExpanded: true,
          decoration: InputDecoration(
            filled: true,
            fillColor: c.surface,
            hintText: 'Pilih toko yang menjual makanan ini',
          ),
          items: [
            for (final s in stores)
              DropdownMenuItem<int>(
                value: s.id,
                enabled: s.isOpen && !s.isPermanentlyClosed || s.id == widget.editing?.storeId,
                child: Text(
                  s.isOpen && !s.isPermanentlyClosed ? s.name : '${s.name} (tutup)',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (val) => setState(() => _selectedStoreId = val),
          validator: (val) => val == null ? 'Pilih toko yang menjual makanan ini.' : null,
        ),
      ],
    );
  }

  /// Blok preview foto 4:3 + input URL foto (ob72c).
  Widget _buildPhotoSection(BuildContext context) {
    final c = AppColors.of(context);
    final url = _imageCtrl.text.trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: AspectRatio(
            aspectRatio: 4 / 3,
            child: Container(
              color: c.surface2,
              child: url.startsWith('http://') || url.startsWith('https://')
                  ? Image.network(
                      url,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Center(
                        child: Icon(Icons.broken_image_outlined, size: 40, color: c.textMuted),
                      ),
                    )
                  : Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.add_a_photo_outlined, size: 36, color: c.textMuted),
                        const SizedBox(height: AppSpace.xs),
                        Text(
                          'Pratinjau foto 4:3',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: c.textMuted),
                        ),
                      ],
                    ),
            ),
          ),
        ),
        const SizedBox(height: AppSpace.sm),
        AppInput(
          label: 'URL foto makanan',
          controller: _imageCtrl,
          hint: 'https://contoh.com/foto-roti.jpg',
          help: 'Wajib diawali http:// atau https:// (sesuai validasi server).',
          onChanged: (_) => setState(() {}),
          validator: (v) {
            final text = v?.trim() ?? '';
            if (text.isEmpty) return 'URL foto makanan wajib diisi.';
            if (!text.startsWith('http://') && !text.startsWith('https://')) {
              return 'URL foto harus menggunakan http:// atau https://.';
            }
            return null;
          },
        ),
      ],
    );
  }

  /// Pilihan kategori single-select dengan AppChip.
  Widget _buildCategorySection(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Kategori', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: AppSpace.sm),
        Wrap(
          spacing: AppSpace.sm,
          runSpacing: AppSpace.sm,
          children: [
            for (final cat in _categories)
              AppChip(
                cat,
                selected: _category == cat,
                onSelected: (_) => setState(() => _category = cat),
              ),
          ],
        ),
      ],
    );
  }

  /// Switch Donasi Gratis + Harga normal & Harga sekarang + live persentase hemat.
  Widget _buildPricingSection(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final savings = _liveSavingsPercent;

    return Container(
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: c.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Gratis (donasi)', style: t.titleSmall),
                    Text(
                      'Pembeli klaim tanpa layar bayar.',
                      style: t.bodySmall?.copyWith(color: c.textMuted),
                    ),
                  ],
                ),
              ),
              Switch(
                value: _isDonation,
                onChanged: (val) => setState(() => _isDonation = val),
              ),
            ],
          ),
          if (!_isDonation) ...[
            const Divider(height: AppSpace.lg),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: AppInput(
                    label: 'Harga normal (Rp)',
                    controller: _originalPriceCtrl,
                    hint: '20000',
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setState(() {}),
                    validator: (v) {
                      final normal = int.tryParse(v?.trim() ?? '');
                      if (normal == null || normal <= 0) return 'Isi harga normal.';
                      return null;
                    },
                  ),
                ),
                const SizedBox(width: AppSpace.md),
                Expanded(
                  child: AppInput(
                    label: 'Harga sekarang (Rp)',
                    controller: _priceCtrl,
                    hint: '8000',
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setState(() {}),
                    validator: (v) {
                      final price = int.tryParse(v?.trim() ?? '');
                      final normal = int.tryParse(_originalPriceCtrl.text.trim()) ?? 0;
                      if (price == null || price <= 0) return 'Isi harga jual.';
                      if (price > 50000) return 'Maksimal Rp50.000.';
                      if (normal > 0 && price >= normal) return 'Harus < harga normal.';
                      return null;
                    },
                  ),
                ),
              ],
            ),
            if (savings != null) ...[
              const SizedBox(height: AppSpace.sm),
              Text(
                'Hemat $savings% dari harga normal',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: c.primary),
              ),
            ],
          ],
        ],
      ),
    );
  }

  /// Stepper jumlah porsi (`− N +`) dan pemilih jam batas ambil + quick chips (ob72c).
  Widget _buildStockAndPickupSection(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: c.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Jumlah porsi', style: t.titleSmall),
                    Text(
                      'Stok berkurang otomatis saat dipesan',
                      style: t.bodySmall?.copyWith(color: c.textMuted),
                    ),
                  ],
                ),
              ),
              // Stepper stok 44px
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton.outlined(
                    tooltip: 'Kurangi porsi',
                    onPressed: _stock > (_isEditing ? 0 : 1)
                        ? () => setState(() => _stock--)
                        : null,
                    icon: const Icon(Icons.remove, size: 18),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text('$_stock', style: AppText.mono.copyWith(fontSize: 18)),
                  ),
                  IconButton.outlined(
                    tooltip: 'Tambah porsi',
                    onPressed: () => setState(() => _stock++),
                    icon: const Icon(Icons.add, size: 18),
                  ),
                ],
              ),
            ],
          ),
          const Divider(height: AppSpace.lg),
          Row(
            children: [
              Expanded(child: Text('Ambil sebelum', style: t.titleSmall)),
              OutlinedButton.icon(
                icon: const Icon(Icons.schedule, size: 18),
                label: Text('${_formatTime(_pickupEndTime)} WIB', style: AppText.mono),
                onPressed: () async {
                  final picked = await showTimePicker(
                    context: context,
                    initialTime: _pickupEndTime,
                  );
                  if (picked != null) setState(() => _pickupEndTime = picked);
                },
              ),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          Wrap(
            spacing: AppSpace.sm,
            children: [
              for (final qt in _quickTimes)
                AppChip(
                  _formatTime(qt),
                  selected: _pickupEndTime.hour == qt.hour && _pickupEndTime.minute == qt.minute,
                  onSelected: (_) => setState(() => _pickupEndTime = qt),
                ),
            ],
          ),
        ],
      ),
    );
  }

  /// Sticky CTA bar di bawah form (ob72c / 17b).
  Widget _buildStickyBar(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(top: BorderSide(color: c.divider)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _isEditing
                  ? 'Perubahan langsung terlihat di peta & katalog.'
                  : 'Langsung tampil di peta setelah tayang.',
              style: t.bodySmall?.copyWith(color: c.textMuted),
            ),
            const SizedBox(height: 8),
            AppButton(
              _isEditing ? 'Simpan perubahan' : 'Tayangkan listing',
              expand: true,
              loading: _submitting,
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }
}
