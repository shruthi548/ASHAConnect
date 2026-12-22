import 'package:flutter/foundation.dart';

import '../database/local_database.dart';
import '../models/household_model.dart';
import '../models/sync_status.dart';
import '../utils/date_helper.dart';
import '../utils/uuid_helper.dart';

/// Manages offline-first household CRUD operations backed by SQLite.
/// Extends [ChangeNotifier] so Provider automatically updates screens
/// whenever households are added, edited, deleted, or searched.
class HouseholdService extends ChangeNotifier {
  HouseholdService({LocalDatabase? database})
      : _database = database ?? LocalDatabase.instance;

  final LocalDatabase _database;

  List<HouseholdModel> _households = [];
  bool _isLoading = false;
  String? _errorMessage;
  String _searchQuery = '';
  SyncStatus? _syncFilter;
  int _pendingSyncCount = 0;

  List<HouseholdModel> get households => List.unmodifiable(_households);
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  String get searchQuery => _searchQuery;
  SyncStatus? get syncFilter => _syncFilter;
  int get pendingSyncCount => _pendingSyncCount;

  /// Loads households and pending sync count from SQLite.
  Future<void> loadHouseholds({
    String? query,
    SyncStatus? syncFilter,
    bool clearSyncFilter = false,
  }) async {
    if (query != null) {
      _searchQuery = query;
    }
    if (clearSyncFilter) {
      _syncFilter = null;
    } else if (syncFilter != null) {
      _syncFilter = syncFilter;
    }

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _households = await _database.getHouseholds(
        query: _searchQuery,
        syncStatusFilter: _syncFilter,
      );
      _pendingSyncCount = await _database.getPendingSyncCount();
    } catch (e) {
      _errorMessage = 'Could not load households from local storage.';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Creates a new household with a UUID and immediately saves it to SQLite
  /// along with a pending entry in `sync_queue`.
  Future<HouseholdModel> addHousehold({
    required String headName,
    required String contactNumber,
    required String address,
    required String ward,
    required String localBody,
    required int familyMembersCount,
    String? ashaWorkerId,
  }) async {
    final now = DateHelper.nowIso();
    final household = HouseholdModel(
      id: UuidHelper.generate(),
      headName: headName.trim(),
      contactNumber: contactNumber.trim(),
      address: address.trim(),
      ward: ward.trim(),
      localBody: localBody.trim(),
      familyMembersCount: familyMembersCount,
      ashaWorkerId: ashaWorkerId,
      createdAt: now,
      updatedAt: now,
      isSynced: false,
      syncStatus: SyncStatus.pending,
    );

    await _database.saveHousehold(household);
    await loadHouseholds();
    return household;
  }

  /// Updates an existing household in SQLite and marks it pending for sync.
  Future<HouseholdModel> updateHousehold(
    HouseholdModel existing, {
    required String headName,
    required String contactNumber,
    required String address,
    required String ward,
    required String localBody,
    required int familyMembersCount,
  }) async {
    final updated = existing.copyWith(
      headName: headName.trim(),
      contactNumber: contactNumber.trim(),
      address: address.trim(),
      ward: ward.trim(),
      localBody: localBody.trim(),
      familyMembersCount: familyMembersCount,
      updatedAt: DateHelper.nowIso(),
      isSynced: false,
      syncStatus: SyncStatus.pending,
    );

    await _database.updateHousehold(updated);
    await loadHouseholds();
    return updated;
  }

  /// Soft-deletes a household in SQLite and queues the deletion for sync.
  Future<void> deleteHousehold(String householdId) async {
    await _database.softDeleteHousehold(householdId);
    await loadHouseholds();
  }

  Future<HouseholdModel?> getHouseholdById(String householdId) {
    return _database.getHouseholdById(householdId);
  }
}
