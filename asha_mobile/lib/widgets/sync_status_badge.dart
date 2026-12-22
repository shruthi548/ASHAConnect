import 'package:material_ui/material_ui.dart';

import '../core/app_theme.dart';
import '../models/sync_status.dart';

/// Compact status pill indicating whether a record is synced, pending, or failed.
class SyncStatusBadge extends StatelessWidget {
  const SyncStatusBadge({super.key, required this.status});

  final SyncStatus status;

  @override
  Widget build(BuildContext context) {
    final (Color fg, Color bg, IconData icon) = switch (status) {
      SyncStatus.synced => (
          AppTheme.syncedGreen,
          AppTheme.syncedBg,
          Icons.cloud_done_outlined,
        ),
      SyncStatus.pending => (
          AppTheme.pendingAmber,
          AppTheme.pendingBg,
          Icons.cloud_upload_outlined,
        ),
      SyncStatus.syncing => (
          AppTheme.primaryTeal,
          AppTheme.lightTeal,
          Icons.sync,
        ),
      SyncStatus.failed => (
          AppTheme.failedRed,
          AppTheme.failedBg,
          Icons.cloud_off_outlined,
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: fg),
          const SizedBox(width: 5),
          Text(
            status.label,
            style: TextStyle(
              color: fg,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
