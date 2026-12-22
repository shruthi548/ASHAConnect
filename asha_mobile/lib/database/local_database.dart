import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../core/constants.dart';
import '../models/beneficiary_model.dart';
import '../models/health_record_model.dart';
import '../models/household_model.dart';
import '../models/medicine_record_model.dart';
import '../models/sync_queue_item.dart';
import '../models/sync_status.dart';
import '../models/visit_log_model.dart';
import '../utils/date_helper.dart';
import '../utils/uuid_helper.dart';

/// Singleton SQLite helper for ASHA Connect's offline-first local database.
///
/// Every important record is saved here first before any API request.
/// When a record is added, updated, or soft-deleted locally, a matching row
/// is inserted into `sync_queue` inside the SAME database transaction so the
/// local data and sync queue stay consistent even if the app closes suddenly.
class LocalDatabase {
  LocalDatabase._internal();

  static final LocalDatabase instance = LocalDatabase._internal();

  Database? _database;

  /// Creates an isolated instance for unit tests (for example with sqflite_ffi
  /// and `inMemoryDatabasePath`).
  LocalDatabase.forTesting();

  Future<Database> get database async {
    if (_database != null && _database!.isOpen) {
      return _database!;
    }
    _database = await _openDatabase();
    return _database!;
  }

  /// Opens an in-memory or custom-path database (used by automated tests).
  Future<Database> initWithFactory({
    required DatabaseFactory factory,
    required String path,
  }) async {
    if (_database != null && _database!.isOpen) {
      await _database!.close();
    }
    _database = await factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: AppConstants.databaseVersion,
        onConfigure: _onConfigure,
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
      ),
    );
    return _database!;
  }

  Future<Database> _openDatabase() async {
    final databasesPath = await getDatabasesPath();
    final fullPath = p.join(databasesPath, AppConstants.databaseName);
    return openDatabase(
      fullPath,
      version: AppConstants.databaseVersion,
      onConfigure: _onConfigure,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  /// Always enforce SQLite foreign key constraints.
  Future<void> _onConfigure(Database db) async {
    await db.execute('PRAGMA foreign_keys = ON');
  }

  Future<void> _onCreate(Database db, int version) async {
    final batch = db.batch();

    // 1. users
    batch.execute('''
      CREATE TABLE ${AppConstants.tableUsers} (
        id TEXT PRIMARY KEY,
        full_name TEXT NOT NULL,
        phone_number TEXT NOT NULL,
        role TEXT NOT NULL DEFAULT 'asha_worker',
        asha_id TEXT DEFAULT '',
        ward TEXT DEFAULT '',
        local_body TEXT DEFAULT '',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        is_synced INTEGER NOT NULL DEFAULT 1,
        sync_status TEXT NOT NULL DEFAULT 'synced',
        deleted_at TEXT
      )
    ''');

    // 2. households
    batch.execute('''
      CREATE TABLE ${AppConstants.tableHouseholds} (
        id TEXT PRIMARY KEY,
        head_name TEXT NOT NULL,
        contact_number TEXT NOT NULL DEFAULT '',
        address TEXT NOT NULL,
        ward TEXT NOT NULL,
        local_body TEXT NOT NULL,
        family_members_count INTEGER NOT NULL DEFAULT 1,
        asha_worker_id TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        is_synced INTEGER NOT NULL DEFAULT 0,
        sync_status TEXT NOT NULL DEFAULT 'pending',
        deleted_at TEXT
      )
    ''');

    // 3. beneficiaries
    batch.execute('''
      CREATE TABLE ${AppConstants.tableBeneficiaries} (
        id TEXT PRIMARY KEY,
        household_id TEXT NOT NULL,
        full_name TEXT NOT NULL,
        date_of_birth TEXT,
        age INTEGER,
        gender TEXT NOT NULL,
        mobile_number TEXT,
        relationship_to_head TEXT NOT NULL,
        category TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        is_synced INTEGER NOT NULL DEFAULT 0,
        sync_status TEXT NOT NULL DEFAULT 'pending',
        deleted_at TEXT,
        FOREIGN KEY (household_id) REFERENCES ${AppConstants.tableHouseholds} (id) ON DELETE CASCADE
      )
    ''');

    // 4. health_records
    batch.execute('''
      CREATE TABLE ${AppConstants.tableHealthRecords} (
        id TEXT PRIMARY KEY,
        beneficiary_id TEXT NOT NULL,
        record_type TEXT NOT NULL,
        record_date TEXT NOT NULL,
        details_json TEXT NOT NULL DEFAULT '{}',
        remarks TEXT NOT NULL DEFAULT '',
        follow_up_status TEXT NOT NULL DEFAULT 'No Follow-up',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        is_synced INTEGER NOT NULL DEFAULT 0,
        sync_status TEXT NOT NULL DEFAULT 'pending',
        deleted_at TEXT,
        FOREIGN KEY (beneficiary_id) REFERENCES ${AppConstants.tableBeneficiaries} (id) ON DELETE CASCADE
      )
    ''');

    // 5. visit_logs
    batch.execute('''
      CREATE TABLE ${AppConstants.tableVisitLogs} (
        id TEXT PRIMARY KEY,
        household_id TEXT NOT NULL,
        beneficiary_id TEXT,
        visit_date TEXT NOT NULL,
        observations TEXT NOT NULL DEFAULT '',
        follow_up_required INTEGER NOT NULL DEFAULT 0,
        follow_up_date TEXT,
        follow_up_completed INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        is_synced INTEGER NOT NULL DEFAULT 0,
        sync_status TEXT NOT NULL DEFAULT 'pending',
        deleted_at TEXT,
        FOREIGN KEY (household_id) REFERENCES ${AppConstants.tableHouseholds} (id) ON DELETE CASCADE,
        FOREIGN KEY (beneficiary_id) REFERENCES ${AppConstants.tableBeneficiaries} (id) ON DELETE SET NULL
      )
    ''');

    // 6. medicine_records
    batch.execute('''
      CREATE TABLE ${AppConstants.tableMedicineRecords} (
        id TEXT PRIMARY KEY,
        beneficiary_id TEXT NOT NULL,
        item_name TEXT NOT NULL,
        item_type TEXT NOT NULL DEFAULT 'medicine',
        quantity TEXT NOT NULL,
        date_given TEXT NOT NULL,
        next_follow_up_date TEXT,
        remarks TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        is_synced INTEGER NOT NULL DEFAULT 0,
        sync_status TEXT NOT NULL DEFAULT 'pending',
        deleted_at TEXT,
        FOREIGN KEY (beneficiary_id) REFERENCES ${AppConstants.tableBeneficiaries} (id) ON DELETE CASCADE
      )
    ''');

    // 7. forms (dynamic forms published by administrators)
    batch.execute('''
      CREATE TABLE ${AppConstants.tableForms} (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        description TEXT NOT NULL DEFAULT '',
        version TEXT NOT NULL DEFAULT '1.0',
        category TEXT NOT NULL DEFAULT 'General',
        schema_json TEXT NOT NULL DEFAULT '[]',
        published_at TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        is_synced INTEGER NOT NULL DEFAULT 1,
        sync_status TEXT NOT NULL DEFAULT 'synced',
        deleted_at TEXT
      )
    ''');

    // 8. form_submissions (drafts and completed submissions)
    batch.execute('''
      CREATE TABLE ${AppConstants.tableFormSubmissions} (
        id TEXT PRIMARY KEY,
        form_id TEXT NOT NULL,
        household_id TEXT,
        beneficiary_id TEXT,
        answers_json TEXT NOT NULL DEFAULT '{}',
        status TEXT NOT NULL DEFAULT 'draft',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        is_synced INTEGER NOT NULL DEFAULT 0,
        sync_status TEXT NOT NULL DEFAULT 'pending',
        deleted_at TEXT,
        FOREIGN KEY (form_id) REFERENCES ${AppConstants.tableForms} (id) ON DELETE CASCADE,
        FOREIGN KEY (household_id) REFERENCES ${AppConstants.tableHouseholds} (id) ON DELETE SET NULL,
        FOREIGN KEY (beneficiary_id) REFERENCES ${AppConstants.tableBeneficiaries} (id) ON DELETE SET NULL
      )
    ''');

    // 9. notifications (official announcements stored for offline reading)
    batch.execute('''
      CREATE TABLE ${AppConstants.tableNotifications} (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        body TEXT NOT NULL,
        category TEXT NOT NULL DEFAULT 'announcement',
        source TEXT NOT NULL DEFAULT 'Health Department',
        published_at TEXT NOT NULL,
        is_read INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        is_synced INTEGER NOT NULL DEFAULT 1,
        sync_status TEXT NOT NULL DEFAULT 'synced'
      )
    ''');

    // 10. sync_queue (tracks pending offline changes awaiting FastAPI sync)
    batch.execute('''
      CREATE TABLE ${AppConstants.tableSyncQueue} (
        id TEXT PRIMARY KEY,
        entity_type TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        operation TEXT NOT NULL,
        payload_json TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'pending',
        retry_count INTEGER NOT NULL DEFAULT 0,
        last_error TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    // Useful indexes for fast search, filtering, and sync lookups
    batch.execute(
      'CREATE INDEX idx_households_head ON ${AppConstants.tableHouseholds} (head_name)',
    );
    batch.execute(
      'CREATE INDEX idx_households_ward ON ${AppConstants.tableHouseholds} (ward)',
    );
    batch.execute(
      'CREATE INDEX idx_households_sync ON ${AppConstants.tableHouseholds} (sync_status, deleted_at)',
    );
    batch.execute(
      'CREATE INDEX idx_beneficiaries_household ON ${AppConstants.tableBeneficiaries} (household_id)',
    );
    batch.execute(
      'CREATE INDEX idx_beneficiaries_category ON ${AppConstants.tableBeneficiaries} (category)',
    );
    batch.execute(
      'CREATE INDEX idx_health_records_beneficiary ON ${AppConstants.tableHealthRecords} (beneficiary_id)',
    );
    batch.execute(
      'CREATE INDEX idx_visit_logs_household ON ${AppConstants.tableVisitLogs} (household_id)',
    );
    batch.execute(
      'CREATE INDEX idx_visit_logs_followup ON ${AppConstants.tableVisitLogs} (follow_up_required, follow_up_completed, follow_up_date)',
    );
    batch.execute(
      'CREATE INDEX idx_medicine_beneficiary ON ${AppConstants.tableMedicineRecords} (beneficiary_id)',
    );
    batch.execute(
      'CREATE INDEX idx_form_submissions_form ON ${AppConstants.tableFormSubmissions} (form_id, status)',
    );
    batch.execute(
      'CREATE INDEX idx_sync_queue_status ON ${AppConstants.tableSyncQueue} (status, entity_type, entity_id)',
    );

    await batch.commit(noResult: true);
  }

  /// Placeholder for future schema migrations as databaseVersion increases.
  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    // Example for future versions:
    // if (oldVersion < 2) {
    //   await db.execute('ALTER TABLE ...');
    // }
  }

  // ---------------------------------------------------------------------------
  // Reusable Generic CRUD Helpers
  // ---------------------------------------------------------------------------

  Future<void> insertRecord(
    String table,
    Map<String, dynamic> data, {
    ConflictAlgorithm conflictAlgorithm = ConflictAlgorithm.replace,
  }) async {
    final db = await database;
    await db.insert(table, data, conflictAlgorithm: conflictAlgorithm);
  }

  Future<Map<String, dynamic>?> getRecordById(
    String table,
    String id, {
    bool includeDeleted = false,
  }) async {
    final db = await database;
    final where = includeDeleted ? 'id = ?' : 'id = ? AND deleted_at IS NULL';
    final rows = await db.query(table, where: where, whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  Future<List<Map<String, dynamic>>> getAllRecords(
    String table, {
    String? where,
    List<Object?>? whereArgs,
    String? orderBy,
  }) async {
    final db = await database;
    return db.query(
      table,
      where: where,
      whereArgs: whereArgs,
      orderBy: orderBy,
    );
  }

  Future<int> updateRecord(
    String table,
    String id,
    Map<String, dynamic> data,
  ) async {
    final db = await database;
    return db.update(table, data, where: 'id = ?', whereArgs: [id]);
  }

  Future<List<Map<String, dynamic>>> searchRecords(
    String table, {
    required String where,
    required List<Object?> whereArgs,
    String? orderBy,
  }) async {
    final db = await database;
    return db.query(
      table,
      where: where,
      whereArgs: whereArgs,
      orderBy: orderBy,
    );
  }

  /// Inserts or updates a row in `sync_queue` using the given transaction/executor.
  /// Deduplicating pending queue items for the same entity prevents sending
  /// duplicate create/update requests when a worker edits a record offline
  /// multiple times before syncing.
  Future<void> upsertSyncQueueItem(
    DatabaseExecutor executor, {
    required String entityType,
    required String entityId,
    required String operation,
    required Map<String, dynamic> payload,
  }) async {
    final now = DateHelper.nowIso();
    final existing = await executor.query(
      AppConstants.tableSyncQueue,
      where: 'entity_type = ? AND entity_id = ? AND status IN (?, ?)',
      whereArgs: [
        entityType,
        entityId,
        SyncStatus.pending.dbValue,
        SyncStatus.failed.dbValue,
      ],
      limit: 1,
    );

    if (existing.isNotEmpty) {
      final existingOp = existing.first['operation'] as String;
      // If a brand-new offline record is updated before syncing, keep 'create'.
      final mergedOp =
          (existingOp == AppConstants.opCreate &&
              operation == AppConstants.opUpdate)
          ? AppConstants.opCreate
          : operation;

      await executor.update(
        AppConstants.tableSyncQueue,
        {
          'operation': mergedOp,
          'payload_json': jsonEncode(payload),
          'status': SyncStatus.pending.dbValue,
          'last_error': null,
          'updated_at': now,
        },
        where: 'id = ?',
        whereArgs: [existing.first['id']],
      );
      return;
    }

    await executor.insert(
      AppConstants.tableSyncQueue,
      SyncQueueItem(
        id: UuidHelper.generate(),
        entityType: entityType,
        entityId: entityId,
        operation: operation,
        payloadJson: jsonEncode(payload),
        status: SyncStatus.pending,
        createdAt: now,
        updatedAt: now,
      ).toMap(),
    );
  }

  // ---------------------------------------------------------------------------
  // Household Operations (Atomic: data + sync_queue saved together)
  // ---------------------------------------------------------------------------

  Future<void> saveHousehold(HouseholdModel household) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.insert(
        AppConstants.tableHouseholds,
        household.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await upsertSyncQueueItem(
        txn,
        entityType: AppConstants.tableHouseholds,
        entityId: household.id,
        operation: AppConstants.opCreate,
        payload: household.toApiJson(),
      );
    });
  }

  Future<void> updateHousehold(HouseholdModel household) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.update(
        AppConstants.tableHouseholds,
        household.toMap(),
        where: 'id = ?',
        whereArgs: [household.id],
      );
      await upsertSyncQueueItem(
        txn,
        entityType: AppConstants.tableHouseholds,
        entityId: household.id,
        operation: AppConstants.opUpdate,
        payload: household.toApiJson(),
      );
    });
  }

  /// Soft-deletes a household so the deletion can also sync safely to the server.
  Future<void> softDeleteHousehold(String householdId) async {
    final db = await database;
    final now = DateHelper.nowIso();

    await db.transaction((txn) async {
      final rows = await txn.query(
        AppConstants.tableHouseholds,
        where: 'id = ?',
        whereArgs: [householdId],
        limit: 1,
      );
      if (rows.isEmpty) return;

      final updated = HouseholdModel.fromMap(rows.first).copyWith(
        deletedAt: now,
        updatedAt: now,
        isSynced: false,
        syncStatus: SyncStatus.pending,
      );

      await txn.update(
        AppConstants.tableHouseholds,
        updated.toMap(),
        where: 'id = ?',
        whereArgs: [householdId],
      );

      await upsertSyncQueueItem(
        txn,
        entityType: AppConstants.tableHouseholds,
        entityId: householdId,
        operation: AppConstants.opDelete,
        payload: updated.toApiJson(),
      );
    });
  }

  /// Returns active (non-deleted) households along with each household's linked
  /// beneficiary count. Supports optional search text and sync status filter.
  Future<List<HouseholdModel>> getHouseholds({
    String query = '',
    SyncStatus? syncStatusFilter,
  }) async {
    final db = await database;
    final conditions = <String>['h.deleted_at IS NULL'];
    final args = <Object?>[];

    final trimmed = query.trim();
    if (trimmed.isNotEmpty) {
      final pattern = '%$trimmed%';
      conditions.add(
        '(h.head_name LIKE ? OR h.address LIKE ? OR h.contact_number LIKE ? OR h.ward LIKE ? OR h.id LIKE ?)',
      );
      args.addAll([pattern, pattern, pattern, pattern, pattern]);
    }

    if (syncStatusFilter != null) {
      conditions.add('h.sync_status = ?');
      args.add(syncStatusFilter.dbValue);
    }

    final sql =
        '''
      SELECT h.*,
             COUNT(b.id) AS beneficiary_count
      FROM ${AppConstants.tableHouseholds} h
      LEFT JOIN ${AppConstants.tableBeneficiaries} b
        ON b.household_id = h.id AND b.deleted_at IS NULL
      WHERE ${conditions.join(' AND ')}
      GROUP BY h.id
      ORDER BY h.updated_at DESC
    ''';

    final rows = await db.rawQuery(sql, args);
    return rows.map(HouseholdModel.fromMap).toList();
  }

  Future<HouseholdModel?> getHouseholdById(String householdId) async {
    final db = await database;
    const sql =
        '''
      SELECT h.*,
             COUNT(b.id) AS beneficiary_count
      FROM ${AppConstants.tableHouseholds} h
      LEFT JOIN ${AppConstants.tableBeneficiaries} b
        ON b.household_id = h.id AND b.deleted_at IS NULL
      WHERE h.id = ? AND h.deleted_at IS NULL
      GROUP BY h.id
      LIMIT 1
    ''';
    final rows = await db.rawQuery(sql, [householdId]);
    if (rows.isEmpty) return null;
    return HouseholdModel.fromMap(rows.first);
  }

  // ---------------------------------------------------------------------------
  // Beneficiary Operations (Atomic: data + sync_queue saved together)
  // ---------------------------------------------------------------------------

  Future<void> saveBeneficiary(BeneficiaryModel beneficiary) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.insert(
        AppConstants.tableBeneficiaries,
        beneficiary.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await upsertSyncQueueItem(
        txn,
        entityType: AppConstants.tableBeneficiaries,
        entityId: beneficiary.id,
        operation: AppConstants.opCreate,
        payload: beneficiary.toApiJson(),
      );
    });
  }

  Future<void> updateBeneficiary(BeneficiaryModel beneficiary) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.update(
        AppConstants.tableBeneficiaries,
        beneficiary.toMap(),
        where: 'id = ?',
        whereArgs: [beneficiary.id],
      );
      await upsertSyncQueueItem(
        txn,
        entityType: AppConstants.tableBeneficiaries,
        entityId: beneficiary.id,
        operation: AppConstants.opUpdate,
        payload: beneficiary.toApiJson(),
      );
    });
  }

  Future<void> softDeleteBeneficiary(String beneficiaryId) async {
    final db = await database;
    final now = DateHelper.nowIso();

    await db.transaction((txn) async {
      final rows = await txn.query(
        AppConstants.tableBeneficiaries,
        where: 'id = ?',
        whereArgs: [beneficiaryId],
        limit: 1,
      );
      if (rows.isEmpty) return;

      final updated = BeneficiaryModel.fromMap(rows.first).copyWith(
        deletedAt: now,
        updatedAt: now,
        isSynced: false,
        syncStatus: SyncStatus.pending,
      );

      await txn.update(
        AppConstants.tableBeneficiaries,
        updated.toMap(),
        where: 'id = ?',
        whereArgs: [beneficiaryId],
      );
      await upsertSyncQueueItem(
        txn,
        entityType: AppConstants.tableBeneficiaries,
        entityId: beneficiaryId,
        operation: AppConstants.opDelete,
        payload: updated.toApiJson(),
      );
    });
  }

  Future<List<BeneficiaryModel>> getBeneficiaries({
    String? householdId,
    String? category,
    String query = '',
    SyncStatus? syncStatusFilter,
  }) async {
    final db = await database;
    final conditions = <String>['deleted_at IS NULL'];
    final args = <Object?>[];

    if (householdId != null && householdId.isNotEmpty) {
      conditions.add('household_id = ?');
      args.add(householdId);
    }
    if (category != null && category.isNotEmpty) {
      conditions.add('category = ?');
      args.add(category);
    }
    final trimmed = query.trim();
    if (trimmed.isNotEmpty) {
      final pattern = '%$trimmed%';
      conditions.add(
        '(full_name LIKE ? OR mobile_number LIKE ? OR relationship_to_head LIKE ? OR id LIKE ?)',
      );
      args.addAll([pattern, pattern, pattern, pattern]);
    }
    if (syncStatusFilter != null) {
      conditions.add('sync_status = ?');
      args.add(syncStatusFilter.dbValue);
    }

    final rows = await db.query(
      AppConstants.tableBeneficiaries,
      where: conditions.join(' AND '),
      whereArgs: args,
      orderBy: 'updated_at DESC',
    );
    return rows.map(BeneficiaryModel.fromMap).toList();
  }

  Future<BeneficiaryModel?> getBeneficiaryById(String beneficiaryId) async {
    final row = await getRecordById(
      AppConstants.tableBeneficiaries,
      beneficiaryId,
    );
    if (row == null) return null;
    return BeneficiaryModel.fromMap(row);
  }

  // ---------------------------------------------------------------------------
  // Health Record Operations
  // ---------------------------------------------------------------------------

  Future<void> saveHealthRecord(HealthRecordModel record) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.insert(
        AppConstants.tableHealthRecords,
        record.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await upsertSyncQueueItem(
        txn,
        entityType: AppConstants.tableHealthRecords,
        entityId: record.id,
        operation: AppConstants.opCreate,
        payload: record.toApiJson(),
      );
    });
  }

  Future<void> updateHealthRecord(HealthRecordModel record) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.update(
        AppConstants.tableHealthRecords,
        record.toMap(),
        where: 'id = ?',
        whereArgs: [record.id],
      );
      await upsertSyncQueueItem(
        txn,
        entityType: AppConstants.tableHealthRecords,
        entityId: record.id,
        operation: AppConstants.opUpdate,
        payload: record.toApiJson(),
      );
    });
  }

  Future<void> softDeleteHealthRecord(String recordId) async {
    final db = await database;
    final now = DateHelper.nowIso();

    await db.transaction((txn) async {
      final rows = await txn.query(
        AppConstants.tableHealthRecords,
        where: 'id = ?',
        whereArgs: [recordId],
        limit: 1,
      );
      if (rows.isEmpty) return;

      final existing = HealthRecordModel.fromMap(rows.first);
      final updated = HealthRecordModel(
        id: existing.id,
        beneficiaryId: existing.beneficiaryId,
        recordType: existing.recordType,
        recordDate: existing.recordDate,
        details: existing.details,
        remarks: existing.remarks,
        followUpStatus: existing.followUpStatus,
        createdAt: existing.createdAt,
        updatedAt: now,
        isSynced: false,
        syncStatus: SyncStatus.pending,
        deletedAt: now,
      );

      await txn.update(
        AppConstants.tableHealthRecords,
        updated.toMap(),
        where: 'id = ?',
        whereArgs: [recordId],
      );
      await upsertSyncQueueItem(
        txn,
        entityType: AppConstants.tableHealthRecords,
        entityId: recordId,
        operation: AppConstants.opDelete,
        payload: updated.toApiJson(),
      );
    });
  }

  Future<List<HealthRecordModel>> getHealthRecords({
    String? beneficiaryId,
    String? recordType,
  }) async {
    final db = await database;
    final conditions = <String>['deleted_at IS NULL'];
    final args = <Object?>[];

    if (beneficiaryId != null && beneficiaryId.isNotEmpty) {
      conditions.add('beneficiary_id = ?');
      args.add(beneficiaryId);
    }
    if (recordType != null && recordType.isNotEmpty) {
      conditions.add('record_type = ?');
      args.add(recordType);
    }

    final rows = await db.query(
      AppConstants.tableHealthRecords,
      where: conditions.join(' AND '),
      whereArgs: args,
      orderBy: 'record_date DESC, updated_at DESC',
    );
    return rows.map(HealthRecordModel.fromMap).toList();
  }

  // ---------------------------------------------------------------------------
  // Visit Log Operations
  // ---------------------------------------------------------------------------

  Future<void> saveVisitLog(VisitLogModel visit) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.insert(
        AppConstants.tableVisitLogs,
        visit.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await upsertSyncQueueItem(
        txn,
        entityType: AppConstants.tableVisitLogs,
        entityId: visit.id,
        operation: AppConstants.opCreate,
        payload: visit.toApiJson(),
      );
    });
  }

  Future<void> updateVisitLog(VisitLogModel visit) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.update(
        AppConstants.tableVisitLogs,
        visit.toMap(),
        where: 'id = ?',
        whereArgs: [visit.id],
      );
      await upsertSyncQueueItem(
        txn,
        entityType: AppConstants.tableVisitLogs,
        entityId: visit.id,
        operation: AppConstants.opUpdate,
        payload: visit.toApiJson(),
      );
    });
  }

  Future<void> toggleVisitFollowUpCompleted(
    String visitId,
    bool completed,
  ) async {
    final db = await database;
    final now = DateHelper.nowIso();

    await db.transaction((txn) async {
      final rows = await txn.query(
        AppConstants.tableVisitLogs,
        where: 'id = ? AND deleted_at IS NULL',
        whereArgs: [visitId],
        limit: 1,
      );
      if (rows.isEmpty) return;

      final existing = VisitLogModel.fromMap(rows.first);
      final updated = VisitLogModel(
        id: existing.id,
        householdId: existing.householdId,
        beneficiaryId: existing.beneficiaryId,
        visitDate: existing.visitDate,
        observations: existing.observations,
        followUpRequired: existing.followUpRequired,
        followUpDate: existing.followUpDate,
        followUpCompleted: completed,
        createdAt: existing.createdAt,
        updatedAt: now,
        isSynced: false,
        syncStatus: SyncStatus.pending,
      );

      await txn.update(
        AppConstants.tableVisitLogs,
        updated.toMap(),
        where: 'id = ?',
        whereArgs: [visitId],
      );
      await upsertSyncQueueItem(
        txn,
        entityType: AppConstants.tableVisitLogs,
        entityId: visitId,
        operation: AppConstants.opUpdate,
        payload: updated.toApiJson(),
      );
    });
  }

  Future<void> softDeleteVisitLog(String visitId) async {
    final db = await database;
    final now = DateHelper.nowIso();

    await db.transaction((txn) async {
      final rows = await txn.query(
        AppConstants.tableVisitLogs,
        where: 'id = ?',
        whereArgs: [visitId],
        limit: 1,
      );
      if (rows.isEmpty) return;

      final existing = VisitLogModel.fromMap(rows.first);
      final updated = VisitLogModel(
        id: existing.id,
        householdId: existing.householdId,
        beneficiaryId: existing.beneficiaryId,
        visitDate: existing.visitDate,
        observations: existing.observations,
        followUpRequired: existing.followUpRequired,
        followUpDate: existing.followUpDate,
        followUpCompleted: existing.followUpCompleted,
        createdAt: existing.createdAt,
        updatedAt: now,
        isSynced: false,
        syncStatus: SyncStatus.pending,
        deletedAt: now,
      );

      await txn.update(
        AppConstants.tableVisitLogs,
        updated.toMap(),
        where: 'id = ?',
        whereArgs: [visitId],
      );
      await upsertSyncQueueItem(
        txn,
        entityType: AppConstants.tableVisitLogs,
        entityId: visitId,
        operation: AppConstants.opDelete,
        payload: updated.toApiJson(),
      );
    });
  }

  Future<List<VisitLogModel>> getVisitLogs({
    String? householdId,
    String? beneficiaryId,
    bool todayOnly = false,
    bool pendingFollowUpsOnly = false,
  }) async {
    final db = await database;
    final conditions = <String>['deleted_at IS NULL'];
    final args = <Object?>[];

    if (householdId != null && householdId.isNotEmpty) {
      conditions.add('household_id = ?');
      args.add(householdId);
    }
    if (beneficiaryId != null && beneficiaryId.isNotEmpty) {
      conditions.add('beneficiary_id = ?');
      args.add(beneficiaryId);
    }
    if (todayOnly) {
      conditions.add('visit_date LIKE ?');
      args.add('${DateHelper.todayDateKey()}%');
    }
    if (pendingFollowUpsOnly) {
      conditions.add('follow_up_required = 1 AND follow_up_completed = 0');
    }

    final rows = await db.query(
      AppConstants.tableVisitLogs,
      where: conditions.join(' AND '),
      whereArgs: args,
      orderBy: 'visit_date DESC, updated_at DESC',
    );
    return rows.map(VisitLogModel.fromMap).toList();
  }

  // ---------------------------------------------------------------------------
  // Medicine & Vaccination Record Operations
  // ---------------------------------------------------------------------------

  Future<void> saveMedicineRecord(MedicineRecordModel record) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.insert(
        AppConstants.tableMedicineRecords,
        record.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await upsertSyncQueueItem(
        txn,
        entityType: AppConstants.tableMedicineRecords,
        entityId: record.id,
        operation: AppConstants.opCreate,
        payload: record.toApiJson(),
      );
    });
  }

  Future<void> updateMedicineRecord(MedicineRecordModel record) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.update(
        AppConstants.tableMedicineRecords,
        record.toMap(),
        where: 'id = ?',
        whereArgs: [record.id],
      );
      await upsertSyncQueueItem(
        txn,
        entityType: AppConstants.tableMedicineRecords,
        entityId: record.id,
        operation: AppConstants.opUpdate,
        payload: record.toApiJson(),
      );
    });
  }

  Future<void> softDeleteMedicineRecord(String recordId) async {
    final db = await database;
    final now = DateHelper.nowIso();

    await db.transaction((txn) async {
      final rows = await txn.query(
        AppConstants.tableMedicineRecords,
        where: 'id = ?',
        whereArgs: [recordId],
        limit: 1,
      );
      if (rows.isEmpty) return;

      final existing = MedicineRecordModel.fromMap(rows.first);
      final updated = MedicineRecordModel(
        id: existing.id,
        beneficiaryId: existing.beneficiaryId,
        itemName: existing.itemName,
        itemType: existing.itemType,
        quantity: existing.quantity,
        dateGiven: existing.dateGiven,
        nextFollowUpDate: existing.nextFollowUpDate,
        remarks: existing.remarks,
        createdAt: existing.createdAt,
        updatedAt: now,
        isSynced: false,
        syncStatus: SyncStatus.pending,
        deletedAt: now,
      );

      await txn.update(
        AppConstants.tableMedicineRecords,
        updated.toMap(),
        where: 'id = ?',
        whereArgs: [recordId],
      );
      await upsertSyncQueueItem(
        txn,
        entityType: AppConstants.tableMedicineRecords,
        entityId: recordId,
        operation: AppConstants.opDelete,
        payload: updated.toApiJson(),
      );
    });
  }

  Future<List<MedicineRecordModel>> getMedicineRecords({
    String? beneficiaryId,
    String? itemType,
  }) async {
    final db = await database;
    final conditions = <String>['deleted_at IS NULL'];
    final args = <Object?>[];

    if (beneficiaryId != null && beneficiaryId.isNotEmpty) {
      conditions.add('beneficiary_id = ?');
      args.add(beneficiaryId);
    }
    if (itemType != null && itemType.isNotEmpty) {
      conditions.add('item_type = ?');
      args.add(itemType);
    }

    final rows = await db.query(
      AppConstants.tableMedicineRecords,
      where: conditions.join(' AND '),
      whereArgs: args,
      orderBy: 'date_given DESC, updated_at DESC',
    );
    return rows.map(MedicineRecordModel.fromMap).toList();
  }

  // ---------------------------------------------------------------------------
  // Sync Queue & Dashboard Summary Helpers
  // ---------------------------------------------------------------------------

  Future<List<SyncQueueItem>> getPendingSyncItems() async {
    final db = await database;
    final rows = await db.query(
      AppConstants.tableSyncQueue,
      where: 'status IN (?, ?)',
      whereArgs: [SyncStatus.pending.dbValue, SyncStatus.failed.dbValue],
      orderBy: 'created_at ASC',
    );
    return rows.map(SyncQueueItem.fromMap).toList();
  }

  Future<int> getPendingSyncCount() async {
    final db = await database;
    final result = await db.rawQuery(
      'SELECT COUNT(*) AS count FROM ${AppConstants.tableSyncQueue} WHERE status IN (?, ?)',
      [SyncStatus.pending.dbValue, SyncStatus.failed.dbValue],
    );
    return Sqflite.firstIntValue(result) ?? 0;
  }

  Future<void> markSyncItemCompleted(
    String queueId,
    String table,
    String entityId,
  ) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete(
        AppConstants.tableSyncQueue,
        where: 'id = ?',
        whereArgs: [queueId],
      );
      await txn.update(
        table,
        {'is_synced': 1, 'sync_status': SyncStatus.synced.dbValue},
        where: 'id = ?',
        whereArgs: [entityId],
      );
    });
  }

  /// Marks an uploaded queue item complete only if it is still the exact
  /// snapshot sent to the server. Edits made during an in-flight request keep
  /// their newer queue entry and local pending state.
  Future<bool> markSyncItemCompletedIfUnchanged(SyncQueueItem sentItem) async {
    const syncableTables = {
      AppConstants.tableHouseholds,
      AppConstants.tableBeneficiaries,
      AppConstants.tableHealthRecords,
      AppConstants.tableVisitLogs,
      AppConstants.tableMedicineRecords,
    };
    if (!syncableTables.contains(sentItem.entityType)) return false;

    final sentPayload = jsonDecode(sentItem.payloadJson);
    if (sentPayload is! Map<String, dynamic> ||
        sentPayload['updated_at'] is! String) {
      return false;
    }

    final db = await database;
    return db.transaction((txn) async {
      final queueRows = await txn.query(
        AppConstants.tableSyncQueue,
        where: 'id = ? AND entity_type = ? AND entity_id = ? AND payload_json = ? AND updated_at = ?',
        whereArgs: [
          sentItem.id,
          sentItem.entityType,
          sentItem.entityId,
          sentItem.payloadJson,
          sentItem.updatedAt,
        ],
        limit: 1,
      );
      if (queueRows.isEmpty) return false;

      final recordRows = await txn.query(
        sentItem.entityType,
        columns: ['id'],
        where: 'id = ? AND updated_at = ?',
        whereArgs: [sentItem.entityId, sentPayload['updated_at']],
        limit: 1,
      );
      if (recordRows.isEmpty) return false;

      await txn.update(
        sentItem.entityType,
        {'is_synced': 1, 'sync_status': SyncStatus.synced.dbValue},
        where: 'id = ? AND updated_at = ?',
        whereArgs: [sentItem.entityId, sentPayload['updated_at']],
      );
      await txn.delete(
        AppConstants.tableSyncQueue,
        where: 'id = ? AND payload_json = ? AND updated_at = ?',
        whereArgs: [sentItem.id, sentItem.payloadJson, sentItem.updatedAt],
      );
      return true;
    });
  }

  Future<void> markSyncItemFailed(
    String queueId,
    String table,
    String entityId,
    String error,
  ) async {
    final db = await database;
    final now = DateHelper.nowIso();
    await db.transaction((txn) async {
      await txn.rawUpdate(
        '''
        UPDATE ${AppConstants.tableSyncQueue}
        SET status = ?, retry_count = retry_count + 1, last_error = ?, updated_at = ?
        WHERE id = ?
        ''',
        [SyncStatus.failed.dbValue, error, now, queueId],
      );
      await txn.update(
        table,
        {'is_synced': 0, 'sync_status': SyncStatus.failed.dbValue},
        where: 'id = ?',
        whereArgs: [entityId],
      );
    });
  }

  /// Records a failed attempt only if the queued snapshot was not edited while
  /// the request was in flight. A newer edit remains pending for its own retry.
  Future<bool> markSyncItemFailedIfUnchanged(
    SyncQueueItem sentItem,
    String error,
  ) async {
    const syncableTables = {
      AppConstants.tableHouseholds,
      AppConstants.tableBeneficiaries,
      AppConstants.tableHealthRecords,
      AppConstants.tableVisitLogs,
      AppConstants.tableMedicineRecords,
    };
    if (!syncableTables.contains(sentItem.entityType)) return false;

    final sentPayload = jsonDecode(sentItem.payloadJson);
    if (sentPayload is! Map<String, dynamic> ||
        sentPayload['updated_at'] is! String) {
      return false;
    }

    final db = await database;
    final now = DateHelper.nowIso();
    return db.transaction((txn) async {
      final queueRows = await txn.query(
        AppConstants.tableSyncQueue,
        where: 'id = ? AND entity_type = ? AND entity_id = ? AND payload_json = ? AND updated_at = ?',
        whereArgs: [
          sentItem.id,
          sentItem.entityType,
          sentItem.entityId,
          sentItem.payloadJson,
          sentItem.updatedAt,
        ],
        limit: 1,
      );
      if (queueRows.isEmpty) return false;

      final recordRows = await txn.query(
        sentItem.entityType,
        columns: ['id'],
        where: 'id = ? AND updated_at = ?',
        whereArgs: [sentItem.entityId, sentPayload['updated_at']],
        limit: 1,
      );
      if (recordRows.isEmpty) return false;

      await txn.rawUpdate(
        '''
        UPDATE ${AppConstants.tableSyncQueue}
        SET status = ?, retry_count = retry_count + 1, last_error = ?, updated_at = ?
        WHERE id = ? AND payload_json = ? AND updated_at = ?
        ''',
        [
          SyncStatus.failed.dbValue,
          error.substring(0, error.length > 500 ? 500 : error.length),
          now,
          sentItem.id,
          sentItem.payloadJson,
          sentItem.updatedAt,
        ],
      );
      await txn.update(
        sentItem.entityType,
        {'is_synced': 0, 'sync_status': SyncStatus.failed.dbValue},
        where: 'id = ? AND updated_at = ?',
        whereArgs: [sentItem.entityId, sentPayload['updated_at']],
      );
      return true;
    });
  }

  /// Returns real counts directly from SQLite for the dashboard and overview.
  Future<Map<String, int>> getSummaryCounts() async {
    final db = await database;
    final today = DateHelper.todayDateKey();

    Future<int> count(String sql, [List<Object?>? args]) async {
      final result = await db.rawQuery(sql, args);
      return Sqflite.firstIntValue(result) ?? 0;
    }

    return {
      'households': await count(
        'SELECT COUNT(*) FROM ${AppConstants.tableHouseholds} WHERE deleted_at IS NULL',
      ),
      'beneficiaries': await count(
        'SELECT COUNT(*) FROM ${AppConstants.tableBeneficiaries} WHERE deleted_at IS NULL',
      ),
      'todays_visits': await count(
        'SELECT COUNT(*) FROM ${AppConstants.tableVisitLogs} WHERE deleted_at IS NULL AND visit_date LIKE ?',
        ['$today%'],
      ),
      'pending_follow_ups': await count(
        'SELECT COUNT(*) FROM ${AppConstants.tableVisitLogs} WHERE deleted_at IS NULL AND follow_up_required = 1 AND follow_up_completed = 0',
      ),
      'pending_forms': await count(
        "SELECT COUNT(*) FROM ${AppConstants.tableFormSubmissions} WHERE deleted_at IS NULL AND status = 'submitted' AND is_synced = 0",
      ),
      'pending_sync': await getPendingSyncCount(),
    };
  }

  Future<void> close() async {
    if (_database != null && _database!.isOpen) {
      await _database!.close();
      _database = null;
    }
  }
}
