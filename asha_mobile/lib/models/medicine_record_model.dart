import 'sync_status.dart';

/// Tracks verified medicine distribution or vaccinations given to a beneficiary.
class MedicineRecordModel {
  final String id;
  final String beneficiaryId;
  final String itemName;
  final String itemType; // 'medicine' or 'vaccine'
  final String quantity;
  final String dateGiven;
  final String? nextFollowUpDate;
  final String remarks;
  final String createdAt;
  final String updatedAt;
  final bool isSynced;
  final SyncStatus syncStatus;
  final String? deletedAt;

  const MedicineRecordModel({
    required this.id,
    required this.beneficiaryId,
    required this.itemName,
    this.itemType = 'medicine',
    required this.quantity,
    required this.dateGiven,
    this.nextFollowUpDate,
    this.remarks = '',
    required this.createdAt,
    required this.updatedAt,
    this.isSynced = false,
    this.syncStatus = SyncStatus.pending,
    this.deletedAt,
  });

  factory MedicineRecordModel.fromMap(Map<String, dynamic> map) {
    return MedicineRecordModel(
      id: map['id'] as String,
      beneficiaryId: map['beneficiary_id'] as String,
      itemName: map['item_name'] as String? ?? '',
      itemType: map['item_type'] as String? ?? 'medicine',
      quantity: map['quantity'] as String? ?? '',
      dateGiven: map['date_given'] as String? ?? '',
      nextFollowUpDate: map['next_follow_up_date'] as String?,
      remarks: map['remarks'] as String? ?? '',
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
      'item_name': itemName,
      'item_type': itemType,
      'quantity': quantity,
      'date_given': dateGiven,
      'next_follow_up_date': nextFollowUpDate,
      'remarks': remarks,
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
      'item_name': itemName,
      'item_type': itemType,
      'quantity': quantity,
      'date_given': dateGiven,
      'next_follow_up_date': nextFollowUpDate,
      'remarks': remarks,
      'created_at': createdAt,
      'updated_at': updatedAt,
      'deleted_at': deletedAt,
    };
  }
}
