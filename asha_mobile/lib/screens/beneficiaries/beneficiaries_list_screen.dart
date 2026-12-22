import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../models/beneficiary_model.dart';
import '../../models/household_model.dart';
import '../../services/beneficiary_service.dart';
import '../../services/household_service.dart';
import '../../widgets/empty_state_widget.dart';
import '../../widgets/sync_status_badge.dart';
import 'beneficiary_detail_screen.dart';
import 'beneficiary_form_screen.dart';

/// Displays all beneficiaries stored locally with search and category filters.
class BeneficiariesListScreen extends StatefulWidget {
  const BeneficiariesListScreen({super.key, this.showAppBar = true});

  final bool showAppBar;

  @override
  State<BeneficiariesListScreen> createState() =>
      _BeneficiariesListScreenState();
}

class _BeneficiariesListScreenState extends State<BeneficiariesListScreen> {
  final _searchController = TextEditingController();
  Map<String, HouseholdModel> _householdMap = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  Future<void> _refresh() async {
    final hhService = context.read<HouseholdService>();
    final benService = context.read<BeneficiaryService>();
    await hhService.loadHouseholds();
    await benService.loadBeneficiaries();
    if (!mounted) return;
    setState(() {
      _householdMap = {for (final h in hhService.households) h.id: h};
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openAddBeneficiary() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => const BeneficiaryFormScreen(),
      ),
    );
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final service = context.watch<BeneficiaryService>();

    final body = Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
          child: TextField(
            controller: _searchController,
            onChanged: (v) => service.loadBeneficiaries(query: v),
            decoration: InputDecoration(
              hintText: 'Search by name, mobile, or relationship...',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _searchController.text.isNotEmpty
                  ? IconButton(
                      tooltip: 'Clear search',
                      icon: const Icon(Icons.close),
                      onPressed: () {
                        _searchController.clear();
                        service.loadBeneficiaries(query: '');
                      },
                    )
                  : null,
            ),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Row(
            children: [
              ChoiceChip(
                label: const Text('All'),
                selected: service.categoryFilter == null,
                onSelected: (_) =>
                    service.loadBeneficiaries(clearCategoryFilter: true),
              ),
              const SizedBox(width: 8),
              ...BeneficiaryCategories.all.map(
                (category) => Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(category),
                    selected: service.categoryFilter == category,
                    onSelected: (_) =>
                        service.loadBeneficiaries(categoryFilter: category),
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: service.isLoading
              ? const Center(child: CircularProgressIndicator())
              : service.beneficiaries.isEmpty
                  ? EmptyStateWidget(
                      icon: Icons.people_outline,
                      title: 'No beneficiaries yet',
                      message:
                          'Register pregnant women, children, elderly residents, or other follow-up beneficiaries.',
                      actionLabel: 'Add Beneficiary',
                      onAction: _openAddBeneficiary,
                    )
                  : RefreshIndicator(
                      onRefresh: _refresh,
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 96),
                        itemCount: service.beneficiaries.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final b = service.beneficiaries[index];
                          final hh = _householdMap[b.householdId];

                          return Card(
                            child: ListTile(
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 8,
                              ),
                              leading: CircleAvatar(
                                backgroundColor: AppTheme.lightTeal,
                                child: const Icon(
                                  Icons.person_outline,
                                  color: AppTheme.primaryTeal,
                                ),
                              ),
                              title: Text(
                                b.fullName,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                              subtitle: Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  '${b.category}'
                                  '${b.age != null ? ' • ${b.age} yrs' : ''}'
                                  '${hh != null ? '\nHousehold: ${hh.headName}' : ''}',
                                  style: const TextStyle(fontSize: 12.5),
                                ),
                              ),
                              isThreeLine: hh != null,
                              trailing: SyncStatusBadge(status: b.syncStatus),
                              onTap: () async {
                                await Navigator.of(context).push<void>(
                                  MaterialPageRoute<void>(
                                    builder: (_) =>
                                        BeneficiaryDetailScreen(beneficiary: b),
                                  ),
                                );
                                await _refresh();
                              },
                            ),
                          );
                        },
                      ),
                    ),
        ),
      ],
    );

    final fab = FloatingActionButton.extended(
      onPressed: _openAddBeneficiary,
      icon: const Icon(Icons.person_add_outlined),
      label: const Text('Add Beneficiary'),
    );

    if (!widget.showAppBar) {
      return Scaffold(body: body, floatingActionButton: fab);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Beneficiaries')),
      body: body,
      floatingActionButton: fab,
    );
  }
}
