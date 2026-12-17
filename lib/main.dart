import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import 'app_navigation.dart';
import 'firebase_options.dart';
import 'screens/download_screen.dart';
import 'screens/info_page.dart';
import 'screens/login_screen.dart';
import 'screens/public_support_screen.dart';
import 'screens/role_gate.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  if (!kIsWeb) {
    FirebaseFirestore.instance.settings = const Settings(
      persistenceEnabled: true,
      cacheSizeBytes: 20 * 1024 * 1024,
    );
  }

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    final routes = <String, WidgetBuilder>{
      '/': (_) => const AuthGate(),
      '/download.html': (_) => const DownloadScreen(),
      '/terms': (_) =>
          const InfoPage(title: 'Terms & Conditions', body: LegalTexts.terms),
      '/privacy': (_) =>
          const InfoPage(title: 'Privacy Policy', body: LegalTexts.privacy),
      '/support': (_) => const PublicSupportScreen(),
    };
    final uri = Uri.base;
    final requestedRoute = kIsWeb
        ? (uri.fragment.startsWith('/')
              ? uri.fragment.split('?').first
              : uri.path)
        : '/';

    return MaterialApp(
      navigatorKey: appNavigatorKey,
      debugShowCheckedModeBanner: false,
      title: 'RANZOWIN Tournament',
      initialRoute: routes.containsKey(requestedRoute) ? requestedRoute : '/',
      routes: routes,
      theme: ThemeData(
        colorScheme:
            ColorScheme.fromSeed(
              seedColor: const Color(0xFFDC2626),
              brightness: Brightness.dark,
            ).copyWith(
              primary: const Color(0xFFDC2626),
              secondary: const Color(0xFFF59E0B),
              surface: const Color(0xFF1E0808),
              onSurface: const Color(0xFFF8FAFC),
            ),
        scaffoldBackgroundColor: const Color(0xFF070101),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF100303),
          foregroundColor: Color(0xFFF8FAFC),
          elevation: 0,
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFFDC2626),
            foregroundColor: Colors.white,
          ),
        ),
        inputDecorationTheme: const InputDecorationTheme(
          filled: true,
          fillColor: Color(0xFF0D0303),
          border: OutlineInputBorder(
            borderSide: BorderSide(color: Color(0xFF5C1212)),
          ),
          enabledBorder: OutlineInputBorder(
            borderSide: BorderSide(color: Color(0xFF5C1212)),
          ),
          focusedBorder: OutlineInputBorder(
            borderSide: BorderSide(color: Color(0xFFF59E0B)),
          ),
        ),
        bottomAppBarTheme: const BottomAppBarThemeData(
          color: Color(0xFF100303),
        ),
        useMaterial3: true,
      ),
    );
  }
}

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late final Stream<User?> _authChanges;
  Timer? _authFallbackTimer;
  bool _authTimedOut = false;

  @override
  void initState() {
    super.initState();
    _authChanges = FirebaseAuth.instance.authStateChanges();
    _authFallbackTimer = Timer(const Duration(seconds: 6), () {
      if (mounted) setState(() => _authTimedOut = true);
    });
  }

  @override
  void dispose() {
    _authFallbackTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: _authChanges,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.waiting) {
          _authFallbackTimer?.cancel();
        }
        if (snapshot.connectionState == ConnectionState.waiting) {
          if (_authTimedOut) {
            return const LoginScreen();
          }
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final user = snapshot.data;
        if (user != null) {
          return RoleGate(key: ValueKey(user.uid), user: user);
        }

        return const LoginScreen();
      },
    );
  }
}

// ===== FILE END =====
