import 'package:intl/intl.dart';

/// Helper methods for consistent UTC timestamps and readable UI dates.
class DateHelper {
  /// Returns current UTC timestamp in ISO-8601 format for SQLite and API sync.
  static String nowIso() => DateTime.now().toUtc().toIso8601String();

  /// Returns today's date as `yyyy-MM-dd`.
  static String todayDateKey() => DateFormat('yyyy-MM-dd').format(DateTime.now());

  /// Formats an ISO-8601 timestamp into a readable local date (e.g. `21 Dec 2026`).
  static String formatDate(String? isoString) {
    if (isoString == null || isoString.isEmpty) return '-';
    final parsed = DateTime.tryParse(isoString);
    if (parsed == null) return isoString;
    return DateFormat('dd MMM yyyy').format(parsed.toLocal());
  }

  /// Formats an ISO-8601 timestamp into date and time (e.g. `21 Dec 2026, 01:30 PM`).
  static String formatDateTime(String? isoString) {
    if (isoString == null || isoString.isEmpty) return '-';
    final parsed = DateTime.tryParse(isoString);
    if (parsed == null) return isoString;
    return DateFormat('dd MMM yyyy, hh:mm a').format(parsed.toLocal());
  }

  /// Shortens a UUID for clean display in cards (e.g. `a1b2c3d4`).
  static String shortId(String id) {
    if (id.length <= 8) return id.toUpperCase();
    return id.substring(0, 8).toUpperCase();
  }
}
