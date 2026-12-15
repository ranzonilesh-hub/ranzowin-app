import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

class _PlayerStat {
  final String uid;
  String name = 'Player';
  int matches = 0;
  int wins = 0;
  int kills = 0;

  _PlayerStat(this.uid);
}

// Rank ka result phone mein yaad rakhta hai, taaki baar baar reads na lagein
class _RankCache {
  static List<_PlayerStat>? data;
  static DateTime? at;
}

class RankTab extends StatefulWidget {
  const RankTab({super.key});

  @override
  State<RankTab> createState() => _RankTabState();
}

class _RankTabState extends State<RankTab> {
  late Future<List<_PlayerStat>> future;

  @override
  void initState() {
    super.initState();
    future = load();
  }

  Future<List<_PlayerStat>> load({
    Duration maxAge = const Duration(minutes: 10),
  }) async {
    // Naya result mojood ho to wahi do, database mat padho
    final cached = _RankCache.data;
    final cachedAt = _RankCache.at;
    if (cached != null &&
        cachedAt != null &&
        DateTime.now().difference(cachedAt) < maxAge) {
      return cached;
    }

    final snap = await FirebaseFirestore.instance
        .collection('leaderboards')
        .orderBy('wins', descending: true)
        .limit(100)
        .get();

    final list = snap.docs.map((d) {
      final data = d.data();
      final stat = _PlayerStat(d.id);
      stat.name = (data['name'] ?? 'Player').toString();
      stat.matches = ((data['matches'] ?? 0) as num).toInt();
      stat.wins = ((data['wins'] ?? 0) as num).toInt();
      stat.kills = ((data['kills'] ?? 0) as num).toInt();
      return stat;
    }).toList();
    list.sort((a, b) {
      if (b.wins != a.wins) return b.wins.compareTo(a.wins);
      if (b.kills != a.kills) return b.kills.compareTo(a.kills);
      return a.matches.compareTo(b.matches);
    });

    final top = list.take(10).toList();
    _RankCache.data = top;
    _RankCache.at = DateTime.now();
    return top;
  }

  Future<void> refresh() async {
    // Pull-to-refresh: result 2 minute se purana ho tabhi naya padho
    setState(() => future = load(maxAge: const Duration(minutes: 2)));
    try {
      await future;
    } catch (_) {}
  }

  String rankLabel(int rank) {
    if (rank == 1) return '🥇';
    if (rank == 2) return '🥈';
    if (rank == 3) return '🥉';
    return '#$rank';
  }

  @override
  Widget build(BuildContext context) {
    final myUid = FirebaseAuth.instance.currentUser?.uid;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Rank',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.red,
      ),
      body: FutureBuilder<List<_PlayerStat>>(
        future: future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Text(
                  'Rank load nahi hua: ${snapshot.error}\n\n'
                  'Firestore rules mein entries wali line lagi hai ya nahi, check karo.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }

          final players = snapshot.data ?? [];

          if (players.isEmpty) {
            return RefreshIndicator(
              onRefresh: refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: const [
                  SizedBox(height: 120),
                  Icon(Icons.leaderboard, size: 70, color: Colors.red),
                  SizedBox(height: 12),
                  Center(
                    child: Text(
                      'Abhi koi result declare nahi hua',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }

          return RefreshIndicator(
            onRefresh: refresh,
            child: ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              itemCount: players.length,
              itemBuilder: (context, i) {
                final p = players[i];
                final isMe = p.uid == myUid;

                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(
                      color: isMe ? Colors.red : Colors.transparent,
                      width: 1.5,
                    ),
                  ),
                  child: ListTile(
                    leading: SizedBox(
                      width: 42,
                      child: Center(
                        child: Text(
                          rankLabel(i + 1),
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                    title: Text(
                      isMe ? '${p.name} (You)' : p.name,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text('Matches ${p.matches}  •  Kills ${p.kills}'),
                    trailing: Column(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          '${p.wins}',
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const Text(
                          'Wins',
                          style: TextStyle(fontSize: 10, color: Colors.grey),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

// ===== FILE END =====
