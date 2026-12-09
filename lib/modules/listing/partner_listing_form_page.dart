import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/services/api_service.dart';
import '../../core/theme.dart';
import '../../core/widgets/components.dart';
import '../catalog/catalog_store.dart';
import '../catalog/models/listing.dart';
import '../catalog/models/store_detail.dart';
import 'partner_listing_store.dart';

/// Halaman Penuh Tambah & Ubah Listing Mitra (Modul 3, design.pen ob72c & 17b + parity Web FE).
/// Mendukung crop foto 4:3 (400x300–1600x1200 px), URL foto, 3 pemilih waktu WIB
/// (`prepared_at`, `pickup_start`, `pickup_end`), multi-toko (`store_id`), dan sorot error per kolom.
class PartnerListingFormPage extends StatefulWidget {
  const PartnerListingFormPage({super.key, this.editing, this.copySource});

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
  final _cropBoundaryKey = GlobalKey();
  final _errorBandKey = GlobalKey();

  // Key per kolom/bagian agar form bisa otomatis scroll ke kolom pertama yang error
  late final Map<String, GlobalKey> _fieldKeys = {
    'store_id': GlobalKey(),
    'photo': GlobalKey(),
    'image': GlobalKey(),
    'name': GlobalKey(),
    'category': GlobalKey(),
    'original_price': GlobalKey(),
    'price': GlobalKey(),
    'schedule': GlobalKey(),
    'prepared_at': GlobalKey(),
    'pickup_start': GlobalKey(),
    'pickup_end': GlobalKey(),
    'description': GlobalKey(),
    'packaging': GlobalKey(),
    'storage_notes': GlobalKey(),
    'allergens': GlobalKey(),
    'buyer_notes': GlobalKey(),
  };

  // Label manusiawi untuk pemetaan error field dari backend DRF
  static const Map<String, String> _fieldLabels = {
    'store_id': 'Toko penjual',
    'photo': 'Foto makanan',
    'image': 'URL foto makanan',
    'image_file': 'Foto makanan',
    'image_source': 'Foto makanan',
    'name': 'Nama makanan',
    'category': 'Kategori',
    'original_price': 'Harga normal (Rp)',
    'price': 'Harga sekarang (Rp)',
    'stock': 'Jumlah porsi',
    'prepared_at': 'Makanan dibuat (WIB)',
    'pickup_start': 'Mulai pengambilan (WIB)',
    'pickup_end': 'Batas pengambilan (WIB)',
    'description': 'Deskripsi makanan',
    'packaging': 'Kemasan',
    'storage_notes': 'Penyimpanan',
    'allergens': 'Alergen',
    'buyer_notes': 'Catatan untuk pembeli',
  };

  // Urutan visual kolom dari atas ke bawah untuk menentukan target scroll pertama
  static const List<String> _fieldOrder = [
    'store_id',
    'photo',
    'image',
    'name',
    'category',
    'original_price',
    'price',
    'stock',
    'prepared_at',
    'pickup_start',
    'pickup_end',
    'schedule',
    'description',
    'packaging',
    'storage_notes',
    'allergens',
    'buyer_notes',
  ];

  // Batas karakter kolom teks selaras dengan serializer backend DRF (URL foto tanpa batas)
  static const int _maxTextChars = 250;
  static const int _cropWidth = 1200;
  static const int _cropHeight = 900;
  static const int _cropFallbackWidth = 800;
  static const int _cropFallbackHeight = 600;

  late final TextEditingController _nameCtrl;
  late final TextEditingController _imageCtrl;
  late final TextEditingController _originalPriceCtrl;
  late final TextEditingController _priceCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _packagingCtrl;
  late final TextEditingController _storageCtrl;
  late final TextEditingController _allergensCtrl;
  late final TextEditingController _buyerNotesCtrl;

  // State foto (upload + crop 4:3 vs URL)
  bool _useUpload = true;
  Uint8List? _pickedBytes;
  Uint8List? _croppedBytes;
  String? _pickedFileName;
  bool _isCropping = false;
  bool _cropping = false;
  double _previewZoom = 1.0;
  int _quarterTurns = 0;
  bool _showPhotoHelp = false;

  // State bisnis & jadwal (WIB)
  int? _selectedStoreId; // Dipakai saat mode Ubah (1 listing = 1 toko)
  final Set<int> _selectedStoreIds =
      {}; // Dipakai saat mode Tambah (inklusif >= 1 toko)
  String _category = 'Makanan berat';
  bool _isDonation = false;
  int _stock = 5;
  late DateTime _preparedAt;
  late DateTime _pickupStart;
  late DateTime _pickupEnd;

  bool _submitting = false;
  String? _serverError;
  final Map<String, String> _fieldErrors = {};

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

    final hasExternalUrl =
        item?.image != null &&
        item!.image!.isNotEmpty &&
        !_isUploadedMediaUrl(item.image);

    _nameCtrl = TextEditingController(text: item?.name ?? '');
    // Jangan pernah mengisi input URL dengan URL media internal hasil upload (/media/listings/...)
    _imageCtrl = TextEditingController(text: hasExternalUrl ? item.image! : '');
    _originalPriceCtrl = TextEditingController(
      text: item != null && item.originalPrice > 0
          ? '${item.originalPrice}'
          : '',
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
    _preparedAt =
        item?.preparedAt?.toLocal() ?? now.subtract(const Duration(hours: 1));
    _pickupStart = item?.pickupStart?.toLocal() ?? now;
    _pickupEnd =
        item?.pickupEnd?.toLocal() ?? now.add(const Duration(hours: 2));

    // Hanya buka tab Gunakan URL jika foto tersimpan benar-benar URL eksternal
    if (hasExternalUrl) {
      _useUpload = false;
    }

    final partnerStores = context.read<PartnerListingStore>().stores;
    if (item != null) {
      _selectedStoreId = item.storeId > 0 ? item.storeId : null;
      _category = _categories.contains(item.category)
          ? item.category
          : 'Lainnya';
      _isDonation = item.isDonation;
      _stock = item.stock;
    } else if (partnerStores.isNotEmpty) {
      // Hanya pilih otomatis toko yang sedang buka; jangan pre-select toko tutup
      final openStore = partnerStores
          .where((s) => s.isOpen && !s.isPermanentlyClosed)
          .firstOrNull;
      if (openStore != null) {
        _selectedStoreId = openStore.id;
        _selectedStoreIds.add(openStore.id);
      }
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

  /// Hapus status error pada satu kolom begitu pengguna mulai memperbaikinya.
  void _clearFieldError(String key) {
    if (_fieldErrors.containsKey(key)) {
      setState(() => _fieldErrors.remove(key));
    }
  }

  /// Gulir halus ke widget target agar kolom error langsung terlihat di layar.
  void _scrollToKey(GlobalKey? key) {
    if (key == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = key.currentContext;
      if (ctx == null || !mounted) return;
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
        alignment: 0.15,
      );
    });
  }

  /// Deteksi URL media internal server hasil upload (`/media/listings/...`).
  bool _isUploadedMediaUrl(String? url) =>
      url != null && url.contains('/media/listings/');

  /// Ekstrak URL gambar langsung bila pengguna menempel tautan redirect Google Images (`/imgres`).
  String _normalizeImageUrl(String raw) {
    final trimmed = raw.trim();
    final uri = Uri.tryParse(trimmed);
    if (uri != null &&
        uri.host.contains('google.') &&
        uri.path.contains('/imgres')) {
      final imgUrl = uri.queryParameters['imgurl'];
      if (imgUrl != null &&
          (imgUrl.startsWith('http://') || imgUrl.startsWith('https://'))) {
        return imgUrl;
      }
    }
    return trimmed;
  }

  /// Cari key kolom pertama yang gagal validasi klien sesuai urutan tampilan.
  String? _firstClientInvalidKey() {
    if (!_useUpload) {
      final url = _normalizeImageUrl(_imageCtrl.text);
      if (url.isEmpty ||
          (!url.startsWith('http://') && !url.startsWith('https://'))) {
        return 'image';
      }
    }
    final name = _nameCtrl.text.trim();
    if (name.isEmpty || name.length > 60) return 'name';
    if (!_isDonation) {
      final normal = int.tryParse(_originalPriceCtrl.text.trim());
      if (normal == null || normal <= 0) return 'original_price';
      final price = int.tryParse(_priceCtrl.text.trim());
      if (price == null || price <= 0 || price > 50000 || price >= normal) {
        return 'price';
      }
    }
    final desc = _descCtrl.text.trim();
    if (desc.isEmpty || desc.length > _maxTextChars) return 'description';
    if (_packagingCtrl.text.trim().length > _maxTextChars) return 'packaging';
    if (_storageCtrl.text.trim().length > _maxTextChars) return 'storage_notes';
    if (_allergensCtrl.text.trim().length > _maxTextChars) return 'allergens';
    if (_buyerNotesCtrl.text.trim().length > 140) return 'buyer_notes';
    return null;
  }

  /// Petakan JSON error per-field dari DRF (`ApiException.body`) ke border merah & auto-scroll.
  void _applyServerErrors(ApiException e) {
    final mapped = <String, String>{};
    final general = <String>[];

    if (e.body is Map) {
      final body = e.body as Map;
      for (final entry in body.entries) {
        final rawKey = '${entry.key}';
        final val = entry.value;
        final text = val is List ? val.map((v) => '$v').join(' ') : '$val';
        if (text.trim().isEmpty) continue;

        if (rawKey == 'detail' ||
            rawKey == 'message' ||
            rawKey == 'non_field_errors') {
          general.add(text);
          continue;
        }
        // Normalisasi nama field backend ke key kolom form
        final key = switch (rawKey) {
          'store' => 'store_id',
          'image_file' || 'image_source' => 'photo',
          'image' => _useUpload ? 'photo' : 'image',
          _ => rawKey,
        };
        if (_fieldKeys.containsKey(key)) {
          mapped[key] = text;
        } else {
          final label = _fieldLabels[rawKey];
          general.add(label != null ? '$label: $text' : text);
        }
      }
    }

    // Ringkas pesan banner dengan menyebut nama kolom yang bermasalah
    String? banner;
    if (general.isNotEmpty) {
      banner = general.join('\n');
    } else if (mapped.isNotEmpty) {
      final firstEntry = mapped.entries.first;
      final label = _fieldLabels[firstEntry.key] ?? firstEntry.key;
      banner = '$label: ${firstEntry.value}';
    } else {
      banner = e.message;
    }

    setState(() {
      _fieldErrors
        ..clear()
        ..addAll(mapped);
      _serverError = banner;
    });

    // Gulir ke kolom error pertama sesuai urutan form (atau ke banner jika error umum)
    for (final key in _fieldOrder) {
      if (mapped.containsKey(key)) {
        _scrollToKey(_fieldKeys[key]);
        return;
      }
    }
    _scrollToKey(_errorBandKey);
  }

  /// Pilih foto makanan dari galeri perangkat lalu langsung buka mode crop 4:3.
  Future<void> _pickPhoto() async {
    try {
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 2048,
        imageQuality: 92,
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
        _croppedBytes = null;
        _pickedFileName = picked.name;
        _isCropping = true;
        _previewZoom = 1.0;
        _quarterTurns = 0;
        _transformController.value = Matrix4.identity();
        _fieldErrors.remove('photo');
      });
    } catch (_) {
      if (mounted) showMessage(context, 'Gagal membuka pemilih foto.');
    }
  }

  /// Perbarui skala zoom pratinjau crop 4:3 dari slider.
  void _setPreviewZoom(double zoom) {
    setState(() {
      _previewZoom = zoom;
      final current = _transformController.value;
      final tx = current.getTranslation().x;
      final ty = current.getTranslation().y;
      _transformController.value = Matrix4.identity()
        ..setTranslationRaw(tx, ty, 0)
        ..scaleByDouble(zoom, zoom, 1.0, 1.0);
    });
  }

  /// Sinkronkan posisi slider saat pengguna mencubit (pinch-to-zoom) pada area crop.
  void _syncZoomFromMatrix() {
    final scale = _transformController.value.getMaxScaleOnAxis().clamp(
      1.0,
      3.0,
    );
    if ((scale - _previewZoom).abs() > 0.02) {
      setState(() => _previewZoom = scale);
    }
  }

  /// Render area crop 4:3 menjadi PNG tepat 1200x900 px (dalam rentang backend 400x300–1600x1200).
  Future<Uint8List?> _renderCropped4x3Bytes() async {
    final ctx = _cropBoundaryKey.currentContext;
    final boundary = ctx?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null ||
        boundary.size.width <= 0 ||
        boundary.size.height <= 0) {
      return null;
    }

    final ratio = (_cropWidth / boundary.size.width).clamp(1.0, 4.0);
    final captured = await boundary.toImage(pixelRatio: ratio);
    try {
      final png = await _encodeExactSizePng(captured, _cropWidth, _cropHeight);
      if (png != null && png.length <= 4500 * 1024) return png;
      // Fallback ke 800x600 (tetap tepat 4:3 & >= 400x300) bila hasil PNG terlalu besar
      return await _encodeExactSizePng(
        captured,
        _cropFallbackWidth,
        _cropFallbackHeight,
      );
    } finally {
      captured.dispose();
    }
  }

  /// Gambar ulang [source] ke kanvas ukuran bulat exact [targetW]x[targetH] agar rasio 4:3 presisi.
  Future<Uint8List?> _encodeExactSizePng(
    ui.Image source,
    int targetW,
    int targetH,
  ) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final src = Rect.fromLTWH(
      0,
      0,
      source.width.toDouble(),
      source.height.toDouble(),
    );
    final dst = Rect.fromLTWH(0, 0, targetW.toDouble(), targetH.toDouble());
    canvas.drawImageRect(
      source,
      src,
      dst,
      Paint()..filterQuality = FilterQuality.high,
    );
    final picture = recorder.endRecording();
    final resized = await picture.toImage(targetW, targetH);
    try {
      final data = await resized.toByteData(format: ui.ImageByteFormat.png);
      return data?.buffer.asUint8List();
    } finally {
      resized.dispose();
      picture.dispose();
    }
  }

  /// Terapkan crop 4:3 saat tombol "Gunakan foto" ditekan (atau otomatis saat submit).
  Future<bool> _applyCrop() async {
    if (_pickedBytes == null || _cropping) return false;
    setState(() => _cropping = true);
    try {
      final cropped = await _renderCropped4x3Bytes();
      if (!mounted) return false;
      if (cropped == null) {
        setState(() {
          _fieldErrors['photo'] =
              'Gagal memotong foto ke rasio 4:3. Coba lagi.';
        });
        return false;
      }
      final baseName = (_pickedFileName ?? 'listing').replaceAll(
        RegExp(r'\.[^.]+$'),
        '',
      );
      setState(() {
        _croppedBytes = cropped;
        _pickedFileName = '${baseName}_4x3.png';
        _isCropping = false;
        _fieldErrors.remove('photo');
      });
      return true;
    } catch (_) {
      if (mounted) {
        setState(() {
          _fieldErrors['photo'] = 'Gagal memproses crop foto 4:3.';
        });
      }
      return false;
    } finally {
      if (mounted) setState(() => _cropping = false);
    }
  }

  /// Salin field utama dari listing sebelumnya agar mitra bisa posting cepat (ob72c).
  void _copyFromPrevious() {
    final src = widget.copySource;
    if (src == null) return;
    setState(() {
      _nameCtrl.text = src.name;
      final isExternal =
          src.image != null &&
          src.image!.isNotEmpty &&
          !_isUploadedMediaUrl(src.image);
      _imageCtrl.text = isExternal ? src.image! : '';
      if (isExternal) {
        _useUpload = false;
        _pickedBytes = null;
        _croppedBytes = null;
        _isCropping = false;
      }
      _category = _categories.contains(src.category) ? src.category : 'Lainnya';
      _isDonation = src.isDonation;
      _originalPriceCtrl.text = src.originalPrice > 0
          ? '${src.originalPrice}'
          : '';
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
      _fieldErrors.clear();
    });
    showMessage(
      context,
      'Data disalin dari "${src.name}". Sesuaikan jadwal & stok.',
    );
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

  /// Tandai satu bagian error dengan border merah lalu gulir otomatis ke sana.
  void _failSection(String key, String message) {
    setState(() {
      _fieldErrors[key] = message;
      _serverError = message;
    });
    _scrollToKey(_fieldKeys[key]);
  }

  /// Validasi form, foto 4:3, dan lintas-waktu WIB lalu kirim POST/PATCH ke backend DRF.
  Future<void> _submit() async {
    setState(() {
      _serverError = null;
      _fieldErrors.clear();
    });

    final store = context.read<PartnerListingStore>();
    final formValid = _formKey.currentState!.validate();

    // 1. Validasi pilihan toko penjual (mode Tambah butuh minimal 1 toko terbuka)
    final availableStores = store.stores;
    if (!_isEditing &&
        availableStores.isNotEmpty &&
        _selectedStoreIds.isEmpty) {
      final hasOpen = availableStores.any(
        (s) => s.isOpen && !s.isPermanentlyClosed,
      );
      _failSection(
        'store_id',
        hasOpen ? 'Pilih minimal satu toko penjual.' : 'Semua toko sedang tutup. Buka toko terlebih dahulu sebelum menayangkan listing.',
      );
      return;
    }

    // 2. Validasi foto wajib (mode Upload: terapkan crop 4:3 otomatis bila masih di editor crop)
    final hasExistingPhoto =
        _isEditing && (widget.editing!.image?.isNotEmpty ?? false);
    if (_useUpload) {
      if (_isCropping && _pickedBytes != null && _croppedBytes == null) {
        final ok = await _applyCrop();
        if (!mounted) return;
        if (!ok) {
          _scrollToKey(_fieldKeys['photo']);
          return;
        }
      }
      if (_croppedBytes == null && !hasExistingPhoto) {
        _failSection(
          'photo',
          'Foto makanan wajib dipilih & dipotong 4:3, atau gunakan tab URL.',
        );
        return;
      }
    }

    // 3. Jika ada kolom teks/angka tidak valid, auto-scroll ke kolom pertama yang salah
    if (!formValid) {
      final firstInvalid = _firstClientInvalidKey();
      if (firstInvalid != null) _scrollToKey(_fieldKeys[firstInvalid]);
      return;
    }

    // 4. Validasi lintas-waktu persis seperti PartnerListingSerializer di backend
    final now = DateTime.now();
    if (_preparedAt.isAfter(now)) {
      _failSection(
        'prepared_at',
        'Waktu makanan dibuat tidak boleh di masa depan.',
      );
      return;
    }
    if (!_pickupEnd.isAfter(_pickupStart)) {
      _failSection(
        'pickup_end',
        'Batas pengambilan harus setelah waktu mulai pengambilan.',
      );
      return;
    }
    if (!_pickupEnd.isAfter(now)) {
      _failSection('pickup_end', 'Batas pengambilan harus di masa depan.');
      return;
    }
    if (_preparedAt.isAfter(_pickupEnd)) {
      _failSection(
        'prepared_at',
        'Waktu makanan dibuat tidak boleh setelah batas pengambilan.',
      );
      return;
    }

    final normalPrice = int.tryParse(_originalPriceCtrl.text.trim()) ?? 0;
    final sellPrice = _isDonation
        ? 0
        : (int.tryParse(_priceCtrl.text.trim()) ?? 0);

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

    // Eksklusif salah satu sumber foto mengikuti tab aktif saat tombol simpan ditekan
    final Uint8List? uploadBytes = _useUpload ? _croppedBytes : null;
    final String? uploadName = _useUpload && uploadBytes != null
        ? _pickedFileName
        : null;
    if (_useUpload) {
      if (uploadBytes != null) {
        payload['image_source'] = 'upload';
        if (_isEditing) {
          payload['image'] =
              ''; // Ganti URL lama bila mitra mengunggah foto baru
        }
      }
    } else {
      payload['image_source'] = 'url';
      payload['image'] = _normalizeImageUrl(_imageCtrl.text);
    }

    setState(() => _submitting = true);
    try {
      if (_isEditing) {
        await store.update(
          widget.editing!.id,
          payload,
          imageBytes: uploadBytes,
          imageFileName: uploadName,
        );
      } else {
        await store.createForStores(
          _selectedStoreIds.toList(),
          payload,
          imageBytes: uploadBytes,
          imageFileName: uploadName,
        );
      }
      if (!mounted) return;
      _refreshPublicCatalog();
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
      _applyServerErrors(e);
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _serverError =
            'Gagal menyimpan listing. Periksa koneksi lalu coba lagi.',
      );
      _scrollToKey(_errorBandKey);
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
        content: Text(
          '"${item.name}" akan dihapus permanen dari inventaris toko.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.of(ctx).error,
            ),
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
      _refreshPublicCatalog();
      showMessage(context, 'Listing dihapus.');
      Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _serverError = e.message;
        _submitting = false;
      });
      _scrollToKey(_errorBandKey);
    }
  }

  /// Segarkan cache peta & katalog publik setelah mitra menambah, mengubah, atau menghapus listing.
  void _refreshPublicCatalog() {
    try {
      context.read<CatalogStore>().load();
    } catch (_) {
      // Abaikan saat dirender terpisah dalam widget test tanpa CatalogStore
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final stores = context.watch<PartnerListingStore>().stores;

    final mainFields = <Widget>[
      if (_serverError != null) ...[
        KeyedSubtree(key: _errorBandKey, child: ErrorBand(_serverError!)),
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
      KeyedSubtree(
        key: _fieldKeys['name'],
        child: AppInput(
          label: 'Nama makanan',
          controller: _nameCtrl,
          hint: 'Mis. Roti Sisir Mentega',
          maxLength: 60,
          errorText: _fieldErrors['name'],
          onChanged: (_) => _clearFieldError('name'),
          validator: (v) {
            if (v == null || v.trim().isEmpty) {
              return 'Nama makanan wajib diisi.';
            }
            if (v.trim().length > 60) {
              return 'Nama makanan maksimal 60 karakter.';
            }
            return null;
          },
        ),
      ),
      const SizedBox(height: AppSpace.lg),
      _buildCategorySection(context),
      const SizedBox(height: AppSpace.lg),
      _buildPricingSection(context),
    ];

    final scheduleAndDetails = <Widget>[
      _buildStockAndScheduleSection(context),
      const SizedBox(height: AppSpace.lg),
      KeyedSubtree(
        key: _fieldKeys['description'],
        child: AppInput(
          label: 'Deskripsi makanan',
          controller: _descCtrl,
          hint: 'Ceritakan isi porsi atau kondisi makanan',
          maxLines: 3,
          maxLength: _maxTextChars,
          errorText: _fieldErrors['description'],
          onChanged: (_) => _clearFieldError('description'),
          validator: (v) {
            if (v == null || v.trim().isEmpty) {
              return 'Deskripsi makanan wajib diisi.';
            }
            if (v.trim().length > _maxTextChars) {
              return 'Deskripsi maksimal $_maxTextChars karakter.';
            }
            return null;
          },
        ),
      ),
      const SizedBox(height: AppSpace.md),
      KeyedSubtree(
        key: _fieldKeys['packaging'],
        child: AppInput(
          label: 'Kemasan (opsional)',
          controller: _packagingCtrl,
          hint: 'Mis. Plastik tertutup, label tanggal',
          maxLength: _maxTextChars,
          errorText: _fieldErrors['packaging'],
          onChanged: (_) => _clearFieldError('packaging'),
        ),
      ),
      const SizedBox(height: AppSpace.md),
      KeyedSubtree(
        key: _fieldKeys['storage_notes'],
        child: AppInput(
          label: 'Penyimpanan (opsional)',
          controller: _storageCtrl,
          hint: 'Mis. Etalase tertutup, suhu ruang',
          maxLength: _maxTextChars,
          errorText: _fieldErrors['storage_notes'],
          onChanged: (_) => _clearFieldError('storage_notes'),
        ),
      ),
      const SizedBox(height: AppSpace.md),
      KeyedSubtree(
        key: _fieldKeys['allergens'],
        child: AppInput(
          label: 'Alergen (opsional)',
          controller: _allergensCtrl,
          hint: 'Mis. Gandum, susu, kacang',
          maxLength: _maxTextChars,
          errorText: _fieldErrors['allergens'],
          onChanged: (_) => _clearFieldError('allergens'),
        ),
      ),
      const SizedBox(height: AppSpace.md),
      KeyedSubtree(
        key: _fieldKeys['buyer_notes'],
        child: AppInput(
          label: 'Catatan untuk pembeli (opsional)',
          controller: _buyerNotesCtrl,
          hint: 'Mis. Bawa kantong sendiri, ambil di kasir depan',
          maxLength: 140,
          errorText: _fieldErrors['buyer_notes'],
          onChanged: (_) => _clearFieldError('buyer_notes'),
        ),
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
          narrow: [
            ...mainFields,
            const SizedBox(height: AppSpace.lg),
            ...scheduleAndDetails,
          ],
          rightWidth: 380,
        ),
      ),
    );
  }

  /// Pemilih Toko penjual: multi-toko inklusif saat Tambah, single-select dropdown saat Ubah.
  Widget _buildStoreSelector(BuildContext context, List<StoreDetail> stores) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final storeErr = _fieldErrors['store_id'];

    if (_isEditing) {
      return KeyedSubtree(
        key: _fieldKeys['store_id'],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Toko penjual', style: t.labelMedium),
            const SizedBox(height: 6),
            DropdownButtonFormField<int>(
              initialValue: stores.any((s) => s.id == _selectedStoreId)
                  ? _selectedStoreId
                  : null,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.storefront_outlined),
                hintText: 'Pilih toko',
                errorText: storeErr,
              ),
              items: [
                for (final s in stores)
                  DropdownMenuItem(
                    value: s.id,
                    enabled:
                        s.isOpen && !s.isPermanentlyClosed ||
                        s.id == widget.editing?.storeId,
                    child: Text(
                      s.isOpen && !s.isPermanentlyClosed
                          ? s.name
                          : '${s.name} (tutup)',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (val) {
                setState(() {
                  _selectedStoreId = val;
                  _fieldErrors.remove('store_id');
                });
              },
            ),
          ],
        ),
      );
    }

    // Mode Tambah: inklusif, mitra bisa memilih 1 atau beberapa cabang toko sekaligus
    final openStores = stores
        .where((s) => s.isOpen && !s.isPermanentlyClosed)
        .toList();
    final allSelected =
        openStores.isNotEmpty &&
        openStores.every((s) => _selectedStoreIds.contains(s.id));

    return KeyedSubtree(
      key: _fieldKeys['store_id'],
      child: Container(
        padding: const EdgeInsets.all(AppSpace.md),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(
            color: storeErr != null ? c.error : c.divider,
            width: storeErr != null ? 1.5 : 1,
          ),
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
                      _fieldErrors.remove('store_id');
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
                      allSelected
                          ? 'Pilih satu saja'
                          : 'Pilih semua (${openStores.length})',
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
                    s.isOpen && !s.isPermanentlyClosed
                        ? s.name
                        : '${s.name} (tutup)',
                    icon: Icons.storefront_outlined,
                    selected: _selectedStoreIds.contains(s.id),
                    onSelected: s.isOpen && !s.isPermanentlyClosed
                        ? (checked) => setState(() {
                            _fieldErrors.remove('store_id');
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
            if (storeErr != null) ...[
              const SizedBox(height: AppSpace.sm),
              Text(storeErr, style: t.bodySmall?.copyWith(color: c.error)),
            ],
          ],
        ),
      ),
    );
  }

  /// Seksi Foto Makanan: Upload + crop 4:3 presisi (400x300–1600x1200 px) atau Gunakan URL.
  Widget _buildPhotoSection(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final url = _imageCtrl.text.trim();
    final photoErr = _fieldErrors['photo'];
    final hasCardError =
        photoErr != null || (!_useUpload && _fieldErrors.containsKey('image'));

    return KeyedSubtree(
      key: _fieldKeys['photo'],
      child: Container(
        padding: const EdgeInsets.all(AppSpace.md),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(
            color: hasCardError ? c.error : c.divider,
            width: hasCardError ? 1.5 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Foto makanan *', style: t.titleSmall),
            const SizedBox(height: AppSpace.sm),

            // Toggle sumber foto: Upload foto vs Gunakan URL
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(
                    value: true,
                    icon: Icon(Icons.upload_outlined),
                    label: Text('Upload foto'),
                  ),
                  ButtonSegment(
                    value: false,
                    icon: Icon(Icons.link),
                    label: Text('Gunakan URL'),
                  ),
                ],
                selected: {_useUpload},
                onSelectionChanged: (s) => setState(() {
                  _useUpload = s.first;
                  _fieldErrors.remove('photo');
                  _fieldErrors.remove('image');
                }),
              ),
            ),
            const SizedBox(height: AppSpace.md),

            if (_useUpload) ...[
              if (_pickedBytes == null &&
                  _croppedBytes == null &&
                  _isEditing &&
                  _isUploadedMediaUrl(widget.editing?.image)) ...[
                // Tampilkan foto hasil upload sebelumnya saat mode Ubah tanpa memindahkan ke tab URL
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  child: AspectRatio(
                    aspectRatio: 4 / 3,
                    child: Container(
                      color: c.surface2,
                      child: Image.network(
                        widget.editing!.image!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Center(
                          child: Icon(
                            Icons.broken_image_outlined,
                            size: 40,
                            color: c.textMuted,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpace.sm),
                AppButton.secondary(
                  'Ganti foto',
                  icon: Icons.photo_library_outlined,
                  expand: true,
                  onPressed: _pickPhoto,
                ),
              ] else if (_pickedBytes == null && _croppedBytes == null)
                // Area ketuk pilih foto 4:3
                InkWell(
                  onTap: _pickPhoto,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  child: AspectRatio(
                    aspectRatio: 4 / 3,
                    child: Container(
                      decoration: BoxDecoration(
                        color: c.primaryTint.withValues(alpha: 0.4),
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        border: Border.all(
                          color: photoErr != null
                              ? c.error
                              : c.primary.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.add_photo_alternate_outlined,
                            size: 38,
                            color: c.primary,
                          ),
                          const SizedBox(height: AppSpace.sm),
                          Text(
                            'Tambahkan foto makanan',
                            style: t.titleSmall?.copyWith(color: c.primary),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Foto akan dipotong ke rasio 4:3 (400×300 – 1600×1200 px).',
                            style: t.bodySmall?.copyWith(color: c.textMuted),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else if (_isCropping && _pickedBytes != null) ...[
                // Editor crop 4:3 interaktif (geser, cubit/slider zoom, putar 90°, simpan crop)
                Text('Atur foto · 4:3', style: t.titleSmall),
                const SizedBox(height: 4),
                Text(
                  'Geser foto pada area crop. Cubit atau atur zoom untuk memperbesar.',
                  style: t.bodySmall?.copyWith(color: c.textMuted),
                ),
                const SizedBox(height: AppSpace.sm),
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  child: AspectRatio(
                    aspectRatio: 4 / 3,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        // RepaintBoundary hanya membungkus foto (bukan garis bantu) agar hasil crop bersih
                        RepaintBoundary(
                          key: _cropBoundaryKey,
                          child: Container(
                            color: c.surface2,
                            child: InteractiveViewer(
                              transformationController: _transformController,
                              minScale: 1.0,
                              maxScale: 3.0,
                              onInteractionUpdate: (_) => _syncZoomFromMatrix(),
                              child: SizedBox.expand(
                                child: RotatedBox(
                                  quarterTurns: _quarterTurns,
                                  child: Image.memory(
                                    _pickedBytes!,
                                    fit: BoxFit.cover,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        // Garis bantu grid 3x3 (rule of thirds) di atas area crop
                        const IgnorePointer(
                          child: CustomPaint(painter: _CropGridPainter()),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpace.sm),
                Text(
                  'Zoom foto (${_previewZoom.toStringAsFixed(1)}×)',
                  style: t.bodySmall?.copyWith(color: c.textMuted),
                ),
                Slider(
                  value: _previewZoom,
                  min: 1.0,
                  max: 3.0,
                  onChanged: _setPreviewZoom,
                ),
                Row(
                  children: [
                    Expanded(
                      child: AppButton.secondary(
                        'Putar 90°',
                        icon: Icons.rotate_right,
                        expand: true,
                        onPressed: _cropping
                            ? null
                            : () => setState(
                                () => _quarterTurns = (_quarterTurns + 1) % 4,
                              ),
                      ),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: AppButton.secondary(
                        'Reset crop',
                        expand: true,
                        onPressed: _cropping
                            ? null
                            : () => setState(() {
                                _previewZoom = 1.0;
                                _quarterTurns = 0;
                                _transformController.value = Matrix4.identity();
                              }),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.sm),
                Row(
                  children: [
                    Expanded(
                      child: AppButton.secondary(
                        'Batal crop',
                        expand: true,
                        onPressed: _cropping
                            ? null
                            : () => setState(() {
                                if (_croppedBytes != null) {
                                  _isCropping = false;
                                } else {
                                  _pickedBytes = null;
                                  _pickedFileName = null;
                                  _isCropping = false;
                                }
                              }),
                      ),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: AppButton(
                        'Gunakan foto',
                        expand: true,
                        loading: _cropping,
                        onPressed: _applyCrop,
                      ),
                    ),
                  ],
                ),
              ] else if (_croppedBytes != null) ...[
                // Pratinjau foto 4:3 hasil crop yang siap diunggah ke server
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  child: AspectRatio(
                    aspectRatio: 4 / 3,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.memory(_croppedBytes!, fit: BoxFit.cover),
                        Positioned(
                          left: 8,
                          bottom: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.65),
                              borderRadius: BorderRadius.circular(AppRadius.sm),
                            ),
                            child: const Text(
                              'Siap diunggah · 4:3',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpace.sm),
                Row(
                  children: [
                    if (_pickedBytes != null) ...[
                      Expanded(
                        child: AppButton.secondary(
                          'Atur ulang crop',
                          icon: Icons.crop,
                          expand: true,
                          onPressed: () => setState(() => _isCropping = true),
                        ),
                      ),
                      const SizedBox(width: AppSpace.sm),
                    ],
                    Expanded(
                      child: AppButton.secondary(
                        'Ganti foto',
                        icon: Icons.photo_library_outlined,
                        expand: true,
                        onPressed: _pickPhoto,
                      ),
                    ),
                  ],
                ),
              ],
              if (photoErr != null) ...[
                const SizedBox(height: AppSpace.sm),
                Text(photoErr, style: t.bodySmall?.copyWith(color: c.error)),
              ],
              const SizedBox(height: AppSpace.xs),
              // Info lipat "Format dan ukuran foto" sesuai kriteria backend DRF
              InkWell(
                onTap: () => setState(() => _showPhotoHelp = !_showPhotoHelp),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _showPhotoHelp
                            ? Icons.expand_more
                            : Icons.chevron_right,
                        size: 16,
                        color: c.textMuted,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Format dan ukuran foto',
                        style: t.bodySmall?.copyWith(color: c.textMuted),
                      ),
                    ],
                  ),
                ),
              ),
              if (_showPhotoHelp)
                Text(
                  'Format JPG, PNG, atau WebP · maksimal 5 MB. Foto dipotong ke rasio 4:3 (400×300 hingga 1600×1200 piksel).',
                  style: t.bodySmall?.copyWith(color: c.textMuted),
                ),
            ] else ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.md),
                child: AspectRatio(
                  aspectRatio: 4 / 3,
                  child: Container(
                    color: c.surface2,
                    child:
                        _normalizeImageUrl(url).startsWith('http://') ||
                            _normalizeImageUrl(url).startsWith('https://')
                        ? Image.network(
                            _normalizeImageUrl(url),
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Center(
                              child: Icon(
                                Icons.broken_image_outlined,
                                size: 40,
                                color: c.textMuted,
                              ),
                            ),
                          )
                        : Center(
                            child: Icon(
                              Icons.image_outlined,
                              size: 36,
                              color: c.textMuted,
                            ),
                          ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpace.sm),
              KeyedSubtree(
                key: _fieldKeys['image'],
                child: AppInput(
                  label: 'URL foto makanan',
                  controller: _imageCtrl,
                  hint: 'https://contoh.com/foto-roti.jpg',
                  errorText: _fieldErrors['image'],
                  onChanged: (_) =>
                      setState(() => _fieldErrors.remove('image')),
                  validator: (v) {
                    if (_useUpload) return null;
                    final text = _normalizeImageUrl(v ?? '');
                    if (text.isEmpty) return 'URL foto makanan wajib diisi.';
                    if (!text.startsWith('http://') &&
                        !text.startsWith('https://')) {
                      return 'URL foto harus menggunakan http:// atau https://.';
                    }
                    return null;
                  },
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Pilihan kategori single-select dengan AppChip.
  Widget _buildCategorySection(BuildContext context) {
    final c = AppColors.of(context);
    final catErr = _fieldErrors['category'];
    return KeyedSubtree(
      key: _fieldKeys['category'],
      child: Column(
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
                  onSelected: (_) => setState(() {
                    _category = cat;
                    _fieldErrors.remove('category');
                  }),
                ),
            ],
          ),
          if (catErr != null) ...[
            const SizedBox(height: AppSpace.xs),
            Text(
              catErr,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: c.error),
            ),
          ],
        ],
      ),
    );
  }

  /// Switch Donasi Gratis + Harga normal & Harga sekarang + live persentase hemat.
  Widget _buildPricingSection(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final savings = _liveSavingsPercent;
    final hasPriceErr =
        _fieldErrors.containsKey('original_price') ||
        _fieldErrors.containsKey('price');

    return Container(
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(
          color: hasPriceErr ? c.error : c.divider,
          width: hasPriceErr ? 1.5 : 1,
        ),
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
                onChanged: (val) => setState(() {
                  _isDonation = val;
                  if (val) {
                    _fieldErrors.remove('original_price');
                    _fieldErrors.remove('price');
                  }
                }),
              ),
            ],
          ),
          if (!_isDonation) ...[
            const Divider(height: AppSpace.lg),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: KeyedSubtree(
                    key: _fieldKeys['original_price'],
                    child: AppInput(
                      label: 'Harga normal (Rp)',
                      controller: _originalPriceCtrl,
                      hint: '20000',
                      keyboardType: TextInputType.number,
                      errorText: _fieldErrors['original_price'],
                      onChanged: (_) =>
                          setState(() => _fieldErrors.remove('original_price')),
                      validator: (v) {
                        final normal = int.tryParse(v?.trim() ?? '');
                        if (normal == null || normal <= 0) {
                          return 'Isi harga normal.';
                        }
                        return null;
                      },
                    ),
                  ),
                ),
                const SizedBox(width: AppSpace.md),
                Expanded(
                  child: KeyedSubtree(
                    key: _fieldKeys['price'],
                    child: AppInput(
                      label: 'Harga sekarang (Rp)',
                      controller: _priceCtrl,
                      hint: '8000',
                      keyboardType: TextInputType.number,
                      errorText: _fieldErrors['price'],
                      onChanged: (_) =>
                          setState(() => _fieldErrors.remove('price')),
                      validator: (v) {
                        final price = int.tryParse(v?.trim() ?? '');
                        final normal =
                            int.tryParse(_originalPriceCtrl.text.trim()) ?? 0;
                        if (price == null || price <= 0) {
                          return 'Isi harga jual.';
                        }
                        if (price > 50000) return 'Maksimal Rp50.000.';
                        if (normal > 0 && price >= normal) {
                          return 'Harus < harga normal.';
                        }
                        return null;
                      },
                    ),
                  ),
                ),
              ],
            ),
            if (savings != null) ...[
              const SizedBox(height: AppSpace.sm),
              Text(
                'Hemat $savings% dari harga normal',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: c.primary,
                ),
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
    final hasScheduleErr =
        _fieldErrors.containsKey('stock') ||
        _fieldErrors.containsKey('prepared_at') ||
        _fieldErrors.containsKey('pickup_start') ||
        _fieldErrors.containsKey('pickup_end') ||
        _fieldErrors.containsKey('schedule');

    return KeyedSubtree(
      key: _fieldKeys['schedule'],
      child: Container(
        padding: const EdgeInsets.all(AppSpace.md),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(
            color: hasScheduleErr ? c.error : c.divider,
            width: hasScheduleErr ? 1.5 : 1,
          ),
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
                      onPressed: _stock > (_isEditing ? 0 : 1)
                          ? () => setState(() {
                              _stock--;
                              _fieldErrors.remove('stock');
                            })
                          : null,
                      icon: const Icon(Icons.remove, size: 18),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Text(
                        '$_stock',
                        style: AppText.mono.copyWith(fontSize: 18),
                      ),
                    ),
                    IconButton.outlined(
                      tooltip: 'Tambah porsi',
                      onPressed: () => setState(() {
                        _stock++;
                        _fieldErrors.remove('stock');
                      }),
                      icon: const Icon(Icons.add, size: 18),
                    ),
                  ],
                ),
              ],
            ),
            if (_fieldErrors['stock'] != null) ...[
              const SizedBox(height: AppSpace.xs),
              Text(
                _fieldErrors['stock']!,
                style: t.bodySmall?.copyWith(color: c.error),
              ),
            ],
            const Divider(height: AppSpace.lg),

            // 1. Makanan dibuat (WIB) — prepared_at
            KeyedSubtree(
              key: _fieldKeys['prepared_at'],
              child: _DateTimeFieldTile(
                label: 'Makanan dibuat (WIB)',
                value: _formatDateTimeWib(_preparedAt),
                errorText: _fieldErrors['prepared_at'],
                onTap: () async {
                  final picked = await _pickDateTime(_preparedAt);
                  if (picked != null) {
                    setState(() {
                      _preparedAt = picked;
                      _fieldErrors.remove('prepared_at');
                    });
                  }
                },
              ),
            ),
            const SizedBox(height: AppSpace.md),

            // 2. Mulai pengambilan (WIB) — pickup_start
            KeyedSubtree(
              key: _fieldKeys['pickup_start'],
              child: _DateTimeFieldTile(
                label: 'Mulai pengambilan (WIB)',
                value: _formatDateTimeWib(_pickupStart),
                errorText: _fieldErrors['pickup_start'],
                onTap: () async {
                  final picked = await _pickDateTime(_pickupStart);
                  if (picked != null) {
                    setState(() {
                      _pickupStart = picked;
                      _fieldErrors.remove('pickup_start');
                    });
                  }
                },
              ),
            ),
            const SizedBox(height: AppSpace.md),

            // 3. Batas pengambilan (WIB) — pickup_end + quick-time chips
            KeyedSubtree(
              key: _fieldKeys['pickup_end'],
              child: _DateTimeFieldTile(
                label: 'Batas pengambilan (WIB)',
                value: _formatDateTimeWib(_pickupEnd),
                errorText: _fieldErrors['pickup_end'],
                onTap: () async {
                  final picked = await _pickDateTime(_pickupEnd);
                  if (picked != null) {
                    setState(() {
                      _pickupEnd = picked;
                      _fieldErrors.remove('pickup_end');
                    });
                  }
                },
              ),
            ),
            const SizedBox(height: AppSpace.sm),
            Wrap(
              spacing: AppSpace.sm,
              children: [
                for (final qt in _quickTimes)
                  AppChip(
                    _formatClock(qt),
                    selected:
                        _pickupEnd.hour == qt.hour &&
                        _pickupEnd.minute == qt.minute,
                    onSelected: (_) {
                      final now = DateTime.now();
                      var next = DateTime(
                        now.year,
                        now.month,
                        now.day,
                        qt.hour,
                        qt.minute,
                      );
                      if (!next.isAfter(now)) {
                        next = next.add(const Duration(days: 1));
                      }
                      setState(() {
                        _pickupEnd = next;
                        _fieldErrors.remove('pickup_end');
                      });
                    },
                  ),
              ],
            ),
          ],
        ),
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

/// Garis bantu grid 3x3 (rule of thirds) pada editor crop 4:3.
class _CropGridPainter extends CustomPainter {
  const _CropGridPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final borderPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    canvas.drawRect(Offset.zero & size, borderPaint);
    for (final fraction in const [1 / 3, 2 / 3]) {
      final x = size.width * fraction;
      final y = size.height * fraction;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Field tanggal & jam bergaya input 48px dengan ikon kalender dan border merah saat error.
class _DateTimeFieldTile extends StatelessWidget {
  const _DateTimeFieldTile({
    required this.label,
    required this.value,
    required this.onTap,
    this.errorText,
  });

  final String label;
  final String value;
  final VoidCallback onTap;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final hasError = errorText != null && errorText!.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: t.labelMedium),
        const SizedBox(height: 6),
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.sm),
          child: Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(AppRadius.sm),
              border: Border.all(
                color: hasError ? c.error : c.divider,
                width: hasError ? 1.5 : 1,
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    value,
                    style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Icon(
                  Icons.calendar_today_outlined,
                  size: 18,
                  color: hasError ? c.error : c.textMuted,
                ),
              ],
            ),
          ),
        ),
        if (hasError) ...[
          const SizedBox(height: 4),
          Text(errorText!, style: t.bodySmall?.copyWith(color: c.error)),
        ],
      ],
    );
  }
}
