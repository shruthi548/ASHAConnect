import 'package:asha_mobile/core/constants.dart';
import 'package:asha_mobile/database/local_database.dart';
import 'package:asha_mobile/models/user_model.dart';
import 'package:asha_mobile/screens/login_screen.dart';
import 'package:asha_mobile/services/api_service.dart';
import 'package:asha_mobile/services/auth_service.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  late LocalDatabase database;
  late _MemorySecureStorage secureStorage;
  late _UnreachableApiService api;

  setUp(() async {
    database = LocalDatabase.forTesting();
    await database.initWithFactory(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    secureStorage = _MemorySecureStorage();
    api = _UnreachableApiService();
  });

  tearDown(() async {
    await database.close();
  });

  test('demo mobile and ASHA IDs log in locally without calling FastAPI',
      () async {
    final authService = AuthService(
      api: api,
      secureStorage: secureStorage,
      database: database,
    );

    for (final identifier in ['9876543210', 'ASHA-001']) {
      final user = await authService.login(
        identifier: identifier,
        password: 'ASHA@123',
      );
      expect(user.fullName, 'Demo ASHA Worker');
      expect(user.ashaId, 'ASHA-001');
    }

    expect(api.postCalls, 0);
    expect(
      await secureStorage.read(key: AppConstants.accessTokenKey),
      'DEMO_OFFLINE_SESSION',
    );
    expect(await authService.restoreOfflineSession(), isA<UserModel>());
    expect(
      await database.getRecordById(AppConstants.tableUsers, 'demo-asha-worker'),
      isNotNull,
    );
  });

  test('incorrect demo password does not use the offline demo account',
      () async {
    final authService = AuthService(
      api: api,
      secureStorage: secureStorage,
      database: database,
    );

    await expectLater(
      authService.login(identifier: '9876543210', password: 'wrong-password'),
      throwsA(isA<AuthException>()),
    );
    expect(api.postCalls, 1);
    expect(
      await database.getRecordById(AppConstants.tableUsers, 'demo-asha-worker'),
      isNull,
    );
  });

  testWidgets('login screen clearly labels demo access',
      (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));

    expect(find.text('DEMO LOGIN'), findsOneWidget);
    expect(find.textContaining('Not for production authentication.'), findsOneWidget);
  });
}

class _UnreachableApiService extends ApiService {
  int postCalls = 0;

  @override
  Future<dynamic> post(String endpoint, Map<String, dynamic> data) async {
    postCalls++;
    throw const ApiException('FastAPI is unavailable.');
  }
}

class _MemorySecureStorage extends FlutterSecureStorage {
  final Map<String, String> values = {};

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
    }
  }

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => values[key];

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    values.remove(key);
  }
}
