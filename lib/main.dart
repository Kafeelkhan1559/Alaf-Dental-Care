import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'models/user_role.dart';
import 'screens/login_screen.dart';
import 'screens/patients_screen.dart';
import 'screens/role_selection_screen.dart';
import 'theme/app_theme.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Lock to portrait mode
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  // Transparent status bar
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
    ),
  );

  // Initialize Firebase with error handling
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (e) {
    debugPrint('❌ Firebase initialization failed: $e');
  }

  runApp(const MedFlowApp());
}

class MedFlowApp extends StatelessWidget {
  const MedFlowApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Alaf Dental Care',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.theme,
      initialRoute: '/',
      onGenerateRoute: (settings) {
        switch (settings.name) {
          case '/':
            return MaterialPageRoute(
                builder: (_) => const RoleSelectionScreen());

          case '/login/doctor':
            return MaterialPageRoute(
                builder: (_) => LoginScreen(role: UserRole.doctor));

          case '/login/admin':
            return MaterialPageRoute(
                builder: (_) => LoginScreen(role: UserRole.admin));

          // Both Doctor and Admin land on PatientsScreen after login
          case '/doctor-dashboard':
          case '/admin-dashboard':
          case '/patients':
            return MaterialPageRoute(
                builder: (_) => const PatientsScreen());

          default:
            return MaterialPageRoute(
                builder: (_) => const RoleSelectionScreen());
        }
      },
    );
  }
}
