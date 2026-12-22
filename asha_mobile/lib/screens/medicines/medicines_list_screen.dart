import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../models/beneficiary_model.dart';
import '../../models/medicine_record_model.dart';
import '../../services/beneficiary_service.dart';
import '../../services/medicine_service.dart';
import '../../utils/date_helper.dart';
import '../../widgets/empty_state_widget.dart';
import '../../widgets/sync_status_badge.dart';
import 'medicine_form_screen.dart';

/// Displays verified medicine distribution and vaccination records stored locally.
class MedicinesListScreen extends StatefulWidget {
  const MedicinesListScreen({super.key});

  @override
  State<MedicinesListScreen> createState() => _MedicinesListScreenState();
}

class _MedicinesListScreenState extends State<MedicinesListScreen> {
  Map<String, BeneficiaryModel> _beneficiaryMap = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  Future<void> _refresh() async {
    final benService = context.read<BeneficiaryService>();
    final medService = context.read<MedicineService>();
    await benService.loadBeneficiaries();
    await medService.loadRecords();
    if (!mounted) return;
    setState(() {
      _beneficiaryMap = {for (final b in benService.beneficiaries) b.id: b};
    });
  }

  Future<void> _deleteRecord(MedicineRecordModel record) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Record?'),
        content: Text(
          'Remove "${record.itemName}" from active records? It will be soft-deleted locally and synced later.',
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
    await context.read<MedicineService>().deleteRecord(record.id);
  }

  @override
  Widget build(BuildContext context) {
    final service = context.watch<MedicineService>();

    return Scaffold(
      appBar: AppBar(title: const Text('Medicines & Vaccines')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('All'),
                  selected: service.typeFilter == null,
                  onSelected: (_) => service.loadRecords(clearTypeFilter: true),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Medicines'),
                  selected: service.typeFilter == 'medicine',
                  onSelected: (_) => service.loadRecords(typeFilter: 'medicine'),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Vaccines'),
                  selected: service.typeFilter == 'vaccine',
                  onSelected: (_) => service.loadRecords(typeFilter: 'vaccine'),
                ),
              ],
            ),
          ),
          Expanded(
            child: service.isLoading
                ? const Center(child: CircularProgressIndicator())
                : service.records.isEmpty
                    ? EmptyStateWidget(
                        icon: Icons.medication_outlined,
                        title: 'No records yet',
                        message:
                            'Log verified medicines distributed or vaccines administered to beneficiaries offline.',
                        actionLabel: 'Add Record',
                        onAction: () async {
                          await Navigator.of(context).push<void>(
                            MaterialPageRoute<void>(
                              builder: (_) => const MedicineFormScreen(),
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
                            final isVaccine = record.itemType == 'vaccine';

                            return Card(
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        CircleAvatar(
                                          radius: 18,
                                          backgroundColor: isVaccine
                                              ? AppTheme.infoBg
                                              : AppTheme.lightTeal,
                                          child: Icon(
                                            isVaccine
                                                ? Icons.vaccines_outlined
                                                : Icons.medication_outlined,
                                            size: 18,
                                            color: isVaccine
                                                ? AppTheme.infoBlue
                                                : AppTheme.primaryTeal,
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                record.itemName,
                                                style: const TextStyle(
                                                  fontSize: 15.5,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                              Text(
                                                '${beneficiary?.fullName ?? 'Beneficiary'}  •  ${record.quantity}',
                                                style: const TextStyle(
                                                  fontSize: 12.5,
                                                  color: AppTheme.textSecondary,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        SyncStatusBadge(
                                          status: record.syncStatus,
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      'Given: ${DateHelper.formatDate(record.dateGiven)}'
                                      '${record.nextFollowUpDate != null ? '  •  Next: ${DateHelper.formatDate(record.nextFollowUpDate)}' : ''}',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        color: AppTheme.textSecondary,
                                      ),
                                    ),
                                    if (record.remarks.isNotEmpty) ...[
                                      const SizedBox(height: 4),
                                      Text(record.remarks,
                                          style: const TextStyle(fontSize: 13)),
                                    ],
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.end,
                                      children: [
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
                                                    MedicineFormScreen(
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
              builder: (_) => const MedicineFormScreen(),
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
