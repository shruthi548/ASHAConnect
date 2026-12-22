import 'dart:convert';

import 'sync_status.dart';

/// Records observational health measurements (no diagnosis or prescriptions).
class HealthRecordModel {
  final String id;
  final String beneficiaryId;
  final String recordType;
  final String recordDate;
  final Map<String, dynamic> details;
  final String remarks;
  final String followUpStatus;
  final String createdAt;
  final String updatedAt;
  final bool isSynced;
  final SyncStatus syncStatus;
  final String? deletedAt;

  const HealthRecordModel({
    required this.id,
    required this.beneficiaryId,
    required this.recordType,
    required this.recordDate,
    required this.details,
    this.remarks = '',
    this.followUpStatus = 'No Follow-up',
    required this.createdAt,
    required this.updatedAt,
    this.isSynced = false,
    this.syncStatus = SyncStatus.pending,
    this.deletedAt,
  });

  factory HealthRecordModel.fromMap(Map<String, dynamic> map) {
    Map<String, dynamic> parsedDetails = {};
    final rawDetails = map['details_json'];
    if (rawDetails is String && rawDetails.isNotEmpty) {
      final decoded = jsonDecode(rawDetails);
      if (decoded is Map<String, dynamic>) {
        parsedDetails = decoded;
      }
    }

    return HealthRecordModel(
      id: map['id'] as String,
      beneficiaryId: map['beneficiary_id'] as String,
      recordType: map['record_type'] as String? ?? 'General Checkup',
      recordDate: map['record_date'] as String? ?? '',
      details: parsedDetails,
      remarks: map['remarks'] as String? ?? '',
      followUpStatus: map['follow_up_status'] as String? ?? 'No Follow-up',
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
      'beneficiary_id': beneficiaryId,
      'record_type': recordType,
      'record_date': recordDate,
      'details_json': jsonEncode(details),
      'remarks': remarks,
      'follow_up_status': followUpStatus,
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
      'beneficiary_id': beneficiaryId,
      'record_type': recordType,
      'record_date': recordDate,
      'details': details,
      'remarks': remarks,
      'follow_up_status': followUpStatus,
      'created_at': createdAt,
      'updated_at': updatedAt,
      'deleted_at': deletedAt,
    };
  }
}
