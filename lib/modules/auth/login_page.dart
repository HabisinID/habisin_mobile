import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/routes.dart';
import '../../core/services/api_service.dart';
import '../../core/session.dart';
import '../../core/state.dart';
import '../../core/theme.dart';
import '../../core/widgets/components.dart';
import 'account_management_pages.dart';
import 'auth_store.dart';
import 'models/user.dart';

/// Tab Akun (Pembeli & Mitra) dan halaman akun Admin (dibuka dari avatar) — Modul 1.
class LoginPage extends StatefulWidget {
  const LoginPage({super.key, this.standalone = false});

  final bool standalone;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  bool _loggingOut = false;

  Future<void> _refresh() => context.read<AuthStore>().refreshProfile();

  Future<void> _handleLogout() async {
    setState(() => _loggingOut = true);
    try {
      await context.read<AuthStore>().logout();
      if (!mounted) return;
      showMessage(context, 'Berhasil keluar.');
      if (widget.standalone && Navigator.canPop(context)) {
        Navigator.pop(context);
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      showMessage(context, e.message);
    } catch (_) {
      if (!mounted) return;
      showMessage(context, 'Gagal keluar dari sesi.');
    } finally {
      if (mounted) {
        clearUserData(context);
        setState(() => _loggingOut = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthStore>();
    final user = auth.user;

    final body = ValueListenableBuilder<Role>(
      valueListenable: currentRole,
      builder: (context, role, _) {
        final content = RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(AppSpace.lg),
            children: [
              if (auth.error != null && !auth.error!.needsLogin)
                ErrorBand(auth.error!.message),
              if (user != null)
                _ProfileCard(user: user)
              else
                const _GuestCard(),
              const SizedBox(height: AppSpace.lg),
              if (user != null) ...[
                const SectionHeader('Kelola Akun'),
                const SizedBox(height: AppSpace.sm),
                _MenuCard(
                  icon: Icons.edit_outlined,
                  title: 'Edit Profil',
                  subtitle: 'Ubah nama lengkap dan email',
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => EditProfilePage(user: user),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpace.sm),
                _MenuCard(
                  icon: Icons.lock_reset_outlined,
                  title: 'Ganti Password',
                  subtitle: 'Perbarui kata sandi akun',
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => const ChangePasswordPage(),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpace.sm),
                _MenuCard(
                  icon: Icons.delete_forever_outlined,
                  title: 'Hapus Akun',
                  subtitle: 'Hapus akun secara permanen',
                  destructive: true,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => DeleteAccountPage(user: user),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpace.lg),
              ],
              if ((role == Role.pembeli && user != null) ||
                  role == Role.mitra) ...[
                const SectionHeader('Layanan'),
                const SizedBox(height: AppSpace.sm),
                if (role == Role.pembeli)
                  _MenuCard(
                    icon: Icons.rate_review_outlined,
                    title: 'Ulasan & Komplain saya',
                    subtitle: 'Pantau ulasan dan laporan pesananmu',
                    onTap: () => Navigator.pushNamed(context, AppRoutes.review),
                  ),
                if (role == Role.mitra)
                  _MenuCard(
                    icon: Icons.store_outlined,
                    title: 'Profil Toko',
                    subtitle: 'Kelola toko, alamat geocoding, dan jam buka',
                    onTap: () => Navigator.pushNamed(context, AppRoutes.store),
                  ),
                const SizedBox(height: AppSpace.lg),
              ],
              const SectionHeader('Tampilan'),
              const SizedBox(height: AppSpace.sm),
              ValueListenableBuilder<ThemeMode>(
                valueListenable: themeMode,
                builder: (_, mode, _) => SegmentedButton<ThemeMode>(
                  segments: const [
                    ButtonSegment(
                      value: ThemeMode.system,
                      icon: Icon(Icons.brightness_auto_outlined),
                      label: Text('Sistem'),
                    ),
                    ButtonSegment(
                      value: ThemeMode.light,
                      icon: Icon(Icons.light_mode_outlined),
                      label: Text('Terang'),
                    ),
                    ButtonSegment(
                      value: ThemeMode.dark,
                      icon: Icon(Icons.dark_mode_outlined),
                      label: Text('Gelap'),
                    ),
                  ],
                  selected: {mode},
                  onSelectionChanged: (s) => themeMode.value = s.first,
                ),
              ),
              const SizedBox(height: AppSpace.lg),
              _MenuCard(
                icon: Icons.palette_outlined,
                title: 'Galeri komponen (dev)',
                subtitle: 'Pratinjau komponen UI HABISIN',
                onTap: () => Navigator.pushNamed(context, AppRoutes.components),
              ),
              if (user != null) ...[
                const SizedBox(height: AppSpace.xl),
                AppButton.secondary(
                  'Keluar',
                  icon: Icons.logout,
                  expand: true,
                  loading: _loggingOut,
                  onPressed: _handleLogout,
                ),
              ],
            ],
          ),
        );

        return Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: content,
          ),
        );
      },
    );

    if (!widget.standalone) return body;
    return Scaffold(
      appBar: AppBar(title: const Text('Akun')),
      body: body,
    );
  }
}

class _GuestCard extends StatelessWidget {
  const _GuestCard();

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: c.primaryTint,
                  child: Icon(Icons.person_outline, color: c.primary),
                ),
                const SizedBox(width: AppSpace.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Masuk ke HABISIN', style: t.titleMedium),
                      const SizedBox(height: 2),
                      Text(
                        'Pesan makanan surplus atau kelola toko mitra.',
                        style: t.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.lg),
            Row(
              children: [
                Expanded(
                  child: AppButton(
                    'Masuk',
                    icon: Icons.login,
                    onPressed: () =>
                        Navigator.pushNamed(context, AppRoutes.login),
                  ),
                ),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: AppButton.secondary(
                    'Daftar akun',
                    icon: Icons.person_add_alt,
                    onPressed: () =>
                        Navigator.pushNamed(context, AppRoutes.register),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.user});

  final User user;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final hasPhoto = user.profilePicture != null;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Row(
          children: [
            CircleAvatar(
              radius: 28,
              backgroundColor: c.primaryTint,
              foregroundImage: hasPhoto
                  ? NetworkImage(user.profilePicture!)
                  : null,
              onForegroundImageError: hasPhoto ? (_, _) {} : null,
              child: Text(
                user.initials,
                style: t.titleMedium?.copyWith(color: c.primary),
              ),
            ),
            const SizedBox(width: AppSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          user.displayName,
                          style: t.titleMedium,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: AppSpace.sm),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpace.sm,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: c.primaryTint,
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                        ),
                        child: Text(
                          user.roleLabel,
                          style: t.labelSmall?.copyWith(color: c.primary),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '@${user.username}',
                    style: t.bodyMedium?.copyWith(color: c.textMuted),
                  ),
                  if (user.email.isNotEmpty)
                    Text(user.email, style: t.bodySmall),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MenuCard extends StatelessWidget {
  const _MenuCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.destructive = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final fg = destructive ? c.error : c.text;

    return Card(
      child: ListTile(
        leading: Icon(icon, color: destructive ? c.error : c.primary),
        title: Text(
          title,
          style: TextStyle(color: fg, fontWeight: FontWeight.w600),
        ),
        subtitle: Text(subtitle),
        trailing: Icon(Icons.chevron_right, color: c.textMuted),
        onTap: onTap,
      ),
    );
  }
}
