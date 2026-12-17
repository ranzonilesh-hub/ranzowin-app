import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'dart:async';

import '../services/ban_service.dart';
import '../services/device_service.dart';

// Login ke baad ke screens ko is se lapetna hai.
// Player ban hai to "Account band hai" dikhegi, nahi to normal app.
class BanGate extends StatefulWidget {
  final Widget child;
  const BanGate({super.key, required this.child});

  @override
  State<BanGate> createState() => _BanGateState();
}

class _BanGateState extends State<BanGate> {
  bool? banned;

  @override
  void initState() {
    super.initState();
    check();
  }

  Future<void> check() async {
    try {
      final registerFuture = DeviceService.register()
          .timeout(const Duration(seconds: 3))
          .catchError((_) {});
      final banFuture = BanService.isCurrentUserBanned().timeout(
        Duration(seconds: kIsWeb ? 8 : 12),
      );
      await registerFuture;
      final b = await banFuture;
      if (mounted) setState(() => banned = b);
    } catch (_) {
      if (mounted) setState(() => banned = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (banned == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (banned == true) return const BannedScreen();
    return widget.child;
  }
}

class BannedScreen extends StatelessWidget {
  const BannedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.block, color: Colors.red, size: 90),
              const SizedBox(height: 20),
              const Text(
                'Account band hai',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              const Text(
                'Rules todne ki wajah se is account ko band kar diya gaya hai. '
                'Tum tournament join ya deposit nahi kar sakte. '
                'Galti lagti hai to admin se sampark karo.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey),
              ),
              const SizedBox(height: 28),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () => FirebaseAuth.instance.signOut(),
                  child: const Text(
                    'LOGOUT',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ===== FILE END =====
