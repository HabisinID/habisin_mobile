import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/services/api_service.dart';
import '../../core/state.dart';
import '../../core/theme.dart';
import '../../core/widgets/components.dart';
import 'auth_api.dart';
import 'auth_store.dart';

/// Halaman Masuk / Daftar akun HABISIN (Modul 1).
class AuthPage extends StatefulWidget {
  const AuthPage({super.key, this.register = false, this.initialRole = 'buyer'});

  final bool register;
  final String initialRole;

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _usernameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();

  late bool _isRegister = widget.register;
  late String _role = widget.initialRole == 'partner' ? 'partner' : 'buyer';
  bool _hidePassword = true;
  bool _hideConfirm = true;
  bool _submitting = false;
  String? _error;

  // State cek ketersediaan username (debounced)
  Timer? _debounce;
  int _checkGen = 0;
  bool _checkingUsername = false;
  bool? _usernameAvailable;
  bool _usernameValid = true;
  String? _usernameNote;

  static final _usernamePattern = RegExp(r'^[a-zA-Z0-9_]{3,30}$');
  static final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  @override
  void dispose() {
    _debounce?.cancel();
    _nameCtrl.dispose();
    _usernameCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  void _toggleMode() {
    _debounce?.cancel();
    setState(() {
      _isRegister = !_isRegister;
      _error = null;
      _checkingUsername = false;
      _usernameAvailable = null;
      _usernameValid = true;
      _usernameNote = null;
    });
    if (_isRegister && _usernameCtrl.text.trim().isNotEmpty) {
      _onUsernameChanged(_usernameCtrl.text);
    }
  }

  void _onUsernameChanged(String raw) {
    if (!_isRegister) return;
    _debounce?.cancel();
    final value = raw.trim();
    final gen = ++_checkGen;

    if (value.isEmpty) {
      setState(() {
        _checkingUsername = false;
        _usernameAvailable = null;
        _usernameValid = true;
        _usernameNote = null;
      });
      return;
    }

    if (!_usernamePattern.hasMatch(value)) {
      setState(() {
        _checkingUsername = false;
        _usernameAvailable = false;
        _usernameValid = false;
        _usernameNote = 'Gunakan 3–30 huruf, angka, atau underscore.';
      });
      return;
    }

    setState(() {
      _checkingUsername = true;
      _usernameAvailable = null;
      _usernameValid = true;
      _usernameNote = 'Memeriksa ketersediaan username…';
    });

    _debounce = Timer(const Duration(milliseconds: 400), () async {
      try {
        final res = await AuthApi.checkUsername(value);
        if (!mounted || gen != _checkGen) return;
        setState(() {
          _checkingUsername = false;
          _usernameValid = res.valid;
          _usernameAvailable = res.available;
          _usernameNote = !res.valid
              ? 'Gunakan 3–30 huruf, angka, atau underscore.'
              : res.available
                  ? 'Username tersedia ✓'
                  : 'Username sudah digunakan.';
        });
      } catch (_) {
        if (!mounted || gen != _checkGen) return;
        setState(() {
          _checkingUsername = false;
          _usernameAvailable = null;
          _usernameNote = 'Belum bisa memeriksa username.';
        });
      }
    });
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;
    if (_isRegister && _usernameAvailable == false) {
      setState(() => _error = 'Pilih username lain yang tersedia.');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    final auth = context.read<AuthStore>();
    try {
      final user = _isRegister
          ? await auth.register(
              name: _nameCtrl.text,
              username: _usernameCtrl.text,
              email: _emailCtrl.text,
              password: _passwordCtrl.text,
              role: _role,
            )
          : await auth.login(
              username: _usernameCtrl.text,
              password: _passwordCtrl.text,
            );
      if (!mounted) return;
      clearUserData(context);
      final msg = _isRegister && user.isPartner
          ? 'Akun mitra terdaftar! Menunggu persetujuan admin.'
          : 'Selamat datang, ${user.displayName}!';
      showMessage(context, msg);
      if (Navigator.canPop(context)) {
        Navigator.pop(context, true);
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Terjadi kesalahan. Coba lagi.');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;

    Color usernameStatusColor() {
      if (_checkingUsername || _usernameAvailable == null) return c.textMuted;
      if (!_usernameValid || _usernameAvailable == false) return c.error;
      return c.success;
    }

    return Scaffold(
      appBar: AppBar(title: Text(_isRegister ? 'Daftar' : 'Masuk')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpace.lg),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      _isRegister ? 'Buat akun HABISIN' : 'Masuk ke akunmu',
                      style: t.headlineSmall,
                    ),
                    const SizedBox(height: AppSpace.xs),
                    Text(
                      _isRegister
                          ? 'Mulai selamatkan makanan surplus di sekitarmu.'
                          : 'Masuk untuk memesan makanan, melihat tiket, atau mengelola toko.',
                      style: t.bodyMedium?.copyWith(color: c.textMuted),
                    ),
                    const SizedBox(height: AppSpace.xl),
                    if (_error != null) ErrorBand(_error!),
                    if (_isRegister) ...[
                      AppInput(
                        label: 'Nama lengkap',
                        controller: _nameCtrl,
                        hint: 'Nama kamu',
                        prefixIcon: Icons.badge_outlined,
                        maxLength: 150,
                        enabled: !_submitting,
                        textInputAction: TextInputAction.next,
                        validator: (v) => (v == null || v.trim().isEmpty) ? 'Nama lengkap wajib diisi.' : null,
                      ),
                      const SizedBox(height: AppSpace.md),
                    ],
                    AppInput(
                      label: 'Username',
                      controller: _usernameCtrl,
                      hint: 'username_kamu',
                      prefixIcon: Icons.alternate_email,
                      maxLength: 30,
                      enabled: !_submitting,
                      textInputAction: TextInputAction.next,
                      onChanged: _onUsernameChanged,
                      validator: (v) {
                        final val = (v ?? '').trim();
                        if (val.isEmpty) return 'Username wajib diisi.';
                        if (_isRegister && !_usernamePattern.hasMatch(val)) {
                          return 'Gunakan 3–30 huruf, angka, atau underscore.';
                        }
                        return null;
                      },
                    ),
                    if (_isRegister && _usernameNote != null) ...[
                      const SizedBox(height: AppSpace.xs),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          _usernameNote!,
                          style: t.bodySmall?.copyWith(
                            color: usernameStatusColor(),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpace.md),
                    if (_isRegister) ...[
                      AppInput(
                        label: 'Email',
                        controller: _emailCtrl,
                        hint: 'kamu@email.com',
                        prefixIcon: Icons.email_outlined,
                        keyboardType: TextInputType.emailAddress,
                        enabled: !_submitting,
                        textInputAction: TextInputAction.next,
                        validator: (v) {
                          final val = (v ?? '').trim();
                          if (val.isEmpty) return 'Email wajib diisi.';
                          if (!_emailPattern.hasMatch(val)) return 'Format email tidak valid.';
                          return null;
                        },
                      ),
                      const SizedBox(height: AppSpace.md),
                    ],
                    AppInput(
                      label: 'Password',
                      controller: _passwordCtrl,
                      hint: _isRegister ? 'Minimal 8 karakter' : 'Masukkan password',
                      prefixIcon: Icons.lock_outline,
                      obscureText: _hidePassword,
                      maxLength: 128,
                      enabled: !_submitting,
                      textInputAction: _isRegister ? TextInputAction.next : TextInputAction.done,
                      suffix: IconButton(
                        tooltip: _hidePassword ? 'Tampilkan password' : 'Sembunyikan password',
                        icon: Icon(_hidePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                        onPressed: () => setState(() => _hidePassword = !_hidePassword),
                      ),
                      validator: (v) {
                        final val = v ?? '';
                        if (val.isEmpty) return 'Password wajib diisi.';
                        if (_isRegister && val.length < 8) return 'Password minimal 8 karakter.';
                        return null;
                      },
                    ),
                    if (_isRegister) ...[
                      const SizedBox(height: AppSpace.md),
                      AppInput(
                        label: 'Konfirmasi password',
                        controller: _confirmCtrl,
                        hint: 'Ulangi password kamu',
                        prefixIcon: Icons.lock_outline,
                        obscureText: _hideConfirm,
                        maxLength: 128,
                        enabled: !_submitting,
                        textInputAction: TextInputAction.done,
                        suffix: IconButton(
                          tooltip: _hideConfirm ? 'Tampilkan password' : 'Sembunyikan password',
                          icon: Icon(_hideConfirm ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                          onPressed: () => setState(() => _hideConfirm = !_hideConfirm),
                        ),
                        validator: (v) {
                          if (v == null || v.isEmpty) return 'Konfirmasi password wajib diisi.';
                          if (v != _passwordCtrl.text) return 'Konfirmasi password harus sama dengan password.';
                          return null;
                        },
                      ),
                      const SizedBox(height: AppSpace.lg),
                      Text('Daftar sebagai', style: t.labelMedium),
                      const SizedBox(height: AppSpace.sm),
                      SegmentedButton<String>(
                        segments: const [
                          ButtonSegment(value: 'buyer', icon: Icon(Icons.shopping_bag_outlined), label: Text('Pembeli')),
                          ButtonSegment(value: 'partner', icon: Icon(Icons.storefront_outlined), label: Text('Mitra')),
                        ],
                        selected: {_role},
                        onSelectionChanged: _submitting ? null : (s) => setState(() => _role = s.first),
                      ),
                      const SizedBox(height: AppSpace.xs),
                      Text(
                        _role == 'partner'
                            ? 'Akun mitra perlu disetujui admin sebelum dapat mendaftarkan toko dan listing.'
                            : 'Cari dan pesan makanan surplus di sekitar Depok.',
                        style: t.bodySmall,
                      ),
                    ],
                    const SizedBox(height: AppSpace.xl),
                    AppButton(
                      _isRegister ? 'Buat akun' : 'Masuk',
                      expand: true,
                      loading: _submitting,
                      onPressed: _submit,
                    ),
                    const SizedBox(height: AppSpace.md),
                    Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          _isRegister ? 'Sudah punya akun?' : 'Belum punya akun?',
                          style: t.bodyMedium?.copyWith(color: c.textMuted),
                        ),
                        TextButton(
                          onPressed: _submitting ? null : _toggleMode,
                          child: Text(_isRegister ? 'Masuk' : 'Daftar gratis'),
                        ),
                      ],
                    ),
                    const Divider(height: AppSpace.xl),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.verified_user_outlined, size: 16, color: c.textMuted),
                        const SizedBox(width: AppSpace.xs),
                        Flexible(
                          child: Text(
                            'Sesi aman. Password tersimpan terenkripsi satu arah.',
                            style: t.bodySmall,
                            textAlign: TextAlign.center,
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
