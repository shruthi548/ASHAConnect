import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../models/beneficiary_model.dart';
import '../../models/household_model.dart';
import '../../models/visit_log_model.dart';
import '../../services/beneficiary_service.dart';
import '../../services/household_service.dart';
import '../../services/visit_service.dart';
import '../../utils/date_helper.dart';
import '../../widgets/empty_state_widget.dart';
import '../../widgets/sync_status_badge.dart';
import 'visit_form_screen.dart';

/// Displays field visits with All / Today / Pending Follow-up filters.
class VisitsListScreen extends StatefulWidget {
  const VisitsListScreen({super.key, this.showAppBar = true});

  final bool showAppBar;

  @override
  State<VisitsListScreen> createState() => _VisitsListScreenState();
}

class _VisitsListScreenState extends State<VisitsListScreen> {
  Map<String, HouseholdModel> _householdMap = {};
  Map<String, BeneficiaryModel> _beneficiaryMap = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  Future<void> _refresh() async {
    final hhService = context.read<HouseholdService>();
    final benService = context.read<BeneficiaryService>();
    final visitService = context.read<VisitService>();
    await hhService.loadHouseholds();
    await benService.loadBeneficiaries();
    await visitService.loadVisits();
    if (!mounted) return;
    setState(() {
      _householdMap = {for (final h in hhService.households) h.id: h};
      _beneficiaryMap = {for (final b in benService.beneficiaries) b.id: b};
    });
  }

  Future<void> _deleteVisit(VisitLogModel visit) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Visit?'),
        content: const Text(
          'This visit will be soft-deleted locally and queued for sync.',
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
    await context.read<VisitService>().deleteVisit(visit.id);
  }

  @override
  Widget build(BuildContext context) {
    final service = context.watch<VisitService>();

    final body = Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
          child: Row(
            children: [
              ChoiceChip(
                label: const Text('All Visits'),
                selected: service.filter == VisitFilter.all,
                onSelected: (_) => service.loadVisits(filter: VisitFilter.all),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: const Text("Today's Visits"),
                selected: service.filter == VisitFilter.today,
                onSelected: (_) =>
                    service.loadVisits(filter: VisitFilter.today),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: const Text('Pending Follow-ups'),
                selected: service.filter == VisitFilter.pendingFollowUp,
                onSelected: (_) =>
                    service.loadVisits(filter: VisitFilter.pendingFollowUp),
              ),
            ],
          ),
        ),
        Expanded(
          child: service.isLoading
              ? const Center(child: CircularProgressIndicator())
              : service.visits.isEmpty
                  ? EmptyStateWidget(
                      icon: Icons.event_note_outlined,
                      title: 'No visits found',
                      message:
                          'Record home visits offline and schedule follow-up dates so you never miss a check-in.',
                      actionLabel: 'Record Visit',
                      onAction: () async {
                        await Navigator.of(context).push<void>(
                          MaterialPageRoute<void>(
                            builder: (_) => const VisitFormScreen(),
                          ),
                        );
                        await _refresh();
                      },
                    )
                  : RefreshIndicator(
                      onRefresh: _refresh,
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 96),
                        itemCount: service.visits.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final visit = service.visits[index];
                          final household = _householdMap[visit.householdId];
                          final beneficiary = visit.beneficiaryId != null
                              ? _beneficiaryMap[visit.beneficiaryId!]
                              : null;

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
                                          household?.headName ?? 'Household Visit',
                                          style: const TextStyle(
                                            fontSize: 15.5,
                                            fontWeight: FontWeight.w700,
                                            color: AppTheme.textPrimary,
                                          ),
                                        ),
                                      ),
                                      SyncStatusBadge(status: visit.syncStatus),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Visited ${DateHelper.formatDate(visit.visitDate)}'
                                    '${beneficiary != null ? '  •  ${beneficiary.fullName}' : ''}',
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      color: AppTheme.textSecondary,
                                    ),
                                  ),
                                  if (visit.observations.isNotEmpty) ...[
                                    const SizedBox(height: 8),
                                    Text(
                                      visit.observations,
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        color: AppTheme.textPrimary,
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      if (visit.followUpRequired)
                                        Expanded(
                                          child: InkWell(
                                            onTap: () => service
                                                .toggleFollowUpCompleted(visit),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  visit.followUpCompleted
                                                      ? Icons.check_circle
                                                      : Icons
                                                          .radio_button_unchecked,
                                                  size: 20,
                                                  color: visit.followUpCompleted
                                                      ? AppTheme.syncedGreen
                                                      : AppTheme.pendingAmber,
                                                ),
                                                const SizedBox(width: 6),
                                                Flexible(
                                                  child: Text(
                                                    visit.followUpCompleted
                                                        ? 'Follow-up done'
                                                        : 'Follow-up due ${DateHelper.formatDate(visit.followUpDate)}',
                                                    style: TextStyle(
                                                      fontSize: 12.5,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color: visit
                                                              .followUpCompleted
                                                          ? AppTheme.syncedGreen
                                                          : AppTheme
                                                              .pendingAmber,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        )
                                      else
                                        const Spacer(),
                                      IconButton(
                                        tooltip: 'Edit visit',
                                        icon: const Icon(
                                          Icons.edit_outlined,
                                          size: 20,
                                        ),
                                        onPressed: () async {
                                          await Navigator.of(context)
                                              .push<void>(
                                            MaterialPageRoute<void>(
                                              builder: (_) => VisitFormScreen(
                                                existingVisit: visit,
                                              ),
                                            ),
                                          );
                                          await _refresh();
                                        },
                                      ),
                                      IconButton(
                                        tooltip: 'Delete visit',
                                        icon: const Icon(
                                          Icons.delete_outline,
                                          size: 20,
                                          color: AppTheme.failedRed,
                                        ),
                                        onPressed: () => _deleteVisit(visit),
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
    );

    final fab = FloatingActionButton.extended(
      onPressed: () async {
        await Navigator.of(context).push<void>(
          MaterialPageRoute<void>(
            builder: (_) => const VisitFormScreen(),
          ),
        );
        await _refresh();
      },
      icon: const Icon(Icons.add),
      label: const Text('Record Visit'),
    );

    if (!widget.showAppBar) {
      return Scaffold(body: body, floatingActionButton: fab);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Visits')),
      body: body,
      floatingActionButton: fab,
    );
  }
}
