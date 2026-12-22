import 'package:flutter/foundation.dart';

import '../database/local_database.dart';
import '../models/medicine_record_model.dart';
import '../models/sync_status.dart';
import '../utils/date_helper.dart';
import '../utils/uuid_helper.dart';

/// Offline-first CRUD service for verified medicine distribution and vaccinations.
class MedicineService extends ChangeNotifier {
  MedicineService({LocalDatabase? database})
      : _database = database ?? LocalDatabase.instance;

  final LocalDatabase _database;

  List<MedicineRecordModel> _records = [];
  bool _isLoading = false;
  String? _errorMessage;
  String? _typeFilter; // null, 'medicine', or 'vaccine'

  List<MedicineRecordModel> get records => List.unmodifiable(_records);
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  String? get typeFilter => _typeFilter;

  Future<void> loadRecords({
    String? typeFilter,
    bool clearTypeFilter = false,
  }) async {
    if (clearTypeFilter) {
      _typeFilter = null;
    } else if (typeFilter != null) {
      _typeFilter = typeFilter;
    }

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _records = await _database.getMedicineRecords(itemType: _typeFilter);
    } catch (_) {
      _errorMessage = 'Could not load medicine records from local storage.';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<List<MedicineRecordModel>> getByBeneficiary(String beneficiaryId) {
    return _database.getMedicineRecords(beneficiaryId: beneficiaryId);
  }

  Future<MedicineRecordModel> addRecord({
    required String beneficiaryId,
    required String itemName,
    required String itemType,
    required String quantity,
    required String dateGiven,
    String? nextFollowUpDate,
    String remarks = '',
  }) async {
    final now = DateHelper.nowIso();
    final record = MedicineRecordModel(
      id: UuidHelper.generate(),
      beneficiaryId: beneficiaryId,
      itemName: itemName.trim(),
      itemType: itemType,
      quantity: quantity.trim(),
      dateGiven: dateGiven,
      nextFollowUpDate:
          nextFollowUpDate?.trim().isEmpty == true ? null : nextFollowUpDate?.trim(),
      remarks: remarks.trim(),
      createdAt: now,
      updatedAt: now,
      isSynced: false,
      syncStatus: SyncStatus.pending,
    );

    await _database.saveMedicineRecord(record);
    await loadRecords();
    return record;
  }

  Future<MedicineRecordModel> updateRecord(
    MedicineRecordModel existing, {
    required String itemName,
    required String itemType,
    required String quantity,
    required String dateGiven,
    String? nextFollowUpDate,
    String remarks = '',
  }) async {
    final updated = MedicineRecordModel(
      id: existing.id,
      beneficiaryId: existing.beneficiaryId,
      itemName: itemName.trim(),
      itemType: itemType,
      quantity: quantity.trim(),
      dateGiven: dateGiven,
      nextFollowUpDate:
          nextFollowUpDate?.trim().isEmpty == true ? null : nextFollowUpDate?.trim(),
      remarks: remarks.trim(),
      createdAt: existing.createdAt,
      updatedAt: DateHelper.nowIso(),
      isSynced: false,
      syncStatus: SyncStatus.pending,
    );

    await _database.updateMedicineRecord(updated);
    await loadRecords();
    return updated;
  }

  Future<void> deleteRecord(String recordId) async {
    await _database.softDeleteMedicineRecord(recordId);
    await loadRecords();
  }
}
