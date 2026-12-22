import 'sync_status.dart';

/// Supported beneficiary categories for ASHA tracking.
class BeneficiaryCategories {
  static const String pregnantWoman = 'Pregnant Woman';
  static const String child = 'Child';
  static const String elderly = 'Elderly';
  static const String other = 'Other Follow-up';

  static const List<String> all = [
    pregnantWoman,
    child,
    elderly,
    other,
  ];
}

/// Represents an individual beneficiary linked to a household.
class BeneficiaryModel {
  final String id;
  final String householdId;
  final String fullName;
  final String? dateOfBirth;
  final int? age;
  final String gender;
  final String? mobileNumber;
  final String relationshipToHead;
  final String category;
  final String createdAt;
  final String updatedAt;
  final bool isSynced;
  final SyncStatus syncStatus;
  final String? deletedAt;

  const BeneficiaryModel({
    required this.id,
    required this.householdId,
    required this.fullName,
    this.dateOfBirth,
    this.age,
    required this.gender,
    this.mobileNumber,
    required this.relationshipToHead,
    required this.category,
    required this.createdAt,
    required this.updatedAt,
    this.isSynced = false,
    this.syncStatus = SyncStatus.pending,
    this.deletedAt,
  });

  factory BeneficiaryModel.fromMap(Map<String, dynamic> map) {
    return BeneficiaryModel(
      id: map['id'] as String,
      householdId: map['household_id'] as String,
      fullName: map['full_name'] as String? ?? '',
      dateOfBirth: map['date_of_birth'] as String?,
      age: (map['age'] as num?)?.toInt(),
      gender: map['gender'] as String? ?? '',
      mobileNumber: map['mobile_number'] as String?,
      relationshipToHead: map['relationship_to_head'] as String? ?? '',
      category: map['category'] as String? ?? BeneficiaryCategories.other,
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
      'full_name': fullName,
      'date_of_birth': dateOfBirth,
      'age': age,
      'gender': gender,
      'mobile_number': mobileNumber,
      'relationship_to_head': relationshipToHead,
      'category': category,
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
      'full_name': fullName,
      'date_of_birth': dateOfBirth,
      'age': age,
      'gender': gender,
      'mobile_number': mobileNumber,
      'relationship_to_head': relationshipToHead,
      'category': category,
      'created_at': createdAt,
      'updated_at': updatedAt,
      'deleted_at': deletedAt,
    };
  }

  BeneficiaryModel copyWith({
    String? id,
    String? householdId,
    String? fullName,
    String? dateOfBirth,
    int? age,
    String? gender,
    String? mobileNumber,
    String? relationshipToHead,
    String? category,
    String? createdAt,
    String? updatedAt,
    bool? isSynced,
    SyncStatus? syncStatus,
    String? deletedAt,
  }) {
    return BeneficiaryModel(
      id: id ?? this.id,
      householdId: householdId ?? this.householdId,
      fullName: fullName ?? this.fullName,
      dateOfBirth: dateOfBirth ?? this.dateOfBirth,
      age: age ?? this.age,
      gender: gender ?? this.gender,
      mobileNumber: mobileNumber ?? this.mobileNumber,
      relationshipToHead: relationshipToHead ?? this.relationshipToHead,
      category: category ?? this.category,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isSynced: isSynced ?? this.isSynced,
      syncStatus: syncStatus ?? this.syncStatus,
      deletedAt: deletedAt ?? this.deletedAt,
    );
  }
}
