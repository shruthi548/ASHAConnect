import 'package:flutter/foundation.dart';

import '../database/local_database.dart';
import '../models/health_record_model.dart';
import '../models/sync_status.dart';
import '../utils/date_helper.dart';
import '../utils/uuid_helper.dart';

/// Supported observational health record types (no diagnosis or prescriptions).
class HealthRecordTypes {
  static const String bloodPressure = 'Blood Pressure';
  static const String bloodSugar = 'Blood Sugar';
  static const String generalCheckup = 'Health Checkup';
  static const String pregnancyFollowUp = 'Pregnancy Follow-up';
  static const String childHealth = 'Child Health';
  static const String vaccinationFollowUp = 'Vaccination Follow-up';
  static const String other = 'Other Observation';

  static const List<String> all = [
    generalCheckup,
    bloodPressure,
    bloodSugar,
    pregnancyFollowUp,
    childHealth,
    vaccinationFollowUp,
    other,
  ];
}

class FollowUpStatuses {
  static const String noFollowUp = 'No Follow-up';
  static const String pending = 'Pending';
  static const String completed = 'Completed';

  static const List<String> all = [noFollowUp, pending, completed];
}

/// Offline-first CRUD service for beneficiary health observation records.
class HealthRecordService extends ChangeNotifier {
  HealthRecordService({LocalDatabase? database})
      : _database = database ?? LocalDatabase.instance;

  final LocalDatabase _database;

  List<HealthRecordModel> _records = [];
  bool _isLoading = false;
  String? _errorMessage;
  String? _typeFilter;

  List<HealthRecordModel> get records => List.unmodifiable(_records);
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
      _records = await _database.getHealthRecords(recordType: _typeFilter);
    } catch (_) {
      _errorMessage = 'Could not load health records from local storage.';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<List<HealthRecordModel>> getByBeneficiary(String beneficiaryId) {
    return _database.getHealthRecords(beneficiaryId: beneficiaryId);
  }

  Future<HealthRecordModel> addRecord({
    required String beneficiaryId,
    required String recordType,
    required String recordDate,
    required Map<String, dynamic> details,
    String remarks = '',
    String followUpStatus = FollowUpStatuses.noFollowUp,
  }) async {
    final now = DateHelper.nowIso();
    final record = HealthRecordModel(
      id: UuidHelper.generate(),
      beneficiaryId: beneficiaryId,
      recordType: recordType,
      recordDate: recordDate,
      details: details,
      remarks: remarks.trim(),
      followUpStatus: followUpStatus,
      createdAt: now,
      updatedAt: now,
      isSynced: false,
      syncStatus: SyncStatus.pending,
    );

    await _database.saveHealthRecord(record);
    await loadRecords();
    return record;
  }

  Future<HealthRecordModel> updateRecord(
    HealthRecordModel existing, {
    required String recordType,
    required String recordDate,
    required Map<String, dynamic> details,
    String remarks = '',
    String followUpStatus = FollowUpStatuses.noFollowUp,
  }) async {
    final updated = HealthRecordModel(
      id: existing.id,
      beneficiaryId: existing.beneficiaryId,
      recordType: recordType,
      recordDate: recordDate,
      details: details,
      remarks: remarks.trim(),
      followUpStatus: followUpStatus,
      createdAt: existing.createdAt,
      updatedAt: DateHelper.nowIso(),
      isSynced: false,
      syncStatus: SyncStatus.pending,
    );

    await _database.updateHealthRecord(updated);
    await loadRecords();
    return updated;
  }

  Future<void> deleteRecord(String recordId) async {
    await _database.softDeleteHealthRecord(recordId);
    await loadRecords();
  }
}
