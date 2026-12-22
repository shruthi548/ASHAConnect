import 'sync_status.dart';

/// Represents a field visit made by an ASHA worker to a household or beneficiary.
class VisitLogModel {
  final String id;
  final String householdId;
  final String? beneficiaryId;
  final String visitDate;
  final String observations;
  final bool followUpRequired;
  final String? followUpDate;
  final bool followUpCompleted;
  final String createdAt;
  final String updatedAt;
  final bool isSynced;
  final SyncStatus syncStatus;
  final String? deletedAt;

  const VisitLogModel({
    required this.id,
    required this.householdId,
    this.beneficiaryId,
    required this.visitDate,
    this.observations = '',
    this.followUpRequired = false,
    this.followUpDate,
    this.followUpCompleted = false,
    required this.createdAt,
    required this.updatedAt,
    this.isSynced = false,
    this.syncStatus = SyncStatus.pending,
    this.deletedAt,
  });

  factory VisitLogModel.fromMap(Map<String, dynamic> map) {
    return VisitLogModel(
      id: map['id'] as String,
      householdId: map['household_id'] as String,
      beneficiaryId: map['beneficiary_id'] as String?,
      visitDate: map['visit_date'] as String? ?? '',
      observations: map['observations'] as String? ?? '',
      followUpRequired: (map['follow_up_required'] as int? ?? 0) == 1,
      followUpDate: map['follow_up_date'] as String?,
      followUpCompleted: (map['follow_up_completed'] as int? ?? 0) == 1,
      createdAt: map['created_at'] as String? ?? '',
      updatedAt: map['updated_at'] as String? ?? '',
      isSynced: (map['is_synced'] as int? ?? 0) == 1,
      syncStatus: SyncStatus.fromString(map['sync_status'] as String?),
      deletedAt: map['deleted_at'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'household_id': householdId,
      'beneficiary_id': beneficiaryId,
      'visit_date': visitDate,
      'observations': observations,
      'follow_up_required': followUpRequired ? 1 : 0,
      'follow_up_date': followUpDate,
      'follow_up_completed': followUpCompleted ? 1 : 0,
      'created_at': createdAt,
      'updated_at': updatedAt,
      'is_synced': isSynced ? 1 : 0,
      'sync_status': syncStatus.dbValue,
      'deleted_at': deletedAt,
    };
  }

  Map<String, dynamic> toApiJson() {
    return {
      'id': id,
      'household_id': householdId,
      'beneficiary_id': beneficiaryId,
      'visit_date': visitDate,
      'observations': observations,
      'follow_up_required': followUpRequired,
      'follow_up_date': followUpDate,
      'follow_up_completed': followUpCompleted,
      'created_at': createdAt,
      'updated_at': updatedAt,
      'deleted_at': deletedAt,
    };
  }
}
