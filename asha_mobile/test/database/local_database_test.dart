import 'package:asha_mobile/core/constants.dart';
import 'package:asha_mobile/database/local_database.dart';
import 'package:asha_mobile/models/beneficiary_model.dart';
import 'package:asha_mobile/models/household_model.dart';
import 'package:asha_mobile/models/sync_status.dart';
import 'package:asha_mobile/utils/date_helper.dart';
import 'package:asha_mobile/utils/uuid_helper.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  late LocalDatabase localDb;

  setUp(() async {
    localDb = LocalDatabase.forTesting();
    await localDb.initWithFactory(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
  });

  tearDown(() async {
    await localDb.close();
  });

  HouseholdModel makeHousehold({
    String? id,
    String headName = 'Lakshmi Nair',
    String contactNumber = '9876543210',
    String address = 'House 12, Green Lane',
    String ward = '4',
    String localBody = 'Kovalam Grama Panchayat',
    int members = 4,
  }) {
    final now = DateHelper.nowIso();
    return HouseholdModel(
      id: id ?? UuidHelper.generate(),
      headName: headName,
      contactNumber: contactNumber,
      address: address,
      ward: ward,
      localBody: localBody,
      familyMembersCount: members,
      createdAt: now,
      updatedAt: now,
    );
  }

  test(
    'creates all 10 required SQLite tables and enables foreign keys',
    () async {
      final db = await localDb.database;
      final tables = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      );
      final names = tables.map((row) => row['name'] as String).toSet();

      expect(
        names,
        containsAll([
          AppConstants.tableUsers,
          AppConstants.tableHouseholds,
          AppConstants.tableBeneficiaries,
          AppConstants.tableHealthRecords,
          AppConstants.tableVisitLogs,
          AppConstants.tableMedicineRecords,
          AppConstants.tableForms,
          AppConstants.tableFormSubmissions,
          AppConstants.tableNotifications,
          AppConstants.tableSyncQueue,
        ]),
      );

      final fkResult = await db.rawQuery('PRAGMA foreign_keys');
      expect(fkResult.first.values.first, 1);
    },
  );

  test(
    'saving a household stores record locally and queues create sync item',
    () async {
      final household = makeHousehold();
      await localDb.saveHousehold(household);

      final list = await localDb.getHouseholds();
      expect(list.length, 1);
      expect(list.first.id, household.id);
      expect(list.first.headName, 'Lakshmi Nair');
      expect(list.first.syncStatus, SyncStatus.pending);
      expect(list.first.isSynced, isFalse);

      final queue = await localDb.getPendingSyncItems();
      expect(queue.length, 1);
      expect(queue.first.entityType, AppConstants.tableHouseholds);
      expect(queue.first.entityId, household.id);
      expect(queue.first.operation, AppConstants.opCreate);
    },
  );

  test(
    'updating an unsynced household keeps a single deduplicated create item',
    () async {
      final household = makeHousehold();
      await localDb.saveHousehold(household);

      final edited = household.copyWith(
        headName: 'Lakshmi R Nair',
        familyMembersCount: 5,
        updatedAt: DateHelper.nowIso(),
      );
      await localDb.updateHousehold(edited);

      final loaded = await localDb.getHouseholdById(household.id);
      expect(loaded?.headName, 'Lakshmi R Nair');
      expect(loaded?.familyMembersCount, 5);

      final queue = await localDb.getPendingSyncItems();
      expect(queue.length, 1);
      expect(queue.first.operation, AppConstants.opCreate);
      expect(queue.first.payloadJson, contains('Lakshmi R Nair'));
    },
  );

  test('search and sync status filtering return matching households', () async {
    final h1 = makeHousehold(headName: 'Meera Devi', ward: '2');
    final h2 = makeHousehold(headName: 'Ramesh Kumar', ward: '5');
    await localDb.saveHousehold(h1);
    await localDb.saveHousehold(h2);

    // Mark h1 as synced
    final queue = await localDb.getPendingSyncItems();
    final h1Queue = queue.firstWhere((item) => item.entityId == h1.id);
    await localDb.markSyncItemCompleted(
      h1Queue.id,
      AppConstants.tableHouseholds,
      h1.id,
    );

    final searchByName = await localDb.getHouseholds(query: 'Ramesh');
    expect(searchByName.length, 1);
    expect(searchByName.first.id, h2.id);

    final syncedOnly = await localDb.getHouseholds(
      syncStatusFilter: SyncStatus.synced,
    );
    expect(syncedOnly.length, 1);
    expect(syncedOnly.first.id, h1.id);

    final pendingOnly = await localDb.getHouseholds(
      syncStatusFilter: SyncStatus.pending,
    );
    expect(pendingOnly.length, 1);
    expect(pendingOnly.first.id, h2.id);
  });

  test(
    'soft delete hides household from active list and queues delete sync',
    () async {
      final household = makeHousehold();
      await localDb.saveHousehold(household);

      await localDb.softDeleteHousehold(household.id);

      final active = await localDb.getHouseholds();
      expect(active, isEmpty);

      // Record still exists in SQLite with deleted_at set
      final raw = await localDb.getRecordById(
        AppConstants.tableHouseholds,
        household.id,
        includeDeleted: true,
      );
      expect(raw, isNotNull);
      expect(raw!['deleted_at'], isNotNull);

      final queue = await localDb.getPendingSyncItems();
      expect(queue.length, 1);
      expect(queue.first.operation, AppConstants.opDelete);
    },
  );

  test('foreign key blocks beneficiary with missing household_id', () async {
    final now = DateHelper.nowIso();
    final orphan = BeneficiaryModel(
      id: UuidHelper.generate(),
      householdId: 'non-existent-household-id',
      fullName: 'Orphan Record',
      gender: 'Female',
      relationshipToHead: 'Self',
      category: BeneficiaryCategories.pregnantWoman,
      createdAt: now,
      updatedAt: now,
    );

    expect(
      () =>
          localDb.insertRecord(AppConstants.tableBeneficiaries, orphan.toMap()),
      throwsA(isA<DatabaseException>()),
    );
  });

  test(
    'failed sync preserves local record and increments retry count',
    () async {
      final household = makeHousehold();
      await localDb.saveHousehold(household);

      final queue = await localDb.getPendingSyncItems();
      await localDb.markSyncItemFailed(
        queue.first.id,
        AppConstants.tableHouseholds,
        household.id,
        'Connection refused',
      );

      final loaded = await localDb.getHouseholdById(household.id);
      expect(loaded, isNotNull);
      expect(loaded!.syncStatus, SyncStatus.failed);
      expect(loaded.isSynced, isFalse);

      final retryQueue = await localDb.getPendingSyncItems();
      expect(retryQueue.length, 1);
      expect(retryQueue.first.retryCount, 1);
      expect(retryQueue.first.lastError, 'Connection refused');
    },
  );

  test('confirmed unchanged queue snapshot marks its record synced', () async {
    final household = makeHousehold();
    await localDb.saveHousehold(household);
    final sentItem = (await localDb.getPendingSyncItems()).single;

    expect(await localDb.markSyncItemCompletedIfUnchanged(sentItem), isTrue);
    expect(await localDb.getPendingSyncItems(), isEmpty);
    final stored = await localDb.getRecordById(
      AppConstants.tableHouseholds,
      household.id,
    );
    expect(stored?['is_synced'], 1);
    expect(stored?['sync_status'], SyncStatus.synced.dbValue);
  });

  test(
    'an edit during upload remains pending after the older response',
    () async {
      final household = makeHousehold();
      await localDb.saveHousehold(household);
      final sentItem = (await localDb.getPendingSyncItems()).single;

      await localDb.updateHousehold(
        household.copyWith(
          headName: 'Newer Offline Edit',
          updatedAt: DateHelper.nowIso(),
        ),
      );

      expect(await localDb.markSyncItemCompletedIfUnchanged(sentItem), isFalse);
      expect(
        await localDb.markSyncItemFailedIfUnchanged(
          sentItem,
          'old request failed',
        ),
        isFalse,
      );
      final queue = await localDb.getPendingSyncItems();
      expect(queue, hasLength(1));
      expect(queue.single.payloadJson, contains('Newer Offline Edit'));
      expect(queue.single.retryCount, 0);
      final stored = await localDb.getRecordById(
        AppConstants.tableHouseholds,
        household.id,
      );
      expect(stored?['head_name'], 'Newer Offline Edit');
      expect(stored?['sync_status'], SyncStatus.pending.dbValue);
    },
  );

  test(
    'beneficiary count and summary counts reflect actual SQLite rows',
    () async {
      final household = makeHousehold();
      await localDb.saveHousehold(household);

      final now = DateHelper.nowIso();
      final b1 = BeneficiaryModel(
        id: UuidHelper.generate(),
        householdId: household.id,
        fullName: 'Ananya',
        age: 26,
        gender: 'Female',
        relationshipToHead: 'Daughter-in-law',
        category: BeneficiaryCategories.pregnantWoman,
        createdAt: now,
        updatedAt: now,
      );
      await localDb.insertRecord(AppConstants.tableBeneficiaries, b1.toMap());

      final list = await localDb.getHouseholds();
      expect(list.first.beneficiaryCount, 1);

      final counts = await localDb.getSummaryCounts();
      expect(counts['households'], 1);
      expect(counts['beneficiaries'], 1);
      expect(counts['pending_sync'], 1);
    },
  );
}
