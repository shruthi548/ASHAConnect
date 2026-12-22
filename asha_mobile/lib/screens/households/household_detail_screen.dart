import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../models/beneficiary_model.dart';
import '../../models/household_model.dart';
import '../../services/beneficiary_service.dart';
import '../../services/household_service.dart';
import '../../utils/date_helper.dart';
import '../../widgets/sync_status_badge.dart';
import '../beneficiaries/beneficiary_detail_screen.dart';
import '../beneficiaries/beneficiary_form_screen.dart';
import '../visits/visit_form_screen.dart';
import 'household_form_screen.dart';

/// Displays full details of a household plus its real linked beneficiaries from SQLite.
class HouseholdDetailScreen extends StatefulWidget {
  const HouseholdDetailScreen({
    super.key,
    required this.household,
  });

  final HouseholdModel household;

  @override
  State<HouseholdDetailScreen> createState() => _HouseholdDetailScreenState();
}

class _HouseholdDetailScreenState extends State<HouseholdDetailScreen> {
  late HouseholdModel _household;
  List<BeneficiaryModel> _beneficiaries = [];
  bool _loadingBeneficiaries = true;

  @override
  void initState() {
    super.initState();
    _household = widget.household;
    _loadLinkedBeneficiaries();
  }

  Future<void> _loadLinkedBeneficiaries() async {
    final hhService = context.read<HouseholdService>();
    final benService = context.read<BeneficiaryService>();
    final latestHh = await hhService.getHouseholdById(_household.id);
    final bens = await benService.getByHousehold(_household.id);
    if (!mounted) return;
    setState(() {
      if (latestHh != null) _household = latestHh;
      _beneficiaries = bens;
      _loadingBeneficiaries = false;
    });
  }

  Future<void> _editHousehold() async {
    final updated = await Navigator.of(context).push<HouseholdModel>(
      MaterialPageRoute<HouseholdModel>(
        builder: (_) => HouseholdFormScreen(existingHousehold: _household),
      ),
    );
    if (updated != null && mounted) {
      setState(() => _household = updated);
    }
  }

  Future<void> _confirmDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Household?'),
        content: Text(
          'Remove "${_household.headName}" from your active list? '
          'It will be soft-deleted locally and synced when online.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.failedRed,
              minimumSize: const Size(0, 42),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    await context.read<HouseholdService>().deleteHousehold(_household.id);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Household removed locally • Pending sync'),
        ),
      );
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Household Details'),
        actions: [
          IconButton(
            tooltip: 'Record visit',
            onPressed: () async {
              await Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (_) => VisitFormScreen(householdId: _household.id),
                ),
              );
            },
            icon: const Icon(Icons.event_available_outlined),
          ),
          IconButton(
            tooltip: 'Edit household',
            onPressed: _editHousehold,
            icon: const Icon(Icons.edit_outlined),
          ),
          IconButton(
            tooltip: 'Delete household',
            onPressed: _confirmDelete,
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _loadLinkedBeneficiaries,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 52,
                            height: 52,
                            decoration: BoxDecoration(
                              color: AppTheme.lightTeal,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: const Icon(
                              Icons.home_work_outlined,
                              color: AppTheme.primaryTeal,
                              size: 28,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _household.headName,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleLarge
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 4),
                                SyncStatusBadge(status: _household.syncStatus),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 28),
                      _DetailRow(
                        icon: Icons.badge_outlined,
                        label: 'Household ID (UUID)',
                        value: _household.id,
                      ),
                      _DetailRow(
                        icon: Icons.phone_outlined,
                        label: 'Contact number',
                        value: _household.contactNumber.isEmpty
                            ? 'Not provided'
                            : _household.contactNumber,
                      ),
                      _DetailRow(
                        icon: Icons.location_on_outlined,
                        label: 'Address',
                        value: _household.address,
                      ),
                      _DetailRow(
                        icon: Icons.map_outlined,
                        label: 'Ward',
                        value: _household.ward,
                      ),
                      _DetailRow(
                        icon: Icons.location_city_outlined,
                        label: 'Local body',
                        value: _household.localBody,
                      ),
                      _DetailRow(
                        icon: Icons.groups_outlined,
                        label: 'Family members',
                        value: '${_household.familyMembersCount}',
                      ),
                      _DetailRow(
                        icon: Icons.calendar_today_outlined,
                        label: 'Created',
                        value: DateHelper.formatDateTime(_household.createdAt),
                      ),
                      _DetailRow(
                        icon: Icons.update_outlined,
                        label: 'Last updated',
                        value: DateHelper.formatDateTime(_household.updatedAt),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.people_outline,
                              color: AppTheme.primaryTeal),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Linked Beneficiaries (${_beneficiaries.length})',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ),
                          TextButton.icon(
                            onPressed: () async {
                              await Navigator.of(context).push<void>(
                                MaterialPageRoute<void>(
                                  builder: (_) => BeneficiaryFormScreen(
                                    householdId: _household.id,
                                  ),
                                ),
                              );
                              await _loadLinkedBeneficiaries();
                            },
                            icon: const Icon(Icons.person_add_outlined, size: 18),
                            label: const Text('Add'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (_loadingBeneficiaries)
                        const Center(child: CircularProgressIndicator())
                      else if (_beneficiaries.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            'No beneficiaries linked yet. Tap "+ Add" to register a member of this household.',
                            style: TextStyle(
                              color: AppTheme.textSecondary,
                              fontSize: 13.5,
                            ),
                          ),
                        )
                      else
                        ..._beneficiaries.map(
                          (b) => ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: CircleAvatar(
                              backgroundColor: AppTheme.lightTeal,
                              child: const Icon(
                                Icons.person_outline,
                                color: AppTheme.primaryTeal,
                              ),
                            ),
                            title: Text(
                              b.fullName,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            subtitle: Text(
                              '${b.category}'
                              '${b.age != null ? ' • ${b.age} yrs' : ''}'
                              ' • ${b.relationshipToHead}',
                            ),
                            trailing: SyncStatusBadge(status: b.syncStatus),
                            onTap: () async {
                              await Navigator.of(context).push<void>(
                                MaterialPageRoute<void>(
                                  builder: (_) =>
                                      BeneficiaryDetailScreen(beneficiary: b),
                                ),
                              );
                              await _loadLinkedBeneficiaries();
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 19, color: AppTheme.primaryTeal),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.textSecondary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
