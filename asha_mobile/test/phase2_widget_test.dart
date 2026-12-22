import 'package:asha_mobile/database/local_database.dart';
import 'package:asha_mobile/models/beneficiary_model.dart';
import 'package:asha_mobile/models/household_model.dart';
import 'package:asha_mobile/models/medicine_record_model.dart';
import 'package:asha_mobile/models/sync_status.dart';
import 'package:asha_mobile/models/user_model.dart';
import 'package:asha_mobile/screens/beneficiaries/beneficiary_form_screen.dart';
import 'package:asha_mobile/screens/home_shell.dart';
import 'package:asha_mobile/screens/medicines/medicine_form_screen.dart';
import 'package:asha_mobile/services/auth_service.dart';
import 'package:asha_mobile/services/beneficiary_service.dart';
import 'package:asha_mobile/services/health_record_service.dart';
import 'package:asha_mobile/services/household_service.dart';
import 'package:asha_mobile/services/medicine_service.dart';
import 'package:asha_mobile/services/visit_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  testWidgets('HomeShell refreshes dashboard counts after a household change', (
    WidgetTester tester,
  ) async {
    final testDb = LocalDatabase.instance;
    await tester.runAsync(() async {
      await testDb.initWithFactory(
        factory: databaseFactoryFfi,
        path: inMemoryDatabasePath,
      );
    });

    final householdService = _DashboardHouseholdService(testDb);
    final beneficiaryService = _QuietBeneficiaryService(testDb);
    final healthRecordService = _QuietHealthRecordService(testDb);
    final visitService = _QuietVisitService(testDb);
    final medicineService = _QuietMedicineService(testDb);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<AuthService>(create: (_) => AuthService()),
          ChangeNotifierProvider<HouseholdService>.value(
            value: householdService,
          ),
          ChangeNotifierProvider<BeneficiaryService>.value(
            value: beneficiaryService,
          ),
          ChangeNotifierProvider<HealthRecordService>.value(
            value: healthRecordService,
          ),
          ChangeNotifierProvider<VisitService>.value(value: visitService),
          ChangeNotifierProvider<MedicineService>.value(value: medicineService),
        ],
        child: MaterialApp(
          home: HomeShell(
            user: UserModel(
              id: 'worker-1',
              fullName: 'Test Worker',
              phoneNumber: '9876543210',
              role: 'asha_worker',
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(seconds: 1));
    });
    await tester.pump();
    final householdCard = find.ancestor(
      of: find.text('Households'),
      matching: find.byType(Card),
    );
    expect(
      find.descendant(of: householdCard, matching: find.text('0')),
      findsOneWidget,
    );

    await tester.runAsync(() async {
      await testDb.saveHousehold(
        HouseholdModel(
          id: 'dashboard-test-household',
          headName: 'Dashboard Test',
          contactNumber: '9876543210',
          address: '1 Test Road',
          ward: '1',
          localBody: 'Test Panchayat',
          familyMembersCount: 2,
          createdAt: DateTime.now().toIso8601String(),
          updatedAt: DateTime.now().toIso8601String(),
        ),
      );
      expect((await testDb.getSummaryCounts())['households'], 1);
    });
    await tester.runAsync(() async {
      householdService.notifyDashboardChanged();
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pump();

    expect(
      find.descendant(of: householdCard, matching: find.text('1')),
      findsOneWidget,
    );
    expect(
      find.text('Records are saved on this device and available offline.'),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    householdService.dispose();
    beneficiaryService.dispose();
    healthRecordService.dispose();
    visitService.dispose();
    medicineService.dispose();
    await tester.runAsync(testDb.close);
  });

  testWidgets(
    'BeneficiaryFormScreen saves a beneficiary linked to a household',
    (WidgetTester tester) async {
      late LocalDatabase testDb;
      late HouseholdService hhService;
      late BeneficiaryService benService;
      late HouseholdModel hh;

      await tester.runAsync(() async {
        testDb = LocalDatabase.forTesting();
        await testDb.initWithFactory(
          factory: databaseFactoryFfi,
          path: inMemoryDatabasePath,
        );
        hhService = HouseholdService(database: testDb);
        benService = BeneficiaryService(database: testDb);
        hh = await hhService.addHousehold(
          headName: 'Shanti Devi',
          contactNumber: '9876543210',
          address: '42 Hill View',
          ward: '1',
          localBody: 'Demo Panchayat',
          familyMembersCount: 3,
        );
      });

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<HouseholdService>.value(value: hhService),
            ChangeNotifierProvider<BeneficiaryService>.value(value: benService),
          ],
          child: MaterialApp(home: BeneficiaryFormScreen(householdId: hh.id)),
        ),
      );
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pump();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Full name *'),
        'Asha Kumari',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Age (yrs)'),
        '27',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Relationship to household head *'),
        'Daughter',
      );

      await tester.ensureVisible(find.text('Save Beneficiary'));
      await tester.tap(find.text('Save Beneficiary'));
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 250));
      });
      await tester.pump();

      late List<BeneficiaryModel> saved;
      await tester.runAsync(() async {
        saved = await testDb.getBeneficiaries(householdId: hh.id);
        await testDb.close();
      });

      expect(saved.length, 1);
      expect(saved.first.fullName, 'Asha Kumari');
      expect(saved.first.householdId, hh.id);
      expect(saved.first.age, 27);
    },
  );

  testWidgets(
    'MedicineFormScreen requires verification checkbox before saving record',
    (WidgetTester tester) async {
      late LocalDatabase testDb;
      late HouseholdService hhService;
      late BeneficiaryService benService;
      late MedicineService medService;
      late BeneficiaryModel beneficiary;

      await tester.runAsync(() async {
        testDb = LocalDatabase.forTesting();
        await testDb.initWithFactory(
          factory: databaseFactoryFfi,
          path: inMemoryDatabasePath,
        );
        hhService = HouseholdService(database: testDb);
        benService = BeneficiaryService(database: testDb);
        medService = MedicineService(database: testDb);
        final hh = await hhService.addHousehold(
          headName: 'Mohan Lal',
          contactNumber: '9876543211',
          address: '8 Temple Street',
          ward: '2',
          localBody: 'Demo Panchayat',
          familyMembersCount: 2,
        );
        beneficiary = await benService.addBeneficiary(
          householdId: hh.id,
          fullName: 'Rani',
          age: 3,
          gender: 'Female',
          relationshipToHead: 'Daughter',
          category: BeneficiaryCategories.child,
        );
      });

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<BeneficiaryService>.value(value: benService),
            ChangeNotifierProvider<MedicineService>.value(value: medService),
          ],
          child: MaterialApp(
            home: MedicineFormScreen(beneficiaryId: beneficiary.id),
          ),
        ),
      );
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pump();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Medicine name *'),
        'ORS Packet',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Quantity / Dose *'),
        '2 packets',
      );

      // Attempt to save WITHOUT verification checkbox -> must not save!
      await tester.ensureVisible(find.text('Save Record'));
      await tester.tap(find.text('Save Record'));
      await tester.pump();

      late List<MedicineRecordModel> beforeCheck;
      await tester.runAsync(() async {
        beforeCheck = await testDb.getMedicineRecords();
      });
      expect(beforeCheck, isEmpty);
      expect(
        find.text(
          'Please confirm this item was actually given/administered and verified.',
        ),
        findsOneWidget,
      );

      // Check confirmation checkbox and save -> must save to SQLite!
      await tester.ensureVisible(find.byType(CheckboxListTile));
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pump();

      await tester.ensureVisible(find.text('Save Record'));
      await tester.tap(find.text('Save Record'));
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 250));
      });
      await tester.pump();

      late List<MedicineRecordModel> afterCheck;
      await tester.runAsync(() async {
        afterCheck = await testDb.getMedicineRecords();
        await testDb.close();
      });
      expect(afterCheck.length, 1);
      expect(afterCheck.first.itemName, 'ORS Packet');
    },
  );
}

class _DashboardHouseholdService extends HouseholdService {
  _DashboardHouseholdService(LocalDatabase database)
    : super(database: database);

  @override
  Future<void> loadHouseholds({
    String? query,
    SyncStatus? syncFilter,
    bool clearSyncFilter = false,
  }) async {}

  void notifyDashboardChanged() => notifyListeners();
}

class _QuietBeneficiaryService extends BeneficiaryService {
  _QuietBeneficiaryService(LocalDatabase database) : super(database: database);

  @override
  Future<void> loadBeneficiaries({
    String? query,
    String? categoryFilter,
    bool clearCategoryFilter = false,
  }) async {}
}

class _QuietHealthRecordService extends HealthRecordService {
  _QuietHealthRecordService(LocalDatabase database) : super(database: database);

  @override
  Future<void> loadRecords({
    String? typeFilter,
    bool clearTypeFilter = false,
  }) async {}
}

class _QuietVisitService extends VisitService {
  _QuietVisitService(LocalDatabase database) : super(database: database);

  @override
  Future<void> loadVisits({VisitFilter? filter}) async {}
}

class _QuietMedicineService extends MedicineService {
  _QuietMedicineService(LocalDatabase database) : super(database: database);

  @override
  Future<void> loadRecords({
    String? typeFilter,
    bool clearTypeFilter = false,
  }) async {}
}
