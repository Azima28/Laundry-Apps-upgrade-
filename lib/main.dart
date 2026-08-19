import 'dart:io';
import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'dashboard.dart';
import 'utils/app_colors.dart';
import 'screens/orders/desktop_pos_screen.dart';
import 'screens/orders/pesan.dart';
import 'screens/orders/tambah_item.dart';
import 'screens/orders/tambah_item_gosok.dart';
import 'screens/orders/pesan_gosok.dart';
import 'screens/orders/restock_screen.dart';
import 'screens/history/history.dart';
import 'screens/history/history_gosok.dart';
import 'screens/history/history_mesin_cuci.dart';
import 'screens/history/history_pengering.dart';
import 'screens/auth/login_screen.dart';
import 'screens/customers/customer_screen.dart';
import 'screens/admin/admin_dashboard.dart';
import 'screens/settings/settings_screen.dart';
import 'screens/admin/printer_settings_screen.dart';
import 'screens/admin/payment_settings_screen.dart';
import 'screens/admin/laundry_settings_screen.dart';
import 'screens/admin/hubungi_pelanggan_screen.dart';
import 'screens/admin/pengeluaran_screen.dart';
import 'screens/history/global_history_screen.dart';
import 'screens/auth/check_role.dart';
import 'screens/auth/setup_wizard_screen.dart';
import 'screens/machines/mesin_cuci_screen.dart';
import 'services/machine_status_service.dart';
import 'services/notification_service.dart';
import 'screens/machines/mesin_pengering_screen.dart';
import 'database/models/database_helper.dart';
import 'database/models/user_model.dart';
import 'transactions/user_repository.dart';
import 'utils/globals.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';
import 'package:flutter/foundation.dart';
import 'utils/error_boundary.dart';

void main() async {
  WidgetsBinding widgetsBinding = WidgetsFlutterBinding.ensureInitialized();
  FlutterNativeSplash.preserve(widgetsBinding: widgetsBinding);

  // Initialize SQLite FFI for desktop platforms (Windows, Linux, macOS)
  if (!kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }

  // Initialize Indonesian date formatting locale
  try {
    await initializeDateFormatting('id_ID', null);
  } catch (e) {
    debugPrint('Locale id_ID initialization warning: $e');
  }

  // Error boundary protection
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    debugPrint('UNCAUGHT_FLUTTER_ERROR: ${details.exceptionAsString()}');
  };

  PlatformDispatcher.instance.onError = (Object exception, StackTrace stackTrace) {
    debugPrint('UNCAUGHT_ASYNC_ERROR: $exception');
    return true; // prevent crash
  };

  ErrorWidget.builder = (FlutterErrorDetails details) {
    return CustomErrorScreen(details: details);
  };

  // 1. Jalankan tugas KRITIS secara paralel (Database & SharedPreferences)
  // Ini mempercepat startup karena tidak saling menunggu
  final initResults = await Future.wait([
    DatabaseHelper.instance.database,
    SharedPreferences.getInstance(),
  ]);

  final prefs = initResults[1] as SharedPreferences;
  final bool isSetupCompleted = prefs.getBool('is_setup_completed') ?? false;
  final userId = prefs.getInt('user_id');
  final bool adminExists = await UserRepository().checkAdminExists();

  String initialRoute;
  if (!isSetupCompleted || !adminExists) {
    initialRoute = '/setup_wizard';
  } else if (userId != null) {
    initialRoute = '/check_role';
  } else {
    initialRoute = '/';
  }

  // 2. Tampilkan UI secepat mungkin
  runApp(MyApp(initialRoute: initialRoute));

  // 3. Jalankan tugas NON-KRITIS di background SETELAH UI muncul
  // User tidak akan merasa loading karena ini jalan di belakang layar
  WidgetsBinding.instance.addPostFrameCallback((_) async {
    // Hilangkan splash screen
    FlutterNativeSplash.remove();

    // Inisialisasi notifikasi
    try {
      await NotificationService.instance.init();
    } catch (_) {}

    // Jalankan service status mesin
    try {
      await MachineStatusService.instance.start();
    } catch (_) {}

    // Cleanup data sampah/stuck (dilakukan terakhir agar tidak mengganggu)
    try {
      await DatabaseHelper.instance.cleanupStuckUsageRecords();
    } catch (_) {}
  });
}

class MyApp extends StatelessWidget {
  final String initialRoute;
  const MyApp({super.key, required this.initialRoute});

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
      title: 'Laundry POS Pro',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: AppColors.primary,
          primary: AppColors.primary,
          secondary: AppColors.secondary,
          surface: AppColors.surface,
        ),
        scaffoldBackgroundColor: AppColors.background,
        visualDensity: VisualDensity.adaptivePlatformDensity,
        appBarTheme: const AppBarTheme(
          backgroundColor: AppColors.surface,
          foregroundColor: AppColors.textPrimary,
          elevation: 0,
          centerTitle: false,
        ),
        cardTheme: CardThemeData(
          elevation: 1,
          color: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: AppColors.border),
          ),
        ),
      ),
      scaffoldMessengerKey: Globals.scaffoldMessengerKey,
      initialRoute: initialRoute,
      routes: {
        '/': (context) => LoginScreen(),
        '/setup_wizard': (context) => const SetupWizardScreen(),
        '/check_role': (context) => CheckRolePage(),
        '/dashboard': (context) {
          final user = ModalRoute.of(context)?.settings.arguments as UserModel?;
          return DashboardPage(user: user);
        },
        '/admin_dashboard': (context) => const AdminDashboard(),
        '/pos': (context) => const DesktopPosScreen(),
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
        '/customers': (context) => const CustomerScreen(),
        '/hubungi_pelanggan': (context) => const HubungiPelangganScreen(),
        '/pengeluaran': (context) => const PengeluaranScreen(),
        '/global_history': (context) => const GlobalHistoryScreen(),
        '/restock': (context) => const RestockScreen(),
      },
    );
  }
}
