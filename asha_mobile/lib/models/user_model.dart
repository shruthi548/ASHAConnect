import '../utils/date_helper.dart';
import 'sync_status.dart';

class UserModel {
  final String id;
  final String fullName;
  final String phoneNumber;
  final String role;
  final String ashaId;
  final String ward;
  final String localBody;
  final String createdAt;
  final String updatedAt;
  final bool isSynced;
  final SyncStatus syncStatus;
  final String? deletedAt;

  UserModel({
    required this.id,
    required this.fullName,
    required this.phoneNumber,
    required this.role,
    this.ashaId = '',
    this.ward = '',
    this.localBody = '',
    String? createdAt,
    String? updatedAt,
    this.isSynced = true,
    this.syncStatus = SyncStatus.synced,
    this.deletedAt,
  })  : createdAt = createdAt ?? DateHelper.nowIso(),
        updatedAt = updatedAt ?? DateHelper.nowIso();

  /// Accepts both `id` (FastAPI/Mongo transformed) and `_id` (raw Mongo style).
  factory UserModel.fromJson(Map<String, dynamic> json) {
    final rawId = json['id'] ?? json['_id'] ?? '';
    final now = DateHelper.nowIso();
    return UserModel(
      id: rawId.toString(),
      fullName: (json['full_name'] ?? '').toString(),
      phoneNumber: (json['phone_number'] ?? '').toString(),
      role: (json['role'] ?? 'asha_worker').toString(),
      ashaId: (json['asha_id'] ?? rawId ?? '').toString(),
      ward: (json['ward'] ?? '').toString(),
      localBody: (json['local_body'] ?? '').toString(),
      createdAt: (json['created_at'] ?? now).toString(),
      updatedAt: (json['updated_at'] ?? now).toString(),
      isSynced: json['is_synced'] == null
          ? true
          : (json['is_synced'] == true || json['is_synced'] == 1),
      syncStatus: SyncStatus.fromString(json['sync_status']?.toString() ?? 'synced'),
      deletedAt: json['deleted_at']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'full_name': fullName,
      'phone_number': phoneNumber,
      'role': role,
      'asha_id': ashaId,
      'ward': ward,
      'local_body': localBody,
      'created_at': createdAt,
      'updated_at': updatedAt,
      'is_synced': isSynced,
      'sync_status': syncStatus.dbValue,
      'deleted_at': deletedAt,
    };
  }

  factory UserModel.fromMap(Map<String, dynamic> map) {
    return UserModel(
      id: map['id'] as String,
      fullName: map['full_name'] as String? ?? '',
      phoneNumber: map['phone_number'] as String? ?? '',
      role: map['role'] as String? ?? 'asha_worker',
      ashaId: map['asha_id'] as String? ?? '',
      ward: map['ward'] as String? ?? '',
      localBody: map['local_body'] as String? ?? '',
      createdAt: map['created_at'] as String? ?? DateHelper.nowIso(),
      updatedAt: map['updated_at'] as String? ?? DateHelper.nowIso(),
      isSynced: (map['is_synced'] as int? ?? 1) == 1,
      syncStatus: SyncStatus.fromString(map['sync_status'] as String?),
      deletedAt: map['deleted_at'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'full_name': fullName,
      'phone_number': phoneNumber,
      'role': role,
      'asha_id': ashaId,
      'ward': ward,
      'local_body': localBody,
      'created_at': createdAt,
      'updated_at': updatedAt,
      'is_synced': isSynced ? 1 : 0,
      'sync_status': syncStatus.dbValue,
      'deleted_at': deletedAt,
    };
  }

  UserModel copyWith({
    String? id,
    String? fullName,
    String? phoneNumber,
    String? role,
    String? ashaId,
    String? ward,
    String? localBody,
    String? createdAt,
    String? updatedAt,
    bool? isSynced,
    SyncStatus? syncStatus,
    String? deletedAt,
  }) {
    return UserModel(
      id: id ?? this.id,
      fullName: fullName ?? this.fullName,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      role: role ?? this.role,
      ashaId: ashaId ?? this.ashaId,
      ward: ward ?? this.ward,
      localBody: localBody ?? this.localBody,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isSynced: isSynced ?? this.isSynced,
      syncStatus: syncStatus ?? this.syncStatus,
      deletedAt: deletedAt ?? this.deletedAt,
    );
  }
}
