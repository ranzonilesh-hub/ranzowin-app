import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../services/firestore_rest_service.dart';

class AdminCoinGrantScreen extends StatefulWidget {
  const AdminCoinGrantScreen({super.key});

  @override
  State<AdminCoinGrantScreen> createState() => _AdminCoinGrantScreenState();
}

class _AdminCoinGrantScreenState extends State<AdminCoinGrantScreen> {
  final emailController = TextEditingController();
  final gameIdController = TextEditingController();
  final balanceController = TextEditingController();
  final winningsController = TextEditingController();
  final referenceController = TextEditingController();
  bool isLoading = false;
  String? foundUid;
  String? foundName;

  void showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> findPlayer() async {
    final email = emailController.text.trim().toLowerCase();
    final gameId = gameIdController.text.trim();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      showMessage('Sahi email address daalo');
      return;
    }
    if (!RegExp(r'^[0-9]{6,15}$').hasMatch(gameId)) {
      showMessage('Game UID 6 se 15 digits ka hona chahiye');
      return;
    }

    setState(() {
      isLoading = true;
      foundUid = null;
      foundName = null;
    });

    try {
      final db = FirebaseFirestore.instance;
      final rawEmail = emailController.text.trim();
      final emails = <String>{email, rawEmail};
      final candidateNames = <String, String>{};

      if (kIsWeb) {
        final rest = FirestoreRestService();
        for (final collection in ['user_details', 'users', 'profiles']) {
          for (final candidateEmail in emails) {
            final matches = await rest.listCollection(
              collection,
              fieldEquals: {'email': candidateEmail},
              limit: 10,
            );
            for (final match in matches) {
              final fields = rest.decodeFields(
                Map<String, dynamic>.from(match['fields'] as Map),
              );
              candidateNames.putIfAbsent(
                match['id'].toString(),
                () => (fields['fullName'] ?? '').toString(),
              );
            }
          }
        }
      } else {
        for (final collection in ['user_details', 'users', 'profiles']) {
          for (final candidateEmail in emails) {
            final matches = await db
                .collection(collection)
                .where('email', isEqualTo: candidateEmail)
                .limit(10)
                .get();
            for (final match in matches.docs) {
              candidateNames.putIfAbsent(
                match.id,
                () => (match.data()['fullName'] ?? '').toString(),
              );
            }
          }
        }
      }

      if (candidateNames.isEmpty) {
        showMessage('Email se koi player account nahi mila');
        return;
      }

      String? matchedUid;
      String matchedName = '';
      for (final candidate in candidateNames.entries) {
        final Map<String, dynamic>? profileData;
        if (kIsWeb) {
          final rest = FirestoreRestService();
          final profile = await rest.getDocument('profiles/${candidate.key}');
          profileData = profile == null
              ? null
              : rest.decodeFields(
                  Map<String, dynamic>.from(profile['fields'] as Map),
                );
        } else {
          final profile = await db
              .collection('profiles')
              .doc(candidate.key)
              .get();
          profileData = profile.data();
        }
        if (profileData != null && _profileHasGameId(profileData, gameId)) {
          matchedUid = candidate.key;
          matchedName = candidate.value;
          break;
        }
      }
      if (matchedUid == null) {
        showMessage('Email aur Game UID ek hi player ke nahi hain');
        return;
      }

      setState(() {
        foundUid = matchedUid;
        foundName = matchedName;
      });
      showMessage(
        'Player mil gaya: ${foundName?.isNotEmpty == true ? foundName : email}',
      );
    } catch (e) {
      showMessage('Player lookup fail: $e');
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  bool _profileHasGameId(Map<String, dynamic> profile, String gameId) {
    if (profile['gameId']?.toString().trim() == gameId ||
        profile['ffUid']?.toString().trim() == gameId ||
        profile['bgmiId']?.toString().trim() == gameId) {
      return true;
    }

    final games = profile['games'];
    if (games is! Map) return false;
    return games.values.any(
      (game) => game is Map && game['gameId']?.toString().trim() == gameId,
    );
  }

  Future<void> grantCoins() async {
    final uid = foundUid;
    if (uid == null) {
      showMessage('Pehle player verify karo');
      return;
    }

    final balance = int.tryParse(balanceController.text.trim()) ?? 0;
    final winnings = int.tryParse(winningsController.text.trim()) ?? 0;
    final reference = referenceController.text.trim();
    if (balance < 0 || winnings < 0 || (balance == 0 && winnings == 0)) {
      showMessage('Kam se kam ek coin amount 1 ya usse zyada daalo');
      return;
    }
    if (balance > 100000 || winnings > 100000) {
      showMessage('Ek baar mein 1,00,000 se zyada coins nahi de sakte');
      return;
    }
    if (reference.isNotEmpty &&
        (!RegExp(r'^[A-Za-z0-9_-]{4,40}$').hasMatch(reference))) {
      showMessage(
        'UTR/reference 4 se 40 letters, digits, - ya _ ka hona chahiye',
      );
      return;
    }

    setState(() => isLoading = true);
    try {
      final db = FirebaseFirestore.instance;
      final grantId = reference.isNotEmpty
          ? 'manual_$reference'
          : 'manual_${const Uuid().v4()}';
      if (kIsWeb) {
        await FirestoreRestService().grantManualCoins(
          uid: uid,
          balance: balance,
          winnings: winnings,
          grantId: grantId,
          reference: reference.isNotEmpty ? reference : grantId,
        );
      } else {
        await db.runTransaction((tx) async {
          final grantRef = db.collection('wallet_transactions').doc(grantId);
          final existing = await tx.get(grantRef);
          if (existing.exists) {
            throw Exception('Ye UTR/reference pehle use ho chuka hai');
          }

          tx.set(db.collection('wallets').doc(uid), {
            'balance': FieldValue.increment(balance),
            'winnings': FieldValue.increment(winnings),
            'updatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));

          tx.set(grantRef, {
            'uid': uid,
            'type': 'manual_grant',
            'amount': balance + winnings,
            'balanceAdded': balance,
            'winningsAdded': winnings,
            'reference': reference.isNotEmpty ? reference : grantId,
            'grantedBy': 'admin',
            'createdAt': FieldValue.serverTimestamp(),
          });
        });
      }

      showMessage('${balance + winnings} coins grant ho gaye');
      balanceController.clear();
      winningsController.clear();
      referenceController.clear();
    } catch (e) {
      showMessage('Coin grant fail: $e');
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  @override
  void dispose() {
    emailController.dispose();
    gameIdController.dispose();
    balanceController.dispose();
    winningsController.dispose();
    referenceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Manual Coin Grant'),
        backgroundColor: Colors.red,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: emailController,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: 'Player Email',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.email),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: gameIdController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Game UID',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.sports_esports),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: isLoading ? null : findPlayer,
                icon: const Icon(Icons.person_search),
                label: const Text('VERIFY EMAIL + GAME UID'),
              ),
            ),
            if (foundUid != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0x1F10B981),
                  border: Border.all(color: Colors.green),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'Verified player: ${foundName?.isNotEmpty == true ? foundName : emailController.text.trim()}\nUID: $foundUid',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: balanceController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Add Balance Coins',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.account_balance_wallet),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: winningsController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Add Winnings Coins',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.emoji_events),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: referenceController,
                decoration: const InputDecoration(
                  labelText: 'UTR / Reference (optional)',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.receipt_long),
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 50,
                child: ElevatedButton.icon(
                  onPressed: isLoading ? null : grantCoins,
                  icon: const Icon(Icons.add_card),
                  label: const Text(
                    'GRANT COINS',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
