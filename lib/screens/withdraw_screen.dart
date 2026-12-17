import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../services/firestore_rest_service.dart';

class WithdrawScreen extends StatefulWidget {
  const WithdrawScreen({super.key});

  @override
  State<WithdrawScreen> createState() => _WithdrawScreenState();
}

class _WithdrawScreenState extends State<WithdrawScreen> {
  static const int minWithdraw = 50;

  final amountController = TextEditingController(text: '50');
  final upiController = TextEditingController();
  String method = 'upi'; // 'upi' ya 'redeem'
  bool isSubmitting = false;

  void showMsg(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: isError ? Colors.red : Colors.green,
        content: Text(msg),
      ),
    );
  }

  Future<void> submitRequest(int withdrawable) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    final email = FirebaseAuth.instance.currentUser?.email ?? '';
    if (uid == null) return;

    final amount = int.tryParse(amountController.text.trim()) ?? 0;
    final upiId = upiController.text.trim();

    if (amount < minWithdraw) {
      showMsg('Minimum withdrawal $minWithdraw coins hai!', isError: true);
      return;
    }
    if (amount > withdrawable) {
      showMsg(
        'Sirf winning coins withdraw ho sakte hain. Aapke paas $withdrawable hain.',
        isError: true,
      );
      return;
    }
    if (method == 'upi' && (!upiId.contains('@') || upiId.length < 5)) {
      showMsg('Sahi UPI ID likho (jaise: name@okaxis)', isError: true);
      return;
    }

    setState(() => isSubmitting = true);

    try {
      if (kIsWeb) {
        final rest = FirestoreRestService();
        final wallet = await rest
            .getDocument('wallets/$uid')
            .timeout(const Duration(seconds: 12));
        final walletFields = wallet == null
            ? <String, dynamic>{}
            : rest.decodeFields(
                Map<String, dynamic>.from(wallet['fields'] as Map),
              );
        final balance =
            ((walletFields['balance'] ?? 0) as num).toInt();
        final winnings =
            ((walletFields['winnings'] ?? 0) as num).toInt();
        final allowed = winnings < balance ? winnings : balance;
        if (amount > allowed) {
          throw Exception('Itne winning coins nahi hain');
        }
        final id = const Uuid().v4();
        await rest.commitWrites([
          rest.writeDocument(
            'wallets/$uid',
            {
              'balance': balance - amount,
              'winnings': winnings - amount,
              'lastWithdraw': id,
            },
            serverTimestampFields: const ['updatedAt'],
          ),
          rest.writeDocument(
            'withdraw_requests/$id',
            {
              'uid': uid,
              'email': email,
              'amount': amount,
              'winningsUsed': amount,
              'method': method,
              'upiId': method == 'upi'
                  ? upiId
                  : 'Google Play Redeem Code',
              'redeemCode': '',
              'status': 'pending',
            },
            serverTimestampFields: const ['createdAt'],
          ),
        ]).timeout(const Duration(seconds: 15));
      } else {
      final db = FirebaseFirestore.instance;
      final reqRef = db.collection('withdraw_requests').doc();
      final walletRef = db.collection('wallets').doc(uid);

      await db.runTransaction((tx) async {
        final wSnap = await tx.get(walletRef);
        final w = wSnap.data() ?? {};
        final bal = ((w['balance'] ?? 0) as num).toInt();
        final win = ((w['winnings'] ?? 0) as num).toInt();
        final allowed = win < bal ? win : bal;
        if (amount > allowed) {
          throw Exception('Itne winning coins nahi hain');
        }

        tx.update(walletRef, {
          'balance': FieldValue.increment(-amount),
          'winnings': FieldValue.increment(-amount),
          'updatedAt': FieldValue.serverTimestamp(),
          'lastWithdraw': reqRef.id,
        });

        tx.set(reqRef, {
          'uid': uid,
          'email': email,
          'amount': amount,
          'winningsUsed': amount,
          'method': method,
          'upiId': method == 'upi' ? upiId : 'Google Play Redeem Code',
          'redeemCode': '',
          'status': 'pending',
          'createdAt': FieldValue.serverTimestamp(),
        });
      });
      }

      if (mounted) {
        showMsg('Withdrawal request lag gayi! Coins kat gaye hain.');
        Navigator.pop(context);
      }
    } catch (e) {
      showMsg('Error: $e', isError: true);
    } finally {
      if (mounted) setState(() => isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Withdraw / Redeem',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.red,
      ),
      body: StreamBuilder<DocumentSnapshot>(
        stream: uid == null
            ? null
            : FirebaseFirestore.instance
                  .collection('wallets')
                  .doc(uid)
                  .snapshots(),
        builder: (context, snapshot) {
          final data = snapshot.data?.data() as Map<String, dynamic>?;
          final balance = ((data?['balance'] ?? 0) as num).toInt();
          final winnings = ((data?['winnings'] ?? 0) as num).toInt();
          final withdrawable = winnings < balance ? winnings : balance;

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Card(
                  color: Colors.red.shade900,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.account_balance_wallet,
                          color: Colors.amber,
                          size: 36,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Winnings (withdraw ke liye)',
                                style: TextStyle(color: Colors.white70),
                              ),
                              Text(
                                '$withdrawable Coins (\u20B9$withdrawable)',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 24,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Total wallet: $balance coins',
                                style: const TextStyle(
                                  color: Colors.white54,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Sirf tournament jeet ke mile prize coins withdraw ho sakte hain. Deposit kiye coins withdraw nahi hote.',
                  style: TextStyle(color: Colors.grey, fontSize: 12),
                ),
                const SizedBox(height: 20),
                const Text(
                  'Payout Method Chuno:',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: ChoiceChip(
                        label: const SizedBox(
                          width: double.infinity,
                          child: Text(
                            '\u{1F3E6} UPI Transfer',
                            textAlign: TextAlign.center,
                          ),
                        ),
                        selected: method == 'upi',
                        selectedColor: Colors.red,
                        labelStyle: TextStyle(
                          color: method == 'upi'
                              ? Colors.white
                              : Colors.white70,
                          fontWeight: FontWeight.bold,
                        ),
                        onSelected: (_) => setState(() => method = 'upi'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ChoiceChip(
                        label: const SizedBox(
                          width: double.infinity,
                          child: Text(
                            '\u25B6\uFE0F Play Redeem',
                            textAlign: TextAlign.center,
                          ),
                        ),
                        selected: method == 'redeem',
                        selectedColor: Colors.green.shade700,
                        labelStyle: TextStyle(
                          color: method == 'redeem'
                              ? Colors.white
                              : Colors.white70,
                          fontWeight: FontWeight.bold,
                        ),
                        onSelected: (_) => setState(() => method = 'redeem'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                TextField(
                  controller: amountController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Coins (Minimum 50)',
                    helperText: '1 Coin = \u20B91  \u2022  Minimum withdrawal: 50 Coins',
                    prefixIcon: Icon(Icons.currency_rupee),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                if (method == 'upi')
                  TextField(
                    controller: upiController,
                    decoration: const InputDecoration(
                      labelText: 'Aapki UPI ID',
                      hintText: 'example@oksbi / 9876543210@ybl',
                      prefixIcon: Icon(Icons.qr_code),
                      border: OutlineInputBorder(),
                    ),
                  )
                else
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.green.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.green),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.card_giftcard, color: Colors.green),
                        SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Google Play Redeem Code approve hone ke baad aapko Wallet -> Transaction History mein dikhega.',
                            style: TextStyle(fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.red,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: isSubmitting
                        ? null
                        : () => submitRequest(withdrawable),
                    child: isSubmitting
                        ? const CircularProgressIndicator(color: Colors.white)
                        : Text(
                            method == 'upi'
                                ? 'WITHDRAW TO UPI'
                                : 'GET GOOGLE PLAY REDEEM CODE',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
