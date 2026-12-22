import 'package:asha_mobile/database/local_database.dart';
import 'package:asha_mobile/models/household_model.dart';
import 'package:asha_mobile/screens/households/household_form_screen.dart';
import 'package:asha_mobile/screens/login_screen.dart';
import 'package:asha_mobile/services/household_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  testWidgets('LoginScreen validates empty fields and short password',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: LoginScreen()),
    );

    expect(find.text('ASHA Connect'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);

    await tester.tap(find.text('Sign in'));
    await tester.pump();

    expect(find.text('Mobile number or ASHA ID is required'), findsOneWidget);
    expect(find.text('Please enter your password'), findsOneWidget);
  });

  testWidgets('HouseholdFormScreen validates and saves a household via service',
      (WidgetTester tester) async {
    late LocalDatabase testDb;
    late HouseholdService householdService;

    await tester.runAsync(() async {
      testDb = LocalDatabase.forTesting();
      await testDb.initWithFactory(
        factory: databaseFactoryFfi,
        path: inMemoryDatabasePath,
      );
      householdService = HouseholdService(database: testDb);
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<HouseholdService>.value(
        value: householdService,
        child: const MaterialApp(
          home: HouseholdFormScreen(
            defaultWard: '3',
            defaultLocalBody: 'Sample Panchayat',
          ),
        ),
      ),
    );

    // Submitting empty form shows validation errors.
    await tester.ensureVisible(find.text('Save Household'));
    await tester.tap(find.text('Save Household'));
    await tester.pump();
    expect(find.text('Head of household is required'), findsOneWidget);
    expect(find.text('Address is required'), findsOneWidget);

    // Fill valid household details and save.
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Head of household *'),
      'Sita Devi',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Contact number (optional)'),
      '9876543210',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'House name / Address *'),
      '15 River Road',
    );

    await tester.ensureVisible(find.text('Save Household'));
    await tester.tap(find.text('Save Household'));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 250));
    });
    await tester.pump();

    late List<HouseholdModel> saved;
    late int pendingCount;
    await tester.runAsync(() async {
      saved = await testDb.getHouseholds();
      pendingCount = await testDb.getPendingSyncCount();
      await testDb.close();
    });

    expect(saved.length, 1);
    expect(saved.first.headName, 'Sita Devi');
    expect(saved.first.ward, '3');
    expect(saved.first.contactNumber, '9876543210');
    expect(pendingCount, 1);
  });
}
