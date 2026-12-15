import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import 'game_modes.dart';
import 'mode_rules_screen.dart';
import 'tournament_ui.dart';

class FreeFireTournamentScreen extends StatefulWidget {
  const FreeFireTournamentScreen({super.key});

  static const Color red = Color(0xFFDC2626);
  static const Color dark = Color(0xFF070101);

  @override
  State<FreeFireTournamentScreen> createState() =>
      _FreeFireTournamentScreenState();
}

class _FreeFireTournamentScreenState extends State<FreeFireTournamentScreen> {
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _tournamentsStream;

  @override
  void initState() {
    super.initState();
    // Read a bounded set without filtering on inconsistent status values.
    _tournamentsStream = FirebaseFirestore.instance
        .collection('tournaments')
        .orderBy(FieldPath.documentId)
        .limit(100)
        .snapshots();
  }

  // Mode dabane par pehle uske rules ka page khulta hai
  void openRules(BuildContext context, ModeInfo m) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ModeRulesScreen(game: 'Free Fire', mode: m),
      ),
    );
  }

  // Har mode ke chalu Free Fire tournaments mein judne wale players ka total
  Map<String, int> countPlayers(QuerySnapshot<Map<String, dynamic>> snap) {
    final out = <String, int>{};
    for (final d in snap.docs) {
      final data = d.data();

      final game = (data['game'] ?? '').toString().trim().toLowerCase();
      if (game != 'free fire') continue;
      final status = normalizeTournamentStatus(data['status']);
      if (status == 'completed' || status == 'cancelled') continue;

      final mode = (data['mode'] ?? '').toString();
      final players = data['players'];
      final n = players is List ? players.length : 0;
      out[mode] = (out[mode] ?? 0) + n;
    }
    return out;
  }

  Widget fallback(ModeInfo m) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [m.c1, m.c2],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Center(child: Icon(m.icon, color: Colors.white70, size: 42)),
    );
  }

  Widget liveBadge(int count) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.black54,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: const BoxDecoration(
              color: Color(0xFF4CAF50),
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            '$count',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget modeTile(BuildContext context, ModeInfo m, int count) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => openRules(context, m),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Upar image (na mile to gradient + icon), uspar live badge
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (m.image != null)
                        Image.asset(
                          m.image!,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stack) => fallback(m),
                        )
                      else
                        fallback(m),
                      Positioned(top: 6, right: 6, child: liveBadge(count)),
                    ],
                  ),
                ),

                // Neeche laal patti mein mode ka naam
                Container(
                  height: 30,
                  color: FreeFireTournamentScreen.red,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      m.label,
                      maxLines: 1,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),
              ],
            ),

            // Laal border
            Positioned.fill(
              child: IgnorePointer(
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: FreeFireTournamentScreen.red.withValues(alpha: 0.7),
                      width: 1.2,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final modes = GameModes.forGame('Free Fire');

    return Scaffold(
      backgroundColor: FreeFireTournamentScreen.dark,
      appBar: AppBar(
        backgroundColor: FreeFireTournamentScreen.dark,
        foregroundColor: Colors.white,
        title: const Text(
          'FREE FIRE',
          style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1),
        ),
      ),
      body: SafeArea(
        child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _tournamentsStream,
          builder: (context, snap) {
            final counts = snap.hasData
                ? countPlayers(snap.data!)
                : <String, int>{};

            return GridView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: modes.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                childAspectRatio: 0.78,
              ),
              itemBuilder: (context, index) {
                final m = modes[index];
                return modeTile(context, m, counts[m.label] ?? 0);
              },
            );
          },
        ),
      ),
    );
  }
}

// ===== FILE END =====
