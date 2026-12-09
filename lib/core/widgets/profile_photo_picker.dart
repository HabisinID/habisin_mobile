import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:image_picker/image_picker.dart';

import '../theme.dart';
import 'components.dart';

/// Controller agar halaman form dapat menerapkan crop yang masih terbuka saat tombol Simpan ditekan.
class ProfilePhotoPickerController {
  Future<bool> Function()? _applyPendingCrop;

  /// Jika pengguna masih berada di mode crop, terapkan crop secara otomatis sebelum submit.
  Future<bool> applyPendingCropIfNeeded() async {
    final fn = _applyPendingCrop;
    if (fn == null) return true;
    return fn();
  }
}

/// Kartu pemilih & editor crop 1:1 untuk foto profil (dipakai oleh Profil Akun & Profil Toko).
/// Mendukung pratinjau lingkaran, inisial fallback, zoom slider/pinch, putar 90°, reset, dan hapus foto.
class ProfilePhotoPicker extends StatefulWidget {
  const ProfilePhotoPicker({
    super.key,
    required this.initials,
    this.existingImageUrl,
    this.enabled = true,
    this.controller,
    this.title = 'Foto profil',
    this.subtitle = 'Biar lebih mudah dikenali.',
    this.onChanged,
  });

  final String initials;
  final String? existingImageUrl;
  final bool enabled;
  final ProfilePhotoPickerController? controller;
  final String title;
  final String subtitle;

  /// Dipanggil setiap kali hasil crop baru siap atau status hapus foto berubah.
  final void Function(Uint8List? croppedBytes, String? fileName, bool removed)?
  onChanged;

  @override
  State<ProfilePhotoPicker> createState() => _ProfilePhotoPickerState();
}

class _ProfilePhotoPickerState extends State<ProfilePhotoPicker> {
  static const int _cropSize = 800;
  static const int _cropFallbackSize = 512;

  final _picker = ImagePicker();
  final _transformController = TransformationController();
  final _cropBoundaryKey = GlobalKey();

  Uint8List? _pickedBytes;
  Uint8List? _croppedBytes;
  String? _fileName;
  bool _removed = false;
  bool _isCropping = false;
  bool _cropping = false;
  double _previewZoom = 1.0;
  int _quarterTurns = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    widget.controller?._applyPendingCrop = _applyPendingCropIfNeeded;
  }

  @override
  void didUpdateWidget(covariant ProfilePhotoPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?._applyPendingCrop = null;
      widget.controller?._applyPendingCrop = _applyPendingCropIfNeeded;
    }
  }

  @override
  void dispose() {
    widget.controller?._applyPendingCrop = null;
    _transformController.dispose();
    super.dispose();
  }

  void _notifyParent() {
    widget.onChanged?.call(_croppedBytes, _fileName, _removed);
  }

  Future<bool> _applyPendingCropIfNeeded() async {
    if (_isCropping && _pickedBytes != null) {
      return _applyCrop();
    }
    return true;
  }

  /// Pilih foto dari galeri lalu langsung buka mode crop 1:1.
  Future<void> _pickPhoto() async {
    if (!widget.enabled || _cropping) return;
    try {
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 2048,
        imageQuality: 92,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (bytes.length > 5 * 1024 * 1024) {
        if (mounted) {
          setState(() => _error = 'Ukuran foto maksimal 5 MiB.');
        }
        return;
      }
      if (!mounted) return;
      setState(() {
        _pickedBytes = bytes;
        _fileName = picked.name;
        _isCropping = true;
        _removed = false;
        _previewZoom = 1.0;
        _quarterTurns = 0;
        _transformController.value = Matrix4.identity();
        _error = null;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Gagal membuka pemilih foto.');
      }
    }
  }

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

  void _syncZoomFromMatrix() {
    final scale = _transformController.value.getMaxScaleOnAxis().clamp(
      1.0,
      3.0,
    );
    if ((scale - _previewZoom).abs() > 0.02) {
      setState(() => _previewZoom = scale);
    }
  }

  /// Render area crop 1:1 menjadi PNG tepat 800x800 px (fallback 512x512 px bila > 4.5 MiB).
  Future<Uint8List?> _renderCroppedSquareBytes() async {
    final ctx = _cropBoundaryKey.currentContext;
    final boundary = ctx?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null ||
        boundary.size.width <= 0 ||
        boundary.size.height <= 0) {
      return null;
    }

    final ratio = (_cropSize / boundary.size.width).clamp(1.0, 4.0);
    final captured = await boundary.toImage(pixelRatio: ratio);
    try {
      final png = await _encodeExactSquarePng(captured, _cropSize);
      if (png != null && png.length <= 4500 * 1024) return png;
      return await _encodeExactSquarePng(captured, _cropFallbackSize);
    } finally {
      captured.dispose();
    }
  }

  Future<Uint8List?> _encodeExactSquarePng(ui.Image source, int size) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final src = Rect.fromLTWH(
      0,
      0,
      source.width.toDouble(),
      source.height.toDouble(),
    );
    final dst = Rect.fromLTWH(0, 0, size.toDouble(), size.toDouble());
    canvas.drawImageRect(
      source,
      src,
      dst,
      Paint()..filterQuality = FilterQuality.high,
    );
    final picture = recorder.endRecording();
    final resized = await picture.toImage(size, size);
    try {
      final data = await resized.toByteData(format: ui.ImageByteFormat.png);
      return data?.buffer.asUint8List();
    } finally {
      resized.dispose();
      picture.dispose();
    }
  }

  Future<bool> _applyCrop() async {
    if (_pickedBytes == null || _cropping) return false;
    setState(() {
      _cropping = true;
      _error = null;
    });
    try {
      final cropped = await _renderCroppedSquareBytes();
      if (!mounted) return false;
      if (cropped == null) {
        setState(() => _error = 'Gagal memotong foto profil. Coba lagi.');
        return false;
      }
      final baseName = (_fileName ?? 'profile').replaceAll(
        RegExp(r'\.[^.]+$'),
        '',
      );
      setState(() {
        _croppedBytes = cropped;
        _fileName = '${baseName}_1x1.png';
        _isCropping = false;
        _removed = false;
      });
      _notifyParent();
      return true;
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Gagal memproses crop foto profil.');
      }
      return false;
    } finally {
      if (mounted) setState(() => _cropping = false);
    }
  }

  void _removePhoto() {
    if (!widget.enabled || _cropping) return;
    setState(() {
      _pickedBytes = null;
      _croppedBytes = null;
      _fileName = null;
      _isCropping = false;
      _removed =
          widget.existingImageUrl != null &&
          widget.existingImageUrl!.isNotEmpty;
      _error = null;
    });
    _notifyParent();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final hasExisting =
        widget.existingImageUrl != null &&
        widget.existingImageUrl!.isNotEmpty &&
        !_removed;
    final hasAnyPhoto = _croppedBytes != null || hasExisting;

    ImageProvider<Object>? avatarImage;
    if (_croppedBytes != null) {
      avatarImage = MemoryImage(_croppedBytes!);
    } else if (hasExisting) {
      avatarImage = NetworkImage(widget.existingImageUrl!);
    }

    return Container(
      padding: const EdgeInsets.all(AppSpace.lg),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(
          color: _error != null ? c.error : c.border,
          width: _error != null ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Avatar lingkaran + badge ikon kamera sesuai desain referensi
              InkWell(
                onTap: widget.enabled ? _pickPhoto : null,
                borderRadius: BorderRadius.circular(40),
                child: SizedBox(
                  width: 72,
                  height: 72,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      CircleAvatar(
                        radius: 36,
                        backgroundColor: c.primaryTint,
                        foregroundImage: avatarImage,
                        onForegroundImageError: avatarImage != null
                            ? (_, _) {}
                            : null,
                        child: Text(
                          widget.initials,
                          style: t.titleLarge?.copyWith(color: c.primary),
                        ),
                      ),
                      Positioned(
                        right: -2,
                        bottom: -2,
                        child: Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(
                            color: c.primary,
                            shape: BoxShape.circle,
                            border: Border.all(color: c.surface, width: 2),
                          ),
                          child: Icon(
                            Icons.photo_camera_outlined,
                            size: 14,
                            color: c.onPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: AppSpace.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.title, style: t.titleMedium),
                    const SizedBox(height: 2),
                    Text(
                      widget.subtitle,
                      style: t.bodySmall?.copyWith(color: c.textMuted),
                    ),
                    const SizedBox(height: AppSpace.sm),
                    Wrap(
                      spacing: AppSpace.sm,
                      runSpacing: AppSpace.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        OutlinedButton.icon(
                          onPressed: widget.enabled && !_cropping
                              ? _pickPhoto
                              : null,
                          icon: const Icon(Icons.upload_outlined, size: 18),
                          label: Text(
                            hasAnyPhoto ? 'Ganti foto' : 'Pilih foto',
                          ),
                        ),
                        if (_croppedBytes != null && _pickedBytes != null)
                          TextButton.icon(
                            onPressed: widget.enabled && !_cropping
                                ? () => setState(() => _isCropping = true)
                                : null,
                            icon: const Icon(Icons.crop, size: 16),
                            label: const Text('Atur crop'),
                          ),
                        if (hasAnyPhoto)
                          TextButton(
                            onPressed: widget.enabled && !_cropping
                                ? _removePhoto
                                : null,
                            child: Text(
                              'Hapus foto',
                              style: TextStyle(color: c.error),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpace.xs),
                    Text(
                      'JPEG, PNG, atau WebP · Maks. 5 MiB · 20 megapiksel',
                      style: t.bodySmall?.copyWith(color: c.textMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (_isCropping && _pickedBytes != null) ...[
            const Divider(height: AppSpace.xl),
            Text('Atur foto profil · 1:1', style: t.titleSmall),
            const SizedBox(height: 4),
            Text(
              'Geser foto pada area crop. Cubit atau atur zoom untuk memperbesar.',
              style: t.bodySmall?.copyWith(color: c.textMuted),
            ),
            const SizedBox(height: AppSpace.sm),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        // RepaintBoundary membungkus foto saja agar garis panduan tidak ikut tersimpan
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
                        const IgnorePointer(
                          child: CustomPaint(
                            painter: _AvatarCropGuidePainter(),
                          ),
                        ),
                      ],
                    ),
                  ),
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
              onChanged: _cropping ? null : _setPreviewZoom,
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
                              _fileName = null;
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
          ],
          if (_error != null) ...[
            const SizedBox(height: AppSpace.sm),
            Text(_error!, style: t.bodySmall?.copyWith(color: c.error)),
          ],
        ],
      ),
    );
  }
}

/// Garis bantu grid 3x3 dan lingkaran avatar pada editor crop 1:1.
class _AvatarCropGuidePainter extends CustomPainter {
  const _AvatarCropGuidePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final borderPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    canvas.drawRect(Offset.zero & size, borderPaint);
    for (final fraction in const [1 / 3, 2 / 3]) {
      final x = size.width * fraction;
      final y = size.height * fraction;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    // Lingkaran panduan agar pengguna bisa memusatkan wajah/logo toko di area avatar
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.shortestSide / 2) - 1;
    canvas.drawCircle(center, radius, borderPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
