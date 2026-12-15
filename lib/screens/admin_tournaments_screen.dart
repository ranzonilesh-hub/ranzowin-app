import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import 'game_modes.dart';
import 'tournament_detail_screen.dart';

class AdminTournamentsScreen extends StatefulWidget {
  const AdminTournamentsScreen({super.key});

  @override
  State<AdminTournamentsScreen> createState() => _AdminTournamentsScreenState();
}

class _AdminTournamentsScreenState extends State<AdminTournamentsScreen> {
  static const _pageSize = 100;
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _tournamentsStream;
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> _olderTournaments =
      [];
  bool _hasMoreTournaments = false;
  bool _loadingMore = false;

  @override
  void initState() {
    super.initState();
    _tournamentsStream = FirebaseFirestore.instance
        .collection('tournaments')
        .orderBy(FieldPath.documentId)
        .limit(_pageSize)
        .snapshots();
  }

  Future<void> _loadMoreTournaments(
    QueryDocumentSnapshot<Map<String, dynamic>> cursor,
  ) async {
    if (_loadingMore) return;
    setState(() => _loadingMore = true);
    try {
      final page = await FirebaseFirestore.instance
          .collection('tournaments')
          .orderBy(FieldPath.documentId)
          .startAfterDocument(cursor)
          .limit(_pageSize)
          .get();
      if (!mounted) return;
      setState(() {
        _olderTournaments.addAll(page.docs);
        _hasMoreTournaments = page.docs.length == _pageSize;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('More tournaments could not be loaded: $e')),
      );
    }
  }

  String formatDateTime(DateTime d) {
    final hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final minute = d.minute.toString().padLeft(2, '0');
    final period = d.hour >= 12 ? 'PM' : 'AM';
    return '${d.day}/${d.month}/${d.year}  $hour:$minute $period';
  }

  // ===== Delete (paid hone par coins wapas) =====
  Future<void> deleteTournament(
    BuildContext context,
    QueryDocumentSnapshot doc,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final data = doc.data() as Map<String, dynamic>;
    final name = (data['name'] ?? '').toString();

    final fee = ((data['entryFee'] ?? 0) as num).toInt();
    final isPaid = data['isPaid'] == true && fee > 0;
    final completed = data['status'] == 'completed';
    final needsRefund = isPaid && !completed;

    // Team match mein teammates ke placeholder ids (uid_m1...) asli players nahi hain
    final playerCount = List<String>.from(data['players'] ?? [])
        .where((p) => !RegExp(r'_m[1-3]$').hasMatch(p))
        .length;

    String message =
        '"$name", uski saari entries, room details aur result hamesha ke liye hat jayenge.';
    if (needsRefund) {
      message +=
          '\n\nHar joined player ko uski entry fee wapas mil jayegi '
          '($playerCount players).';
    } else if (isPaid && completed) {
      message += '\n\nYe tournament khatam ho chuka hai, isliye entry coins wapas nahi honge.';
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tournament delete karein?'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      final db = FirebaseFirestore.instance;
      final ref = doc.reference;
      final entries = await ref.collection('entries').get();
      final list = entries.docs;

      final shortName = name.length > 60 ? name.substring(0, 60) : name;

      // Entries ko 150-150 ke group mein hatao (aur paid hone par refund do)
      for (int i = 0; i < list.length; i += 150) {
        final end = i + 150 > list.length ? list.length : i + 150;
        final chunk = list.sublist(i, end);

        // Har player ne asli mein kitne coins diye (team match mein fee x team size)
        final paid = <String, int>{};
        if (needsRefund) {
          for (final e in chunk) {
            int amt = fee;
            try {
              final tx = await db
                  .collection('wallet_transactions')
                  .doc('join_${doc.id}_${e.id}')
                  .get();
              final a = tx.data()?['amount'];
              if (a is num && a > 0) amt = a.toInt();
            } catch (_) {}
            paid[e.id] = amt;
          }
        }

        final batch = db.batch();

        for (final e in chunk) {
          if (needsRefund) {
            final uid = e.id;
            final refund = paid[uid] ?? fee;

            // 1. Wallet mein coins wapas jodo
            batch.set(db.collection('wallets').doc(uid), {
              'balance': FieldValue.increment(refund),
              'updatedAt': FieldValue.serverTimestamp(),
            }, SetOptions(merge: true));

            // 2. Refund ka record (naam tay hai, isliye dobara nahi likha ja sakta)
            batch.set(
              db.collection('wallet_transactions').doc('refund_${doc.id}_$uid'),
              {
                'uid': uid,
                'type': 'refund',
                'tournamentId': doc.id,
                'tournamentName': shortName,
                'amount': refund,
                'createdAt': FieldValue.serverTimestamp(),
              },
            );
          }

          // 3. Entry hatao
          batch.delete(e.reference);
        }

        await batch.commit();
      }

      // Aakhir mein room details aur tournament hatao
      final last = db.batch();
      last.delete(ref.collection('private').doc('room'));
      last.delete(ref);
      await last.commit();

      messenger.showSnackBar(
        SnackBar(
          content: Text(
            needsRefund
                ? 'Tournament delete ho gaya. Coins wapas kar diye gaye.'
                : 'Tournament delete ho gaya',
          ),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  // ===== Edit (naam, mode, max players, prize, date/time) =====
  Future<void> editTournament(
    BuildContext context,
    QueryDocumentSnapshot doc,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final data = doc.data() as Map<String, dynamic>;
    final players = List<String>.from(data['players'] ?? []);

    final game = (data['game'] ?? 'Other').toString();
    final modeLabels = GameModes.labelsFor(game);

    final nameController = TextEditingController(
      text: (data['name'] ?? '').toString(),
    );
    final prizeController = TextEditingController(
      text: (data['prize'] ?? '').toString(),
    );
    final maxController = TextEditingController(
      text: (data['maxPlayers'] ?? '').toString(),
    );
    DateTime? dateTime = (data['dateTime'] as Timestamp?)?.toDate();

    final currentMode = (data['mode'] ?? '').toString();
    String? selectedMode = modeLabels.contains(currentMode)
        ? currentMode
        : null;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Tournament edit karo'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameController,
                  decoration: const InputDecoration(
                    labelText: 'Tournament Name',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: selectedMode,
                  isExpanded: true,
                  hint: const Text('Mode chuno'),
                  decoration: InputDecoration(
                    labelText: 'Mode ($game)',
                    helperText: players.isNotEmpty
                        ? 'Players join ho chuke hain, mode na badlo'
                        : null,
                    border: const OutlineInputBorder(),
                  ),
                  items: modeLabels
                      .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                      .toList(),
                  onChanged: (v) => setState(() => selectedMode = v),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: maxController,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Max Players',
                    helperText: 'Abhi ${players.length} spots bhar chuke hain',
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: prizeController,
                  decoration: const InputDecoration(
                    labelText: 'Prize',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () async {
                    final date = await showDatePicker(
                      context: ctx,
                      initialDate: dateTime ?? DateTime.now(),
                      firstDate: DateTime(2020),
                      lastDate: DateTime.now().add(const Duration(days: 730)),
                    );
                    if (date == null || !ctx.mounted) return;

                    final time = await showTimePicker(
                      context: ctx,
                      initialTime: TimeOfDay.fromDateTime(
                        dateTime ?? DateTime.now(),
                      ),
                    );
                    if (time == null) return;

                    setState(() {
                      dateTime = DateTime(
                        date.year,
                        date.month,
                        date.day,
                        time.hour,
                        time.minute,
                      );
                    });
                  },
                  icon: const Icon(Icons.calendar_month),
                  label: Text(
                    dateTime == null
                        ? 'Date & Time chuno'
                        : formatDateTime(dateTime!),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    if (saved != true) return;

    final name = nameController.text.trim();
    final prize = prizeController.text.trim();
    final maxPlayers = int.tryParse(maxController.text.trim());

    if (name.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Tournament ka naam likho')),
      );
      return;
    }

    final minAllowed = players.length < 2 ? 2 : players.length;
    if (maxPlayers == null || maxPlayers < minAllowed) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Max players kam se kam $minAllowed hone chahiye'),
        ),
      );
      return;
    }

    if (dateTime == null) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Date aur time chuno')),
      );
      return;
    }

    try {
      final update = <String, dynamic>{
        'name': name,
        'prize': prize,
        'maxPlayers': maxPlayers,
        'dateTime': Timestamp.fromDate(dateTime!),
      };
      if (selectedMode != null) {
        update['mode'] = selectedMode;
      }

      await doc.reference.update(update);

      messenger.showSnackBar(
        const SnackBar(content: Text('Tournament update ho gaya')),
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
          'Manage Tournaments',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.red,
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _tournamentsStream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final firstPage = snapshot.data?.docs ?? [];
          final byId = <String, QueryDocumentSnapshot<Map<String, dynamic>>>{};
          for (final doc in firstPage) {
            byId[doc.id] = doc;
          }
          for (final doc in _olderTournaments) {
            byId.putIfAbsent(doc.id, () => doc);
          }
          final docs = byId.values.toList();
          if (docs.isEmpty) {
            return const Center(child: Text('Abhi koi tournament nahi hai'));
          }
          final cursor = _olderTournaments.isNotEmpty
              ? _olderTournaments.last
              : (firstPage.isNotEmpty ? firstPage.last : null);
          final canLoadMore = cursor != null &&
              (_olderTournaments.isEmpty
                  ? firstPage.length == _pageSize
                  : _hasMoreTournaments);

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: docs.length + (canLoadMore ? 1 : 0),
            itemBuilder: (context, index) {
              if (canLoadMore && index == docs.length) {
                return Center(
                  child: TextButton(
                    onPressed: _loadingMore
                        ? null
                        : () => _loadMoreTournaments(cursor),
                    child: Text(
                      _loadingMore
                          ? 'Loading tournaments...'
                          : 'Load more tournaments',
                    ),
                  ),
                );
              }
              final doc = docs[index];
              final data = doc.data();

              final players = List<String>.from(data['players'] ?? []);
              final maxPlayers = data['maxPlayers'] ?? 0;
              final status = (data['status'] ?? 'upcoming').toString();
              final dateTime = (data['dateTime'] as Timestamp?)?.toDate();
              final mode = (data['mode'] ?? '').toString();

              String statusText;
              if (status == 'completed') {
                statusText = '✅ COMPLETED';
              } else if (status == 'cancelled') {
                statusText = '🚫 CANCELLED';
              } else {
                statusText = '🕒 UPCOMING';
              }

              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: ListTile(
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            TournamentDetailScreen(tournamentId: doc.id),
                      ),
                    );
                  },
                  isThreeLine: true,
                  title: Text(
                    (data['name'] ?? '').toString(),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    '${data['game'] ?? ''}  •  ${mode.isEmpty ? 'mode set nahi' : mode}\n'
                    '${dateTime != null ? '${formatDateTime(dateTime)}\n' : ''}'
                    '👥 ${players.length} / $maxPlayers   $statusText',
                  ),
                  trailing: PopupMenuButton<String>(
                    onSelected: (value) {
                      if (value == 'edit') {
                        editTournament(context, doc);
                      } else if (value == 'delete') {
                        deleteTournament(context, doc);
                      }
                    },
                    itemBuilder: (context) => const [
                      PopupMenuItem(value: 'edit', child: Text('Edit')),
                      PopupMenuItem(value: 'delete', child: Text('Delete')),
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

// ===== FILE END =====
