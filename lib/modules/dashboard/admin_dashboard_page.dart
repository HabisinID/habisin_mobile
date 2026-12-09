import 'package:flutter/material.dart';

import '../../core/services/api_service.dart';
import '../../core/theme.dart';
import '../../core/widgets/components.dart';
import '../moderation/moderation_log_page.dart';
import '../moderation/partner_approval_page.dart';
import '../review/admin_complaints_page.dart';
import 'admin_dashboard_api.dart';

class AdminDashboardPage extends StatefulWidget {
  const AdminDashboardPage({super.key});

  @override
  State<AdminDashboardPage> createState() => _AdminDashboardPageState();
}

class _AdminDashboardPageState extends State<AdminDashboardPage>
    with WidgetsBindingObserver {
  AdminDashboardSummary? _summary;
  ApiException? _error;
  bool _loading = true;
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    final generation = ++_loadGeneration;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final value = await AdminDashboardApi.load();
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _summary = value;
        _loading = false;
      });
    } on ApiException catch (error) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  Future<void> _open(String title, Widget page) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        appBar: AppBar(title: Text(title)),
        body: page,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final summary = _summary;
    final c = AppColors.of(context);
    if (summary == null && _loading) return const StateView.loading();
    if (summary == null && _error != null) {
      return LoadError(_error!, onRetry: _load);
    }
    if (summary == null) return StateView.error(onAction: _load);

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpace.lg),
        children: [
          if (_loading) const LinearProgressIndicator(),
          if (_error != null)
            ErrorBand('Gagal memperbarui: ${_error!.message}'),
          Text(
            'Data aplikasi saat ini dan aktivitas moderasi terbaru.',
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: c.textMuted),
          ),
          const SizedBox(height: AppSpace.lg),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 680 ? 2 : 1;
              final gap = AppSpace.md;
              final width =
                  (constraints.maxWidth - gap * (columns - 1)) / columns;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  SizedBox(
                    width: width,
                    child: _complaintsCard(context, summary, c),
                  ),
                  SizedBox(
                    width: width,
                    child: _approvalsCard(context, summary, c),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: AppSpace.xl),
          Text(
            'DATA APLIKASI',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: c.textMuted,
              letterSpacing: 1.1,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppSpace.sm),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 760
                  ? 4
                  : constraints.maxWidth >= 420
                  ? 2
                  : 1;
              final gap = AppSpace.sm;
              final width =
                  (constraints.maxWidth - gap * (columns - 1)) / columns;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  SizedBox(
                    width: width,
                    child: _metricCard(
                      'Listing tayang',
                      summary.liveListings,
                      Icons.inventory_2_outlined,
                    ),
                  ),
                  SizedBox(
                    width: width,
                    child: _metricCard(
                      'Pesanan hari ini',
                      summary.ordersToday,
                      Icons.receipt_long_outlined,
                    ),
                  ),
                  SizedBox(
                    width: width,
                    child: _metricCard(
                      'Mitra aktif',
                      summary.activePartners,
                      Icons.storefront_outlined,
                    ),
                  ),
                  SizedBox(
                    width: width,
                    child: _metricCard(
                      'Porsi terselamatkan hari ini',
                      summary.pickedUpPortionsToday,
                      Icons.volunteer_activism_outlined,
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: AppSpace.xl),
          SectionHeader(
            'Aktivitas moderasi terbaru',
            action: 'Buka log',
            onAction: () => _open('Log moderasi', const ModerationLogPage()),
          ),
          const SizedBox(height: AppSpace.sm),
          if (summary.recentActivity.isEmpty)
            _emptyCard(
              context,
              icon: Icons.history,
              title: 'Belum ada aktivitas moderasi.',
              detail: 'Tindakan turunkan atau pulihkan listing akan muncul di sini.',
            )
          else
            for (final activity in summary.recentActivity)
              _activityCard(context, activity, c),
          const SizedBox(height: AppSpace.xl),
        ],
      ),
    );
  }

  Widget _complaintsCard(
    BuildContext context,
    AdminDashboardSummary summary,
    AppColors c,
  ) => Card(
    child: Padding(
      padding: const EdgeInsets.all(AppSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.gpp_maybe_outlined, color: c.urgencyText),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Laporan komplain terbuka',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      '${summary.newComplaints} baru · ${summary.reviewedComplaints} sedang ditinjau',
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: c.textMuted),
                    ),
                  ],
                ),
              ),
              Text(
                '${summary.openComplaints}',
                style: Theme.of(context).textTheme.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.md),
          if (summary.complaintPreview.isEmpty)
            Text(
              'Tidak ada laporan komplain terbuka.',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: c.textMuted),
            )
          else
            for (final complaint in summary.complaintPreview.take(3))
              _complaintPreview(context, complaint, c),
          const SizedBox(height: AppSpace.sm),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () =>
                  _open('Laporan komplain', const AdminComplaintsPage()),
              icon: const Icon(Icons.arrow_forward, size: 16),
              label: const Text('Buka laporan komplain'),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _complaintPreview(
    BuildContext context,
    AdminComplaintPreview item,
    AppColors c,
  ) => Container(
    padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
    decoration: BoxDecoration(
      border: Border(top: BorderSide(color: c.divider)),
    ),
    child: Row(
      children: [
        SizedBox(
          width: 54,
          child: Text(
            'LK-${item.id.toString().padLeft(4, '0')}',
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: c.textMuted, fontFamily: 'JetBrains Mono'),
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.listingName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleSmall,
              ),
              Text(
                '${item.reason} · ${item.storeName}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: c.textMuted),
              ),
            ],
          ),
        ),
        const SizedBox(width: AppSpace.xs),
        Text(
          _dateTime(item.createdAt),
          textAlign: TextAlign.end,
          style: Theme.of(context).textTheme.labelSmall
              ?.copyWith(color: c.textMuted),
        ),
      ],
    ),
  );

  Widget _approvalsCard(
    BuildContext context,
    AdminDashboardSummary summary,
    AppColors c,
  ) => Card(
    child: Padding(
      padding: const EdgeInsets.all(AppSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Pendaftaran mitra menunggu',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              Text(
                '${summary.pendingApprovals}',
                style: Theme.of(context).textTheme.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
            ],
          ),
          Text(
            'Menunggu persetujuan admin.',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: c.textMuted),
          ),
          const SizedBox(height: AppSpace.md),
          if (summary.approvalPreview.isEmpty)
            Text(
              'Tidak ada pendaftaran mitra yang menunggu.',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: c.textMuted),
            )
          else
            for (final approval in summary.approvalPreview.take(3))
              _approvalPreview(context, approval, c),
          const SizedBox(height: AppSpace.sm),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () =>
                  _open('Pendaftaran mitra', const PartnerApprovalPage()),
              icon: const Icon(Icons.arrow_forward, size: 16),
              label: Text(
                'Buka pendaftaran mitra (${summary.pendingApprovals})',
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _approvalPreview(
    BuildContext context,
    AdminApprovalPreview item,
    AppColors c,
  ) {
    final detail = item.storeName == null
        ? 'Pendaftar · ${item.name}'
        : [
            item.category,
            item.neighborhood,
          ].whereType<String>().where((value) => value.isNotEmpty).join(' · ');
    return Container(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: c.divider)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.storeName ?? item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                if (detail.isNotEmpty)
                  Text(
                    detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: c.textMuted),
                  ),
              ],
            ),
          ),
          const SizedBox(width: AppSpace.xs),
          Text(
            _relativeTime(item.requestedAt),
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: c.textMuted),
          ),
        ],
      ),
    );
  }

  Widget _metricCard(String label, int value, IconData icon) {
    final c = AppColors.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.md),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(AppSpace.sm),
              decoration: BoxDecoration(
                color: c.primaryTint,
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              child: Icon(icon, color: c.primary, size: 20),
            ),
            const SizedBox(width: AppSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$value',
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  Text(
                    label,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: c.textMuted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _activityCard(
    BuildContext context,
    AdminModerationActivity item,
    AppColors c,
  ) => Card(
    margin: const EdgeInsets.only(bottom: AppSpace.sm),
    child: Padding(
      padding: const EdgeInsets.all(AppSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  item.targetName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              Chip(
                label: Text(
                  item.action == 'take_down' ? 'Turunkan' : 'Pulihkan',
                ),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          Text(
            '${item.storeName} · ${item.actorName} · ${_dateTime(item.createdAt)} WIB',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: c.textMuted),
          ),
          if (item.reason.isNotEmpty) ...[
            const SizedBox(height: AppSpace.xs),
            Text(item.reason),
          ],
        ],
      ),
    ),
  );

  Widget _emptyCard(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String detail,
  }) {
    final c = AppColors.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Row(
          children: [
            Icon(icon, color: c.textMuted),
            const SizedBox(width: AppSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: Theme.of(context).textTheme.titleSmall),
                  Text(
                    detail,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: c.textMuted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _dateTime(DateTime value) {
    final jakarta = value.toUtc().add(const Duration(hours: 7));
    return '${jakarta.day} ${_month(jakarta.month)} · ${jakarta.hour.toString().padLeft(2, '0')}.${jakarta.minute.toString().padLeft(2, '0')}';
  }

  String _relativeTime(DateTime value) {
    final age = DateTime.now().toUtc().difference(value.toUtc());
    if (age.inMinutes < 60) return '<1 jam';
    if (age.inHours < 24) return '${age.inHours} jam';
    return '${age.inDays} hari';
  }

  String _month(int month) => const [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ][month - 1];
}
