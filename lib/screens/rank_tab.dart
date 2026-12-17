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

class RankTab extends StatefulWidget {
  const RankTab({super.key});

  @override
  State<RankTab> createState() => _RankTabState();
}

class _RankTabState extends State<RankTab> {
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _leaderboardStream;

  @override
  void initState() {
    super.initState();
    _leaderboardStream = FirebaseFirestore.instance
        .collection('leaderboards')
        .orderBy('wins', descending: true)
        .limit(100)
        .snapshots();
  }

  Future<void> refresh() async {
    await FirebaseFirestore.instance
        .collection('leaderboards')
        .orderBy('wins', descending: true)
        .limit(100)
        .get(const GetOptions(source: Source.server));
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
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _leaderboardStream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Text(
                  'Rank load nahi hua: ${snapshot.error}',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final players = snapshot.data!.docs.map((d) {
            final data = d.data();
            final stat = _PlayerStat(d.id)
              ..name = (data['name'] ?? 'Player').toString()
              ..matches = ((data['matches'] ?? 0) as num).toInt()
              ..wins = ((data['wins'] ?? 0) as num).toInt()
              ..kills = ((data['kills'] ?? 0) as num).toInt();
            return stat;
          }).toList()
            ..sort((a, b) {
              if (b.wins != a.wins) return b.wins.compareTo(a.wins);
              if (b.kills != a.kills) return b.kills.compareTo(a.kills);
              return a.matches.compareTo(b.matches);
            });
          final topPlayers = players.take(10).toList();

          if (topPlayers.isEmpty) {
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
              itemCount: topPlayers.length,
              itemBuilder: (context, i) {
                final p = topPlayers[i];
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
