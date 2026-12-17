import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'admin_announcement_screen.dart';
import 'admin_app_update_screen.dart';
import 'admin_ban_screen.dart';
import 'admin_deposits_screen.dart';
import 'admin_tournaments_screen.dart';
import 'admin_coin_grant_screen.dart';
import 'admin_withdrawals_screen.dart';
import 'game_modes.dart';

class AdminCreateTournamentScreen extends StatefulWidget {
  const AdminCreateTournamentScreen({super.key});

  @override
  State<AdminCreateTournamentScreen> createState() =>
      _AdminCreateTournamentScreenState();
}

class _AdminCreateTournamentScreenState
    extends State<AdminCreateTournamentScreen> {
  final nameController = TextEditingController();
  final prizeController = TextEditingController();
  final perKillController = TextEditingController();
  final maxPlayersController = TextEditingController();
  final entryFeeController = TextEditingController();

  final games = ['BGMI', 'Free Fire', 'Call of Duty Mobile', 'Chess', 'Other'];
  String selectedGame = 'Free Fire';
  String selectedMode = GameModes.labelsFor('Free Fire').first;
  bool isPaid = false;
  bool isSaving = false;
  DateTime? startDateTime;
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _pendingDepositsStream;

  @override
  void initState() {
    super.initState();
    _pendingDepositsStream = FirebaseFirestore.instance
        .collection('deposit_requests')
        .where('status', isEqualTo: 'pending')
        .limit(100)
        .snapshots();
  }

  void showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> pickDateTime() async {
    final date = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
    );
    if (time == null) return;

    setState(() {
      startDateTime = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      );
    });
  }

  String formatDateTime(DateTime d) {
    final hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final minute = d.minute.toString().padLeft(2, '0');
    final period = d.hour >= 12 ? 'PM' : 'AM';
    return '${d.day}/${d.month}/${d.year}  $hour:$minute $period';
  }

  Future<void> createTournament() async {
    final name = nameController.text.trim();
    final prize = prizeController.text.trim();
    final maxPlayers = int.tryParse(maxPlayersController.text.trim());
    final entryFee = isPaid
        ? (int.tryParse(entryFeeController.text.trim()) ?? 0)
        : 0;

    // Per kill: khaali chhodo to card par nahi dikhega. Number likho to dikhega.
    final perKillText = perKillController.text.trim();
    final perKill = perKillText.isEmpty ? 0 : (int.tryParse(perKillText) ?? -1);

    if (name.isEmpty) {
      showMessage('Tournament ka naam likho');
      return;
    }
    if (maxPlayers == null || maxPlayers < 2) {
      showMessage('Max players kam se kam 2 hone chahiye');
      return;
    }
    if (startDateTime == null) {
      showMessage('Date aur time chuno');
      return;
    }
    if (perKill < 0) {
      showMessage('Per kill ke coins number mein likho (jaise 8)');
      return;
    }
    if (isPaid && entryFee <= 0) {
      showMessage('Entry fee ke coins likho');
      return;
    }

    setState(() => isSaving = true);

    try {
      if (kIsWeb) {
        await FirebaseFirestore.instance.collection('tournaments').add({
          'name': name,
          'game': selectedGame,
          'mode': selectedMode,
          'dateTime': Timestamp.fromDate(startDateTime!),
          'maxPlayers': maxPlayers,
          'isPaid': isPaid,
          'entryFee': entryFee,
          'prize': prize,
          if (perKill > 0) 'perKill': perKill,
          'players': <String>[],
          'status': 'upcoming',
          'createdBy':
              FirebaseAuth.instance.currentUser?.uid ?? '',
          'createdAt': FieldValue.serverTimestamp(),
        }).timeout(const Duration(seconds: 15));
      } else {
      await FirebaseFirestore.instance.collection('tournaments').add({
        'name': name,
        'game': selectedGame,
        'mode': selectedMode,
        'dateTime': Timestamp.fromDate(startDateTime!),
        'maxPlayers': maxPlayers,
        'isPaid': isPaid,
        'entryFee': entryFee,
        'prize': prize,
        if (perKill > 0) 'perKill': perKill,
        'players': [],
        'status': 'upcoming',
        'createdBy': FirebaseAuth.instance.currentUser?.uid,
        'createdAt': FieldValue.serverTimestamp(),
      });
      }

      showMessage('Tournament ban gaya!');

      nameController.clear();
      prizeController.clear();
      perKillController.clear();
      maxPlayersController.clear();
      entryFeeController.clear();
      setState(() {
        isPaid = false;
        startDateTime = null;
      });
    } catch (e) {
      showMessage('Error: $e');
    } finally {
      if (mounted) setState(() => isSaving = false);
    }
  }

  @override
  void dispose() {
    nameController.dispose();
    prizeController.dispose();
    perKillController.dispose();
    maxPlayersController.dispose();
    entryFeeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final modeLabels = GameModes.labelsFor(selectedGame);

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Create Tournament',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.red,
        actions: [
          IconButton(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const AdminAnnouncementScreen(),
                ),
              );
            },
            icon: const Icon(Icons.campaign),
            tooltip: 'Announcement',
          ),
          IconButton(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const AdminAppUpdateScreen(),
                ),
              );
            },
            icon: const Icon(Icons.system_update),
            tooltip: 'App Update Alert',
          ),
          IconButton(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AdminDepositsScreen()),
              );
            },
                        icon: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: _pendingDepositsStream,
              builder: (context, snap) {
                final count = snap.data?.docs.length ?? 0;
                return Badge(
                  isLabelVisible: count > 0,
                  label: Text('$count'),
                  child: const Icon(Icons.account_balance_wallet),
                );
              },
            ),
            tooltip: 'Wallet Requests',
          ),
          IconButton(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const AdminTournamentsScreen(),
                ),
              );
            },
            icon: const Icon(Icons.list),
            tooltip: 'All Tournaments',
          ),
          IconButton(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AdminBanScreen()),
              );
            },
            icon: const Icon(Icons.block),
            tooltip: 'Ban system',
          ),
          IconButton(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const AdminCoinGrantScreen(),
                ),
              );
            },
            icon: const Icon(Icons.add_card),
            tooltip: 'Manual coin grant',
          ),
          IconButton(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const AdminWithdrawalsScreen(),
                ),
              );
            },
            icon: const Icon(Icons.payments),
            tooltip: 'Withdrawal requests',
          ),
          IconButton(
            onPressed: () async => await FirebaseAuth.instance.signOut(),
            icon: const Icon(Icons.logout),
            tooltip: 'Logout',
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            TextField(
              controller: nameController,
              decoration: const InputDecoration(
                labelText: 'Tournament Name',
                prefixIcon: Icon(Icons.emoji_events),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),

            DropdownButtonFormField<String>(
              initialValue: selectedGame,
              decoration: const InputDecoration(
                labelText: 'Game',
                prefixIcon: Icon(Icons.sports_esports),
                border: OutlineInputBorder(),
              ),
              items: games
                  .map((g) => DropdownMenuItem(value: g, child: Text(g)))
                  .toList(),
              onChanged: (value) {
                if (value != null) {
                  setState(() {
                    selectedGame = value;
                    selectedMode = GameModes.labelsFor(value).first;
                  });
                }
              },
            ),
            const SizedBox(height: 16),

            DropdownButtonFormField<String>(
              key: ValueKey(selectedGame),
              initialValue: selectedMode,
              decoration: const InputDecoration(
                labelText: 'Mode',
                prefixIcon: Icon(Icons.category),
                border: OutlineInputBorder(),
              ),
              items: modeLabels
                  .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                  .toList(),
              onChanged: (value) {
                if (value != null) setState(() => selectedMode = value);
              },
            ),
            const SizedBox(height: 16),

            OutlinedButton.icon(
              onPressed: pickDateTime,
              icon: const Icon(Icons.calendar_month),
              label: Text(
                startDateTime == null
                    ? 'Date & Time chuno'
                    : formatDateTime(startDateTime!),
              ),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(double.infinity, 55),
              ),
            ),
            const SizedBox(height: 16),

            TextField(
              controller: maxPlayersController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Max Players',
                prefixIcon: Icon(Icons.group),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),

            TextField(
              controller: prizeController,
              decoration: const InputDecoration(
                labelText: 'Prize (jaise: 50 coins ya Winner Takes All)',
                prefixIcon: Icon(Icons.card_giftcard),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),

            TextField(
              controller: perKillController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Per Kill Reward (Coins) - optional',
                helperText: 'Jaise 8. Khaali chhodoge to card par nahi dikhega.',
                prefixIcon: Icon(Icons.gps_fixed),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),

            SwitchListTile(
              title: Text(isPaid ? 'Paid Tournament' : 'Free Tournament'),
              subtitle: Text(
                isPaid
                    ? 'Players ko entry fee (coins) deni hogi'
                    : 'Join karna free hai',
              ),
              value: isPaid,
              activeThumbColor: Colors.red,
              onChanged: (value) => setState(() => isPaid = value),
            ),

            if (isPaid) ...[
              const SizedBox(height: 8),
              TextField(
                controller: entryFeeController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Entry Fee (Coins)',
                  prefixIcon: Icon(Icons.monetization_on),
                  border: OutlineInputBorder(),
                ),
              ),
            ],

            const SizedBox(height: 25),

            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red,
                  foregroundColor: Colors.white,
                ),
                onPressed: isSaving ? null : createTournament,
                child: isSaving
                    ? const CircularProgressIndicator(color: Colors.white)
                    : const Text(
                        'CREATE TOURNAMENT',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
