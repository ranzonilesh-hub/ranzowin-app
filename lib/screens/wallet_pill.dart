import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'wallet_screen.dart';

class WalletPill extends StatefulWidget {
  const WalletPill({super.key});

  @override
  State<WalletPill> createState() => _WalletPillState();
}

class _WalletPillState extends State<WalletPill> {
  String? _uid;
  StreamSubscription<User?>? _authSub;
  Stream<DocumentSnapshot>? _walletStream;

  @override
  void initState() {
    super.initState();
    _syncUid(FirebaseAuth.instance.currentUser?.uid);
    _authSub = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (!mounted) return;
      final nextUid = user?.uid;
      if (nextUid == _uid) return;
      setState(() => _syncUid(nextUid));
    });
  }

  void _syncUid(String? uid) {
    _uid = uid;
    _walletStream = uid == null
        ? null
        : FirebaseFirestore.instance.collection('wallets').doc(uid).snapshots();
  }

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot>(
      stream: _walletStream,
      builder: (context, snapshot) {
        final data = snapshot.data?.data() as Map<String, dynamic>?;
        final balance = ((data?['balance'] ?? 0) as num).toInt();

        return GestureDetector(
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const WalletScreen()),
            );
          },
          child: Container(
            margin: const EdgeInsets.only(right: 4),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.red,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.monetization_on,
                  color: Colors.amber,
                  size: 18,
                ),
                const SizedBox(width: 6),
                Text(
                  '$balance',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(Icons.add_circle, color: Colors.white, size: 18),
              ],
            ),
          ),
        );
      },
    );
  }
}

// ===== FILE END =====
