import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'payment_config.dart';

class AdminDepositsScreen extends StatefulWidget {
  const AdminDepositsScreen({super.key});

  @override
  State<AdminDepositsScreen> createState() => _AdminDepositsScreenState();
}

class _AdminDepositsScreenState extends State<AdminDepositsScreen> {
  static const _pageSize = 100;
  // true = Approve dabate hi seedha coins (popup ke bina)
  bool quick = false;
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _pendingDepositsStream;

  @override
  void initState() {
    super.initState();
    _pendingDepositsStream = FirebaseFirestore.instance
        .collection('deposit_requests')
        .where('status', isEqualTo: 'pending')
        .limit(_pageSize)
        .snapshots();
  }

  String rupees(int paise) {
    final r = paise ~/ 100;
    final p = (paise % 100).toString().padLeft(2, '0');
    return '$r.$p';
  }

  String timeAgo(DateTime? t) {
    if (t == null) return '';
    final mins = DateTime.now().difference(t).inMinutes;
    if (mins < 1) return 'abhi abhi';
    if (mins < 60) return '$mins minute pehle';
    final hours = mins ~/ 60;
    if (hours < 24) return '$hours ghante pehle';
    return '${hours ~/ 24} din pehle';
  }

  Future<void> approve(QueryDocumentSnapshot doc) async {
    final messenger = ScaffoldMessenger.of(context);
    final data = doc.data() as Map<String, dynamic>;
    final amount = ((data['amount'] ?? 0) as num).toInt();
    final payPaise = ((data['payPaise'] ?? amount * 100) as num).toInt();
    final utr = (data['utr'] ?? '').toString();
    final bonus = PaymentConfig.depositBonus(amount);
    final coins = PaymentConfig.depositCoins(amount);

    if (!quick) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Approve karein?'),
          content: Text(
            'Pehle apne bank ya UPI app mein check karo:\n\n'
            'UTR: $utr\n'
            'Rakam: ₹${rupees(payPaise)}\n\n'
            'Paisa aa gaya ho tabhi Approve karo. '
            '$amount base coins + $bonus bonus coins = $coins coins '
            'player ke wallet mein jud jayenge.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Approve'),
            ),
          ],
        ),
      );
      if (confirm != true) return;
    }

    try {
      await FirebaseFirestore.instance.runTransaction((tx) async {
        final snap = await tx.get(doc.reference);
        final d = snap.data() as Map<String, dynamic>?;

        if (d == null || d['status'] != 'pending') {
          throw Exception('Ye request pehle hi process ho chuki hai');
        }

        final uid = d['uid'].toString();
        final amt = ((d['amount'] ?? 0) as num).toInt();
        final bonus = PaymentConfig.depositBonus(amt);
        final c = PaymentConfig.depositCoins(amt);

        tx.set(
          FirebaseFirestore.instance.collection('wallets').doc(uid),
          {
            'balance': FieldValue.increment(c),
            'updatedAt': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        );

        tx.set(
          FirebaseFirestore.instance
              .collection('wallet_transactions')
              .doc('deposit_$utr'),
          {
            'uid': uid,
            'type': 'deposit',
            'amount': c,
            'baseCoins': amt,
            'bonus': bonus,
            'utr': utr,
            'createdAt': FieldValue.serverTimestamp(),
          },
        );

        tx.update(doc.reference, {
          'status': 'approved',
          'coins': c,
          'baseCoins': amt,
          'bonus': bonus,
          'processedAt': FieldValue.serverTimestamp(),
        });
      });

      messenger.showSnackBar(
        SnackBar(content: Text('$coins coins add ho gaye')),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  Future<void> reject(QueryDocumentSnapshot doc) async {
    final messenger = ScaffoldMessenger.of(context);

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reject karein?'),
        content: const Text(
          'Ye request reject ho jayegi aur player ko coins nahi milenge.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Reject', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await doc.reference.update({
        'status': 'rejected',
        'processedAt': FieldValue.serverTimestamp(),
      });
      messenger.showSnackBar(
        const SnackBar(content: Text('Request reject kar di')),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Wallet Requests',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.red,
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _pendingDepositsStream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final docs = [...(snapshot.data?.docs ?? [])];
          docs.sort((a, b) {
            final ta = (a.data()['createdAt'] as Timestamp?)?.toDate() ??
                DateTime.now();
            final tb = (b.data()['createdAt'] as Timestamp?)?.toDate() ??
                DateTime.now();
            return ta.compareTo(tb);
          });

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Seedha approve (popup ke bina)'),
                subtitle: const Text(
                  'Pehle bank mein paisa check kar lo. Ye on karne par Approve dabate hi coins chale jayenge.',
                  style: TextStyle(fontSize: 12),
                ),
                value: quick,
                activeThumbColor: Colors.red,
                onChanged: (v) => setState(() => quick = v),
              ),
              const Divider(),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  '${docs.length} pending request${docs.length == 1 ? '' : 's'}',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (docs.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 40),
                  child: Center(child: Text('Koi pending request nahi hai')),
                ),
              for (final doc in docs)
                Builder(builder: (context) {
                  final m = doc.data();
                  final amount = ((m['amount'] ?? 0) as num).toInt();
                  final payPaise =
                      ((m['payPaise'] ?? amount * 100) as num).toInt();
                  final utr = (m['utr'] ?? '').toString();
                  final createdAt = (m['createdAt'] as Timestamp?)?.toDate();

                  return Card(
                    margin: const EdgeInsets.only(bottom: 12),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Bank statement mein ye rakam dhundo',
                            style: TextStyle(color: Colors.grey, fontSize: 12),
                          ),
                          Text(
                            '₹${rupees(payPaise)}',
                            style: const TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.bold,
                              color: Colors.amber,
                            ),
                          ),
                          Text(
                            '→ ${PaymentConfig.depositCoins(amount)} coins '
                            '($amount + ${PaymentConfig.depositBonus(amount)} bonus)',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(child: Text('UTR: $utr')),
                              IconButton(
                                icon: const Icon(Icons.copy, size: 18),
                                tooltip: 'UTR copy karo',
                                onPressed: () async {
                                  await Clipboard.setData(
                                    ClipboardData(text: utr),
                                  );
                                  if (!context.mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('UTR copy ho gayi'),
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                          Text(
                            'Email: ${m['email'] ?? ''}',
                            style: const TextStyle(color: Colors.grey),
                          ),
                          if (createdAt != null)
                            Text(
                              timeAgo(createdAt),
                              style: const TextStyle(color: Colors.grey),
                            ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: () => reject(doc),
                                  child: const Text('REJECT'),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.green,
                                    foregroundColor: Colors.white,
                                  ),
                                  onPressed: () => approve(doc),
                                  child: const Text('APPROVE'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                }),
            ],
          );
        },
      ),
    );
  }
}

// ===== FILE END =====