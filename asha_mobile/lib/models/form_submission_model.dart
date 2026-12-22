import 'dart:convert';

import 'sync_status.dart';

/// Represents a draft or submitted response to a dynamic form.
class FormSubmissionModel {
  final String id;
  final String formId;
  final String? householdId;
  final String? beneficiaryId;
  final Map<String, dynamic> answers;
  final String status; // 'draft' or 'submitted'
  final String createdAt;
  final String updatedAt;
  final bool isSynced;
  final SyncStatus syncStatus;
  final String? deletedAt;

  const FormSubmissionModel({
    required this.id,
    required this.formId,
    this.householdId,
    this.beneficiaryId,
    required this.answers,
    this.status = 'draft',
    required this.createdAt,
    required this.updatedAt,
    this.isSynced = false,
    this.syncStatus = SyncStatus.pending,
    this.deletedAt,
  });

  factory FormSubmissionModel.fromMap(Map<String, dynamic> map) {
    Map<String, dynamic> parsedAnswers = {};
    final raw = map['answers_json'];
    if (raw is String && raw.isNotEmpty) {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        parsedAnswers = decoded;
      }
    }

    return FormSubmissionModel(
      id: map['id'] as String,
      formId: map['form_id'] as String,
      householdId: map['household_id'] as String?,
      beneficiaryId: map['beneficiary_id'] as String?,
      answers: parsedAnswers,
      status: map['status'] as String? ?? 'draft',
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
      'form_id': formId,
      'household_id': householdId,
      'beneficiary_id': beneficiaryId,
      'answers_json': jsonEncode(answers),
      'status': status,
      'created_at': createdAt,
      'updated_at': updatedAt,
      'is_synced': isSynced ? 1 : 0,
      'sync_status': syncStatus.dbValue,
      'deleted_at': deletedAt,
    };
  }
}
