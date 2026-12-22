class AppConstants {
  // Application name
  static const String appName = 'ASHA Connect';
  static const String appVersion = '1.0.0';

  // Backend API address (10.0.2.2 maps to localhost on the Android emulator).
  // For a physical device on Wi-Fi, update this to your computer's LAN IP.
  static const String baseUrl = String.fromEnvironment(
    'ASHA_API_BASE_URL',
    defaultValue: 'http://10.0.2.2:8000',
  );

  // API endpoints
  static const String loginEndpoint = '/auth/login';
  static const String healthEndpoint = '/health';
  static const Duration requestTimeout = Duration(seconds: 15);

  // Secure storage keys
  static const String accessTokenKey = 'access_token';
  static const String sessionUserKey = 'session_user_json';
  static const String lastSyncTimeKey = 'last_sync_time';

  // Local SQLite database config
  static const String databaseName = 'asha_database.db';
  static const int databaseVersion = 1;

  // SQLite table names
  static const String tableUsers = 'users';
  static const String tableHouseholds = 'households';
  static const String tableBeneficiaries = 'beneficiaries';
  static const String tableHealthRecords = 'health_records';
  static const String tableVisitLogs = 'visit_logs';
  static const String tableMedicineRecords = 'medicine_records';
  static const String tableForms = 'forms';
  static const String tableFormSubmissions = 'form_submissions';
  static const String tableNotifications = 'notifications';
  static const String tableSyncQueue = 'sync_queue';

  // Sync queue operations
  static const String opCreate = 'create';
  static const String opUpdate = 'update';
  static const String opDelete = 'delete';
}
