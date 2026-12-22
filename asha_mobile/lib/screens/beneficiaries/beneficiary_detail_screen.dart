import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../models/beneficiary_model.dart';
import '../../models/health_record_model.dart';
import '../../models/household_model.dart';
import '../../models/medicine_record_model.dart';
import '../../models/visit_log_model.dart';
import '../../services/beneficiary_service.dart';
import '../../services/health_record_service.dart';
import '../../services/household_service.dart';
import '../../services/medicine_service.dart';
import '../../services/visit_service.dart';
import '../../utils/date_helper.dart';
import '../../widgets/sync_status_badge.dart';
import '../health_records/health_record_form_screen.dart';
import '../households/household_detail_screen.dart';
import '../medicines/medicine_form_screen.dart';
import '../visits/visit_form_screen.dart';
import 'beneficiary_form_screen.dart';

/// Displays beneficiary details, linked household, and full offline history
/// across health records, visits, and verified medicines/vaccines.
class BeneficiaryDetailScreen extends StatefulWidget {
  const BeneficiaryDetailScreen({
    super.key,
    required this.beneficiary,
  });

  final BeneficiaryModel beneficiary;

  @override
  State<BeneficiaryDetailScreen> createState() =>
      _BeneficiaryDetailScreenState();
}

class _BeneficiaryDetailScreenState extends State<BeneficiaryDetailScreen> {
  late BeneficiaryModel _beneficiary;
  HouseholdModel? _household;
  List<HealthRecordModel> _healthRecords = [];
  List<VisitLogModel> _visits = [];
  List<MedicineRecordModel> _medicines = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _beneficiary = widget.beneficiary;
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    final hh = await context
        .read<HouseholdService>()
        .getHouseholdById(_beneficiary.householdId);
    if (!mounted) return;
    final health = await context
        .read<HealthRecordService>()
        .getByBeneficiary(_beneficiary.id);
    if (!mounted) return;
    final visits =
        await context.read<VisitService>().getByBeneficiary(_beneficiary.id);
    if (!mounted) return;
    final meds =
        await context.read<MedicineService>().getByBeneficiary(_beneficiary.id);
    if (!mounted) return;

    setState(() {
      _household = hh;
      _healthRecords = health;
      _visits = visits;
      _medicines = meds;
      _loading = false;
    });
  }

  Future<void> _edit() async {
    final updated = await Navigator.of(context).push<BeneficiaryModel>(
      MaterialPageRoute<BeneficiaryModel>(
        builder: (_) =>
            BeneficiaryFormScreen(existingBeneficiary: _beneficiary),
      ),
    );
    if (updated != null && mounted) {
      setState(() => _beneficiary = updated);
      await _loadHistory();
    }
  }

  Future<void> _confirmDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Beneficiary?'),
        content: Text(
          'Remove "${_beneficiary.fullName}" from active records? '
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
    await context.read<BeneficiaryService>().deleteBeneficiary(_beneficiary.id);
    if (!mounted) return;
    await context.read<HouseholdService>().loadHouseholds();
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Beneficiary Details'),
        actions: [
          IconButton(
            tooltip: 'Edit beneficiary',
            onPressed: _edit,
            icon: const Icon(Icons.edit_outlined),
          ),
          IconButton(
            tooltip: 'Delete beneficiary',
            onPressed: _confirmDelete,
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadHistory,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 26,
                          backgroundColor: AppTheme.lightTeal,
                          child: const Icon(
                            Icons.person_outline,
                            size: 28,
                            color: AppTheme.primaryTeal,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _beneficiary.fullName,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleLarge
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 4),
                              Wrap(
                                spacing: 8,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Chip(
                                    visualDensity: VisualDensity.compact,
                                    label: Text(_beneficiary.category),
                                  ),
                                  SyncStatusBadge(
                                    status: _beneficiary.syncStatus,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 24),
                    _InfoLine(
                      label: 'Beneficiary ID',
                      value: DateHelper.shortId(_beneficiary.id),
                    ),
                    _InfoLine(
                      label: 'Age / Gender',
                      value:
                          '${_beneficiary.age != null ? '${_beneficiary.age} yrs' : 'Not set'}  •  ${_beneficiary.gender}',
                    ),
                    if (_beneficiary.dateOfBirth != null)
                      _InfoLine(
                        label: 'Date of Birth',
                        value: DateHelper.formatDate(_beneficiary.dateOfBirth),
                      ),
                    _InfoLine(
                      label: 'Relationship to Head',
                      value: _beneficiary.relationshipToHead,
                    ),
                    _InfoLine(
                      label: 'Mobile',
                      value: _beneficiary.mobileNumber?.isNotEmpty == true
                          ? _beneficiary.mobileNumber!
                          : 'Not provided',
                    ),
                    if (_household != null) ...[
                      const SizedBox(height: 6),
                      InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () {
                          Navigator.of(context).push<void>(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  HouseholdDetailScreen(household: _household!),
                            ),
                          );
                        },
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppTheme.lightTeal,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.home_outlined,
                                  color: AppTheme.primaryTeal),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Household: ${_household!.headName} (Ward ${_household!.ward})',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: AppTheme.darkTeal,
                                  ),
                                ),
                              ),
                              const Icon(Icons.chevron_right,
                                  color: AppTheme.primaryTeal),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () async {
                    await Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => HealthRecordFormScreen(
                          beneficiaryId: _beneficiary.id,
                        ),
                      ),
                    );
                    await _loadHistory();
                  },
                  icon: const Icon(Icons.monitor_heart_outlined, size: 18),
                  label: const Text('+ Health Record'),
                ),
                OutlinedButton.icon(
                  onPressed: () async {
                    await Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => VisitFormScreen(
                          householdId: _beneficiary.householdId,
                          beneficiaryId: _beneficiary.id,
                        ),
                      ),
                    );
                    await _loadHistory();
                  },
                  icon: const Icon(Icons.event_available_outlined, size: 18),
                  label: const Text('+ Visit'),
                ),
                OutlinedButton.icon(
                  onPressed: () async {
                    await Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => MedicineFormScreen(
                          beneficiaryId: _beneficiary.id,
                        ),
                      ),
                    );
                    await _loadHistory();
                  },
                  icon: const Icon(Icons.medication_outlined, size: 18),
                  label: const Text('+ Medicine / Vaccine'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (_loading)
              const Center(child: CircularProgressIndicator())
            else ...[
              _HistorySection(
                title: 'Health Records (${_healthRecords.length})',
                emptyText: 'No health records recorded yet.',
                children: _healthRecords
                    .map(
                      (r) => ListTile(
                        dense: true,
                        leading: const Icon(Icons.monitor_heart_outlined,
                            color: AppTheme.primaryTeal),
                        title: Text(r.recordType,
                            style:
                                const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text(
                          '${DateHelper.formatDate(r.recordDate)}'
                          '${r.remarks.isNotEmpty ? ' • ${r.remarks}' : ''}',
                        ),
                        trailing: SyncStatusBadge(status: r.syncStatus),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 12),
              _HistorySection(
                title: 'Visit History (${_visits.length})',
                emptyText: 'No visits recorded for this beneficiary yet.',
                children: _visits
                    .map(
                      (v) => ListTile(
                        dense: true,
                        leading: const Icon(Icons.event_note_outlined,
                            color: AppTheme.infoBlue),
                        title: Text(DateHelper.formatDate(v.visitDate),
                            style:
                                const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text(
                          v.observations.isNotEmpty
                              ? v.observations
                              : 'No observations noted',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: SyncStatusBadge(status: v.syncStatus),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 12),
              _HistorySection(
                title: 'Medicines & Vaccines (${_medicines.length})',
                emptyText: 'No medicines or vaccines recorded yet.',
                children: _medicines
                    .map(
                      (m) => ListTile(
                        dense: true,
                        leading: Icon(
                          m.itemType == 'vaccine'
                              ? Icons.vaccines_outlined
                              : Icons.medication_outlined,
                          color: AppTheme.accentGreen,
                        ),
                        title: Text('${m.itemName} (${m.quantity})',
                            style:
                                const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text(
                          'Given ${DateHelper.formatDate(m.dateGiven)}',
                        ),
                        trailing: SyncStatusBadge(status: m.syncStatus),
                      ),
                    )
                    .toList(),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 140,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12.5,
                color: AppTheme.textSecondary,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: AppTheme.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HistorySection extends StatelessWidget {
  const _HistorySection({
    required this.title,
    required this.emptyText,
    required this.children,
  });

  final String title;
  final String emptyText;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            if (children.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  emptyText,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppTheme.textSecondary,
                  ),
                ),
              )
            else
              ...children,
          ],
        ),
      ),
    );
  }
}
