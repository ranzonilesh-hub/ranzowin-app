import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../services/firestore_rest_service.dart';
import '../services/notification_service.dart';
import '../services/registration_coordinator.dart';
import 'admin_create_tournament_screen.dart';
import 'ban_gate.dart';
import 'player_home_screen.dart';

// Login ke baad user ka role dekhta hai aur sahi screen kholta hai
class RoleGate extends StatefulWidget {
  final User user;
  const RoleGate({super.key, required this.user});

  @override
  State<RoleGate> createState() => _RoleGateState();
}

class _RoleGateState extends State<RoleGate> {
  late Future<String> roleFuture;

  @override
  void initState() {
    super.initState();
    roleFuture = getRole();
    NotificationService.init();

    // Register screen upar khuli ho to use band kar do
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    });
  }

  Future<String> getRole() async {
    await RegistrationCoordinator.waitIfPending();

    if (kIsWeb) {
      final rest = FirestoreRestService();
      final userDoc = await rest
          .getDocument('users/${widget.user.uid}')
          .timeout(const Duration(seconds: 12));

      if (userDoc == null) {
        await rest
            .commitWrites([
              rest.writeDocument(
                'users/${widget.user.uid}',
                {
                  'email': widget.user.email ?? '',
                  'role': 'player',
                },
                serverTimestampFields: const ['createdAt'],
              ),
            ])
            .timeout(const Duration(seconds: 12));
        return 'player';
      }

      final role = userDoc['fields']?['role']?['stringValue'];
      return role is String ? role : 'player';
    }

    final ref = FirebaseFirestore.instance
        .collection('users')
        .doc(widget.user.uid);
    final doc = await ref.get();

    if (!doc.exists) {
      // Naya user: by default player banega
      // merge: true isliye ki Register screen ka data overwrite na ho
      await ref.set({
        'email': widget.user.email,
        'role': 'player',
        'createdAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      return 'player';
    }

    return (doc.data()?['role'] ?? 'player').toString();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String>(
      future: roleFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        if (snapshot.hasError) {
          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Error: ${snapshot.error}'),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: () => FirebaseAuth.instance.signOut(),
                      child: const Text('Logout'),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        if (snapshot.data == 'admin') {
          return const AdminCreateTournamentScreen();
        }

        // Player: pehle ban check, phir normal home
        return const BanGate(child: PlayerHomeScreen());
      },
    );
  }
}

// ===== FILE END =====
