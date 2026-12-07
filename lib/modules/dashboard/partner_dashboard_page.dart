import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/services/api_service.dart';
import '../../core/theme.dart';
import '../../core/widgets/components.dart';
import 'dashboard_api.dart';

class PartnerDashboardPage extends StatefulWidget {
  const PartnerDashboardPage({super.key});
  @override
  State<PartnerDashboardPage> createState() => _PartnerDashboardPageState();
}

class _PartnerDashboardPageState extends State<PartnerDashboardPage>
    with WidgetsBindingObserver {
  static const _periods = [
    ('today', 'Hari ini'),
    ('week', '7 hari'),
    ('month', '30 hari'),
    ('year', 'Tahun'),
  ];
  String _period = 'week';
  PartnerSales? _sales;
  ApiException? _error;
  bool _loading = true;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _load());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    final period = _period;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final value = await DashboardApi.load(period);
      if (mounted && period == _period) {
        setState(() {
          _sales = value;
          _loading = false;
        });
      }
    } on ApiException catch (e) {
      if (mounted && period == _period) {
        setState(() {
          _error = e;
          _loading = false;
        });
      }
    }
  }

  void _selectPeriod(String period) {
    if (_period == period) return;
    setState(() {
      _period = period;
      _sales = null;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final sales = _sales;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(AppSpace.lg),
        children: [
          Text(
            'Performa penjualan',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: AppSpace.xs),
          Text(
            'Porsi yang sudah diambil. Nilai transaksi masih simulasi.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: AppSpace.md),
          SegmentedButton<String>(
            segments: [
              for (final (value, label) in _periods)
                ButtonSegment(value: value, label: Text(label)),
            ],
            selected: {_period},
            onSelectionChanged: (values) => _selectPeriod(values.first),
          ),
          const SizedBox(height: AppSpace.md),
          if (_loading && sales == null)
            const Padding(
              padding: EdgeInsets.all(AppSpace.xl),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_error != null && sales == null)
            LoadError(_error!, onRetry: _load)
          else if (sales != null) ...[
            if (_error != null)
              ErrorBand('Gagal memperbarui data: ${_error!.message}'),
            LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth > 640 ? 3 : 1;
                final width =
                    (constraints.maxWidth - AppSpace.md * (columns - 1)) /
                    columns;
                return Wrap(
                  spacing: AppSpace.md,
                  runSpacing: AppSpace.md,
                  children: [
                    SizedBox(
                      width: width,
                      child: _MetricCard(
                        label: 'Porsi berbayar diambil',
                        value: '${sales.soldPortions}',
                        icon: Icons.shopping_bag_outlined,
                      ),
                    ),
                    SizedBox(
                      width: width,
                      child: _MetricCard(
                        label: 'Nilai transaksi · simulasi',
                        value: rupiah(sales.simulatedTotal),
                        icon: Icons.payments_outlined,
                      ),
                    ),
                    SizedBox(
                      width: width,
                      child: _MetricCard(
                        label: 'Porsi donasi diambil',
                        value: '${sales.freePortions}',
                        icon: Icons.volunteer_activism_outlined,
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: AppSpace.xl),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpace.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Porsi terjual · 7 hari terakhir',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: AppSpace.lg),
                    if (sales.series.isEmpty)
                      const SizedBox(
                        height: 100,
                        child: Center(child: Text('Belum ada data grafik.')),
                      )
                    else
                      _PickupChart(days: sales.series),
                  ],
                ),
              ),
            ),
          ] else if (!_loading)
            StateView.error(
              message: _error?.message ?? 'Data dasbor belum tersedia.',
              onAction: _load,
            ),
          const SizedBox(height: AppSpace.lg),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.refresh, size: 16, color: c.textMuted),
              const SizedBox(width: AppSpace.xs),
              Text(
                'Diperbarui otomatis setiap 30 detik',
                style: TextStyle(color: c.textMuted, fontSize: 12),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.label,
    required this.value,
    required this.icon,
  });
  final String label, value;
  final IconData icon;
  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(AppSpace.md),
              decoration: BoxDecoration(
                color: c.primaryTint,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Icon(icon, color: c.primary),
            ),
            const SizedBox(width: AppSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: AppSpace.xs),
                  Text(
                    value,
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PickupChart extends StatelessWidget {
  const _PickupChart({required this.days});
  final List<PickupDay> days;
  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final max = days.fold<int>(
      0,
      (value, day) => day.portions > value ? day.portions : value,
    );
    return SizedBox(
      height: 160,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final day in days)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(
                      '${day.portions}',
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                    const SizedBox(height: AppSpace.xs),
                    Expanded(
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: FractionallySizedBox(
                          heightFactor: max == 0 ? 0 : day.portions / max,
                          child: Container(
                            width: double.infinity,
                            decoration: BoxDecoration(
                              color: day.portions == 0 ? c.divider : c.primary,
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(5),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpace.sm),
                    Text(
                      _weekday(day.day.weekday),
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                    Text(
                      '${day.day.day}/${day.day.month}',
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  String _weekday(int day) =>
      const ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'][day - 1];
}
