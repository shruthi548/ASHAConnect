import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'core/app_theme.dart';
import 'core/constants.dart';
import 'models/user_model.dart';
import 'screens/home_shell.dart';
import 'screens/login_screen.dart';
import 'services/auth_service.dart';
import 'services/beneficiary_service.dart';
import 'services/health_record_service.dart';
import 'services/household_service.dart';
import 'services/medicine_service.dart';
import 'services/sync_service.dart';
import 'services/visit_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AshaConnectApp());
}

class AshaConnectApp extends StatelessWidget {
  const AshaConnectApp({
    super.key,
    this.authService,
    this.householdService,
    this.beneficiaryService,
    this.healthRecordService,
    this.visitService,
    this.medicineService,
  });

  final AuthService? authService;
  final HouseholdService? householdService;
  final BeneficiaryService? beneficiaryService;
  final HealthRecordService? healthRecordService;
  final VisitService? visitService;
  final MedicineService? medicineService;

  @override
  Widget build(BuildContext context) {
    final resolvedAuth = authService ?? AuthService();

    return MultiProvider(
      providers: [
        Provider<AuthService>.value(value: resolvedAuth),
        ChangeNotifierProvider<HouseholdService>(
          create: (_) => householdService ?? HouseholdService(),
        ),
        ChangeNotifierProvider<BeneficiaryService>(
          create: (_) => beneficiaryService ?? BeneficiaryService(),
        ),
        ChangeNotifierProvider<HealthRecordService>(
          create: (_) => healthRecordService ?? HealthRecordService(),
        ),
        ChangeNotifierProvider<VisitService>(
          create: (_) => visitService ?? VisitService(),
        ),
        ChangeNotifierProvider<MedicineService>(
          create: (_) => medicineService ?? MedicineService(),
        ),
        ChangeNotifierProvider<SyncService>(
          create: (_) => SyncService(authService: resolvedAuth),
        ),
      ],
      child: MaterialApp(
        title: AppConstants.appName,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        home: _SessionGate(authService: resolvedAuth),
      ),
    );
  }
}

/// Checks encrypted secure storage on launch.
/// - If this device already has a valid authenticated session, opens the app
///   directly so the worker can keep working offline.
/// - Otherwise, shows the login screen (no offline bypass on unregistered devices).
class _SessionGate extends StatefulWidget {
  const _SessionGate({required this.authService});

  final AuthService authService;

  @override
  State<_SessionGate> createState() => _SessionGateState();
}

class _SessionGateState extends State<_SessionGate> {
  late final Future<UserModel?> _sessionFuture;

  @override
  void initState() {
    super.initState();
    _sessionFuture = widget.authService.restoreOfflineSession();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<UserModel?>(
      future: _sessionFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final user = snapshot.data;
        if (user != null) {
          return HomeShell(user: user);
        }

        return LoginScreen(authService: widget.authService);
      },
    );
  }
}
