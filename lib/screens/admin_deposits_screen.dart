import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/firestore_rest_service.dart';
import 'payment_config.dart';

class _DepositRequest {
  final String id;
  final Map<String, dynamic> data;
  final Future<void> Function() onApprove;
  final Future<void> Function() onReject;

  const _DepositRequest({
    required this.id,
    required this.data,
    required this.onApprove,
    required this.onReject,
  });
}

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
  final List<Map<String, dynamic>> _webDeposits = [];
  Timer? _webRefreshTimer;
  bool _webLoading = false;
  String? _webError;

  @override
  void initState() {
    super.initState();
    if (kIsWeb) {
      _loadWebDeposits();
      _webRefreshTimer = Timer.periodic(
        const Duration(seconds: 20),
        (_) => _loadWebDeposits(),
      );
    } else {
      _pendingDepositsStream = FirebaseFirestore.instance
          .collection('deposit_requests')
          .where('status', isEqualTo: 'pending')
          .limit(_pageSize)
          .snapshots();
    }
  }

  @override
  void dispose() {
    _webRefreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadWebDeposits() async {
    if (!mounted || _webLoading) return;
    setState(() => _webLoading = true);
    try {
      final rest = FirestoreRestService();
      final rows = await rest
          .listCollection(
            'deposit_requests',
            fieldEquals: const {'status': 'pending'},
            orderBy: 'createdAt',
            descending: true,
            limit: _pageSize,
          )
          .timeout(const Duration(seconds: 15));
      final deposits = rows.map((row) {
        final fields = rest.decodeFields(
          Map<String, dynamic>.from(row['fields'] as Map),
        );
        fields['id'] = row['id'].toString();
        return fields;
      }).toList();
      if (!mounted) return;
      setState(() {
        _webDeposits
          ..clear()
          ..addAll(deposits);
        _webError = null;
        _webLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _webError = error.toString();
        _webLoading = false;
      });
    }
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

  void showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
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

        tx.set(FirebaseFirestore.instance.collection('wallets').doc(uid), {
          'balance': FieldValue.increment(c),
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));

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

  Future<void> approveWeb(String requestId, Map<String, dynamic> data) async {
    final amount = ((data['amount'] ?? 0) as num).toInt();
    final payPaise = ((data['payPaise'] ?? amount * 100) as num).toInt();
    final bonus = PaymentConfig.depositBonus(amount);
    final coins = PaymentConfig.depositCoins(amount);
    if (!quick) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Approve karein?'),
          content: Text(
            'Pehle apne bank ya UPI app mein check karo:\n\n'
            'UTR: ${data['utr'] ?? requestId}\n'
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
      await FirestoreRestService()
          .approveDepositRequest(requestId, bonus: bonus)
          .timeout(const Duration(seconds: 15));
      await _loadWebDeposits();
      showMessage('$coins coins add ho gaye');
    } catch (error) {
      showMessage('Error: $error');
    }
  }

  Future<void> rejectWeb(String requestId) async {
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
      await FirestoreRestService()
          .rejectDepositRequest(requestId)
          .timeout(const Duration(seconds: 15));
      await _loadWebDeposits();
      showMessage('Request reject kar di');
    } catch (error) {
      showMessage('Error: $error');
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
      body: kIsWeb ? _buildWebBody() : _buildNativeBody(),
    );
  }

  Widget _buildWebBody() {
    if (_webLoading && _webDeposits.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_webError != null && _webDeposits.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Deposit requests load nahi ho payi: $_webError'),
              TextButton(
                onPressed: _loadWebDeposits,
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    final requests = _webDeposits.map((data) {
      final id = data['id'].toString();
      return _DepositRequest(
        id: id,
        data: data,
        onApprove: () => approveWeb(id, data),
        onReject: () => rejectWeb(id),
      );
    }).toList();

    return RefreshIndicator(
      onRefresh: _loadWebDeposits,
      child: _buildRequestList(requests),
    );
  }

  Widget _buildNativeBody() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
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
          final ta =
              (a.data()['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now();
          final tb =
              (b.data()['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now();
          return ta.compareTo(tb);
        });
        final requests = docs
            .map(
              (doc) => _DepositRequest(
                id: doc.id,
                data: doc.data(),
                onApprove: () => approve(doc),
                onReject: () => reject(doc),
              ),
            )
            .toList();
        return _buildRequestList(requests);
      },
    );
  }

  Widget _buildRequestList(List<_DepositRequest> requests) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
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
          onChanged: (value) => setState(() => quick = value),
        ),
        const Divider(),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(
            '${requests.length} pending request${requests.length == 1 ? '' : 's'}',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
        ),
        if (requests.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: Center(child: Text('Koi pending request nahi hai')),
          ),
        for (final request in requests) _buildRequestCard(request),
      ],
    );
  }

  Widget _buildRequestCard(_DepositRequest request) {
    final data = request.data;
    final amount = ((data['amount'] ?? 0) as num).toInt();
    final payPaise = ((data['payPaise'] ?? amount * 100) as num).toInt();
    final utr = (data['utr'] ?? request.id).toString();
    final createdAt = switch (data['createdAt']) {
      Timestamp value => value.toDate(),
      DateTime value => value,
      _ => null,
    };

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
                    await Clipboard.setData(ClipboardData(text: utr));
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('UTR copy ho gayi')),
                    );
                  },
                ),
              ],
            ),
            Text(
              'Email: ${data['email'] ?? ''}',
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
                    onPressed: request.onReject,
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
                    onPressed: request.onApprove,
                    child: const Text('APPROVE'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ===== FILE END =====
