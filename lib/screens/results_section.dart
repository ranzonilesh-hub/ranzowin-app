import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

class ResultsSection extends StatefulWidget {
  final String tournamentId;
  final bool isAdmin;

  const ResultsSection({
    super.key,
    required this.tournamentId,
    required this.isAdmin,
  });

  @override
  State<ResultsSection> createState() => _ResultsSectionState();
}

class _ResultsSectionState extends State<ResultsSection> {
  final Map<String, TextEditingController> positionControllers = {};
  final Map<String, TextEditingController> killControllers = {};
  final Map<String, TextEditingController> prizeControllers = {};
  late Stream<QuerySnapshot> _entriesStream;
  bool isSaving = false;
  bool isPaying = false;

  @override
  void initState() {
    super.initState();
    _entriesStream = _buildEntriesStream();
  }

  @override
  void didUpdateWidget(covariant ResultsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tournamentId != widget.tournamentId) {
      _entriesStream = _buildEntriesStream();
    }
  }

  Stream<QuerySnapshot> _buildEntriesStream() {
    return FirebaseFirestore.instance
        .collection('tournaments')
        .doc(widget.tournamentId)
        .collection('entries')
        .orderBy('joinedAt')
        .snapshots();
  }

  TextEditingController controllerFor(
    Map<String, TextEditingController> map,
    String id,
    String initial,
  ) {
    return map.putIfAbsent(id, () => TextEditingController(text: initial));
  }

  @override
  void dispose() {
    for (final c in positionControllers.values) {
      c.dispose();
    }
    for (final c in killControllers.values) {
      c.dispose();
    }
    for (final c in prizeControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  void showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  // ===== Result (rank, kills, prize coins) save karo =====
  Future<void> saveResults(List<QueryDocumentSnapshot> docs) async {
    final batch = FirebaseFirestore.instance.batch();
    int count = 0;

    for (final d in docs) {
      final data = d.data() as Map<String, dynamic>;
      final name = (data['inGameName'] ?? '').toString();

      final positionText = positionControllers[d.id]?.text.trim() ?? '';
      if (positionText.isEmpty) continue;

      final position = int.tryParse(positionText);
      final kills = int.tryParse(killControllers[d.id]?.text.trim() ?? '') ?? 0;
      final prize =
          int.tryParse(prizeControllers[d.id]?.text.trim() ?? '') ?? 0;

      if (position == null || position < 1) {
        showMessage('$name ka Rank sahi number mein likho');
        return;
      }
      if (prize < 0 || prize > 1000000) {
        showMessage('$name ke prize coins 0 se 10,00,000 ke beech likho');
        return;
      }

      final update = <String, dynamic>{'position': position, 'kills': kills};

      // Jis player ko prize mil chuka hai, uska prize badalna nahi hai
      if (data['prizePaid'] != true) {
        update['prizeCoins'] = prize;
      }

      if (data['leaderboardAggregated'] != true) {
        update['leaderboardAggregated'] = true;
        final uid = d.id;
        final inGameName = (data['inGameName'] ?? '').toString();
        batch.set(
          FirebaseFirestore.instance.collection('leaderboards').doc(uid),
          {
            'matches': FieldValue.increment(1),
            'wins': FieldValue.increment(position == 1 ? 1 : 0),
            'kills': FieldValue.increment(kills),
            'name': inGameName,
            'updatedAt': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        );
      }

      batch.update(d.reference, update);
      count++;
    }

    if (count == 0) {
      showMessage('Kam se kam ek player ka Rank likho');
      return;
    }

    batch.update(
      FirebaseFirestore.instance
          .collection('tournaments')
          .doc(widget.tournamentId),
      {'status': 'completed'},
    );

    setState(() => isSaving = true);

    try {
      await batch.commit();
      showMessage('Result save ho gaya!');
    } catch (e) {
      showMessage('Error: $e');
    } finally {
      if (mounted) setState(() => isSaving = false);
    }
  }

  // ===== Prize coins wallet mein do =====
  Future<void> payPrizes(List<QueryDocumentSnapshot> docs) async {
    final payable = <QueryDocumentSnapshot>[];
    int total = 0;

    for (final d in docs) {
      final m = d.data() as Map<String, dynamic>;
      final prize = ((m['prizeCoins'] ?? 0) as num).toInt();
      if (prize > 0 && m['prizePaid'] != true) {
        payable.add(d);
        total += prize;
      }
    }

    if (payable.isEmpty) {
      showMessage(
        'Koi prize baaki nahi hai. Pehle Rank, Kills aur Prize likh ke SAVE RESULTS dabao.',
      );
      return;
    }

    final lines = payable
        .map((d) {
          final m = d.data() as Map<String, dynamic>;
          return '${m['inGameName'] ?? ''}: ${m['prizeCoins']} coins';
        })
        .join('\n');

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Prize coins dein?'),
        content: SingleChildScrollView(
          child: Text(
            '$lines\n\nKul: $total coins\n\n'
            'Ye coins turant player ke wallet mein chale jayenge aur wapas nahi liye ja sakte.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Prize do'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    setState(() => isPaying = true);

    try {
      final db = FirebaseFirestore.instance;

      final tSnap = await db
          .collection('tournaments')
          .doc(widget.tournamentId)
          .get();
      final tName = (tSnap.data()?['name'] ?? '').toString();
      final shortName = tName.length > 60 ? tName.substring(0, 60) : tName;

      // Ek batch mein 150 players tak (har player ke 3 kaam)
      for (int i = 0; i < payable.length; i += 150) {
        final end = i + 150 > payable.length ? payable.length : i + 150;
        final chunk = payable.sublist(i, end);
        final batch = db.batch();

        for (final p in chunk) {
          final m = p.data() as Map<String, dynamic>;
          final uid = p.id;
          final prize = ((m['prizeCoins'] ?? 0) as num).toInt();

          // 1. Wallet mein coins jodo
          batch.set(db.collection('wallets').doc(uid), {
            'balance': FieldValue.increment(prize),
            'winnings': FieldValue.increment(prize),
            'updatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));

          // 2. Record likho (naam tay hai, isliye dobara nahi likha ja sakta)
          batch.set(
            db
                .collection('wallet_transactions')
                .doc('prize_${widget.tournamentId}_$uid'),
            {
              'uid': uid,
              'type': 'prize',
              'tournamentId': widget.tournamentId,
              'tournamentName': shortName,
              'amount': prize,
              'createdAt': FieldValue.serverTimestamp(),
            },
          );

          // 3. Entry par likho ki prize de diya gaya
          batch.update(p.reference, {
            'prizePaid': true,
            'prizePaidAt': FieldValue.serverTimestamp(),
          });
        }

        await batch.commit();
      }

      showMessage('$total coins prize mein de diye gaye!');
    } catch (e) {
      showMessage('Error: $e');
    } finally {
      if (mounted) setState(() => isPaying = false);
    }
  }

  String rankLabel(int position) {
    if (position == 1) return '🥇';
    if (position == 2) return '🥈';
    if (position == 3) return '🥉';
    return '#$position';
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot>(
      stream: _entriesStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Text('Error: ${snapshot.error}');
        }
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        final docs = snapshot.data?.docs ?? [];

        // Jin players ka rank declare ho chuka hai, unhe sort karo
        final ranked =
            docs
                .where(
                  (d) => (d.data() as Map<String, dynamic>)['position'] != null,
                )
                .toList()
              ..sort((a, b) {
                final da = a.data() as Map<String, dynamic>;
                final db = b.data() as Map<String, dynamic>;
                final byPosition = (da['position'] as int).compareTo(
                  db['position'] as int,
                );
                if (byPosition != 0) return byPosition;
                return ((db['kills'] ?? 0) as int).compareTo(
                  (da['kills'] ?? 0) as int,
                );
              });

        // Kitna prize abhi dena baaki hai
        int payableCount = 0;
        int payableTotal = 0;
        for (final d in docs) {
          final m = d.data() as Map<String, dynamic>;
          final prize = ((m['prizeCoins'] ?? 0) as num).toInt();
          if (prize > 0 && m['prizePaid'] != true) {
            payableCount++;
            payableTotal += prize;
          }
        }

        return Column(
          children: [
            // ===== Leaderboard =====
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Leaderboard 🏆',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (ranked.isEmpty)
                      const Text(
                        'Result abhi declare nahi hua.',
                        style: TextStyle(color: Colors.grey),
                      )
                    else
                      for (final d in ranked)
                        Builder(
                          builder: (context) {
                            final data = d.data() as Map<String, dynamic>;
                            final prize = ((data['prizeCoins'] ?? 0) as num)
                                .toInt();
                            final paid = data['prizePaid'] == true;

                            return ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: SizedBox(
                                width: 36,
                                child: Center(
                                  child: Text(
                                    rankLabel(data['position'] as int),
                                    style: const TextStyle(fontSize: 20),
                                  ),
                                ),
                              ),
                              title: Text(
                                (data['inGameName'] ?? '').toString(),
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              trailing: Column(
                                mainAxisSize: MainAxisSize.min,
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text('Kills: ${data['kills'] ?? 0}'),
                                  if (prize > 0)
                                    Text(
                                      '🪙 +$prize${paid ? ' ✓' : ''}',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: paid
                                            ? Colors.green
                                            : Colors.amber,
                                      ),
                                    ),
                                ],
                              ),
                            );
                          },
                        ),
                  ],
                ),
              ),
            ),

            // ===== Admin: result aur prize =====
            if (widget.isAdmin && docs.isNotEmpty) ...[
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Result aur prize (sirf admin)',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        '1. Rank, Kills, Prize likho aur SAVE RESULTS dabao.\n'
                        '2. Phir PRIZE COINS DO dabao.',
                        style: TextStyle(color: Colors.grey, fontSize: 12),
                      ),
                      const SizedBox(height: 14),
                      for (final d in docs)
                        Builder(
                          builder: (context) {
                            final data = d.data() as Map<String, dynamic>;
                            final paid = data['prizePaid'] == true;

                            return Padding(
                              padding: const EdgeInsets.only(bottom: 14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    (data['inGameName'] ?? '').toString(),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: TextField(
                                          controller: controllerFor(
                                            positionControllers,
                                            d.id,
                                            data['position']?.toString() ?? '',
                                          ),
                                          keyboardType: TextInputType.number,
                                          decoration: const InputDecoration(
                                            labelText: 'Rank',
                                            isDense: true,
                                            border: OutlineInputBorder(),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: TextField(
                                          controller: controllerFor(
                                            killControllers,
                                            d.id,
                                            data['kills']?.toString() ?? '',
                                          ),
                                          keyboardType: TextInputType.number,
                                          decoration: const InputDecoration(
                                            labelText: 'Kills',
                                            isDense: true,
                                            border: OutlineInputBorder(),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: TextField(
                                          enabled: !paid,
                                          controller: controllerFor(
                                            prizeControllers,
                                            d.id,
                                            data['prizeCoins']?.toString() ??
                                                '',
                                          ),
                                          keyboardType: TextInputType.number,
                                          decoration: const InputDecoration(
                                            labelText: 'Prize 🪙',
                                            isDense: true,
                                            border: OutlineInputBorder(),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (paid)
                                    const Padding(
                                      padding: EdgeInsets.only(top: 4),
                                      child: Text(
                                        '✓ Prize wallet mein de diya gaya',
                                        style: TextStyle(
                                          color: Colors.green,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            );
                          },
                        ),
                      const SizedBox(height: 4),
                      SizedBox(
                        width: double.infinity,
                        height: 46,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.red,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: isSaving ? null : () => saveResults(docs),
                          child: isSaving
                              ? const CircularProgressIndicator(
                                  color: Colors.white,
                                )
                              : const Text('SAVE RESULTS'),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        payableCount > 0
                            ? 'Dena baaki: $payableTotal coins ($payableCount players)'
                            : 'Koi prize dena baaki nahi hai',
                        style: const TextStyle(color: Colors.grey),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        height: 46,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.green,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: (isPaying || payableCount == 0)
                              ? null
                              : () => payPrizes(docs),
                          child: isPaying
                              ? const CircularProgressIndicator(
                                  color: Colors.white,
                                )
                              : const Text('PRIZE COINS DO'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

// ===== FILE END =====
