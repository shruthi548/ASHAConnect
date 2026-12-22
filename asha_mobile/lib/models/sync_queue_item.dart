import 'sync_status.dart';

/// Represents a pending offline change waiting to be synced with FastAPI.
class SyncQueueItem {
  final String id;
  final String entityType; // table name e.g. 'households'
  final String entityId; // UUID of the local record
  final String operation; // 'create', 'update', 'delete'
  final String payloadJson; // JSON snapshot sent to backend
  final SyncStatus status;
  final int retryCount;
  final String? lastError;
  final String createdAt;
  final String updatedAt;

  const SyncQueueItem({
    required this.id,
    required this.entityType,
    required this.entityId,
    required this.operation,
    required this.payloadJson,
    this.status = SyncStatus.pending,
    this.retryCount = 0,
    this.lastError,
    required this.createdAt,
    required this.updatedAt,
  });

  factory SyncQueueItem.fromMap(Map<String, dynamic> map) {
    return SyncQueueItem(
      id: map['id'] as String,
      entityType: map['entity_type'] as String? ?? '',
      entityId: map['entity_id'] as String? ?? '',
      operation: map['operation'] as String? ?? 'create',
      payloadJson: map['payload_json'] as String? ?? '{}',
      status: SyncStatus.fromString(map['status'] as String?),
      retryCount: (map['retry_count'] as num?)?.toInt() ?? 0,
      lastError: map['last_error'] as String?,
      createdAt: map['created_at'] as String? ?? '',
      updatedAt: map['updated_at'] as String? ?? '',
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'entity_type': entityType,
      'entity_id': entityId,
      'operation': operation,
      'payload_json': payloadJson,
      'status': status.dbValue,
      'retry_count': retryCount,
      'last_error': lastError,
      'created_at': createdAt,
      'updated_at': updatedAt,
    };
  }
}
