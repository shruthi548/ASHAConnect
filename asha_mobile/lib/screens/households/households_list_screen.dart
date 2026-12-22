import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../models/sync_status.dart';
import '../../models/user_model.dart';
import '../../services/household_service.dart';
import '../../widgets/empty_state_widget.dart';
import '../../widgets/household_card.dart';
import 'household_detail_screen.dart';
import 'household_form_screen.dart';

/// Displays all locally stored households with instant SQLite search and sync filters.
class HouseholdsListScreen extends StatefulWidget {
  const HouseholdsListScreen({
    super.key,
    required this.user,
    this.showAppBar = true,
  });

  final UserModel user;
  final bool showAppBar;

  @override
  State<HouseholdsListScreen> createState() => _HouseholdsListScreenState();
}

class _HouseholdsListScreenState extends State<HouseholdsListScreen> {
  final _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<HouseholdService>().loadHouseholds();
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openAddHousehold() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => HouseholdFormScreen(
          defaultWard: widget.user.ward,
          defaultLocalBody: widget.user.localBody,
          ashaWorkerId: widget.user.id,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final service = context.watch<HouseholdService>();

    final body = Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
          child: TextField(
            controller: _searchController,
            onChanged: (value) => service.loadHouseholds(query: value),
            decoration: InputDecoration(
              hintText: 'Search by head name, address, phone, ward...',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _searchController.text.isNotEmpty
                  ? IconButton(
                      tooltip: 'Clear search',
                      icon: const Icon(Icons.close),
                      onPressed: () {
                        _searchController.clear();
                        service.loadHouseholds(query: '');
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
                selected: service.syncFilter == null,
                onSelected: (_) =>
                    service.loadHouseholds(clearSyncFilter: true),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: Text('Pending (${service.pendingSyncCount})'),
                selected: service.syncFilter == SyncStatus.pending,
                onSelected: (_) =>
                    service.loadHouseholds(syncFilter: SyncStatus.pending),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: const Text('Synced'),
                selected: service.syncFilter == SyncStatus.synced,
                onSelected: (_) =>
                    service.loadHouseholds(syncFilter: SyncStatus.synced),
              ),
            ],
          ),
        ),
        if (service.pendingSyncCount > 0)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: AppTheme.pendingBg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(Icons.cloud_upload_outlined,
                    size: 18, color: AppTheme.pendingAmber),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${service.pendingSyncCount} local change(s) saved offline and waiting for sync.',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.pendingAmber,
                    ),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 8),
        Expanded(
          child: _buildListContent(service),
        ),
      ],
    );

    if (!widget.showAppBar) {
      return Scaffold(
        body: body,
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _openAddHousehold,
          icon: const Icon(Icons.add_home_outlined),
          label: const Text('Add Household'),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Households')),
      body: body,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openAddHousehold,
        icon: const Icon(Icons.add_home_outlined),
        label: const Text('Add Household'),
      ),
    );
  }

  Widget _buildListContent(HouseholdService service) {
    if (service.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (service.errorMessage != null) {
      return EmptyStateWidget(
        icon: Icons.error_outline,
        title: 'Something went wrong',
        message: service.errorMessage!,
        actionLabel: 'Retry',
        onAction: () => service.loadHouseholds(),
      );
    }

    if (service.households.isEmpty) {
      final hasFilter =
          service.searchQuery.trim().isNotEmpty || service.syncFilter != null;
      return EmptyStateWidget(
        icon: hasFilter ? Icons.search_off : Icons.home_outlined,
        title: hasFilter ? 'No matching households' : 'No households yet',
        message: hasFilter
            ? 'Try a different search term or clear the selected filter.'
            : 'Add your first household record. It will be saved on your phone even without internet.',
        actionLabel: hasFilter ? null : 'Add Household',
        onAction: hasFilter ? null : _openAddHousehold,
      );
    }

    return RefreshIndicator(
      onRefresh: () => service.loadHouseholds(),
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
        itemCount: service.households.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final household = service.households[index];
          return HouseholdCard(
            household: household,
            onTap: () {
              Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (_) => HouseholdDetailScreen(household: household),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
