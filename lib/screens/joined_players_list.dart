import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class JoinedPlayersList extends StatefulWidget {
  final String tournamentId;
  final bool isAdmin;
  final String game;

  const JoinedPlayersList({
    super.key,
    required this.tournamentId,
    this.isAdmin = false,
    this.game = '',
  });

  @override
  State<JoinedPlayersList> createState() => _JoinedPlayersListState();
}

class _AdminPlayerInfo {
  final String gameId;
  final List<String> mateLines;
  const _AdminPlayerInfo(this.gameId, this.mateLines);
}

class _JoinedPlayersListState extends State<JoinedPlayersList> {
  late Stream<QuerySnapshot> _entriesStream;
  final Map<String, _AdminPlayerInfo> _adminInfoCache = {};

  @override
  void initState() {
    super.initState();
    _entriesStream = _buildStream();
  }

  @override
  void didUpdateWidget(covariant JoinedPlayersList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tournamentId != widget.tournamentId) {
      _entriesStream = _buildStream();
      _adminInfoCache.clear();
    }
  }

  Stream<QuerySnapshot> _buildStream() {
    return FirebaseFirestore.instance
        .collection('tournaments')
        .doc(widget.tournamentId)
        .collection('entries')
        .orderBy('joinedAt')
        .snapshots();
  }

  Widget _tile(QueryDocumentSnapshot d, int index) {
    final data = d.data() as Map<String, dynamic>;

    // Team match mein teammates ke naam
    final mates = <String>[];
    final rawMates = data['teammates'];
    if (rawMates is List) {
      for (final m in rawMates) {
        if (m is Map) {
          final n = (m['name'] ?? '').toString();
          if (n.isNotEmpty) mates.add(n);
        }
      }
    }
    final teamSize = (data['teamSize'] as num?)?.toInt() ?? 1;

    return _PlayerTile(
      key: ValueKey(d.id),
      index: index,
      uid: d.id,
      name: (data['inGameName'] ?? '').toString(),
      mates: mates,
      teamSize: teamSize,
      isAdmin: widget.isAdmin,
      game: widget.game,
      cache: _adminInfoCache,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Joined Players',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            StreamBuilder<QuerySnapshot>(
              stream: _entriesStream,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Text('Error: ${snapshot.error}');
                }
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Padding(
                    padding: EdgeInsets.all(8),
                    child: CircularProgressIndicator(),
                  );
                }

                final docs = snapshot.data?.docs ?? [];
                if (docs.isEmpty) {
                  return const Text(
                    'Abhi koi player nahi hai.',
                    style: TextStyle(color: Colors.grey),
                  );
                }

                return Column(
                  children: [
                    for (int i = 0; i < docs.length; i++) _tile(docs[i], i + 1),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _PlayerTile extends StatefulWidget {
  final int index;
  final String uid;
  final String name;
  final List<String> mates;
  final int teamSize;
  final bool isAdmin;
  final String game;
  final Map<String, _AdminPlayerInfo> cache;

  const _PlayerTile({
    super.key,
    required this.index,
    required this.uid,
    required this.name,
    required this.mates,
    required this.teamSize,
    required this.isAdmin,
    required this.game,
    required this.cache,
  });

  @override
  State<_PlayerTile> createState() => _PlayerTileState();
}

class _PlayerTileState extends State<_PlayerTile> {
  String gameId = '';
  List<String> mateLines = [];
  bool loaded = false;

  @override
  void initState() {
    super.initState();
    if (widget.isAdmin) loadAdminInfo();
  }

  Future<void> loadAdminInfo() async {
    final cached = widget.cache[widget.uid];
    if (cached != null) {
      gameId = cached.gameId;
      mateLines = cached.mateLines;
      loaded = true;
      return;
    }

    final db = FirebaseFirestore.instance;

    // Captain ki game ID
    try {
      final doc = await db.collection('profiles').doc(widget.uid).get();
      final data = doc.data();

      String id = '';
      final gamesRaw = data?['games'];

      if (gamesRaw is Map && gamesRaw.isNotEmpty) {
        // Naye tareeke se save hua hai: is game ki ID lo
        final g = gamesRaw[widget.game];
        if (g is Map) id = (g['gameId'] ?? '').toString();
      } else {
        // Purana profile: seedha gameId lo
        id = (data?['gameId'] ?? '').toString();
      }

      gameId = id;
    } catch (_) {}

    // Teammates ki UID / WhatsApp (sirf admin ko)
    if (widget.mates.isNotEmpty) {
      try {
        final t = await db.collection('teams').doc(widget.uid).get();
        final games = t.data()?['games'];
        final g = games is Map ? games[widget.game] : null;

        final people = <dynamic>[];
        if (g is Map) {
          if (widget.teamSize == 2) {
            if (g['duo'] is Map) people.add(g['duo']);
          } else {
            final sq = g['squad'];
            if (sq is List) people.addAll(sq);
          }
        }

        for (final m in people) {
          if (m is Map) {
            final n = (m['name'] ?? '').toString();
            final u = (m['uid'] ?? '').toString();
            final wa = (m['whatsapp'] ?? '').toString();
            mateLines.add(
              '$n  |  UID: $u${wa.isNotEmpty ? '  |  $wa' : ''}',
            );
          }
        }
      } catch (_) {}
    }

    widget.cache[widget.uid] = _AdminPlayerInfo(gameId, List.of(mateLines));
    if (mounted) setState(() => loaded = true);
  }

  @override
  Widget build(BuildContext context) {
    final lines = <String>[];

    if (widget.mates.isNotEmpty) {
      lines.add('Team: + ${widget.mates.join(', ')}');
    }

    if (widget.isAdmin) {
      if (!loaded) {
        lines.add('Game ID: ...');
      } else if (gameId.isEmpty) {
        lines.add('Game ID: set nahi hai');
      } else {
        lines.add('Game ID: $gameId');
      }
      for (final l in mateLines) {
        lines.add('Teammate: $l');
      }
    }

    return ListTile(
      dense: true,
      isThreeLine: lines.length > 1,
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(
        radius: 14,
        backgroundColor: Colors.red,
        child: Text(
          '${widget.index}',
          style: const TextStyle(fontSize: 12, color: Colors.white),
        ),
      ),
      title: Text(widget.name),
      subtitle: lines.isEmpty ? null : Text(lines.join('\n')),
      trailing: (widget.isAdmin && gameId.isNotEmpty)
          ? IconButton(
              icon: const Icon(Icons.copy, size: 18),
              tooltip: 'Game ID copy karo',
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: gameId));
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Game ID copy ho gayi')),
                );
              },
            )
          : null,
    );
  }
}

// ===== FILE END =====
