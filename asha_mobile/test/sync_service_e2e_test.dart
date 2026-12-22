import 'dart:io';

import 'package:asha_mobile/database/local_database.dart';
import 'package:asha_mobile/models/beneficiary_model.dart';
import 'package:asha_mobile/models/health_record_model.dart';
import 'package:asha_mobile/models/household_model.dart';
import 'package:asha_mobile/models/medicine_record_model.dart';
import 'package:asha_mobile/models/visit_log_model.dart';
import 'package:asha_mobile/services/api_service.dart';
import 'package:asha_mobile/services/auth_service.dart';
import 'package:asha_mobile/services/sync_service.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  final token = Platform.environment['ASHA_SYNC_E2E_TOKEN'];
  final baseUrl = Platform.environment['ASHA_SYNC_E2E_BASE_URL'];
  final marker = Platform.environment['ASHA_SYNC_E2E_MARKER'];

  test(
    'syncs all five SQLite record types through FastAPI to Atlas',
    () async {
      final testDatabase = LocalDatabase.forTesting();
      await testDatabase.initWithFactory(
        factory: databaseFactoryFfi,
        path: inMemoryDatabasePath,
      );
      final storage = _MemorySecureStorage();
      await storage.write(key: 'access_token', value: token);
      final authService = AuthService(
        secureStorage: storage,
        database: testDatabase,
      );
      final syncService = SyncService(
        authService: authService,
        database: testDatabase,
        apiFactory: (accessToken) =>
            ApiService(authToken: accessToken, baseUrl: baseUrl),
        watchConnectivity: false,
      );

      try {
        final now = DateTime.now().toUtc().toIso8601String();
        final householdId = 'sync-e2e-$marker-household';
        final beneficiaryId = 'sync-e2e-$marker-beneficiary';
        final healthRecordId = 'sync-e2e-$marker-health';
        final visitId = 'sync-e2e-$marker-visit';
        final medicineId = 'sync-e2e-$marker-medicine';

        await testDatabase.saveHousehold(
          HouseholdModel(
            id: householdId,
            headName: 'Atlas Sync Verification',
            contactNumber: '',
            address: 'Temporary integration test record',
            ward: 'E2E',
            localBody: 'ASHA Sync Test',
            familyMembersCount: 1,
            ashaWorkerId: marker,
            createdAt: now,
            updatedAt: now,
          ),
        );
        await testDatabase.saveBeneficiary(
          BeneficiaryModel(
            id: beneficiaryId,
            householdId: householdId,
            fullName: 'Temporary Sync Verification',
            mobileNumber: marker,
            gender: 'Other',
            relationshipToHead: 'Test',
            category: 'Other Follow-up',
            createdAt: now,
            updatedAt: now,
          ),
        );
        await testDatabase.saveHealthRecord(
          HealthRecordModel(
            id: healthRecordId,
            beneficiaryId: beneficiaryId,
            recordType: 'Other Observation',
            recordDate: now.substring(0, 10),
            details: {'test_marker': marker},
            remarks: 'Temporary Atlas sync test',
            createdAt: now,
            updatedAt: now,
          ),
        );
        await testDatabase.saveVisitLog(
          VisitLogModel(
            id: visitId,
            householdId: householdId,
            beneficiaryId: beneficiaryId,
            visitDate: now.substring(0, 10),
            observations: 'Temporary Atlas sync test $marker',
            createdAt: now,
            updatedAt: now,
          ),
        );
        await testDatabase.saveMedicineRecord(
          MedicineRecordModel(
            id: medicineId,
            beneficiaryId: beneficiaryId,
            itemName: 'Temporary Sync Verification',
            quantity: '1 test item',
            dateGiven: now.substring(0, 10),
            remarks: 'Temporary Atlas sync test $marker',
            createdAt: now,
            updatedAt: now,
          ),
        );

        expect(await testDatabase.getPendingSyncCount(), 5);
        await syncService.syncPending();

        expect(await testDatabase.getPendingSyncCount(), 0);
        for (final entry in [
          ('households', householdId),
          ('beneficiaries', beneficiaryId),
          ('health_records', healthRecordId),
          ('visit_logs', visitId),
          ('medicine_records', medicineId),
        ]) {
          final localRecord = await testDatabase.getRecordById(
            entry.$1,
            entry.$2,
            includeDeleted: true,
          );
          expect(localRecord?['is_synced'], 1, reason: entry.$1);
          expect(localRecord?['sync_status'], 'synced', reason: entry.$1);
        }
      } finally {
        syncService.dispose();
        await testDatabase.close();
      }
    },
    skip: token == null || baseUrl == null || marker == null
        ? 'Requires the live Atlas end-to-end test harness.'
        : false,
  );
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
