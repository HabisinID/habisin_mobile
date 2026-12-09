import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../core/services/api_service.dart';
import '../../core/theme.dart';
import '../../core/widgets/components.dart';
import '../../core/widgets/profile_photo_picker.dart';
import 'models/partner_store.dart';
import 'partner_store_notifier.dart';
import 'store_api.dart';

/// Halaman Pendaftaran & Edit Toko Mitra dengan Geocoding Nominatim + Konfirmasi Pin Peta (Modul 2).
class StoreFormPage extends StatefulWidget {
  const StoreFormPage({super.key, this.store});

  final PartnerStore? store;

  @override
  State<StoreFormPage> createState() => _StoreFormPageState();
}

class _StoreFormPageState extends State<StoreFormPage> {
  static const _defaultCenter = LatLng(-6.3698, 106.82025);

  final _formKey = GlobalKey<FormState>();
  final _mapCtrl = MapController();
  final _photoCtrl = ProfilePhotoPickerController();

  Uint8List? _croppedPhotoBytes;
  String? _photoFileName;
  bool _removePhoto = false;

  late final _nameCtrl = TextEditingController(text: widget.store?.name ?? '');
  late final _descCtrl = TextEditingController(
    text: widget.store?.description ?? '',
  );
  late final _addressCtrl = TextEditingController(
    text: widget.store?.address ?? '',
  );
  late final _neighborhoodCtrl = TextEditingController(
    text: widget.store?.neighborhood ?? '',
  );
  late final _cityCtrl = TextEditingController(
    text: widget.store?.city ?? 'Depok',
  );
  late final _landmarkCtrl = TextEditingController(
    text: widget.store?.landmark ?? '',
  );
  late final _latCtrl = TextEditingController(
    text: widget.store != null ? widget.store!.latitude.toStringAsFixed(6) : '',
  );
  late final _lngCtrl = TextEditingController(
    text: widget.store != null
        ? widget.store!.longitude.toStringAsFixed(6)
        : '',
  );

  late String _category = widget.store?.category.isNotEmpty == true
      ? widget.store!.category
      : '';
  late List<StoreDaySchedule> _hours =
      widget.store?.effectiveSchedule() ??
      [
        for (var day = 0; day < 7; day++)
          StoreDaySchedule(
            day: day,
            enabled: true,
            sessions: const [StoreSession(start: '08:00', end: '21:00')],
          ),
      ];

  LatLng? _pin;
  String? _geocodeToken;
  String _geocodedAddress = '';
  List<GeocodeCandidate> _candidates = const [];
  bool _confirmed = false;
  bool _searching = false;
  bool _searched = false;
  bool _saving = false;
  String? _searchError;
  String? _formError;
  int _searchGen = 0;

  @override
  void initState() {
    super.initState();
    final store = widget.store;
    if (store != null) {
      _pin = LatLng(store.latitude, store.longitude);
      _geocodedAddress = store.address;
      _confirmed = true;
    }
  }

  @override
  void dispose() {
    _mapCtrl.dispose();
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _addressCtrl.dispose();
    _neighborhoodCtrl.dispose();
    _cityCtrl.dispose();
    _landmarkCtrl.dispose();
    _latCtrl.dispose();
    _lngCtrl.dispose();
    super.dispose();
  }

  bool get _isEditing => widget.store != null;

  String get _storeInitials {
    final words = _nameCtrl.text
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return 'TK';
    if (words.length == 1) {
      final w = words.first;
      return w.substring(0, w.length >= 2 ? 2 : 1).toUpperCase();
    }
    return '${words.first[0]}${words[1][0]}'.toUpperCase();
  }

  bool get _addressMatchesGeocoded =>
      _pin != null &&
      StoreApi.normalizeAddress(_addressCtrl.text) ==
          StoreApi.normalizeAddress(_geocodedAddress);

  bool get _addressChanged =>
      !_isEditing ||
      StoreApi.normalizeAddress(_addressCtrl.text) !=
          StoreApi.normalizeAddress(widget.store!.address);

  bool get _coordsChanged =>
      !_isEditing ||
      _pin == null ||
      (_pin!.latitude - widget.store!.latitude).abs() > 1e-7 ||
      (_pin!.longitude - widget.store!.longitude).abs() > 1e-7;

  void _onAddressChanged(String _) {
    _searchGen++;
    setState(() {
      _pin = null;
      _latCtrl.clear();
      _lngCtrl.clear();
      _candidates = const [];
      _geocodeToken = null;
      _geocodedAddress = '';
      _confirmed = false;
      _searched = false;
      _searching = false;
      _searchError = null;
    });
  }

  Future<void> _searchAddress() async {
    FocusScope.of(context).unfocus();
    final query = StoreApi.normalizeAddress(_addressCtrl.text);
    if (query.length < 5) {
      setState(
        () => _searchError =
            'Tulis alamat lengkap minimal 5 karakter sebelum mencari.',
      );
      return;
    }
    final gen = ++_searchGen;
    setState(() {
      _searching = true;
      _searchError = null;
      _candidates = const [];
      _pin = null;
      _latCtrl.clear();
      _lngCtrl.clear();
      _geocodeToken = null;
      _confirmed = false;
      _searched = false;
    });

    try {
      final res = await StoreApi.geocode(query);
      if (!mounted || gen != _searchGen) return;
      setState(() {
        _searching = false;
        _searched = true;
        _candidates = res.results;
        _geocodeToken = res.geocodeToken;
        _geocodedAddress = query;
      });
      if (res.results.length == 1) {
        final only = res.results.first;
        _movePin(LatLng(only.latitude, only.longitude), zoom: 16.0);
      }
    } on ApiException catch (e) {
      if (!mounted || gen != _searchGen) return;
      setState(() {
        _searching = false;
        _searchError = e.message;
      });
    } catch (_) {
      if (!mounted || gen != _searchGen) return;
      setState(() {
        _searching = false;
        _searchError = 'Gagal mencari koordinat alamat.';
      });
    }
  }

  void _movePin(LatLng point, {double? zoom}) {
    setState(() {
      _pin = point;
      _latCtrl.text = point.latitude.toStringAsFixed(6);
      _lngCtrl.text = point.longitude.toStringAsFixed(6);
      _confirmed = false;
    });
    try {
      _mapCtrl.move(point, zoom ?? _mapCtrl.camera.zoom);
    } catch (_) {
      // Abaikan bila MapController belum terpasang pada frame pertama.
    }
  }

  void _onCoordinateEdited() {
    final lat = double.tryParse(_latCtrl.text.trim().replaceAll(',', '.'));
    final lng = double.tryParse(_lngCtrl.text.trim().replaceAll(',', '.'));
    if (lat != null &&
        lng != null &&
        lat >= -90 &&
        lat <= 90 &&
        lng >= -180 &&
        lng <= 180) {
      setState(() {
        _pin = LatLng(lat, lng);
        _confirmed = false;
      });
      try {
        _mapCtrl.move(_pin!, _mapCtrl.camera.zoom);
      } catch (_) {}
    } else {
      setState(() => _confirmed = false);
    }
  }

  void _zoomBy(double delta) {
    try {
      final cam = _mapCtrl.camera;
      _mapCtrl.move(cam.center, (cam.zoom + delta).clamp(11.0, 18.0));
    } catch (_) {}
  }

  Future<void> _pickSessionTime(
    int dayIndex,
    int sessionIndex,
    bool isStart,
  ) async {
    final current = _hours[dayIndex].sessions[sessionIndex];
    final raw = isStart ? current.start : current.end;
    final parts = raw.split(':');
    final initial = TimeOfDay(
      hour: int.tryParse(parts.elementAtOrNull(0) ?? '') ?? (isStart ? 8 : 21),
      minute: int.tryParse(parts.elementAtOrNull(1) ?? '') ?? 0,
    );

    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
      builder: (ctx, child) => MediaQuery(
        data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked == null || !mounted) return;
    final formatted =
        '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';

    setState(() {
      final day = _hours[dayIndex];
      final updatedSessions = [...day.sessions];
      final old = updatedSessions[sessionIndex];
      updatedSessions[sessionIndex] = StoreSession(
        start: isStart ? formatted : old.start,
        end: isStart ? old.end : formatted,
      );
      _hours[dayIndex] = day.copyWith(sessions: updatedSessions);
    });
  }

  String? _validateSchedule() {
    final intervals = <(int, int)>[];
    for (final day in _hours) {
      if (!day.enabled) continue;
      if (day.sessions.isEmpty) {
        return '${day.dayName} aktif tetapi belum memiliki sesi jam buka.';
      }
      for (final s in day.sessions) {
        final startMins = _toMinutes(s.start);
        var endMins = _toMinutes(s.end);
        if (startMins == endMins) {
          return 'Jam buka dan tutup pada ${day.dayName} harus berbeda.';
        }
        if (endMins < startMins) endMins += 1440;
        intervals.add((day.day * 1440 + startMins, day.day * 1440 + endMins));
      }
    }
    final wrapped = [
      ...intervals,
      for (final (a, b) in intervals) (a + 10080, b + 10080),
    ]..sort((x, y) => x.$1.compareTo(y.$1));
    for (var i = 0; i + 1 < wrapped.length; i++) {
      if (wrapped[i].$2 > wrapped[i + 1].$1) {
        return 'Sesi jam buka tidak boleh tumpang tindih.';
      }
    }
    return null;
  }

  int _toMinutes(String hhmm) {
    final parts = hhmm.split(':');
    final h = int.tryParse(parts[0]) ?? 0;
    final m = int.tryParse(parts[1]) ?? 0;
    return h * 60 + m;
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() => _formError = null);

    // Terapkan crop foto profil secara otomatis jika pengguna masih membuka editor crop
    final cropOk = await _photoCtrl.applyPendingCropIfNeeded();
    if (!mounted || !cropOk) return;

    if (!_formKey.currentState!.validate()) return;
    if (_category.isEmpty) {
      setState(() => _formError = 'Pilih kategori toko terlebih dahulu.');
      return;
    }
    if (_pin == null || !_addressMatchesGeocoded) {
      setState(
        () => _formError = 'Cari alamat dengan tombol "Cari lokasi alamat" lalu pilih titik pin toko.',
      );
      return;
    }
    if ((_addressChanged || _coordsChanged) && !_confirmed) {
      setState(
        () => _formError =
            'Centang konfirmasi posisi pin toko sebelum menyimpan.',
      );
      return;
    }
    if (_addressChanged && (_geocodeToken == null || _geocodeToken!.isEmpty)) {
      setState(
        () => _formError = 'Cari ulang alamat untuk mendapatkan token lokasi sebelum menyimpan.',
      );
      return;
    }
    final scheduleError = _validateSchedule();
    if (scheduleError != null) {
      setState(() => _formError = scheduleError);
      return;
    }

    // Ambil jam default dari hari aktif pertama sebagai fallback opening_time/closing_time.
    final firstOpen = _hours
        .where((d) => d.enabled && d.sessions.isNotEmpty)
        .firstOrNull;
    final openingTime = firstOpen?.sessions.first.start ?? '08:00';
    final closingTime = firstOpen?.sessions.last.end ?? '21:00';

    final payload = <String, dynamic>{
      'name': _nameCtrl.text.trim(),
      'description': _descCtrl.text.trim(),
      'category': _category,
      'address': StoreApi.normalizeAddress(_addressCtrl.text),
      'neighborhood': _neighborhoodCtrl.text.trim(),
      'city': _cityCtrl.text.trim().isEmpty ? 'Depok' : _cityCtrl.text.trim(),
      'landmark': _landmarkCtrl.text.trim(),
      'opening_time': openingTime,
      'closing_time': closingTime,
      'weekly_hours': [for (final d in _hours) d.toJson()],
      'latitude': _pin!.latitude,
      'longitude': _pin!.longitude,
      if (_addressChanged || _coordsChanged) 'location_confirmed': _confirmed,
      if (_addressChanged && _geocodeToken != null)
        'geocode_token': _geocodeToken,
      if (_isEditing && _removePhoto && _croppedPhotoBytes == null)
        'profile_picture': '',
    };

    setState(() => _saving = true);
    try {
      final saved = await context.read<PartnerStoreNotifier>().saveStore(
        existing: widget.store,
        payload: payload,
        imageBytes: _croppedPhotoBytes,
        imageFileName: _photoFileName,
      );
      if (!mounted) return;
      showMessage(
        context,
        _isEditing
            ? 'Data toko berhasil diperbarui.'
            : 'Selamat! Toko ${saved.name} berhasil didaftarkan.',
      );
      Navigator.pop(context, saved);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _formError = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _formError = 'Gagal menyimpan data toko.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: Text(_isEditing ? 'Edit Toko' : 'Daftarkan Toko')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpace.lg),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_formError != null) ErrorBand(_formError!),
                    const SectionHeader('1. Identitas Toko'),
                    const SizedBox(height: AppSpace.sm),
                    AppInput(
                      label: 'Nama toko',
                      controller: _nameCtrl,
                      hint: 'Mis. Toko Roti Margonda',
                      help: 'Tampil di peta dan tiket pembeli (maks. 60 karakter).',
                      maxLength: 60,
                      enabled: !_saving,
                      textInputAction: TextInputAction.next,
                      onChanged: (_) => setState(() {}),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Nama toko wajib diisi.'
                          : null,
                    ),
                    const SizedBox(height: AppSpace.md),
                    AppInput(
                      label: 'Deskripsi toko',
                      controller: _descCtrl,
                      hint: 'Ceritakan jenis makanan atau keunggulan tokomu',
                      maxLines: 3,
                      maxLength: 280,
                      enabled: !_saving,
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Deskripsi toko wajib diisi.'
                          : null,
                    ),
                    const SizedBox(height: AppSpace.md),
                    ProfilePhotoPicker(
                      initials: _storeInitials,
                      existingImageUrl: widget.store?.profilePicture,
                      enabled: !_saving,
                      controller: _photoCtrl,
                      onChanged: (bytes, fileName, removed) {
                        setState(() {
                          _croppedPhotoBytes = bytes;
                          _photoFileName = fileName;
                          _removePhoto = removed;
                        });
                      },
                    ),
                    const SizedBox(height: AppSpace.md),
                    Text('Kategori toko', style: t.labelMedium),
                    const SizedBox(height: AppSpace.sm),
                    Wrap(
                      spacing: AppSpace.sm,
                      runSpacing: AppSpace.sm,
                      children: [
                        for (final cat in storeCategories)
                          AppChip(
                            cat,
                            selected: _category == cat,
                            onSelected: _saving
                                ? null
                                : (_) => setState(() => _category = cat),
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpace.xl),
                    const SectionHeader('2. Alamat & Geocoding Toko'),
                    const SizedBox(height: AppSpace.xs),
                    Text(
                      'Cari alamat lewat Nominatim, lalu sesuaikan & konfirmasi pin toko pada peta.',
                      style: t.bodySmall,
                    ),
                    const SizedBox(height: AppSpace.md),
                    AppInput(
                      label: 'Alamat lengkap',
                      controller: _addressCtrl,
                      hint: 'Jl. Margonda Raya No. 358, Pondok Cina, Beji',
                      maxLines: 2,
                      maxLength: 250,
                      enabled: !_saving,
                      onChanged: _onAddressChanged,
                      validator: (v) {
                        final norm = StoreApi.normalizeAddress(v ?? '');
                        if (norm.length < 5) {
                          return 'Tulis alamat lengkap minimal 5 karakter.';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: AppSpace.md),
                    Row(
                      children: [
                        Expanded(
                          child: AppInput(
                            label: 'Kelurahan',
                            controller: _neighborhoodCtrl,
                            hint: 'Pondok Cina',
                            maxLength: 120,
                            enabled: !_saving,
                          ),
                        ),
                        const SizedBox(width: AppSpace.md),
                        Expanded(
                          child: AppInput(
                            label: 'Kota',
                            controller: _cityCtrl,
                            hint: 'Depok',
                            maxLength: 80,
                            enabled: !_saving,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpace.md),
                    AppInput(
                      label: 'Patokan (opsional)',
                      controller: _landmarkCtrl,
                      hint: 'Mis. Seberang Stasiun Pondok Cina',
                      help: 'Tampil di profil dan tiket pembeli.',
                      maxLength: 250,
                      enabled: !_saving,
                    ),
                    const SizedBox(height: AppSpace.md),
                    AppButton.secondary(
                      'Cari lokasi alamat',
                      icon: Icons.search,
                      expand: true,
                      loading: _searching,
                      onPressed: _saving ? null : _searchAddress,
                    ),
                    if (_searchError != null) ...[
                      const SizedBox(height: AppSpace.md),
                      ErrorBand(_searchError!),
                    ],
                    if (_searched && _candidates.isEmpty) ...[
                      const SizedBox(height: AppSpace.md),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpace.md),
                          child: Text(
                            'Alamat belum ditemukan. Tambahkan nama jalan, kelurahan, kota, atau kode pos.',
                            style: t.bodyMedium?.copyWith(color: c.textMuted),
                          ),
                        ),
                      ),
                    ],
                    if (_candidates.isNotEmpty) ...[
                      const SizedBox(height: AppSpace.md),
                      Text(
                        'Pilih hasil geocoding yang sesuai',
                        style: t.labelMedium,
                      ),
                      const SizedBox(height: AppSpace.xs),
                      for (final candidate in _candidates)
                        Padding(
                          padding: const EdgeInsets.only(bottom: AppSpace.xs),
                          child: Card(
                            child: ListTile(
                              leading: Icon(
                                _pin != null &&
                                        (_pin!.latitude - candidate.latitude)
                                                .abs() <
                                            1e-6 &&
                                        (_pin!.longitude - candidate.longitude)
                                                .abs() <
                                            1e-6
                                    ? Icons.radio_button_checked
                                    : Icons.radio_button_unchecked,
                                color: c.primary,
                              ),
                              title: Text(
                                candidate.displayName,
                                style: t.bodyMedium,
                              ),
                              subtitle: Text(
                                '${candidate.latitude.toStringAsFixed(5)}, ${candidate.longitude.toStringAsFixed(5)}',
                                style: t.bodySmall,
                              ),
                              onTap: _saving
                                  ? null
                                  : () => _movePin(
                                      LatLng(
                                        candidate.latitude,
                                        candidate.longitude,
                                      ),
                                      zoom: 16.0,
                                    ),
                            ),
                          ),
                        ),
                    ],
                    if (_pin != null && _addressMatchesGeocoded) ...[
                      const SizedBox(height: AppSpace.lg),
                      Text(
                        'Konfirmasi pin di peta (ketuk peta untuk menggeser pin)',
                        style: t.labelMedium,
                      ),
                      const SizedBox(height: AppSpace.sm),
                      Container(
                        height: 220,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(AppRadius.md),
                          border: Border.all(color: c.border),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Stack(
                          children: [
                            FlutterMap(
                              mapController: _mapCtrl,
                              options: MapOptions(
                                initialCenter: _pin ?? _defaultCenter,
                                initialZoom: 16.0,
                                onTap: (_, point) {
                                  if (!_saving) _movePin(point);
                                },
                              ),
                              children: [
                                TileLayer(
                                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                                  userAgentPackageName:
                                      'com.habisin.habisin_mobile',
                                ),
                                MarkerLayer(
                                  markers: [
                                    Marker(
                                      point: _pin!,
                                      width: 140,
                                      height: 44,
                                      alignment: Alignment.topCenter,
                                      child: const FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Sticker(
                                          'Pin toko',
                                          kind: StickerKind.selected,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            Positioned(
                              right: AppSpace.sm,
                              top: AppSpace.sm,
                              child: Column(
                                children: [
                                  _MapZoomButton(
                                    icon: Icons.add,
                                    tooltip: 'Perbesar peta',
                                    onTap: () => _zoomBy(1),
                                  ),
                                  const SizedBox(height: AppSpace.xs),
                                  _MapZoomButton(
                                    icon: Icons.remove,
                                    tooltip: 'Perkecil peta',
                                    onTap: () => _zoomBy(-1),
                                  ),
                                ],
                              ),
                            ),
                            Positioned(
                              right: AppSpace.sm,
                              bottom: AppSpace.xs,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.light.surface.withValues(
                                    alpha: 0.9,
                                  ),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  '© OpenStreetMap',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: AppColors.light.text,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpace.md),
                      Row(
                        children: [
                          Expanded(
                            child: AppInput(
                              label: 'Latitude',
                              controller: _latCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                    signed: true,
                                  ),
                              enabled: !_saving,
                              onChanged: (_) => _onCoordinateEdited(),
                              validator: (v) {
                                final n = double.tryParse(
                                  (v ?? '').trim().replaceAll(',', '.'),
                                );
                                if (n == null || n < -90 || n > 90) {
                                  return 'Latitude -90..90.';
                                }
                                return null;
                              },
                            ),
                          ),
                          const SizedBox(width: AppSpace.md),
                          Expanded(
                            child: AppInput(
                              label: 'Longitude',
                              controller: _lngCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                    signed: true,
                                  ),
                              enabled: !_saving,
                              onChanged: (_) => _onCoordinateEdited(),
                              validator: (v) {
                                final n = double.tryParse(
                                  (v ?? '').trim().replaceAll(',', '.'),
                                );
                                if (n == null || n < -180 || n > 180) {
                                  return 'Longitude -180..180.';
                                }
                                return null;
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpace.sm),
                      CheckboxListTile(
                        value: _confirmed,
                        onChanged: _saving
                            ? null
                            : (v) => setState(() => _confirmed = v ?? false),
                        controlAffinity: ListTileControlAffinity.leading,
                        contentPadding: EdgeInsets.zero,
                        title: const Text(
                          'Saya sudah memastikan pin berada di lokasi toko yang benar.',
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpace.xl),
                    SectionHeader(
                      '3. Jam Buka (WIB)',
                      action: 'Salin Senin',
                      onAction: _saving
                          ? null
                          : () {
                              final monday = _hours.first;
                              setState(() {
                                _hours = [
                                  for (final d in _hours)
                                    StoreDaySchedule(
                                      day: d.day,
                                      enabled: monday.enabled,
                                      sessions: [...monday.sessions],
                                    ),
                                ];
                              });
                              showMessage(
                                context,
                                'Jadwal Senin disalin ke semua hari.',
                              );
                            },
                    ),
                    const SizedBox(height: AppSpace.xs),
                    Text(
                      'Maksimal 3 sesi per hari. Jam tutup lebih awal berarti berlanjut ke hari berikutnya.',
                      style: t.bodySmall,
                    ),
                    const SizedBox(height: AppSpace.sm),
                    Card(
                      child: Column(
                        children: [
                          for (var i = 0; i < _hours.length; i++) ...[
                            if (i > 0) const Divider(),
                            _ScheduleDayRow(
                              schedule: _hours[i],
                              disabled: _saving,
                              onToggle: (enabled) {
                                setState(() {
                                  final day = _hours[i];
                                  _hours[i] = day.copyWith(
                                    enabled: enabled,
                                    sessions: enabled && day.sessions.isEmpty
                                        ? const [
                                            StoreSession(
                                              start: '08:00',
                                              end: '21:00',
                                            ),
                                          ]
                                        : day.sessions,
                                  );
                                });
                              },
                              onPickTime: (sessionIdx, isStart) =>
                                  _pickSessionTime(i, sessionIdx, isStart),
                              onAddSession: () {
                                setState(() {
                                  final day = _hours[i];
                                  if (day.sessions.length < 3) {
                                    _hours[i] = day.copyWith(
                                      sessions: [
                                        ...day.sessions,
                                        const StoreSession(
                                          start: '13:00',
                                          end: '21:00',
                                        ),
                                      ],
                                    );
                                  }
                                });
                              },
                              onRemoveSession: (sessionIdx) {
                                setState(() {
                                  final day = _hours[i];
                                  final next = [...day.sessions]
                                    ..removeAt(sessionIdx);
                                  _hours[i] = day.copyWith(sessions: next);
                                });
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpace.xl),
                    Row(
                      children: [
                        Expanded(
                          child: AppButton.secondary(
                            'Batalkan',
                            onPressed: _saving
                                ? null
                                : () => Navigator.pop(context),
                          ),
                        ),
                        const SizedBox(width: AppSpace.md),
                        Expanded(
                          flex: 2,
                          child: AppButton(
                            _isEditing ? 'Simpan perubahan' : 'Daftarkan toko',
                            icon: Icons.check,
                            loading: _saving,
                            onPressed: _submit,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MapZoomButton extends StatelessWidget {
  const _MapZoomButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.light.surface,
      borderRadius: BorderRadius.circular(AppRadius.sm),
      elevation: 1,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.sm),
        onTap: onTap,
        child: Tooltip(
          message: tooltip,
          child: SizedBox(
            width: 36,
            height: 36,
            child: Icon(icon, size: 20, color: AppColors.light.text),
          ),
        ),
      ),
    );
  }
}

class _ScheduleDayRow extends StatelessWidget {
  const _ScheduleDayRow({
    required this.schedule,
    required this.disabled,
    required this.onToggle,
    required this.onPickTime,
    required this.onAddSession,
    required this.onRemoveSession,
  });

  final StoreDaySchedule schedule;
  final bool disabled;
  final ValueChanged<bool> onToggle;
  final void Function(int sessionIndex, bool isStart) onPickTime;
  final VoidCallback onAddSession;
  final ValueChanged<int> onRemoveSession;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.md,
        vertical: AppSpace.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(schedule.dayName, style: t.titleMedium)),
              Text(schedule.enabled ? 'Buka' : 'Tutup', style: t.bodySmall),
              const SizedBox(width: AppSpace.xs),
              Switch(
                value: schedule.enabled,
                onChanged: disabled ? null : onToggle,
              ),
            ],
          ),
          if (schedule.enabled) ...[
            for (var s = 0; s < schedule.sessions.length; s++)
              Padding(
                padding: const EdgeInsets.only(top: AppSpace.xs),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: disabled ? null : () => onPickTime(s, true),
                        child: Text(
                          schedule.sessions[s].start,
                          style: AppText.mono,
                        ),
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: AppSpace.sm),
                      child: Text('–'),
                    ),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: disabled ? null : () => onPickTime(s, false),
                        child: Text(
                          schedule.sessions[s].end,
                          style: AppText.mono,
                        ),
                      ),
                    ),
                    if (schedule.sessions.length > 1)
                      IconButton(
                        tooltip: 'Hapus sesi',
                        icon: Icon(Icons.delete_outline, color: c.error),
                        onPressed: disabled ? null : () => onRemoveSession(s),
                      ),
                  ],
                ),
              ),
            if (schedule.sessions.length < 3)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: disabled ? null : onAddSession,
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('Tambah sesi'),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
