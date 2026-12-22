import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'models/app_config.dart';
import 'screens/login_screen.dart';
import 'screens/patients_screen.dart';
import 'screens/public_consent_signing_page.dart';
import 'theme/app_theme.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppConfig.loadCurrent();

  // Allow both portrait and landscape orientations
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);

  // Transparent status bar
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
    ),
  );

  final initialUser = await _initializeServicesAndRestoreUser();
  runApp(ClinicAssistantApp(initialUser: initialUser));
}

Future<User?> _initializeServicesAndRestoreUser() async {
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );

    return await FirebaseAuth.instance.authStateChanges().first.timeout(
          const Duration(seconds: 4),
          onTimeout: () => FirebaseAuth.instance.currentUser,
        );
  } catch (e) {
    debugPrint('Firebase initialization failed: $e');
    return null;
  }
}

class ClinicAssistantApp extends StatelessWidget {
  const ClinicAssistantApp({
    super.key,
    this.initialUser,
  });

  final User? initialUser;
  Future<void> get initialization => Future<void>.value();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConfig.current.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.theme,
      home: AuthGate(initialUser: initialUser),
      onGenerateRoute: (settings) {
        final publicConsentRoute = _publicConsentRoute(settings);
        if (publicConsentRoute != null) return publicConsentRoute;

        switch (settings.name) {
          case '/':
          case '/login':
            return MaterialPageRoute(builder: (_) => const LoginScreen());

          case '/patients':
            return MaterialPageRoute(builder: (_) => const PatientsScreen());

          default:
            return MaterialPageRoute(builder: (_) => const LoginScreen());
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
        builder: (_) => const LoginScreen(),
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
          // Show the consent form immediately while Firebase initializes
          // for a smooth, non-blocking UX.
          return PublicConsentSigningPage(
            userUid: userUid,
            consentId: consentId,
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

class AuthGate extends StatelessWidget {
  const AuthGate({super.key, this.initialUser});

  final User? initialUser;

  @override
  Widget build(BuildContext context) {
    if (Firebase.apps.isEmpty) {
      return const LoginScreen();
    }

    return StreamBuilder<User?>(
      initialData: initialUser,
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, authSnapshot) {
        if (authSnapshot.hasData && authSnapshot.data != null) {
          return const PatientsScreen();
        }

        return const LoginScreen();
      },
    );
  }
}
