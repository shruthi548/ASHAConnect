import 'package:flutter/foundation.dart';

import '../database/local_database.dart';
import '../models/sync_status.dart';
import '../models/visit_log_model.dart';
import '../utils/date_helper.dart';
import '../utils/uuid_helper.dart';

enum VisitFilter { all, today, pendingFollowUp }

/// Offline-first CRUD service for ASHA home visits and follow-up tracking.
class VisitService extends ChangeNotifier {
  VisitService({LocalDatabase? database})
      : _database = database ?? LocalDatabase.instance;

  final LocalDatabase _database;

  List<VisitLogModel> _visits = [];
  bool _isLoading = false;
  String? _errorMessage;
  VisitFilter _filter = VisitFilter.all;

  List<VisitLogModel> get visits => List.unmodifiable(_visits);
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  VisitFilter get filter => _filter;

  Future<void> loadVisits({VisitFilter? filter}) async {
    if (filter != null) {
      _filter = filter;
    }

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _visits = await _database.getVisitLogs(
        todayOnly: _filter == VisitFilter.today,
        pendingFollowUpsOnly: _filter == VisitFilter.pendingFollowUp,
      );
    } catch (_) {
      _errorMessage = 'Could not load visits from local storage.';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<List<VisitLogModel>> getByBeneficiary(String beneficiaryId) {
    return _database.getVisitLogs(beneficiaryId: beneficiaryId);
  }

  Future<List<VisitLogModel>> getByHousehold(String householdId) {
    return _database.getVisitLogs(householdId: householdId);
  }

  Future<VisitLogModel> addVisit({
    required String householdId,
    String? beneficiaryId,
    required String visitDate,
    String observations = '',
    bool followUpRequired = false,
    String? followUpDate,
  }) async {
    final now = DateHelper.nowIso();
    final visit = VisitLogModel(
      id: UuidHelper.generate(),
      householdId: householdId,
      beneficiaryId: beneficiaryId,
      visitDate: visitDate,
      observations: observations.trim(),
      followUpRequired: followUpRequired,
      followUpDate: followUpRequired ? followUpDate : null,
      followUpCompleted: false,
      createdAt: now,
      updatedAt: now,
      isSynced: false,
      syncStatus: SyncStatus.pending,
    );

    await _database.saveVisitLog(visit);
    await loadVisits();
    return visit;
  }

  Future<VisitLogModel> updateVisit(
    VisitLogModel existing, {
    required String householdId,
    String? beneficiaryId,
    required String visitDate,
    String observations = '',
    bool followUpRequired = false,
    String? followUpDate,
    bool followUpCompleted = false,
  }) async {
    final updated = VisitLogModel(
      id: existing.id,
      householdId: householdId,
      beneficiaryId: beneficiaryId,
      visitDate: visitDate,
      observations: observations.trim(),
      followUpRequired: followUpRequired,
      followUpDate: followUpRequired ? followUpDate : null,
      followUpCompleted: followUpRequired ? followUpCompleted : false,
      createdAt: existing.createdAt,
      updatedAt: DateHelper.nowIso(),
      isSynced: false,
      syncStatus: SyncStatus.pending,
    );

    await _database.updateVisitLog(updated);
    await loadVisits();
    return updated;
  }

  Future<void> toggleFollowUpCompleted(VisitLogModel visit) async {
    await _database.toggleVisitFollowUpCompleted(
      visit.id,
      !visit.followUpCompleted,
    );
    await loadVisits();
  }

  Future<void> deleteVisit(String visitId) async {
    await _database.softDeleteVisitLog(visitId);
    await loadVisits();
  }
}
