import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/app_theme.dart';
import '../database/local_database.dart';
import '../models/user_model.dart';
import '../services/auth_service.dart';
import '../services/beneficiary_service.dart';
import '../services/health_record_service.dart';
import '../services/household_service.dart';
import '../services/medicine_service.dart';
import '../services/sync_service.dart';
import '../services/visit_service.dart';
import 'beneficiaries/beneficiaries_list_screen.dart';
import 'health_records/health_records_list_screen.dart';
import 'households/household_form_screen.dart';
import 'households/households_list_screen.dart';
import 'login_screen.dart';
import 'medicines/medicines_list_screen.dart';
import 'visits/visits_list_screen.dart';

/// Main authenticated shell for Phase 2.
/// Hosts Dashboard, Households, Beneficiaries, and Visits, with quick links
/// to Health Records and Medicines & Vaccines.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.user});

  final UserModel user;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _currentIndex = 0;
  final List<ChangeNotifier> _dashboardSources = [];
  SyncService? _syncService;
  bool _refreshingCounts = false;
  bool _refreshCountsAgain = false;
  Timer? _countsRefreshTimer;
  Map<String, int> _summary = const {
    'households': 0,
    'beneficiaries': 0,
    'todays_visits': 0,
    'pending_follow_ups': 0,
    'pending_forms': 0,
    'pending_sync': 0,
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _startSync());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_dashboardSources.isEmpty) {
      _dashboardSources.addAll([
        context.read<HouseholdService>(),
        context.read<BeneficiaryService>(),
        context.read<HealthRecordService>(),
        context.read<VisitService>(),
        context.read<MedicineService>(),
      ]);
      for (final source in _dashboardSources) {
        source.addListener(_scheduleCountRefresh);
      }
    }

    final syncService = context.read<SyncService?>();
    if (syncService == null) return;
    if (!identical(_syncService, syncService)) {
      _syncService?.removeListener(_scheduleCountRefresh);
      _syncService = syncService;
      syncService.setChangeSources(_dashboardSources);
      syncService.addListener(_scheduleCountRefresh);
    }
  }

  @override
  void dispose() {
    _countsRefreshTimer?.cancel();
    _syncService?.removeListener(_scheduleCountRefresh);
    for (final source in _dashboardSources) {
      source.removeListener(_scheduleCountRefresh);
    }
    super.dispose();
  }

  Future<void> _refreshCounts() async {
    if (_refreshingCounts) {
      _refreshCountsAgain = true;
      return;
    }

    _refreshingCounts = true;
    try {
      do {
        _refreshCountsAgain = false;
        final counts = await LocalDatabase.instance.getSummaryCounts();
        if (mounted) setState(() => _summary = counts);
      } while (_refreshCountsAgain && mounted);
    } catch (_) {
      // Keep previous counts if DB read fails transiently.
    } finally {
      _refreshingCounts = false;
    }
  }

  void _scheduleCountRefresh() {
    _countsRefreshTimer?.cancel();
    _countsRefreshTimer = Timer(const Duration(milliseconds: 50), () {
      _countsRefreshTimer = null;
      if (mounted) _refreshCounts();
    });
  }

  Future<void> _startSync() async {
    if (!mounted) return;
    await _refreshCounts();
    await _syncService?.syncPending();
  }

  Future<void> _logout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text(
          'Your unsynchronized offline records will stay safely stored on this phone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 42)),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    await context.read<AuthService>().logout();
    if (!mounted) return;
    Navigator.of(context).pushReplacement<void, void>(
      MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Watch services so dashboard metrics react automatically after edits.
    context.watch<HouseholdService>();
    context.watch<BeneficiaryService>();
    context.watch<HealthRecordService>();
    context.watch<VisitService>();
    context.watch<MedicineService>();

    const titles = ['ASHA Connect', 'Households', 'Beneficiaries', 'Visits'];

    return Scaffold(
      appBar: AppBar(
        title: Text(titles[_currentIndex]),
        actions: [
          IconButton(
            tooltip: 'Sign out',
            onPressed: _logout,
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: IndexedStack(
        index: _currentIndex,
        children: [
          _DashboardTab(
            user: widget.user,
            summary: _summary,
            onRefresh: () async {
              await context.read<HouseholdService>().loadHouseholds();
              await _refreshCounts();
            },
            onSelectTab: (tab) async {
              setState(() => _currentIndex = tab);
              await _refreshCounts();
            },
            onOpenHealthRecords: () async {
              await Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (_) => const HealthRecordsListScreen(),
                ),
              );
              await _refreshCounts();
            },
            onOpenMedicines: () async {
              await Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (_) => const MedicinesListScreen(),
                ),
              );
              await _refreshCounts();
            },
            onAddHousehold: () async {
              await Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (_) => HouseholdFormScreen(
                    defaultWard: widget.user.ward,
                    defaultLocalBody: widget.user.localBody,
                    ashaWorkerId: widget.user.id,
                  ),
                ),
              );
              await _refreshCounts();
            },
          ),
          HouseholdsListScreen(user: widget.user, showAppBar: false),
          const BeneficiariesListScreen(showAppBar: false),
          const VisitsListScreen(showAppBar: false),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (index) {
          setState(() => _currentIndex = index);
          if (index == 0) _refreshCounts();
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard),
            label: 'Dashboard',
          ),
          NavigationDestination(
            icon: Icon(Icons.home_work_outlined),
            selectedIcon: Icon(Icons.home_work),
            label: 'Households',
          ),
          NavigationDestination(
            icon: Icon(Icons.people_outline),
            selectedIcon: Icon(Icons.people),
            label: 'Beneficiaries',
          ),
          NavigationDestination(
            icon: Icon(Icons.event_note_outlined),
            selectedIcon: Icon(Icons.event_note),
            label: 'Visits',
          ),
        ],
      ),
    );
  }
}

class _DashboardTab extends StatelessWidget {
  const _DashboardTab({
    required this.user,
    required this.summary,
    required this.onRefresh,
    required this.onSelectTab,
    required this.onOpenHealthRecords,
    required this.onOpenMedicines,
    required this.onAddHousehold,
  });

  final UserModel user;
  final Map<String, int> summary;
  final Future<void> Function() onRefresh;
  final ValueChanged<int> onSelectTab;
  final VoidCallback onOpenHealthRecords;
  final VoidCallback onOpenMedicines;
  final VoidCallback onAddHousehold;

  @override
  Widget build(BuildContext context) {
    final pendingSync = summary['pending_sync'] ?? 0;

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppTheme.primaryTeal, AppTheme.accentGreen],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Welcome back,',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.9),
                    fontSize: 13.5,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  user.fullName.isEmpty ? 'ASHA Worker' : user.fullName,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 6,
                  children: [
                    if (user.ashaId.isNotEmpty || user.id.isNotEmpty)
                      _HeaderChip(
                        icon: Icons.badge_outlined,
                        label:
                            'ID: ${user.ashaId.isNotEmpty ? user.ashaId : user.id}',
                      ),
                    _HeaderChip(
                      icon: Icons.map_outlined,
                      label: user.ward.isNotEmpty
                          ? 'Ward ${user.ward}'
                          : 'Ward not assigned',
                    ),
                    if (user.localBody.isNotEmpty)
                      _HeaderChip(
                        icon: Icons.location_city_outlined,
                        label: user.localBody,
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Card(
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: pendingSync > 0
                    ? AppTheme.pendingBg
                    : AppTheme.syncedBg,
                child: Icon(
                  pendingSync > 0
                      ? Icons.cloud_upload_outlined
                      : Icons.cloud_done_outlined,
                  color: pendingSync > 0
                      ? AppTheme.pendingAmber
                      : AppTheme.syncedGreen,
                ),
              ),
              title: Text(
                pendingSync > 0
                    ? '$pendingSync change(s) pending sync'
                    : 'All local records synced',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: const Text(
                'Records are saved on this device and available offline.',
                style: TextStyle(fontSize: 12.5),
              ),
            ),
          ),
          const SizedBox(height: 16),
          GridView.count(
            crossAxisCount: 2,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 1.45,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              _StatCard(
                label: 'Households',
                value: '${summary['households'] ?? 0}',
                icon: Icons.home_outlined,
                color: AppTheme.primaryTeal,
                onTap: () => onSelectTab(1),
              ),
              _StatCard(
                label: 'Beneficiaries',
                value: '${summary['beneficiaries'] ?? 0}',
                icon: Icons.people_outline,
                color: AppTheme.accentGreen,
                onTap: () => onSelectTab(2),
              ),
              _StatCard(
                label: "Today's Visits",
                value: '${summary['todays_visits'] ?? 0}',
                icon: Icons.event_available_outlined,
                color: AppTheme.infoBlue,
                onTap: () => onSelectTab(3),
              ),
              _StatCard(
                label: 'Pending Follow-ups',
                value: '${summary['pending_follow_ups'] ?? 0}',
                icon: Icons.notifications_active_outlined,
                color: AppTheme.pendingAmber,
                onTap: () => onSelectTab(3),
              ),
              _StatCard(
                label: 'Pending Forms',
                value: '${summary['pending_forms'] ?? 0}',
                icon: Icons.description_outlined,
                color: AppTheme.darkTeal,
              ),
              _StatCard(
                label: 'Pending Sync',
                value: '$pendingSync',
                icon: Icons.sync_outlined,
                color: pendingSync > 0
                    ? AppTheme.pendingAmber
                    : AppTheme.syncedGreen,
              ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            'Modules',
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          _ModuleTile(
            icon: Icons.monitor_heart_outlined,
            color: AppTheme.primaryTeal,
            title: 'Health Records',
            subtitle: 'BP, blood sugar, pregnancy & checkup observations',
            onTap: onOpenHealthRecords,
          ),
          const SizedBox(height: 8),
          _ModuleTile(
            icon: Icons.medication_outlined,
            color: AppTheme.accentGreen,
            title: 'Medicines & Vaccines',
            subtitle: 'Record verified distribution & vaccinations',
            onTap: onOpenMedicines,
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: onAddHousehold,
            icon: const Icon(Icons.add_home_outlined),
            label: const Text('Add New Household'),
          ),
        ],
      ),
    );
  }
}

class _ModuleTile extends StatelessWidget {
  const _ModuleTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.12),
          child: Icon(icon, color: color),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(subtitle, style: const TextStyle(fontSize: 12.5)),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }
}

class _HeaderChip extends StatelessWidget {
  const _HeaderChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: Colors.white),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    this.onTap,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Icon(icon, color: color, size: 24),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
