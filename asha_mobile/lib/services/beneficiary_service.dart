import 'package:flutter/foundation.dart';

import '../database/local_database.dart';
import '../models/beneficiary_model.dart';
import '../models/sync_status.dart';
import '../utils/date_helper.dart';
import '../utils/uuid_helper.dart';

/// Offline-first CRUD service for beneficiaries linked to households.
class BeneficiaryService extends ChangeNotifier {
  BeneficiaryService({LocalDatabase? database})
      : _database = database ?? LocalDatabase.instance;

  final LocalDatabase _database;

  List<BeneficiaryModel> _beneficiaries = [];
  bool _isLoading = false;
  String? _errorMessage;
  String _searchQuery = '';
  String? _categoryFilter;

  List<BeneficiaryModel> get beneficiaries => List.unmodifiable(_beneficiaries);
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  String get searchQuery => _searchQuery;
  String? get categoryFilter => _categoryFilter;

  Future<void> loadBeneficiaries({
    String? query,
    String? categoryFilter,
    bool clearCategoryFilter = false,
  }) async {
    if (query != null) {
      _searchQuery = query;
    }
    if (clearCategoryFilter) {
      _categoryFilter = null;
    } else if (categoryFilter != null) {
      _categoryFilter = categoryFilter;
    }

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _beneficiaries = await _database.getBeneficiaries(
        query: _searchQuery,
        category: _categoryFilter,
      );
    } catch (_) {
      _errorMessage = 'Could not load beneficiaries from local storage.';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<List<BeneficiaryModel>> getByHousehold(String householdId) {
    return _database.getBeneficiaries(householdId: householdId);
  }

  Future<BeneficiaryModel?> getById(String id) {
    return _database.getBeneficiaryById(id);
  }

  Future<BeneficiaryModel> addBeneficiary({
    required String householdId,
    required String fullName,
    String? dateOfBirth,
    int? age,
    required String gender,
    String? mobileNumber,
    required String relationshipToHead,
    required String category,
  }) async {
    final now = DateHelper.nowIso();
    final beneficiary = BeneficiaryModel(
      id: UuidHelper.generate(),
      householdId: householdId,
      fullName: fullName.trim(),
      dateOfBirth: dateOfBirth?.trim().isEmpty == true ? null : dateOfBirth?.trim(),
      age: age,
      gender: gender,
      mobileNumber:
          mobileNumber?.trim().isEmpty == true ? null : mobileNumber?.trim(),
      relationshipToHead: relationshipToHead.trim(),
      category: category,
      createdAt: now,
      updatedAt: now,
      isSynced: false,
      syncStatus: SyncStatus.pending,
    );

    await _database.saveBeneficiary(beneficiary);
    await loadBeneficiaries();
    return beneficiary;
  }

  Future<BeneficiaryModel> updateBeneficiary(
    BeneficiaryModel existing, {
    required String householdId,
    required String fullName,
    String? dateOfBirth,
    int? age,
    required String gender,
    String? mobileNumber,
    required String relationshipToHead,
    required String category,
  }) async {
    final updated = existing.copyWith(
      householdId: householdId,
      fullName: fullName.trim(),
      dateOfBirth: dateOfBirth?.trim().isEmpty == true ? null : dateOfBirth?.trim(),
      age: age,
      gender: gender,
      mobileNumber:
          mobileNumber?.trim().isEmpty == true ? null : mobileNumber?.trim(),
      relationshipToHead: relationshipToHead.trim(),
      category: category,
      updatedAt: DateHelper.nowIso(),
      isSynced: false,
      syncStatus: SyncStatus.pending,
    );

    await _database.updateBeneficiary(updated);
    await loadBeneficiaries();
    return updated;
  }

  Future<void> deleteBeneficiary(String beneficiaryId) async {
    await _database.softDeleteBeneficiary(beneficiaryId);
    await loadBeneficiaries();
  }
}
