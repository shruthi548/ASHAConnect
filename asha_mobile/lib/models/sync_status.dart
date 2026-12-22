/// Synchronization state stored on every local offline-first record.
enum SyncStatus {
  pending,
  syncing,
  synced,
  failed;

  String get dbValue => name;

  String get label {
    switch (this) {
      case SyncStatus.pending:
        return 'Pending';
      case SyncStatus.syncing:
        return 'Syncing';
      case SyncStatus.synced:
        return 'Synced';
      case SyncStatus.failed:
        return 'Failed';
    }
  }

  static SyncStatus fromString(String? value) {
    switch (value) {
      case 'synced':
        return SyncStatus.synced;
      case 'syncing':
        return SyncStatus.syncing;
      case 'failed':
        return SyncStatus.failed;
      case 'pending':
      default:
        return SyncStatus.pending;
    }
  }
}
