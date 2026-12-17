import 'package:flutter/material.dart';

import 'home_tab.dart';
import 'player_profile_screen.dart';
import 'rank_tab.dart';

class PlayerHomeScreen extends StatefulWidget {
  const PlayerHomeScreen({super.key});

  @override
  State<PlayerHomeScreen> createState() => _PlayerHomeScreenState();
}

class _PlayerHomeScreenState extends State<PlayerHomeScreen> {
  int index = 0;
  final List<bool> _visited = [true, false, false];

  void setTab(int i) => setState(() {
    index = i;
    if (i >= 0 && i < _visited.length) {
      _visited[i] = true;
    }
  });

  Widget navItem(IconData icon, String label, int i) {
    final selected = index == i;
    final color = selected ? const Color(0xFFF59E0B) : const Color(0xFF94A3B8);

    return InkWell(
      onTap: () => setTab(i),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: color,
                fontWeight: selected ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bodyTabs = IndexedStack(
      index: index,
      children: [
        HomeTab(onOpenTab: setTab),
        _visited[1] ? const RankTab() : const SizedBox.shrink(),
        _visited[2] ? const PlayerProfileScreen() : const SizedBox.shrink(),
      ],
    );
    return Scaffold(
      body: bodyTabs,
      floatingActionButton: FloatingActionButton(
        onPressed: () => setTab(0),
        backgroundColor: const Color(0xFFDC2626),
        foregroundColor: Colors.white,
        shape: const CircleBorder(),
        elevation: 4,
        child: const Icon(Icons.home, size: 30),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      bottomNavigationBar: BottomAppBar(
        shape: const CircularNotchedRectangle(),
        notchMargin: 8,
        height: 68,
        padding: EdgeInsets.zero,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            navItem(Icons.leaderboard, 'Rank', 1),
            const SizedBox(width: 56),
            navItem(Icons.person, 'Profile', 2),
          ],
        ),
      ),
    );
  }
}

// ===== FILE END =====
