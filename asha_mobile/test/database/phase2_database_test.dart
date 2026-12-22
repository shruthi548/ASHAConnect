import 'package:asha_mobile/core/constants.dart';
import 'package:asha_mobile/database/local_database.dart';
import 'package:asha_mobile/models/beneficiary_model.dart';
import 'package:asha_mobile/models/health_record_model.dart';
import 'package:asha_mobile/models/household_model.dart';
import 'package:asha_mobile/models/medicine_record_model.dart';
import 'package:asha_mobile/models/sync_status.dart';
import 'package:asha_mobile/models/visit_log_model.dart';
import 'package:asha_mobile/utils/date_helper.dart';
import 'package:asha_mobile/utils/uuid_helper.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  late LocalDatabase localDb;
  late HouseholdModel household;

  setUp(() async {
    localDb = LocalDatabase.forTesting();
    await localDb.initWithFactory(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    final now = DateHelper.nowIso();
    household = HouseholdModel(
      id: UuidHelper.generate(),
      headName: 'Radha Menon',
      contactNumber: '9876543210',
      address: '10 Lotus Lane',
      ward: '2',
      localBody: 'Sample Panchayat',
      familyMembersCount: 4,
      createdAt: now,
      updatedAt: now,
    );
    await localDb.saveHousehold(household);
  });

  tearDown(() async {
    await localDb.close();
  });

  BeneficiaryModel makeBeneficiary({
    required String name,
    required String category,
  }) {
    final now = DateHelper.nowIso();
    return BeneficiaryModel(
      id: UuidHelper.generate(),
      householdId: household.id,
      fullName: name,
      age: category == BeneficiaryCategories.child ? 4 : 28,
      gender: 'Female',
      relationshipToHead: category == BeneficiaryCategories.child
          ? 'Granddaughter'
          : 'Daughter-in-law',
      category: category,
      createdAt: now,
      updatedAt: now,
    );
  }

  test('supports multiple beneficiaries per household, search, update, delete',
      () async {
    final b1 = makeBeneficiary(
      name: 'Priya',
      category: BeneficiaryCategories.pregnantWoman,
    );
    final b2 = makeBeneficiary(
      name: 'Diya',
      category: BeneficiaryCategories.child,
    );
    await localDb.saveBeneficiary(b1);
    await localDb.saveBeneficiary(b2);

    final byHousehold = await localDb.getBeneficiaries(householdId: household.id);
    expect(byHousehold.length, 2);

    final pregnant = await localDb.getBeneficiaries(
      category: BeneficiaryCategories.pregnantWoman,
    );
    expect(pregnant.length, 1);
    expect(pregnant.first.fullName, 'Priya');

    final updated = b1.copyWith(age: 29, updatedAt: DateHelper.nowIso());
    await localDb.updateBeneficiary(updated);
    final loaded = await localDb.getBeneficiaryById(b1.id);
    expect(loaded?.age, 29);

    final hhWithCount = await localDb.getHouseholdById(household.id);
    expect(hhWithCount?.beneficiaryCount, 2);

    await localDb.softDeleteBeneficiary(b2.id);
    final activeAfterDelete = await localDb.getBeneficiaries(
      householdId: household.id,
    );
    expect(activeAfterDelete.length, 1);

    final queue = await localDb.getPendingSyncItems();
    final b2Queue = queue.firstWhere((item) => item.entityId == b2.id);
    expect(b2Queue.operation, AppConstants.opDelete);
  });

  test('saves, filters, updates, and soft-deletes health records', () async {
    final b = makeBeneficiary(
      name: 'Anitha',
      category: BeneficiaryCategories.pregnantWoman,
    );
    await localDb.saveBeneficiary(b);

    final now = DateHelper.nowIso();
    final r = HealthRecordModel(
      id: UuidHelper.generate(),
      beneficiaryId: b.id,
      recordType: 'Blood Pressure',
      recordDate: DateHelper.todayDateKey(),
      details: {'bp_systolic': '118', 'bp_diastolic': '78'},
      remarks: 'Observed during home checkup',
      followUpStatus: 'Pending',
      createdAt: now,
      updatedAt: now,
    );
    await localDb.saveHealthRecord(r);

    final fetched = await localDb.getHealthRecords(
      beneficiaryId: b.id,
      recordType: 'Blood Pressure',
    );
    expect(fetched.length, 1);
    expect(fetched.first.details['bp_systolic'], '118');
    expect(fetched.first.syncStatus, SyncStatus.pending);

    await localDb.softDeleteHealthRecord(r.id);
    expect(await localDb.getHealthRecords(beneficiaryId: b.id), isEmpty);
  });

  test('tracks today visits, pending follow-ups, and completion toggle',
      () async {
    final b = makeBeneficiary(
      name: 'Kavya',
      category: BeneficiaryCategories.elderly,
    );
    await localDb.saveBeneficiary(b);

    final now = DateHelper.nowIso();
    final todayVisit = VisitLogModel(
      id: UuidHelper.generate(),
      householdId: household.id,
      beneficiaryId: b.id,
      visitDate: DateHelper.todayDateKey(),
      observations: 'Checked in at home',
      followUpRequired: true,
      followUpDate: DateHelper.todayDateKey(),
      createdAt: now,
      updatedAt: now,
    );
    await localDb.saveVisitLog(todayVisit);

    final todayList = await localDb.getVisitLogs(todayOnly: true);
    expect(todayList.length, 1);

    final pendingBefore =
        await localDb.getVisitLogs(pendingFollowUpsOnly: true);
    expect(pendingBefore.length, 1);

    await localDb.toggleVisitFollowUpCompleted(todayVisit.id, true);
    final pendingAfter = await localDb.getVisitLogs(pendingFollowUpsOnly: true);
    expect(pendingAfter, isEmpty);
  });

  test('stores medicine and vaccine records and updates dashboard counts',
      () async {
    final b = makeBeneficiary(
      name: 'Neha',
      category: BeneficiaryCategories.child,
    );
    await localDb.saveBeneficiary(b);

    final now = DateHelper.nowIso();
    final med = MedicineRecordModel(
      id: UuidHelper.generate(),
      beneficiaryId: b.id,
      itemName: 'Iron Tablets',
      itemType: 'medicine',
      quantity: '10 tablets',
      dateGiven: DateHelper.todayDateKey(),
      createdAt: now,
      updatedAt: now,
    );
    final vac = MedicineRecordModel(
      id: UuidHelper.generate(),
      beneficiaryId: b.id,
      itemName: 'Polio Drops',
      itemType: 'vaccine',
      quantity: '2 drops',
      dateGiven: DateHelper.todayDateKey(),
      createdAt: now,
      updatedAt: now,
    );
    await localDb.saveMedicineRecord(med);
    await localDb.saveMedicineRecord(vac);

    final vaccines = await localDb.getMedicineRecords(itemType: 'vaccine');
    expect(vaccines.length, 1);
    expect(vaccines.first.itemName, 'Polio Drops');

    final visit = VisitLogModel(
      id: UuidHelper.generate(),
      householdId: household.id,
      visitDate: DateHelper.todayDateKey(),
      observations: 'Routine visit',
      followUpRequired: true,
      followUpDate: DateHelper.todayDateKey(),
      createdAt: now,
      updatedAt: now,
    );
    await localDb.saveVisitLog(visit);

    final summary = await localDb.getSummaryCounts();
    expect(summary['households'], 1);
    expect(summary['beneficiaries'], 1);
    expect(summary['todays_visits'], 1);
    expect(summary['pending_follow_ups'], 1);
    expect(summary['pending_sync'], 5);
  });
}
