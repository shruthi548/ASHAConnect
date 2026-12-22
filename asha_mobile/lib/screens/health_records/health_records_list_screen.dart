import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../models/beneficiary_model.dart';
import '../../models/health_record_model.dart';
import '../../services/beneficiary_service.dart';
import '../../services/health_record_service.dart';
import '../../utils/date_helper.dart';
import '../../widgets/empty_state_widget.dart';
import '../../widgets/sync_status_badge.dart';
import 'health_record_form_screen.dart';

/// Displays all recorded beneficiary health observations stored offline in SQLite.
class HealthRecordsListScreen extends StatefulWidget {
  const HealthRecordsListScreen({super.key});

  @override
  State<HealthRecordsListScreen> createState() =>
      _HealthRecordsListScreenState();
}

class _HealthRecordsListScreenState extends State<HealthRecordsListScreen> {
  Map<String, BeneficiaryModel> _beneficiaryMap = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  Future<void> _refresh() async {
    final benService = context.read<BeneficiaryService>();
    final hrService = context.read<HealthRecordService>();
    await benService.loadBeneficiaries();
    await hrService.loadRecords();
    if (!mounted) return;
    setState(() {
      _beneficiaryMap = {for (final b in benService.beneficiaries) b.id: b};
    });
  }

  String _formatVitals(HealthRecordModel record) {
    final parts = <String>[];
    final sys = record.details['bp_systolic'];
    final dia = record.details['bp_diastolic'];
    if (sys != null && dia != null) {
      parts.add('BP: $sys/$dia mmHg');
    } else if (sys != null) {
      parts.add('BP Sys: $sys');
    }
    if (record.details['blood_sugar'] != null) {
      parts.add('Sugar: ${record.details['blood_sugar']} mg/dL');
    }
    if (record.details['weight_kg'] != null) {
      parts.add('Weight: ${record.details['weight_kg']} kg');
    }
    if (record.details['summary'] != null) {
      parts.add(record.details['summary'].toString());
    }
    return parts.isEmpty ? record.remarks : parts.join('  •  ');
  }

  Future<void> _deleteRecord(HealthRecordModel record) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Health Record?'),
        content: const Text(
          'This record will be soft-deleted locally and synced when online.',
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
    await context.read<HealthRecordService>().deleteRecord(record.id);
  }

  @override
  Widget build(BuildContext context) {
    final service = context.watch<HealthRecordService>();

    return Scaffold(
      appBar: AppBar(title: const Text('Health Records')),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('All'),
                  selected: service.typeFilter == null,
                  onSelected: (_) => service.loadRecords(clearTypeFilter: true),
                ),
                const SizedBox(width: 8),
                ...HealthRecordTypes.all.map(
                  (type) => Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(type),
                      selected: service.typeFilter == type,
                      onSelected: (_) => service.loadRecords(typeFilter: type),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: service.isLoading
                ? const Center(child: CircularProgressIndicator())
                : service.records.isEmpty
                    ? EmptyStateWidget(
                        icon: Icons.monitor_heart_outlined,
                        title: 'No health records yet',
                        message:
                            'Add blood pressure, blood sugar, pregnancy, or checkup observations linked to a beneficiary.',
                        actionLabel: 'Add Record',
                        onAction: () async {
                          await Navigator.of(context).push<void>(
                            MaterialPageRoute<void>(
                              builder: (_) => const HealthRecordFormScreen(),
                            ),
                          );
                          await _refresh();
                        },
                      )
                    : RefreshIndicator(
                        onRefresh: _refresh,
                        child: ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 6, 16, 96),
                          itemCount: service.records.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final record = service.records[index];
                            final beneficiary =
                                _beneficiaryMap[record.beneficiaryId];
                            final vitals = _formatVitals(record);

                            return Card(
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            record.recordType,
                                            style: const TextStyle(
                                              fontSize: 15.5,
                                              fontWeight: FontWeight.w700,
                                              color: AppTheme.textPrimary,
                                            ),
                                          ),
                                        ),
                                        SyncStatusBadge(
                                          status: record.syncStatus,
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${beneficiary?.fullName ?? 'Beneficiary'}  •  ${DateHelper.formatDate(record.recordDate)}',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        color: AppTheme.textSecondary,
                                      ),
                                    ),
                                    if (vitals.isNotEmpty) ...[
                                      const SizedBox(height: 8),
                                      Text(
                                        vitals,
                                        style: const TextStyle(
                                          fontSize: 13.5,
                                          color: AppTheme.textPrimary,
                                        ),
                                      ),
                                    ],
                                    if (record.remarks.isNotEmpty &&
                                        record.details.isNotEmpty) ...[
                                      const SizedBox(height: 4),
                                      Text(
                                        'Remarks: ${record.remarks}',
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          color: AppTheme.textSecondary,
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 8),
                                    Row(
                                      children: [
                                        Chip(
                                          visualDensity: VisualDensity.compact,
                                          label: Text(
                                            'Follow-up: ${record.followUpStatus}',
                                            style:
                                                const TextStyle(fontSize: 11.5),
                                          ),
                                        ),
                                        const Spacer(),
                                        IconButton(
                                          tooltip: 'Edit record',
                                          icon: const Icon(
                                            Icons.edit_outlined,
                                            size: 20,
                                          ),
                                          onPressed: () async {
                                            await Navigator.of(context)
                                                .push<void>(
                                              MaterialPageRoute<void>(
                                                builder: (_) =>
                                                    HealthRecordFormScreen(
                                                  existingRecord: record,
                                                ),
                                              ),
                                            );
                                            await _refresh();
                                          },
                                        ),
                                        IconButton(
                                          tooltip: 'Delete record',
                                          icon: const Icon(
                                            Icons.delete_outline,
                                            size: 20,
                                            color: AppTheme.failedRed,
                                          ),
                                          onPressed: () =>
                                              _deleteRecord(record),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await Navigator.of(context).push<void>(
            MaterialPageRoute<void>(
              builder: (_) => const HealthRecordFormScreen(),
            ),
          );
          await _refresh();
        },
        icon: const Icon(Icons.add),
        label: const Text('Add Record'),
      ),
    );
  }
}
