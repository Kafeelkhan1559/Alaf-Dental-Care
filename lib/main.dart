import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:gap/gap.dart';
import 'package:google_fonts/google_fonts.dart';

import 'models/app_config.dart';
import 'models/user_role.dart';
import 'screens/login_screen.dart';
import 'screens/patients_screen.dart';
import 'screens/public_consent_signing_page.dart';
import 'services/clinic_service.dart';
import 'theme/app_theme.dart';
import 'firebase_options.dart';
import 'widgets/clinic_logo.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppConfig.loadCurrent();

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

  runApp(ClinicAssistantApp(initialization: _initializeServices()));
}

Future<void> _initializeServices() async {
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (e) {
    debugPrint('Firebase initialization failed: $e');
  }
}

class ClinicAssistantApp extends StatelessWidget {
  const ClinicAssistantApp({
    super.key,
    required this.initialization,
  });

  final Future<void> initialization;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConfig.current.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.theme,
      home: StartupSplash(initialization: initialization),
      onGenerateRoute: (settings) {
        final publicConsentRoute = _publicConsentRoute(settings);
        if (publicConsentRoute != null) return publicConsentRoute;

        switch (settings.name) {
          case '/':
            return MaterialPageRoute(
                builder: (_) => LoginScreen(role: UserRole.doctor));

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
            return MaterialPageRoute(builder: (_) => const PatientsScreen());

          default:
            return MaterialPageRoute(
                builder: (_) => LoginScreen(role: UserRole.doctor));
        }
      },
    );
  }

  Route<dynamic>? _publicConsentRoute(RouteSettings settings) {
    final routeName = settings.name;
    if (routeName == null || !routeName.contains('/consent')) {
      return null;
    }

    final uri = Uri.parse(routeName);
    final consentSegmentIndex = uri.pathSegments.indexOf('consent');
    final userUid = uri.queryParameters['userUid'] ??
        uri.queryParameters['user'] ??
        _pathSegmentAfter(uri, consentSegmentIndex);
    final consentId = uri.queryParameters['consentId'] ??
        uri.queryParameters['formId'] ??
        _pathSegmentAfter(uri, consentSegmentIndex + 1);

    if (userUid == null ||
        userUid.isEmpty ||
        consentId == null ||
        consentId.isEmpty) {
      return MaterialPageRoute(
        settings: settings,
        builder: (_) => LoginScreen(role: UserRole.doctor),
      );
    }

    return MaterialPageRoute(
      settings: settings,
      builder: (_) => PublicConsentBootstrap(
        initialization: initialization,
        userUid: userUid,
        consentId: consentId,
      ),
    );
  }

  String? _pathSegmentAfter(Uri uri, int index) {
    if (index < 0) return null;
    final nextIndex = index + 1;
    if (nextIndex >= uri.pathSegments.length) return null;
    return uri.pathSegments[nextIndex];
  }
}

class PublicConsentBootstrap extends StatelessWidget {
  const PublicConsentBootstrap({
    super.key,
    required this.initialization,
    required this.userUid,
    required this.consentId,
  });

  final Future<void> initialization;
  final String userUid;
  final String consentId;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: initialization,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        if (snapshot.hasError) {
          return const Scaffold(
            body: Center(child: Text('Unable to load consent form')),
          );
        }

        return PublicConsentSigningPage(
          userUid: userUid,
          consentId: consentId,
        );
      },
    );
  }
}

class StartupSplash extends StatelessWidget {
  const StartupSplash({
    super.key,
    required this.initialization,
  });

  final Future<void> initialization;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: initialization,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.done) {
          final user = _currentFirebaseUser();
          if (user != null) {
            return _AuthenticatedStartup(userUid: user.uid);
          }
          return LoginScreen(role: UserRole.doctor);
        }

        return const _AnimatedSplashContent(message: 'Preparing workspace');
      },
    );
  }

  User? _currentFirebaseUser() {
    try {
      return FirebaseAuth.instance.currentUser;
    } on FirebaseException {
      return null;
    }
  }
}

class _AuthenticatedStartup extends StatelessWidget {
  const _AuthenticatedStartup({required this.userUid});

  final String userUid;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<AppConfig>(
      future: ClinicService.loadAppConfig(userId: userUid),
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const _AnimatedSplashContent(message: 'Loading clinic setup');
        }

        return const PatientsScreen();
      },
    );
  }
}

class _AnimatedSplashContent extends StatelessWidget {
  const _AnimatedSplashContent({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [
              Color(0xFFEFFBFB),
              AppTheme.background,
              Colors.white,
            ],
            stops: [0, 0.52, 1],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ClinicLogo(
                  size: 132,
                  animated: true,
                  imagePath: AppConfig.current.clinicLogoPath,
                )
                    .animate(onPlay: (controller) => controller.repeat())
                    .scale(
                      begin: const Offset(0.96, 0.96),
                      end: const Offset(1.04, 1.04),
                      duration: 900.ms,
                      curve: Curves.easeInOut,
                    )
                    .then()
                    .scale(
                      begin: const Offset(1.04, 1.04),
                      end: const Offset(0.96, 0.96),
                      duration: 900.ms,
                      curve: Curves.easeInOut,
                    ),
                const Gap(26),
                Text(
                  AppConfig.current.appName,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    color: AppTheme.primaryDark,
                    letterSpacing: 0,
                  ),
                ).animate().fadeIn(duration: 400.ms),
                const Gap(8),
                Text(
                  AppConfig.current.clinicName,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textSecondary,
                    letterSpacing: 0,
                  ),
                ).animate().fadeIn(duration: 400.ms),
                const Gap(16),
                SizedBox(
                  width: 108,
                  child: LinearProgressIndicator(
                    minHeight: 3,
                    borderRadius: BorderRadius.circular(999),
                    backgroundColor: AppTheme.primaryBorder,
                    color: AppTheme.primary,
                  ),
                ),
                const Gap(14),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textMuted,
                    letterSpacing: 0,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
