import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/services/api_service.dart';
import '../../core/state.dart';
import '../../core/theme.dart';
import '../../core/widgets/components.dart';
import '../../core/widgets/profile_photo_picker.dart';
import 'auth_store.dart';
import 'models/user.dart';

/// Halaman Edit Profil (`PATCH /api/auth/me`).
class EditProfilePage extends StatefulWidget {
  const EditProfilePage({super.key, required this.user});

  final User user;

  @override
  State<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends State<EditProfilePage> {
  final _formKey = GlobalKey<FormState>();
  final _photoCtrl = ProfilePhotoPickerController();
  late final _nameCtrl = TextEditingController(text: widget.user.name);
  late final _emailCtrl = TextEditingController(text: widget.user.email);

  Uint8List? _croppedPhotoBytes;
  String? _photoFileName;
  bool _removePicture = false;
  bool _saving = false;
  String? _error;

  static final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final cropOk = await _photoCtrl.applyPendingCropIfNeeded();
    if (!mounted || !cropOk) return;
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      await context.read<AuthStore>().updateProfile(
        name: _nameCtrl.text,
        email: _emailCtrl.text,
        removePicture: _removePicture,
        imageBytes: _croppedPhotoBytes,
        imageFileName: _photoFileName,
      );
      if (!mounted) return;
      showMessage(context, 'Profil berhasil disimpan.');
      Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Gagal menyimpan profil.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Edit Profil')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpace.lg),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_error != null) ErrorBand(_error!),
                    ProfilePhotoPicker(
                      initials: widget.user.initials,
                      existingImageUrl: widget.user.profilePicture,
                      enabled: !_saving,
                      controller: _photoCtrl,
                      onChanged: (bytes, fileName, removed) {
                        setState(() {
                          _croppedPhotoBytes = bytes;
                          _photoFileName = fileName;
                          _removePicture = removed;
                        });
                      },
                    ),
                    const SizedBox(height: AppSpace.md),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpace.md),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '@${widget.user.username}',
                              style: t.titleMedium,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Username dan peran (${widget.user.roleLabel}) tidak dapat diubah.',
                              style: t.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpace.lg),
                    AppInput(
                      label: 'Nama lengkap',
                      controller: _nameCtrl,
                      hint: 'Nama kamu',
                      prefixIcon: Icons.badge_outlined,
                      maxLength: 150,
                      enabled: !_saving,
                      textInputAction: TextInputAction.next,
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Nama lengkap wajib diisi.'
                          : null,
                    ),
                    const SizedBox(height: AppSpace.md),
                    AppInput(
                      label: 'Email',
                      controller: _emailCtrl,
                      hint: 'kamu@email.com',
                      prefixIcon: Icons.email_outlined,
                      keyboardType: TextInputType.emailAddress,
                      enabled: !_saving,
                      textInputAction: TextInputAction.done,
                      validator: (v) {
                        final val = (v ?? '').trim();
                        if (val.isEmpty) return 'Email wajib diisi.';
                        if (!_emailPattern.hasMatch(val)) {
                          return 'Format email tidak valid.';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: AppSpace.xl),
                    AppButton(
                      'Simpan perubahan',
                      expand: true,
                      loading: _saving,
                      onPressed: _submit,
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

/// Halaman Ganti Password (`POST /api/auth/password`).
class ChangePasswordPage extends StatefulWidget {
  const ChangePasswordPage({super.key});

  @override
  State<ChangePasswordPage> createState() => _ChangePasswordPageState();
}

class _ChangePasswordPageState extends State<ChangePasswordPage> {
  final _formKey = GlobalKey<FormState>();
  final _oldCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();

  bool _hideOld = true;
  bool _hideNew = true;
  bool _hideConfirm = true;
  bool _saving = false;
  String? _error;

  static final _hasLetter = RegExp(r'[A-Za-z]');
  static final _hasDigit = RegExp(r'[0-9]');

  @override
  void dispose() {
    _oldCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      await context.read<AuthStore>().changePassword(
        oldPassword: _oldCtrl.text,
        newPassword: _newCtrl.text,
        newPasswordConfirm: _confirmCtrl.text,
      );
      if (!mounted) return;
      showMessage(context, 'Password berhasil diubah.');
      Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Gagal mengubah password.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Ganti Password')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpace.lg),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Gunakan minimal 8 karakter dengan kombinasi huruf dan angka.',
                      style: t.bodyMedium?.copyWith(color: c.textMuted),
                    ),
                    const SizedBox(height: AppSpace.lg),
                    if (_error != null) ErrorBand(_error!),
                    AppInput(
                      label: 'Password lama',
                      controller: _oldCtrl,
                      hint: 'Masukkan password saat ini',
                      prefixIcon: Icons.lock_outline,
                      obscureText: _hideOld,
                      enabled: !_saving,
                      textInputAction: TextInputAction.next,
                      suffix: IconButton(
                        tooltip: _hideOld
                            ? 'Tampilkan password'
                            : 'Sembunyikan password',
                        icon: Icon(
                          _hideOld
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                        onPressed: () => setState(() => _hideOld = !_hideOld),
                      ),
                      validator: (v) => (v == null || v.isEmpty)
                          ? 'Password lama wajib diisi.'
                          : null,
                    ),
                    const SizedBox(height: AppSpace.md),
                    AppInput(
                      label: 'Password baru',
                      controller: _newCtrl,
                      hint: 'Minimal 8 karakter, huruf & angka',
                      prefixIcon: Icons.lock_reset_outlined,
                      obscureText: _hideNew,
                      maxLength: 128,
                      enabled: !_saving,
                      textInputAction: TextInputAction.next,
                      suffix: IconButton(
                        tooltip: _hideNew
                            ? 'Tampilkan password'
                            : 'Sembunyikan password',
                        icon: Icon(
                          _hideNew
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                        onPressed: () => setState(() => _hideNew = !_hideNew),
                      ),
                      validator: (v) {
                        final val = v ?? '';
                        if (val.isEmpty) return 'Password baru wajib diisi.';
                        if (val.length < 8 ||
                            !_hasLetter.hasMatch(val) ||
                            !_hasDigit.hasMatch(val)) {
                          return 'Minimal 8 karakter, campur huruf dan angka.';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: AppSpace.md),
                    AppInput(
                      label: 'Konfirmasi password baru',
                      controller: _confirmCtrl,
                      hint: 'Ulangi password baru',
                      prefixIcon: Icons.lock_reset_outlined,
                      obscureText: _hideConfirm,
                      maxLength: 128,
                      enabled: !_saving,
                      textInputAction: TextInputAction.done,
                      suffix: IconButton(
                        tooltip: _hideConfirm
                            ? 'Tampilkan password'
                            : 'Sembunyikan password',
                        icon: Icon(
                          _hideConfirm
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                        onPressed: () =>
                            setState(() => _hideConfirm = !_hideConfirm),
                      ),
                      validator: (v) {
                        if (v == null || v.isEmpty) {
                          return 'Konfirmasi password wajib diisi.';
                        }
                        if (v != _newCtrl.text) {
                          return 'Ulangi password baru harus sama.';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: AppSpace.xl),
                    AppButton(
                      'Simpan password baru',
                      expand: true,
                      loading: _saving,
                      onPressed: _submit,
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

/// Halaman Hapus Akun Permanen (`DELETE /api/auth/me`).
class DeleteAccountPage extends StatefulWidget {
  const DeleteAccountPage({super.key, required this.user});

  final User user;

  @override
  State<DeleteAccountPage> createState() => _DeleteAccountPageState();
}

class _DeleteAccountPageState extends State<DeleteAccountPage> {
  final _formKey = GlobalKey<FormState>();
  final _passwordCtrl = TextEditingController();

  bool _hidePassword = true;
  bool _confirmed = false;
  bool _deleting = false;
  String? _error;

  @override
  void dispose() {
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;
    if (!_confirmed) {
      setState(
        () => _error = 'Centang persetujuan penghapusan akun terlebih dahulu.',
      );
      return;
    }

    setState(() {
      _deleting = true;
      _error = null;
    });

    try {
      await context.read<AuthStore>().deleteAccount(_passwordCtrl.text);
      if (!mounted) return;
      clearUserData(context);
      showMessage(context, 'Akun berhasil dihapus.');
      Navigator.of(context).popUntil((route) => route.isFirst);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Gagal menghapus akun.');
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Hapus Akun')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpace.lg),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ErrorBand(
                      widget.user.isPartner
                          ? 'Akun mitra dan data terkait akan dihapus permanen. Tangani semua pesanan aktif sebelum menghapus akun mitra.'
                          : 'Akun dan riwayat pesanan akan dihapus permanen. Pesanan aktif dibatalkan dan stok dikembalikan.',
                    ),
                    if (_error != null) ErrorBand(_error!),
                    AppInput(
                      label: 'Konfirmasi password',
                      controller: _passwordCtrl,
                      hint: 'Masukkan password untuk konfirmasi',
                      prefixIcon: Icons.lock_outline,
                      obscureText: _hidePassword,
                      enabled: !_deleting,
                      textInputAction: TextInputAction.done,
                      suffix: IconButton(
                        tooltip: _hidePassword
                            ? 'Tampilkan password'
                            : 'Sembunyikan password',
                        icon: Icon(
                          _hidePassword
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                        onPressed: () =>
                            setState(() => _hidePassword = !_hidePassword),
                      ),
                      validator: (v) => (v == null || v.isEmpty)
                          ? 'Password wajib diisi.'
                          : null,
                    ),
                    const SizedBox(height: AppSpace.md),
                    CheckboxListTile(
                      value: _confirmed,
                      onChanged: _deleting
                          ? null
                          : (v) => setState(() => _confirmed = v ?? false),
                      controlAffinity: ListTileControlAffinity.leading,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        'Saya ingin menghapus akun secara permanen.',
                        style: t.bodyMedium?.copyWith(color: c.text),
                      ),
                    ),
                    const SizedBox(height: AppSpace.xl),
                    AppButton.destructive(
                      'Hapus akun permanen',
                      icon: Icons.delete_forever_outlined,
                      expand: true,
                      loading: _deleting,
                      onPressed: _confirmed ? _submit : null,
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
