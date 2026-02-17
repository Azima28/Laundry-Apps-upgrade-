import 'package:flutter/material.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dashboard.dart';
import 'screens/orders/pesan.dart';
import 'screens/orders/tambah_item.dart';
import 'screens/orders/tambah_item_gosok.dart';
import 'screens/orders/pesan_gosok.dart';
import 'screens/history/history.dart';
import 'screens/history/history_gosok.dart';
import 'screens/history/history_mesin_cuci.dart';
import 'screens/history/history_pengering.dart';
import 'screens/auth/login_screen.dart';
import 'screens/admin/admin_dashboard.dart';
import 'screens/settings/settings_screen.dart';
import 'screens/admin/printer_settings_screen.dart';
import 'screens/admin/payment_settings_screen.dart';
import 'screens/admin/laundry_settings_screen.dart';
import 'screens/auth/check_role.dart';
import 'screens/machines/mesin_cuci_screen.dart';
import 'services/machine_status_service.dart';
import 'services/notification_service.dart';
import 'screens/machines/mesin_pengering_screen.dart';
import 'database/models/database_helper.dart';
import 'transactions/user_repository.dart';
import 'utils/globals.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize database (do not delete existing data)
  await DatabaseHelper.instance.database;
  // Initialize local notifications
  try {
    await NotificationService.instance.init();
  } catch (_) {}
  // Start global machine status polling service
  await MachineStatusService.instance.start();
  // Cleanup any stuck 'Sended' activation records older than 30 mins
  try {
    await DatabaseHelper.instance.cleanupStuckUsageRecords();
  } catch (_) {}

  // Check login status
  final prefs = await SharedPreferences.getInstance();
  final userId = prefs.getInt('user_id');

  runApp(MyApp(isLoggedIn: userId != null));
}

class MyApp extends StatelessWidget {
  final bool isLoggedIn;
  const MyApp({super.key, this.isLoggedIn = false});

  Future<bool> _checkAdminAccess() async {
    final prefs = await SharedPreferences.getInstance();
    final userId = prefs.getInt('user_id');
    if (userId == null) return false;

    final userRepo = UserRepository();
    final user = await userRepo.getUserById(userId);
    return user?.role == 'admin';
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Laundry App',
      scaffoldMessengerKey: Globals.scaffoldMessengerKey,
      initialRoute: isLoggedIn ? '/check_role' : '/',
      routes: {
        '/': (context) => LoginScreen(),
        '/check_role': (context) => CheckRolePage(),
        '/dashboard': (context) => DashboardPage(),
        '/admin_dashboard': (context) => AdminDashboard(),
        '/pesan': (context) => PesanPage(),
        '/pesan_gosok': (context) => PesanGosokPage(),
        '/tambah_item': (context) => FutureBuilder(
          future: _checkAdminAccess(),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return Scaffold(body: Center(child: CircularProgressIndicator()));
            }
            if (snapshot.data == true) {
              return TambahItemScreen();
            }
            // Redirect to dashboard if not admin
            WidgetsBinding.instance.addPostFrameCallback((_) {
              Navigator.of(context).pushReplacementNamed('/dashboard');
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Akses ditolak: Hanya untuk admin')),
              );
            });
            return Container();
          },
        ),
        '/tambah_item_gosok': (context) => FutureBuilder(
          future: _checkAdminAccess(),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return Scaffold(body: Center(child: CircularProgressIndicator()));
            }
            if (snapshot.data == true) {
              return TambahItemGosokScreen();
            }
            // Redirect to dashboard if not admin
            WidgetsBinding.instance.addPostFrameCallback((_) {
              Navigator.of(context).pushReplacementNamed('/dashboard');
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Akses ditolak: Hanya untuk admin')),
              );
            });
            return Container();
          },
        ),
        '/history': (context) => HistoryPage(),
        '/history_gosok': (context) => HistoryGosokPage(),
        '/history_mesin_cuci': (context) => const HistoryMesinCuciPage(),
        '/history_pengering': (context) => const HistoryPengeringPage(),
        '/mesin': (context) => FutureBuilder(
          future: _checkAdminAccess(),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return Scaffold(body: Center(child: CircularProgressIndicator()));
            }
            if (snapshot.data == true) {
              return const MesinCuciScreen();
            }
            // Redirect to dashboard if not admin
            WidgetsBinding.instance.addPostFrameCallback((_) {
              Navigator.of(context).pushReplacementNamed('/dashboard');
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Akses ditolak: Hanya untuk admin')),
              );
            });
            return Container();
          },
        ),
        '/mesin_pengering': (context) => FutureBuilder(
          future: _checkAdminAccess(),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return Scaffold(body: Center(child: CircularProgressIndicator()));
            }
            if (snapshot.data == true) {
              return const MesinPengeringScreen();
            }
            // Redirect to dashboard if not admin
            WidgetsBinding.instance.addPostFrameCallback((_) {
              Navigator.of(context).pushReplacementNamed('/dashboard');
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Akses ditolak: Hanya untuk admin')),
              );
            });
            return Container();
          },
        ),
        '/settings': (context) => SettingsScreen(),
        '/laundry_settings': (context) => const LaundrySettingsScreen(),
        '/printer_settings': (context) => PrinterSettingsScreen(),
        '/payment_settings': (context) => PaymentSettingsScreen(),
      },
    );
  }
}
