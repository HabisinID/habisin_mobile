import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/services/api_service.dart';
import '../../core/theme.dart';
import '../../core/widgets/components.dart';
import '../catalog/models/listing.dart';
import '../catalog/models/store_detail.dart';
import 'partner_listing_store.dart';

/// Halaman Penuh Tambah & Ubah Listing Mitra (Modul 3, design.pen ob72c & 17b + parity Web FE).
/// Mendukung unggah foto lokal (`image_file` multipart) atau URL, 3 pemilih waktu WIB
/// (`prepared_at`, `pickup_start`, `pickup_end`), multi-toko (`store_id`), dan validasi DRF.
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
  final _picker = ImagePicker();
  final _transformController = TransformationController();

  late final TextEditingController _nameCtrl;
  late final TextEditingController _imageCtrl;
  late final TextEditingController _originalPriceCtrl;
  late final TextEditingController _priceCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _packagingCtrl;
  late final TextEditingController _storageCtrl;
  late final TextEditingController _allergensCtrl;
  late final TextEditingController _buyerNotesCtrl;

  // State foto (upload file lokal vs URL)
  bool _useUpload = true;
  Uint8List? _pickedBytes;
  String? _pickedFileName;
  double _previewZoom = 1.0;
  int _quarterTurns = 0;
  bool _showPhotoHelp = false;

  // State bisnis & jadwal (WIB)
  int? _selectedStoreId; // Dipakai saat mode Ubah (1 listing = 1 toko)
  final Set<int> _selectedStoreIds = {}; // Dipakai saat mode Tambah (inklusif >= 1 toko)
  String _category = 'Makanan berat';
  bool _isDonation = false;
  int _stock = 5;
  late DateTime _preparedAt;
  late DateTime _pickupStart;
  late DateTime _pickupEnd;

  bool _submitting = false;
  String? _serverError;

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
    final now = DateTime.now();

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

    // Default jadwal: dibuat 1 jam lalu, mulai ambil sekarang, batas ambil 2 jam ke depan
    _preparedAt = item?.preparedAt?.toLocal() ?? now.subtract(const Duration(hours: 1));
    _pickupStart = item?.pickupStart?.toLocal() ?? now;
    _pickupEnd = item?.pickupEnd?.toLocal() ?? now.add(const Duration(hours: 2));

    // Jika sedang mengedit listing yang sudah punya URL foto, default ke tab Gunakan URL
    if (item != null && item.image != null && item.image!.isNotEmpty) {
      _useUpload = false;
    }

    final partnerStores = context.read<PartnerListingStore>().stores;
    if (item != null) {
      _selectedStoreId = item.storeId > 0 ? item.storeId : null;
      _category = _categories.contains(item.category) ? item.category : 'Lainnya';
      _isDonation = item.isDonation;
      _stock = item.stock;
    } else if (partnerStores.isNotEmpty) {
      final openStore = partnerStores.where((s) => s.isOpen && !s.isPermanentlyClosed).firstOrNull;
      final defaultStore = openStore ?? partnerStores.first;
      _selectedStoreId = defaultStore.id;
      _selectedStoreIds.add(defaultStore.id); // Pilih toko aktif pertama secara bawaan
    }
  }

  @override
  void dispose() {
    _transformController.dispose();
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

  /// Pilih foto makanan dari galeri perangkat (JPG/PNG/WebP, maks. 5 MB).
  Future<void> _pickPhoto() async {
    try {
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        imageQuality: 85,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (bytes.length > 5 * 1024 * 1024) {
        if (mounted) showMessage(context, 'Ukuran foto maksimal 5 MB.');
        return;
      }
      if (!mounted) return;
      setState(() {
        _pickedBytes = bytes;
        _pickedFileName = picked.name;
        _previewZoom = 1.0;
        _quarterTurns = 0;
        _transformController.value = Matrix4.identity();
      });
    } catch (_) {
      if (mounted) showMessage(context, 'Gagal membuka pemilih foto.');
    }
  }

  /// Perbarui skala zoom pratinjau foto 4:3 dari slider.
  void _setPreviewZoom(double zoom) {
    setState(() {
      _previewZoom = zoom;
      _transformController.value = Matrix4.diagonal3Values(zoom, zoom, 1.0);
    });
  }

  /// Salin field utama dari listing sebelumnya agar mitra bisa posting cepat (ob72c).
  void _copyFromPrevious() {
    final src = widget.copySource;
    if (src == null) return;
    setState(() {
      _nameCtrl.text = src.name;
      _imageCtrl.text = src.image ?? '';
      if (src.image != null && src.image!.isNotEmpty) {
        _useUpload = false;
        _pickedBytes = null;
      }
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
      if (src.storeId > 0) {
        _selectedStoreId = src.storeId;
        _selectedStoreIds
          ..clear()
          ..add(src.storeId);
      }
    });
    showMessage(context, 'Data disalin dari "${src.name}". Sesuaikan jadwal & stok.');
  }

  /// Pilih tanggal + jam (WIB) menggunakan picker bawaan Flutter.
  Future<DateTime?> _pickDateTime(DateTime initial) async {
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime.now().subtract(const Duration(days: 3)),
      lastDate: DateTime.now().add(const Duration(days: 14)),
    );
    if (date == null || !mounted) return null;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null) return null;
    return DateTime(date.year, date.month, date.day, time.hour, time.minute);
  }

  /// Format DateTime menjadi "dd/MM/yyyy, HH.mm WIB" sesuai screenshot Web FE.
  String _formatDateTimeWib(DateTime dt) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(dt.day)}/${two(dt.month)}/${dt.year}, ${two(dt.hour)}.${two(dt.minute)} WIB';
  }

  String _formatClock(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}.${t.minute.toString().padLeft(2, '0')}';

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

  /// Validasi form, foto, dan lintas-waktu WIB lalu kirim POST/PATCH ke backend DRF.
  Future<void> _submit() async {
    setState(() => _serverError = null);
    if (!_formKey.currentState!.validate()) return;

    // Validasi pilihan toko penjual (mode Tambah mendukung multi-toko inklusif)
    final availableStores = context.read<PartnerListingStore>().stores;
    if (!_isEditing && availableStores.isNotEmpty && _selectedStoreIds.isEmpty) {
      setState(() => _serverError = 'Pilih minimal satu toko penjual.');
      return;
    }

    // Validasi foto wajib (khusus mode Upload foto)
    final hasExistingPhoto = _isEditing && (widget.editing!.image?.isNotEmpty ?? false);
    if (_useUpload && _pickedBytes == null && !hasExistingPhoto) {
      setState(() => _serverError = 'Foto makanan wajib dipilih atau gunakan tab URL.');
      return;
    }

    // Validasi lintas-waktu persis seperti PartnerListingSerializer di backend
    final now = DateTime.now();
    if (_preparedAt.isAfter(now)) {
      setState(() => _serverError = 'Waktu makanan dibuat tidak boleh di masa depan.');
      return;
    }
    if (!_pickupEnd.isAfter(_pickupStart)) {
      setState(() => _serverError = 'Batas pengambilan harus setelah waktu mulai pengambilan.');
      return;
    }
    if (!_pickupEnd.isAfter(now)) {
      setState(() => _serverError = 'Batas pengambilan harus di masa depan.');
      return;
    }
    if (_preparedAt.isAfter(_pickupEnd)) {
      setState(() => _serverError = 'Waktu makanan dibuat tidak boleh setelah batas pengambilan.');
      return;
    }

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
      'pickup_start': _pickupStart.toUtc().toIso8601String(),
      'pickup_end': _pickupEnd.toUtc().toIso8601String(),
      'prepared_at': _preparedAt.toUtc().toIso8601String(),
      'packaging': _packagingCtrl.text.trim(),
      'storage_notes': _storageCtrl.text.trim(),
      'allergens': _allergensCtrl.text.trim(),
      'buyer_notes': _buyerNotesCtrl.text.trim(),
    };

    // Sertakan sumber foto sesuai mode yang dipilih (upload multipart vs URL)
    if (_useUpload && _pickedBytes != null) {
      payload['image_source'] = 'upload';
    } else if (!_useUpload) {
      payload['image_source'] = 'url';
      payload['image'] = _imageCtrl.text.trim();
    }

    setState(() => _submitting = true);
    try {
      final store = context.read<PartnerListingStore>();
      if (_isEditing) {
        await store.update(
          widget.editing!.id,
          payload,
          imageBytes: _useUpload ? _pickedBytes : null,
          imageFileName: _pickedFileName,
        );
      } else {
        await store.createForStores(
          _selectedStoreIds.toList(),
          payload,
          imageBytes: _useUpload ? _pickedBytes : null,
          imageFileName: _pickedFileName,
        );
      }
      if (!mounted) return;
      final storeCount = _selectedStoreIds.length;
      showMessage(
        context,
        _isEditing
            ? 'Perubahan listing berhasil disimpan.'
            : (storeCount > 1
                ? 'Listing berhasil ditayangkan di $storeCount toko.'
                : 'Listing berhasil ditayangkan.'),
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
      _buildStockAndScheduleSection(context),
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
      appBar: AppBar(title: Text(_isEditing ? 'Ubah listing' : 'Tambah listing')),
      bottomNavigationBar: _buildStickyBar(context),
      body: Form(
        key: _formKey,
        child: ResponsiveColumns(
          left: mainFields,
          right: scheduleAndDetails,
          narrow: [...mainFields, const SizedBox(height: AppSpace.lg), ...scheduleAndDetails],
          rightWidth: 380,
        ),
      ),
    );
  }

  /// Pemilih Toko penjual: multi-toko inklusif saat Tambah, single-select dropdown saat Ubah.
  Widget _buildStoreSelector(BuildContext context, List<StoreDetail> stores) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;

    // Mode Ubah: 1 listing terikat ke 1 toko penjual
    if (_isEditing) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Toko penjual', style: t.titleSmall),
          const SizedBox(height: AppSpace.xs),
          DropdownButtonFormField<int>(
            initialValue: stores.any((s) => s.id == _selectedStoreId) ? _selectedStoreId : null,
            isExpanded: true,
            decoration: InputDecoration(
              filled: true,
              fillColor: c.surface,
              hintText: 'Pilih toko penjual',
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
            validator: (val) => val == null ? 'Pilih toko penjual.' : null,
          ),
        ],
      );
    }

    // Mode Tambah: inklusif, mitra bisa memilih 1 atau beberapa cabang toko sekaligus
    final openStores = stores.where((s) => s.isOpen && !s.isPermanentlyClosed).toList();
    final allSelected =
        openStores.isNotEmpty && openStores.every((s) => _selectedStoreIds.contains(s.id));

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
              Expanded(child: Text('Toko penjual', style: t.titleSmall)),
              if (openStores.length > 1)
                TextButton(
                  onPressed: () => setState(() {
                    if (allSelected) {
                      _selectedStoreIds
                        ..clear()
                        ..add(openStores.first.id);
                    } else {
                      _selectedStoreIds
                        ..clear()
                        ..addAll(openStores.map((s) => s.id));
                    }
                  }),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    allSelected ? 'Pilih satu saja' : 'Pilih semua (${openStores.length})',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            openStores.length > 1
                ? 'Bisa pilih lebih dari satu toko untuk menayangkan makanan yang sama sekaligus.'
                : 'Pilih toko yang menjual makanan ini.',
            style: t.bodySmall?.copyWith(color: c.textMuted),
          ),
          const SizedBox(height: AppSpace.sm),
          Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.sm,
            children: [
              for (final s in stores)
                AppChip(
                  s.isOpen && !s.isPermanentlyClosed ? s.name : '${s.name} (tutup)',
                  icon: Icons.storefront_outlined,
                  selected: _selectedStoreIds.contains(s.id),
                  onSelected: s.isOpen && !s.isPermanentlyClosed
                      ? (checked) => setState(() {
                            if (checked) {
                              _selectedStoreIds.add(s.id);
                            } else {
                              _selectedStoreIds.remove(s.id);
                            }
                          })
                      : (_) {},
                ),
            ],
          ),
        ],
      ),
    );
  }

  /// Seksi Foto Makanan: pilih mode Upload foto (multipart) atau Gunakan URL, lengkap dengan pratinjau 4:3.
  Widget _buildPhotoSection(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final url = _imageCtrl.text.trim();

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
          Text('Foto makanan *', style: t.titleSmall),
          const SizedBox(height: AppSpace.sm),

          // Toggle sumber foto: Upload foto vs Gunakan URL (best practice Flutter)
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: true, icon: Icon(Icons.upload_outlined), label: Text('Upload foto')),
                ButtonSegment(value: false, icon: Icon(Icons.link), label: Text('Gunakan URL')),
              ],
              selected: {_useUpload},
              onSelectionChanged: (s) => setState(() => _useUpload = s.first),
            ),
          ),
          const SizedBox(height: AppSpace.md),

          if (_useUpload) ...[
            if (_pickedBytes == null)
              // Area ketuk pilih foto 4:3 (sesuai screenshot Web FE)
              InkWell(
                onTap: _pickPhoto,
                borderRadius: BorderRadius.circular(AppRadius.md),
                child: AspectRatio(
                  aspectRatio: 4 / 3,
                  child: Container(
                    decoration: BoxDecoration(
                      color: c.primaryTint.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(color: c.primary.withValues(alpha: 0.45)),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.add_photo_alternate_outlined, size: 38, color: c.primary),
                        const SizedBox(height: AppSpace.sm),
                        Text(
                          'Tambahkan foto makanan',
                          style: t.titleSmall?.copyWith(color: c.primary),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Foto dari etalase juga boleh. Rasio 4:3.',
                          style: t.bodySmall?.copyWith(color: c.textMuted),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else ...[
              // Pratinjau interaktif 4:3 (geser/zoom + putar 90° + reset)
              ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.md),
                child: AspectRatio(
                  aspectRatio: 4 / 3,
                  child: Container(
                    color: c.surface2,
                    child: InteractiveViewer(
                      transformationController: _transformController,
                      minScale: 1.0,
                      maxScale: 3.0,
                      child: RotatedBox(
                        quarterTurns: _quarterTurns,
                        child: Image.memory(_pickedBytes!, fit: BoxFit.cover),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpace.sm),
              Row(
                children: [
                  Text(
                    'Zoom (${_previewZoom.toStringAsFixed(1)}×)',
                    style: t.bodySmall?.copyWith(color: c.textMuted),
                  ),
                  Expanded(
                    child: Slider(
                      value: _previewZoom,
                      min: 1.0,
                      max: 3.0,
                      onChanged: _setPreviewZoom,
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: AppSpace.sm,
                runSpacing: AppSpace.sm,
                children: [
                  AppButton.secondary(
                    'Ganti foto',
                    icon: Icons.photo_library_outlined,
                    onPressed: _pickPhoto,
                  ),
                  AppButton.secondary(
                    'Putar 90°',
                    icon: Icons.rotate_right,
                    onPressed: () => setState(() => _quarterTurns = (_quarterTurns + 1) % 4),
                  ),
                  AppButton.secondary(
                    'Reset',
                    onPressed: () => setState(() {
                      _previewZoom = 1.0;
                      _quarterTurns = 0;
                      _transformController.value = Matrix4.identity();
                    }),
                  ),
                ],
              ),
            ],
            const SizedBox(height: AppSpace.xs),
            // Info lipat "Format dan ukuran foto" sesuai screenshot Web FE
            InkWell(
              onTap: () => setState(() => _showPhotoHelp = !_showPhotoHelp),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _showPhotoHelp ? Icons.expand_more : Icons.chevron_right,
                      size: 16,
                      color: c.textMuted,
                    ),
                    const SizedBox(width: 4),
                    Text('Format dan ukuran foto', style: t.bodySmall?.copyWith(color: c.textMuted)),
                  ],
                ),
              ),
            ),
            if (_showPhotoHelp)
              Text(
                'Format JPG, PNG, atau WebP · ukuran maksimal 5 MB. Foto otomatis disesuaikan rasio 4:3 oleh server.',
                style: t.bodySmall?.copyWith(color: c.textMuted),
              ),
          ] else ...[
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
                      : Center(
                          child: Icon(Icons.image_outlined, size: 36, color: c.textMuted),
                        ),
                ),
              ),
            ),
            const SizedBox(height: AppSpace.sm),
            AppInput(
              label: 'URL foto makanan',
              controller: _imageCtrl,
              hint: 'https://contoh.com/foto-roti.jpg',
              onChanged: (_) => setState(() {}),
              validator: (v) {
                if (_useUpload) return null;
                final text = v?.trim() ?? '';
                if (text.isEmpty) return 'URL foto makanan wajib diisi.';
                if (!text.startsWith('http://') && !text.startsWith('https://')) {
                  return 'URL foto harus menggunakan http:// atau https://.';
                }
                return null;
              },
            ),
          ],
        ],
      ),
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

  /// Stepper jumlah porsi + 3 pemilih tanggal & jam WIB (`prepared_at`, `pickup_start`, `pickup_end`).
  Widget _buildStockAndScheduleSection(BuildContext context) {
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
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton.outlined(
                    tooltip: 'Kurangi porsi',
                    onPressed: _stock > (_isEditing ? 0 : 1) ? () => setState(() => _stock--) : null,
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

          // 1. Makanan dibuat (WIB) — prepared_at
          _DateTimeFieldTile(
            label: 'Makanan dibuat (WIB)',
            value: _formatDateTimeWib(_preparedAt),
            onTap: () async {
              final picked = await _pickDateTime(_preparedAt);
              if (picked != null) setState(() => _preparedAt = picked);
            },
          ),
          const SizedBox(height: AppSpace.md),

          // 2. Mulai pengambilan (WIB) — pickup_start
          _DateTimeFieldTile(
            label: 'Mulai pengambilan (WIB)',
            value: _formatDateTimeWib(_pickupStart),
            onTap: () async {
              final picked = await _pickDateTime(_pickupStart);
              if (picked != null) setState(() => _pickupStart = picked);
            },
          ),
          const SizedBox(height: AppSpace.md),

          // 3. Batas pengambilan (WIB) — pickup_end + quick-time chips
          _DateTimeFieldTile(
            label: 'Batas pengambilan (WIB)',
            value: _formatDateTimeWib(_pickupEnd),
            onTap: () async {
              final picked = await _pickDateTime(_pickupEnd);
              if (picked != null) setState(() => _pickupEnd = picked);
            },
          ),
          const SizedBox(height: AppSpace.sm),
          Wrap(
            spacing: AppSpace.sm,
            children: [
              for (final qt in _quickTimes)
                AppChip(
                  _formatClock(qt),
                  selected: _pickupEnd.hour == qt.hour && _pickupEnd.minute == qt.minute,
                  onSelected: (_) {
                    final now = DateTime.now();
                    var next = DateTime(now.year, now.month, now.day, qt.hour, qt.minute);
                    if (!next.isAfter(now)) next = next.add(const Duration(days: 1));
                    setState(() => _pickupEnd = next);
                  },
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

/// Field tanggal & jam bergaya input 48px dengan ikon kalender di kanan.
class _DateTimeFieldTile extends StatelessWidget {
  const _DateTimeFieldTile({
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: t.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.sm),
          child: Container(
            height: 46,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: c.bg,
              borderRadius: BorderRadius.circular(AppRadius.sm),
              border: Border.all(color: c.divider),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    value,
                    style: AppText.mono.copyWith(fontSize: 13, color: c.text),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Icon(Icons.calendar_today_outlined, size: 18, color: c.textMuted),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
