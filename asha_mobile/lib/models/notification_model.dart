import 'sync_status.dart';

/// Represents an official announcement or update cached locally for offline viewing.
class NotificationModel {
  final String id;
  final String title;
  final String body;
  final String category; // scheme, announcement, training, form, instruction
  final String source;
  final String publishedAt;
  final bool isRead;
  final String createdAt;
  final String updatedAt;
  final bool isSynced;
  final SyncStatus syncStatus;

  const NotificationModel({
    required this.id,
    required this.title,
    required this.body,
    required this.category,
    required this.source,
    required this.publishedAt,
    this.isRead = false,
    required this.createdAt,
    required this.updatedAt,
    this.isSynced = true,
    this.syncStatus = SyncStatus.synced,
  });

  factory NotificationModel.fromMap(Map<String, dynamic> map) {
    return NotificationModel(
      id: map['id'] as String,
      title: map['title'] as String? ?? '',
      body: map['body'] as String? ?? '',
      category: map['category'] as String? ?? 'announcement',
      source: map['source'] as String? ?? 'Health Department',
      publishedAt: map['published_at'] as String? ?? '',
      isRead: (map['is_read'] as int? ?? 0) == 1,
      createdAt: map['created_at'] as String? ?? '',
      updatedAt: map['updated_at'] as String? ?? '',
      isSynced: (map['is_synced'] as int? ?? 1) == 1,
      syncStatus: SyncStatus.fromString(map['sync_status'] as String?),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'body': body,
      'category': category,
      'source': source,
      'published_at': publishedAt,
      'is_read': isRead ? 1 : 0,
      'created_at': createdAt,
      'updated_at': updatedAt,
      'is_synced': isSynced ? 1 : 0,
      'sync_status': syncStatus.dbValue,
    };
  }
}
