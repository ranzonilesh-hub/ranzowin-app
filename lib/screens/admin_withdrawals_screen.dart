import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/firestore_rest_service.dart';

class AdminWithdrawalsScreen extends StatefulWidget {
  const AdminWithdrawalsScreen({super.key});

  @override
  State<AdminWithdrawalsScreen> createState() => _AdminWithdrawalsScreenState();
}

class _AdminWithdrawalsScreenState extends State<AdminWithdrawalsScreen> {
  static const _pageSize = 100;
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _withdrawalsStream;
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> _olderWithdrawals =
      [];
  bool _hasMore = false;
  bool _loadingMore = false;
  final List<Map<String, dynamic>> _webWithdrawals = [];
  bool _webLoading = false;
  Timer? _webRefreshTimer;

  @override
  void initState() {
    super.initState();
    if (kIsWeb) {
      _loadWebWithdrawals();
      _webRefreshTimer = Timer.periodic(
        const Duration(seconds: 20),
        (_) => _loadWebWithdrawals(),
      );
      return;
    }
    _withdrawalsStream = FirebaseFirestore.instance
        .collection('withdraw_requests')
        .orderBy('createdAt', descending: true)
        .limit(_pageSize)
        .snapshots();
  }

  @override
  void dispose() {
    _webRefreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadWebWithdrawals() async {
    if (!mounted || _webLoading) return;
    setState(() => _webLoading = true);
    try {
      final rows = await FirestoreRestService()
          .listCollection(
            'withdraw_requests',
            orderBy: 'createdAt',
            descending: true,
            limit: 100,
          )
          .timeout(const Duration(seconds: 15));
      if (!mounted) return;
      setState(() {
        _webWithdrawals
          ..clear()
          ..addAll(rows);
        _webLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _webLoading = false);
      showMsg('Error: $e');
    }
  }

  Future<void> _loadMore(
    QueryDocumentSnapshot<Map<String, dynamic>> cursor,
  ) async {
    if (_loadingMore) return;
    setState(() => _loadingMore = true);
    try {
      final page = await FirebaseFirestore.instance
          .collection('withdraw_requests')
          .orderBy('createdAt', descending: true)
          .startAfterDocument(cursor)
          .limit(_pageSize)
          .get();
      if (!mounted) return;
      setState(() {
        _olderWithdrawals.addAll(page.docs);
        _hasMore = page.docs.length == _pageSize;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
      showMsg('Error: $e');
    }
  }

  void showMsg(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> approveWebRequest(
    BuildContext context,
    Map<String, dynamic> row,
  ) async {
    final data = FirestoreRestService().decodeFields(
      Map<String, dynamic>.from(row['fields'] as Map),
    );
    final method = (data['method'] ?? 'upi').toString();
    final amount = ((data['amount'] ?? 0) as num).toInt();
    final upiId = (data['upiId'] ?? '').toString();
    final codeCtrl = TextEditingController();
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          method == 'redeem'
              ? 'Send Play Redeem Code'
              : 'Approve UPI Withdraw?',
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Amount: ₹$amount'),
            const SizedBox(height: 8),
            if (method == 'upi')
              Text(
                'UPI ID: $upiId\n\nPehle UPI app se ₹$amount bhej dein, phir Approve dabayein.',
              )
            else
              TextField(
                controller: codeCtrl,
                decoration: const InputDecoration(
                  labelText: 'Enter Google Play Redeem Code',
                  border: OutlineInputBorder(),
                ),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
            child: const Text('Approve', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    if (method == 'redeem' && codeCtrl.text.trim().isEmpty) {
      showMsg('Redeem Code likhna zaroori hai!');
      return;
    }
    try {
      await FirestoreRestService()
          .approveWithdrawalRequest(
            row['id'].toString(),
            redeemCode: method == 'redeem' ? codeCtrl.text.trim() : '',
          )
          .timeout(const Duration(seconds: 15));
      await _loadWebWithdrawals();
      showMsg('Request approve ho gayi');
    } catch (error) {
      showMsg('Error: $error');
    }
  }

  Future<void> rejectWebRequest(
    BuildContext context,
    Map<String, dynamic> row,
  ) async {
    final data = FirestoreRestService().decodeFields(
      Map<String, dynamic>.from(row['fields'] as Map),
    );
    final amount = ((data['amount'] ?? 0) as num).toInt();
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reject & Refund Coins?'),
        content: Text(
          'Player ke wallet mein $amount coins wapas chale jayenge.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Back'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text(
              'Reject & Refund',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    try {
      await FirestoreRestService()
          .rejectWithdrawalRequest(row['id'].toString())
          .timeout(const Duration(seconds: 15));
      await _loadWebWithdrawals();
      showMsg('Reject ho gayi, coins wapas ho gaye');
    } catch (error) {
      showMsg('Error: $error');
    }
  }

  Future<void> approveRequest(
    BuildContext context,
    QueryDocumentSnapshot doc,
  ) async {
    final data = doc.data() as Map<String, dynamic>;
    final method = (data['method'] ?? 'upi').toString();
    final amount = ((data['amount'] ?? 0) as num).toInt();
    final upiId = (data['upiId'] ?? '').toString();
    final codeCtrl = TextEditingController();

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          method == 'redeem'
              ? 'Send Play Redeem Code'
              : 'Approve UPI Withdraw?',
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Amount: \u20B9$amount'),
            const SizedBox(height: 8),
            if (method == 'upi')
              Text(
                'UPI ID: $upiId\n\nPehle UPI app se \u20B9$amount bhej dein, phir Approve dabayein.',
              )
            else
              TextField(
                controller: codeCtrl,
                decoration: const InputDecoration(
                  labelText: 'Enter Google Play Redeem Code',
                  hintText: 'XXXX-XXXX-XXXX-XXXX',
                  border: OutlineInputBorder(),
                ),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Approve', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm != true) return;
    if (!mounted) return;
    if (method == 'redeem' && codeCtrl.text.trim().isEmpty) {
      showMsg('Redeem Code likhna zaroori hai!');
      return;
    }

    try {
      await FirebaseFirestore.instance.runTransaction((tx) async {
        final snap = await tx.get(doc.reference);
        final cur = snap.data() as Map<String, dynamic>?;
        if (cur == null || cur['status'] != 'pending') {
          throw Exception('Ye request pehle hi process ho chuki hai');
        }
        tx.update(doc.reference, {
          'status': 'approved',
          'redeemCode': method == 'redeem' ? codeCtrl.text.trim() : '',
          'approvedAt': FieldValue.serverTimestamp(),
        });
      });
      if (!mounted) return;
      showMsg('Request approve ho gayi');
    } catch (e) {
      if (!mounted) return;
      showMsg('Error: $e');
    }
  }

  Future<void> rejectAndRefund(
    BuildContext context,
    QueryDocumentSnapshot doc,
  ) async {
    final data = doc.data() as Map<String, dynamic>;
    final uid = (data['uid'] ?? '').toString();
    final amount = ((data['amount'] ?? 0) as num).toInt();

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reject & Refund Coins?'),
        content: Text(
          'Player ke wallet mein $amount coins wapas chale jayenge.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Back'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Reject & Refund',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      final db = FirebaseFirestore.instance;
      await db.runTransaction((tx) async {
        final snap = await tx.get(doc.reference);
        final cur = snap.data() as Map<String, dynamic>?;
        if (cur == null || cur['status'] != 'pending') {
          throw Exception('Ye request pehle hi process ho chuki hai');
        }
        final winUsed = ((cur['winningsUsed'] ?? 0) as num).toInt();

        tx.update(doc.reference, {
          'status': 'rejected',
          'rejectedAt': FieldValue.serverTimestamp(),
        });

        tx.set(db.collection('wallets').doc(uid), {
          'balance': FieldValue.increment(amount),
          'winnings': FieldValue.increment(winUsed),
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      });
      if (!mounted) return;
      showMsg('Reject ho gayi, coins wapas ho gaye');
    } catch (e) {
      if (!mounted) return;
      showMsg('Error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Withdrawal Requests',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.red,
      ),
      body: kIsWeb
          ? (_webLoading && _webWithdrawals.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _loadWebWithdrawals,
                    child: _webWithdrawals.isEmpty
                        ? ListView(
                            children: const [
                              SizedBox(height: 180),
                              Center(
                                child: Text('Koi withdrawal request nahi hai'),
                              ),
                            ],
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.all(16),
                            itemCount: _webWithdrawals.length,
                            itemBuilder: (context, index) {
                              final row = _webWithdrawals[index];
                              final rest = FirestoreRestService();
                              final d = rest.decodeFields(
                                Map<String, dynamic>.from(row['fields'] as Map),
                              );
                              final amount = ((d['amount'] ?? 0) as num)
                                  .toInt();
                              final method = (d['method'] ?? 'upi').toString();
                              final upiId = (d['upiId'] ?? '').toString();
                              final status = (d['status'] ?? 'pending')
                                  .toString();
                              final email = (d['email'] ?? '').toString();
                              final redeemCode = (d['redeemCode'] ?? '')
                                  .toString();
                              return Card(
                                margin: const EdgeInsets.only(bottom: 12),
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '₹$amount • ${method == 'redeem' ? 'Play Code' : 'UPI'}',
                                        style: const TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      Text(
                                        'Player: $email',
                                        style: const TextStyle(
                                          color: Colors.grey,
                                        ),
                                      ),
                                      if (method == 'upi')
                                        Text(
                                          'UPI ID: $upiId',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      if (status == 'approved' &&
                                          redeemCode.isNotEmpty)
                                        Text(
                                          'Sent Code: $redeemCode',
                                          style: const TextStyle(
                                            color: Colors.green,
                                          ),
                                        ),
                                      if (status == 'pending') ...[
                                        const SizedBox(height: 10),
                                        Row(
                                          children: [
                                            Expanded(
                                              child: OutlinedButton(
                                                onPressed: () =>
                                                    rejectWebRequest(
                                                      context,
                                                      row,
                                                    ),
                                                style: OutlinedButton.styleFrom(
                                                  foregroundColor: Colors.red,
                                                ),
                                                child: const Text(
                                                  'Reject & Refund',
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: ElevatedButton(
                                                onPressed: () =>
                                                    approveWebRequest(
                                                      context,
                                                      row,
                                                    ),
                                                style: ElevatedButton.styleFrom(
                                                  backgroundColor: Colors.green,
                                                  foregroundColor: Colors.white,
                                                ),
                                                child: Text(
                                                  method == 'redeem'
                                                      ? 'Send Code'
                                                      : 'Mark Paid',
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                  ))
          : StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: _withdrawalsStream,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(child: Text('Error: ${snapshot.error}'));
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final firstPage = snapshot.data!.docs;
                final byId =
                    <String, QueryDocumentSnapshot<Map<String, dynamic>>>{};
                for (final doc in firstPage) {
                  byId[doc.id] = doc;
                }
                for (final doc in _olderWithdrawals) {
                  byId.putIfAbsent(doc.id, () => doc);
                }
                final docs = byId.values.toList();
                if (docs.isEmpty) {
                  return const Center(
                    child: Text('Koi withdrawal request nahi hai'),
                  );
                }
                final cursor = _olderWithdrawals.isNotEmpty
                    ? _olderWithdrawals.last
                    : (firstPage.isNotEmpty ? firstPage.last : null);
                final canLoadMore =
                    cursor != null &&
                    (_olderWithdrawals.isEmpty
                        ? firstPage.length == _pageSize
                        : _hasMore);

                return ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: docs.length + (canLoadMore ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (canLoadMore && index == docs.length) {
                      return Center(
                        child: TextButton(
                          onPressed: _loadingMore
                              ? null
                              : () => _loadMore(cursor),
                          child: Text(
                            _loadingMore
                                ? 'Loading withdrawals...'
                                : 'Load more withdrawals',
                          ),
                        ),
                      );
                    }
                    final doc = docs[index];
                    final d = doc.data();
                    final amount = ((d['amount'] ?? 0) as num).toInt();
                    final method = (d['method'] ?? 'upi').toString();
                    final upiId = (d['upiId'] ?? '').toString();
                    final status = (d['status'] ?? 'pending').toString();
                    final email = (d['email'] ?? '').toString();
                    final redeemCode = (d['redeemCode'] ?? '').toString();

                    return Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  '\u20B9$amount  \u2022  ${method == 'redeem' ? 'Play Code' : 'UPI'}',
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Chip(
                                  label: Text(
                                    status.toUpperCase(),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                    ),
                                  ),
                                  backgroundColor: status == 'approved'
                                      ? Colors.green
                                      : status == 'rejected'
                                      ? Colors.red
                                      : Colors.orange.shade800,
                                ),
                              ],
                            ),
                            Text(
                              'Player: $email',
                              style: const TextStyle(color: Colors.grey),
                            ),
                            if (method == 'upi')
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'UPI ID: $upiId',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.copy, size: 18),
                                    onPressed: () {
                                      Clipboard.setData(
                                        ClipboardData(text: upiId),
                                      );
                                      showMsg('UPI ID Copy ho gayi');
                                    },
                                  ),
                                ],
                              ),
                            if (status == 'approved' && redeemCode.isNotEmpty)
                              Text(
                                'Sent Code: $redeemCode',
                                style: const TextStyle(color: Colors.green),
                              ),
                            if (status == 'pending') ...[
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: Colors.red,
                                      ),
                                      onPressed: () =>
                                          rejectAndRefund(context, doc),
                                      child: const Text('Reject & Refund'),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: ElevatedButton(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: Colors.green,
                                        foregroundColor: Colors.white,
                                      ),
                                      onPressed: () =>
                                          approveRequest(context, doc),
                                      child: Text(
                                        method == 'redeem'
                                            ? 'Send Code'
                                            : 'Mark Paid',
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
    );
  }
}
