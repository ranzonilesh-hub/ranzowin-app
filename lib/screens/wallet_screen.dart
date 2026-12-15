import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'add_coins_screen.dart';
import 'withdraw_screen.dart';

class _Txn {
  final String title;
  final String subtitle;
  final String chipText;
  final Color chipColor;
  final IconData icon;
  final DateTime time;
  final String? copyCode;

  _Txn({
    required this.title,
    required this.subtitle,
    required this.chipText,
    required this.chipColor,
    required this.icon,
    required this.time,
    this.copyCode,
  });
}

class WalletScreen extends StatefulWidget {
  const WalletScreen({super.key});

  @override
  State<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends State<WalletScreen> {
  static const _historyPageSize = 50;
  String? _uid;
  StreamSubscription<User?>? _authSubscription;
  Stream<DocumentSnapshot>? _walletStream;
  Stream<QuerySnapshot<Map<String, dynamic>>>? _depositStream;
  Stream<QuerySnapshot<Map<String, dynamic>>>? _transactionStream;
  Stream<QuerySnapshot<Map<String, dynamic>>>? _withdrawStream;

  final List<QueryDocumentSnapshot<Map<String, dynamic>>> _olderDeposits = [];
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> _olderTransactions =
      [];
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> _olderWithdraws = [];

  bool _hasMoreDeposits = false;
  bool _hasMoreTransactions = false;
  bool _hasMoreWithdraws = false;
  bool _loadingMore = false;

  @override
  void initState() {
    super.initState();
    _uid = FirebaseAuth.instance.currentUser?.uid;
    _updateHistoryStreams();
    _authSubscription = FirebaseAuth.instance.authStateChanges().listen((user) {
      final nextUid = user?.uid;
      if (!mounted || nextUid == _uid) return;
      setState(() {
        _uid = nextUid;
        _updateHistoryStreams();
      });
    });
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  void _updateHistoryStreams() {
    _olderDeposits.clear();
    _olderTransactions.clear();
    _olderWithdraws.clear();
    _hasMoreDeposits = false;
    _hasMoreTransactions = false;
    _hasMoreWithdraws = false;
    _loadingMore = false;

    final uid = _uid;
    if (uid == null) {
      _walletStream = null;
      _depositStream = null;
      _transactionStream = null;
      _withdrawStream = null;
      return;
    }
    final db = FirebaseFirestore.instance;
    _walletStream = db.collection('wallets').doc(uid).snapshots();
    _depositStream = db
        .collection('deposit_requests')
        .where('uid', isEqualTo: uid)
        .orderBy('createdAt', descending: true)
        .limit(_historyPageSize)
        .snapshots();
    _transactionStream = db
        .collection('wallet_transactions')
        .where('uid', isEqualTo: uid)
        .orderBy('createdAt', descending: true)
        .limit(_historyPageSize)
        .snapshots();
    _withdrawStream = db
        .collection('withdraw_requests')
        .where('uid', isEqualTo: uid)
        .orderBy('createdAt', descending: true)
        .limit(_historyPageSize)
        .snapshots();
  }

  List<QueryDocumentSnapshot<Map<String, dynamic>>> _mergeDocs(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> firstPage,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> olderPages,
  ) {
    final byId = <String, QueryDocumentSnapshot<Map<String, dynamic>>>{};
    for (final doc in olderPages) {
      byId[doc.id] = doc;
    }
    for (final doc in firstPage) {
      byId[doc.id] = doc;
    }
    return byId.values.toList();
  }

  Future<void> _loadOlderTransactions({
    required QueryDocumentSnapshot<Map<String, dynamic>>? depCursor,
    required QueryDocumentSnapshot<Map<String, dynamic>>? txCursor,
    required QueryDocumentSnapshot<Map<String, dynamic>>? withCursor,
    required bool canLoadDep,
    required bool canLoadTx,
    required bool canLoadWith,
  }) async {
    final uid = _uid;
    if (uid == null || _loadingMore) return;
    setState(() => _loadingMore = true);
    final db = FirebaseFirestore.instance;

    try {
      final futures = <Future<void>>[];

      if (canLoadDep && depCursor != null) {
        futures.add(
          db
              .collection('deposit_requests')
              .where('uid', isEqualTo: uid)
              .orderBy('createdAt', descending: true)
              .startAfterDocument(depCursor)
              .limit(_historyPageSize)
              .get()
              .then((snap) {
                _olderDeposits.addAll(snap.docs);
                _hasMoreDeposits = snap.docs.length == _historyPageSize;
              }),
        );
      }

      if (canLoadTx && txCursor != null) {
        futures.add(
          db
              .collection('wallet_transactions')
              .where('uid', isEqualTo: uid)
              .orderBy('createdAt', descending: true)
              .startAfterDocument(txCursor)
              .limit(_historyPageSize)
              .get()
              .then((snap) {
                _olderTransactions.addAll(snap.docs);
                _hasMoreTransactions = snap.docs.length == _historyPageSize;
              }),
        );
      }

      if (canLoadWith && withCursor != null) {
        futures.add(
          db
              .collection('withdraw_requests')
              .where('uid', isEqualTo: uid)
              .orderBy('createdAt', descending: true)
              .startAfterDocument(withCursor)
              .limit(_historyPageSize)
              .get()
              .then((snap) {
                _olderWithdraws.addAll(snap.docs);
                _hasMoreWithdraws = snap.docs.length == _historyPageSize;
              }),
        );
      }

      await Future.wait(futures);
      if (!mounted) return;
      setState(() => _loadingMore = false);
    } catch (error) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Older transactions could not be loaded: $error')),
      );
    }
  }

  String formatDateTime(DateTime d) {
    final hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final minute = d.minute.toString().padLeft(2, '0');
    final period = d.hour >= 12 ? 'PM' : 'AM';
    return '${d.day}/${d.month}/${d.year}  $hour:$minute $period';
  }

  List<_Txn> buildItems(
    List<QueryDocumentSnapshot> deposits,
    List<QueryDocumentSnapshot> joins,
    List<QueryDocumentSnapshot> withdraws,
  ) {
    final items = <_Txn>[];

    for (final d in deposits) {
      final m = d.data() as Map<String, dynamic>;
      final status = (m['status'] ?? '').toString();
      final amount = ((m['amount'] ?? 0) as num).toInt();
      final addedCoins = m['coins'] ?? amount;
      final utr = (m['utr'] ?? '').toString();
      final time = (m['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now();

      Color chipColor = Colors.amber;
      String chipText = 'PENDING';
      String title = '₹$amount Add Request';

      if (status == 'approved') {
        chipColor = Colors.green;
        chipText = 'ADDED';
        title = '+$addedCoins coins';
      } else if (status == 'rejected') {
        chipColor = Colors.red;
        chipText = 'REJECTED';
      }

      items.add(
        _Txn(
          title: title,
          subtitle: 'UTR: $utr\n${formatDateTime(time)}',
          chipText: chipText,
          chipColor: chipColor,
          icon: Icons.add,
          time: time,
        ),
      );
    }

    for (final w in withdraws) {
      final m = w.data() as Map<String, dynamic>;
      final status = (m['status'] ?? 'pending').toString();
      final amount = ((m['amount'] ?? 0) as num).toInt();
      final method = (m['method'] ?? 'upi').toString();
      final upiId = (m['upiId'] ?? '').toString();
      final redeemCode = (m['redeemCode'] ?? '').toString();
      final time = (m['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now();

      Color chipColor = Colors.amber.shade800;
      String chipText = 'PENDING';
      String title =
          '-$amount coins (${method == 'redeem' ? 'Play Code' : 'UPI'})';
      String sub = method == 'upi'
          ? 'UPI: $upiId\n${formatDateTime(time)}'
          : 'Google Play Redeem Code\n${formatDateTime(time)}';

      if (status == 'approved') {
        chipColor = Colors.green;
        chipText = 'SUCCESS';
        if (method == 'redeem' && redeemCode.isNotEmpty) {
          sub = 'Code: $redeemCode (Tap copy icon)\n${formatDateTime(time)}';
        }
      } else if (status == 'rejected') {
        chipColor = Colors.red;
        chipText = 'REFUNDED';
        title = '+$amount coins (Withdraw Rejected)';
      }

      items.add(
        _Txn(
          title: title,
          subtitle: sub,
          chipText: chipText,
          chipColor: chipColor,
          icon: method == 'redeem'
              ? Icons.card_giftcard
              : Icons.account_balance,
          time: time,
          copyCode: (status == 'approved' && redeemCode.isNotEmpty)
              ? redeemCode
              : null,
        ),
      );
    }

    for (final j in joins) {
      final m = j.data() as Map<String, dynamic>;
      final type = (m['type'] ?? 'join').toString();
      final amount = ((m['amount'] ?? 0) as num).toInt();
      final tName = (m['tournamentName'] ?? '').toString();
      final time = (m['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now();

      String title = '-$amount coins';
      String prefix = 'Join';
      String chipText = 'JOINED';
      Color chipColor = Colors.blueGrey;
      IconData icon = Icons.sports_esports;

      if (type == 'prize') {
        title = '+$amount coins';
        prefix = 'Prize';
        chipText = 'PRIZE';
        chipColor = Colors.green;
        icon = Icons.emoji_events;
      } else if (type == 'refund') {
        title = '+$amount coins';
        prefix = 'Refund';
        chipText = 'REFUNDED';
        chipColor = Colors.orange.shade800;
        icon = Icons.replay;
      }

      items.add(
        _Txn(
          title: title,
          subtitle: '$prefix: $tName\n${formatDateTime(time)}',
          chipText: chipText,
          chipColor: chipColor,
          icon: icon,
          time: time,
        ),
      );
    }

    items.sort((a, b) => b.time.compareTo(a.time));
    return items;
  }

  @override
  Widget build(BuildContext context) {
    final uid = _uid;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Wallet',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.red,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          StreamBuilder<DocumentSnapshot>(
            stream: _walletStream,
            builder: (context, snapshot) {
              final data = snapshot.data?.data() as Map<String, dynamic>?;
              final balance = ((data?['balance'] ?? 0) as num).toInt();

              return Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFFB71C1C), Color(0xFF3E0A0A)],
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'RANZOWIN Coins',
                      style: TextStyle(color: Colors.white70),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Icon(
                          Icons.monetization_on,
                          color: Colors.amber,
                          size: 36,
                        ),
                        const SizedBox(width: 10),
                        Text(
                          '$balance',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 40,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      '1 Coin = ₹1  •  Min Withdraw: ₹50',
                      style: TextStyle(color: Colors.amber),
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 50,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.red,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const AddCoinsScreen(),
                        ),
                      );
                    },
                    icon: const Icon(Icons.add),
                    label: const Text(
                      'ADD COINS',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: SizedBox(
                  height: 50,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green.shade700,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const WithdrawScreen(),
                        ),
                      );
                    },
                    icon: const Icon(Icons.currency_rupee),
                    label: const Text(
                      'WITHDRAW',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 26),
          const Text(
            'Transaction History',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          if (uid != null)
            StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              key: ValueKey(uid),
              stream: _depositStream,
              builder: (context, depSnap) {
                return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: _transactionStream,
                  builder: (context, joinSnap) {
                    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                      stream: _withdrawStream,
                      builder: (context, withSnap) {
                        final depFirst = depSnap.data?.docs ?? [];
                        final txFirst = joinSnap.data?.docs ?? [];
                        final withFirst = withSnap.data?.docs ?? [];

                        final canLoadDep = _olderDeposits.isEmpty
                            ? depFirst.length == _historyPageSize
                            : _hasMoreDeposits;
                        final canLoadTx = _olderTransactions.isEmpty
                            ? txFirst.length == _historyPageSize
                            : _hasMoreTransactions;
                        final canLoadWith = _olderWithdraws.isEmpty
                            ? withFirst.length == _historyPageSize
                            : _hasMoreWithdraws;

                        final depCursor = _olderDeposits.isNotEmpty
                            ? _olderDeposits.last
                            : (depFirst.isNotEmpty ? depFirst.last : null);
                        final txCursor = _olderTransactions.isNotEmpty
                            ? _olderTransactions.last
                            : (txFirst.isNotEmpty ? txFirst.last : null);
                        final withCursor = _olderWithdraws.isNotEmpty
                            ? _olderWithdraws.last
                            : (withFirst.isNotEmpty ? withFirst.last : null);

                        final items = buildItems(
                          _mergeDocs(depFirst, _olderDeposits),
                          _mergeDocs(txFirst, _olderTransactions),
                          _mergeDocs(withFirst, _olderWithdraws),
                        );
                        final hasMore =
                            (canLoadDep && depCursor != null) ||
                            (canLoadTx && txCursor != null) ||
                            (canLoadWith && withCursor != null);

                        void loadMore() => _loadOlderTransactions(
                          depCursor: depCursor,
                          txCursor: txCursor,
                          withCursor: withCursor,
                          canLoadDep: canLoadDep,
                          canLoadTx: canLoadTx,
                          canLoadWith: canLoadWith,
                        );

                        if (items.isEmpty) {
                          return Column(
                            children: [
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 20),
                                child: Text(
                                  'Abhi koi transaction nahi hai.',
                                  style: TextStyle(color: Colors.grey),
                                ),
                              ),
                              if (hasMore)
                                TextButton(
                                  onPressed: _loadingMore ? null : loadMore,
                                  child: Text(
                                    _loadingMore
                                        ? 'Loading...'
                                        : 'Load older transactions',
                                  ),
                                ),
                            ],
                          );
                        }

                        return Column(
                          children: [
                            for (final t in items)
                              Card(
                                margin: const EdgeInsets.only(bottom: 8),
                                child: ListTile(
                                  leading: CircleAvatar(
                                    backgroundColor: Colors.red,
                                    child: Icon(t.icon, color: Colors.white),
                                  ),
                                  title: Text(
                                    t.title,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  subtitle: Text(t.subtitle),
                                  isThreeLine: true,
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (t.copyCode != null)
                                        IconButton(
                                          icon: const Icon(
                                            Icons.copy,
                                            color: Colors.green,
                                          ),
                                          tooltip: 'Copy Redeem Code',
                                          onPressed: () {
                                            Clipboard.setData(
                                              ClipboardData(text: t.copyCode!),
                                            );
                                            ScaffoldMessenger.of(
                                              context,
                                            ).showSnackBar(
                                              const SnackBar(
                                                content: Text(
                                                  'Redeem Code copy ho gaya!',
                                                ),
                                              ),
                                            );
                                          },
                                        ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: t.chipColor,
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                        ),
                                        child: Text(
                                          t.chipText,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            if (hasMore)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 8,
                                ),
                                child: TextButton(
                                  onPressed: _loadingMore ? null : loadMore,
                                  child: Text(
                                    _loadingMore
                                        ? 'Loading...'
                                        : 'Load older transactions',
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                    );
                  },
                );
              },
            ),
        ],
      ),
    );
  }
}
// END OF FILE
