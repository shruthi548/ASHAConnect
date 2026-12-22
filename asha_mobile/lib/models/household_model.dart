import 'sync_status.dart';

/// Represents a household assigned to an ASHA worker.
class HouseholdModel {
  final String id;
  final String headName;
  final String contactNumber;
  final String address;
  final String ward;
  final String localBody;
  final int familyMembersCount;
  final String? ashaWorkerId;
  final String createdAt;
  final String updatedAt;
  final bool isSynced;
  final SyncStatus syncStatus;
  final String? deletedAt;

  /// Transient count populated by list queries (not stored as a column).
  final int beneficiaryCount;

  const HouseholdModel({
    required this.id,
    required this.headName,
    required this.contactNumber,
    required this.address,
    required this.ward,
    required this.localBody,
    required this.familyMembersCount,
    this.ashaWorkerId,
    required this.createdAt,
    required this.updatedAt,
    this.isSynced = false,
    this.syncStatus = SyncStatus.pending,
    this.deletedAt,
    this.beneficiaryCount = 0,
  });

  factory HouseholdModel.fromMap(Map<String, dynamic> map) {
    return HouseholdModel(
      id: map['id'] as String,
      headName: map['head_name'] as String? ?? '',
      contactNumber: map['contact_number'] as String? ?? '',
      address: map['address'] as String? ?? '',
      ward: map['ward'] as String? ?? '',
      localBody: map['local_body'] as String? ?? '',
      familyMembersCount: (map['family_members_count'] as num?)?.toInt() ?? 1,
      ashaWorkerId: map['asha_worker_id'] as String?,
      createdAt: map['created_at'] as String? ?? '',
      updatedAt: map['updated_at'] as String? ?? '',
      isSynced: (map['is_synced'] as int? ?? 0) == 1,
      syncStatus: SyncStatus.fromString(map['sync_status'] as String?),
      deletedAt: map['deleted_at'] as String?,
      beneficiaryCount: (map['beneficiary_count'] as num?)?.toInt() ?? 0,
    );
  }

  /// Map used to save inside SQLite `households` table.
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'head_name': headName,
      'contact_number': contactNumber,
      'address': address,
      'ward': ward,
      'local_body': localBody,
      'family_members_count': familyMembersCount,
      'asha_worker_id': ashaWorkerId,
      'created_at': createdAt,
      'updated_at': updatedAt,
      'is_synced': isSynced ? 1 : 0,
      'sync_status': syncStatus.dbValue,
      'deleted_at': deletedAt,
    };
  }

  /// JSON payload sent to FastAPI during synchronization.
  Map<String, dynamic> toApiJson() {
    return {
      'id': id,
      'head_name': headName,
      'contact_number': contactNumber,
      'address': address,
      'ward': ward,
      'local_body': localBody,
      'family_members_count': familyMembersCount,
      'asha_worker_id': ashaWorkerId,
      'created_at': createdAt,
      'updated_at': updatedAt,
      'deleted_at': deletedAt,
    };
  }

  HouseholdModel copyWith({
    String? id,
    String? headName,
    String? contactNumber,
    String? address,
    String? ward,
    String? localBody,
    int? familyMembersCount,
    String? ashaWorkerId,
    String? createdAt,
    String? updatedAt,
    bool? isSynced,
    SyncStatus? syncStatus,
    String? deletedAt,
    int? beneficiaryCount,
  }) {
    return HouseholdModel(
      id: id ?? this.id,
      headName: headName ?? this.headName,
      contactNumber: contactNumber ?? this.contactNumber,
      address: address ?? this.address,
      ward: ward ?? this.ward,
      localBody: localBody ?? this.localBody,
      familyMembersCount: familyMembersCount ?? this.familyMembersCount,
      ashaWorkerId: ashaWorkerId ?? this.ashaWorkerId,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isSynced: isSynced ?? this.isSynced,
      syncStatus: syncStatus ?? this.syncStatus,
      deletedAt: deletedAt ?? this.deletedAt,
      beneficiaryCount: beneficiaryCount ?? this.beneficiaryCount,
    );
  }
}
