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
  int _requestGeneration = 0;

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
    final generation = ++_requestGeneration;
    final period = _period;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final value = await DashboardApi.load(period);
      if (mounted && generation == _requestGeneration && period == _period) {
        setState(() {
          _sales = value;
          _loading = false;
        });
      }
    } on ApiException catch (e) {
      if (mounted && generation == _requestGeneration && period == _period) {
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
          Card(
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'PERFORMA PENJUALAN',
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    color: c.textMuted,
                                    letterSpacing: 1.1,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                            const SizedBox(height: AppSpace.xs),
                            Text(
                              'Ringkasan ${_periodLabel.toLowerCase()}',
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Perbarui statistik',
                        onPressed: _load,
                        visualDensity: VisualDensity.compact,
                        icon: Icon(Icons.refresh, color: c.textMuted),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.sm),
                  Wrap(
                    spacing: AppSpace.xs,
                    runSpacing: AppSpace.xs,
                    children: [
                      for (final (value, label) in _periods)
                        _PeriodPill(
                          label: label,
                          selected: value == _period,
                          onTap: () => _selectPeriod(value),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.md),
                  if (_loading && sales == null)
                    const SizedBox(
                      height: 150,
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (_error != null && sales == null)
                    LoadError(_error!, onRetry: _load)
                  else if (sales != null) ...[
                    if (_error != null)
                      ErrorBand('Gagal memperbarui data: ${_error!.message}'),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _SummaryMetric(
                            value: '${sales.soldPortions}',
                            label: 'Porsi terjual',
                            detail: 'Porsi berbayar yang sudah diambil',
                          ),
                        ),
                        const SizedBox(width: AppSpace.md),
                        Expanded(
                          child: _SummaryMetric(
                            value: rupiah(sales.simulatedTotal),
                            label: 'Nilai transaksi',
                            detail: 'Pembayaran simulasi',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpace.sm),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpace.sm,
                        vertical: AppSpace.xs,
                      ),
                      decoration: BoxDecoration(
                        color: c.surface2,
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                      ),
                      child: Text(
                        'Porsi donasi diambil  ${sales.freePortions}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: c.textMuted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpace.md),
                    Text(
                      'Porsi terjual · 7 hari terakhir',
                      style: Theme.of(context).textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      'Berdasarkan waktu pengambilan',
                      style: Theme.of(context).textTheme.labelSmall
                          ?.copyWith(color: c.textMuted),
                    ),
                    const SizedBox(height: AppSpace.sm),
                    if (sales.series.isEmpty)
                      const SizedBox(
                        height: 100,
                        child: Center(child: Text('Belum ada data grafik.')),
                      )
                    else
                      _PickupChart(days: sales.series),
                    const Divider(height: AppSpace.lg),
                    Text(
                      'Porsi terjual dan nilai transaksi menghitung pesanan berbayar yang sudah diambil. Donasi gratis dihitung terpisah.',
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: c.textMuted),
                    ),
                  ] else if (!_loading)
                    StateView.error(
                      message: _error?.message ?? 'Data dasbor belum tersedia.',
                      onAction: _load,
                    ),
                  const SizedBox(height: AppSpace.sm),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Icon(Icons.refresh, size: 14, color: c.textMuted),
                      const SizedBox(width: AppSpace.xs),
                      Text(
                        'Otomatis tiap 30 detik',
                        style: Theme.of(context).textTheme.labelSmall
                            ?.copyWith(color: c.textMuted),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String get _periodLabel =>
      _periods.firstWhere((item) => item.$1 == _period).$2;
}

class _PeriodPill extends StatelessWidget {
  const _PeriodPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          constraints: const BoxConstraints(minHeight: 36),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.sm,
            vertical: AppSpace.xs,
          ),
          decoration: BoxDecoration(
            color: selected ? c.primary : c.surface,
            border: Border.all(color: selected ? c.primary : c.border),
            borderRadius: BorderRadius.circular(AppRadius.pill),
          ),
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: selected ? c.onPrimary : c.text,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class _SummaryMetric extends StatelessWidget {
  const _SummaryMetric({
    required this.value,
    required this.label,
    required this.detail,
  });
  final String value, label, detail;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(
          value,
          maxLines: 1,
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
      Text(label, style: Theme.of(context).textTheme.labelMedium),
      Text(
        detail,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: AppColors.of(context).textMuted),
      ),
    ],
  );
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
    return Semantics(
      key: const Key('partner-seven-day-chart'),
      container: true,
      image: true,
      label: 'Jumlah porsi berbayar yang sudah diambil per hari selama 7 hari terakhir',
      child: SizedBox(
        height: 124,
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
                                color: day.portions == 0
                                    ? c.divider
                                    : c.primary,
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(5),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpace.xs),
                      Text(
                        _weekday(day.day.weekday),
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                      Text(
                        '${day.day.day}',
                        style: Theme.of(context).textTheme.labelSmall
                            ?.copyWith(color: c.textMuted),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _weekday(int day) =>
      const ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'][day - 1];
}
