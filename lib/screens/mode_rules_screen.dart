import 'dart:async';

import 'package:flutter/material.dart';

import 'game_modes.dart';
import 'mode_rules.dart';
import 'tournament_list_screen.dart';

class ModeRulesScreen extends StatefulWidget {
  final String game;
  final ModeInfo mode;

  const ModeRulesScreen({super.key, required this.game, required this.mode});

  static const Color red = Color(0xFFE50914);
  static const Color dark = Color(0xFF101010);
  static const Color card = Color(0xFF1A1A1A);

  @override
  State<ModeRulesScreen> createState() => _ModeRulesScreenState();
}

class _ModeRulesScreenState extends State<ModeRulesScreen> {
  late Future<List<RuleSection>> rulesFuture;
  Timer? rulesRefreshTimer;

  @override
  void initState() {
    super.initState();
    rulesFuture = ModeRules.loadForMode(widget.game, widget.mode.label);
    rulesRefreshTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (!mounted) return;
      setState(() {
        rulesFuture = ModeRules.loadForMode(widget.game, widget.mode.label);
      });
    });
  }

  @override
  void dispose() {
    rulesRefreshTimer?.cancel();
    super.dispose();
  }

  void openTournaments(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            TournamentListScreen(game: widget.game, mode: widget.mode.label),
      ),
    );
  }

  Widget header() {
    final mode = widget.mode;
    final icon = Icon(mode.icon, color: Colors.white70, size: 38);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(
          colors: [mode.c1, mode.c2],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: 84,
              height: 84,
              child: mode.image != null
                  ? Image.asset(
                      mode.image!,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stack) =>
                          Center(child: icon),
                    )
                  : Center(child: icon),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.game.toUpperCase(),
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                    letterSpacing: 1.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  mode.label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Rules padho aur follow karo',
                  style: TextStyle(color: Colors.white70, fontSize: 13),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget sectionCard(RuleSection s) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ModeRulesScreen.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ModeRulesScreen.red.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            s.title,
            style: const TextStyle(
              color: ModeRulesScreen.red,
              fontSize: 16,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 10),
          for (final p in s.points)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 2),
                    child: Icon(
                      Icons.check_circle,
                      color: ModeRulesScreen.red,
                      size: 16,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      p,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ModeRulesScreen.dark,
      appBar: AppBar(
        backgroundColor: ModeRulesScreen.dark,
        foregroundColor: Colors.white,
        title: Text(
          '${widget.mode.label} RULES',
          style: const TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: SizedBox(
            height: 50,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: ModeRulesScreen.red,
                foregroundColor: Colors.white,
              ),
              onPressed: () => openTournaments(context),
              child: const Text(
                'TOURNAMENTS DEKHO',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ),
      ),
      body: FutureBuilder<List<RuleSection>>(
        future: rulesFuture,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Rules load nahi ho paye: ${snapshot.error}',
                      textAlign: TextAlign.center,
                    ),
                    TextButton(
                      onPressed: () => setState(() {
                        rulesFuture = ModeRules.loadForMode(
                          widget.game,
                          widget.mode.label,
                        );
                      }),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              header(),
              const SizedBox(height: 16),
              for (final section in snapshot.data!) sectionCard(section),
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text(
                  'Tournament join karne ka matlab hai ki tumne ye rules padh liye hain.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white54, fontSize: 12),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

// ===== FILE END =====
