import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/routes.dart';
import 'core/session.dart';
import 'core/state.dart';
import 'core/theme.dart';
import 'core/widgets/home_shell.dart';
import 'modules/auth/auth_store.dart';

void main() => runApp(const HabisinApp());

class HabisinApp extends StatelessWidget {
  const HabisinApp({super.key});

  @override
  Widget build(BuildContext context) {
    // Provider di atas MaterialApp agar semua halaman (termasuk route) bisa membacanya.
    return AppProviders(
      child: _SessionBootstrap(
        child: ValueListenableBuilder(
          valueListenable: themeMode,
          builder: (_, mode, _) => MaterialApp(
            title: 'HABISIN',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light,
            darkTheme: AppTheme.dark,
            themeMode: mode,
            home: const HomeShell(),
            routes: AppRoutes.routes,
          ),
        ),
      ),
    );
  }
}

/// Memulihkan sesi pengguna tersimpan (jika ada) saat aplikasi dibuka.
class _SessionBootstrap extends StatefulWidget {
  const _SessionBootstrap({required this.child});

  final Widget child;

  @override
  State<_SessionBootstrap> createState() => _SessionBootstrapState();
}

class _SessionBootstrapState extends State<_SessionBootstrap> {
  @override
  void initState() {
    super.initState();
    // Mulai pemulihan sesi secara sinkron agar request awal dari HomeShell menunggunya.
    context.read<AuthStore>().restoreSession();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
