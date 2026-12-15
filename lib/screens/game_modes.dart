import 'package:flutter/material.dart';

class ModeInfo {
  final String label;
  final IconData icon;
  final Color c1;
  final Color c2;
  final String? image;

  const ModeInfo(this.label, this.icon, this.c1, this.c2, {this.image});
}

class GameModes {
  static const List<ModeInfo> freeFire = [
    ModeInfo(
      'FULL MAP',
      Icons.public,
      Color(0xFFDC2626),
      Color(0xFF260606),
      image: 'assets/modes/full_map.jpg',
    ),
    ModeInfo(
      'CS 1 VS 1',
      Icons.flash_on,
      Color(0xFFDC2626),
      Color(0xFF260606),
      image: 'assets/modes/cs_1v1.jpg',
    ),
    ModeInfo(
      'CS 2 VS 2',
      Icons.people,
      Color(0xFFEF4444),
      Color(0xFF260606),
      image: 'assets/modes/cs_2v2.jpg',
    ),
    ModeInfo(
      'CS 4 VS 4',
      Icons.groups,
      Color(0xFFDC2626),
      Color(0xFF260606),
      image: 'assets/modes/cs_4v4.jpg',
    ),
    ModeInfo(
      'LW 1 VS 1',
      Icons.sports_martial_arts,
      Color(0xFFF59E0B),
      Color(0xFF260606),
      image: 'assets/modes/lw_1v1.jpg',
    ),
    ModeInfo(
      'LW 2 VS 2',
      Icons.people_outline,
      Color(0xFFF59E0B),
      Color(0xFF260606),
      image: 'assets/modes/lw_2v2.jpg',
    ),
  ];

  static const List<ModeInfo> bgmi = [
    ModeInfo(
      'CLASSIC SOLO',
      Icons.person,
      Color(0xFFDC2626),
      Color(0xFF260606),
      image: 'assets/modes/bgmi/classic_solo.png',
    ),
    ModeInfo(
      'CLASSIC DUO',
      Icons.people,
      Color(0xFFEF4444),
      Color(0xFF260606),
      image: 'assets/modes/bgmi/classic_duo.png',
    ),
    ModeInfo(
      'CLASSIC SQUAD',
      Icons.groups,
      Color(0xFFDC2626),
      Color(0xFF260606),
      image: 'assets/modes/bgmi/classic_squad.png',
    ),
    ModeInfo(
      'TDM 1 VS 1',
      Icons.sports_martial_arts,
      Color(0xFFF59E0B),
      Color(0xFF260606),
      image: 'assets/modes/bgmi/tdm_1_vs_1.png',
    ),
    ModeInfo(
      'TDM 4 VS 4',
      Icons.shield,
      Color(0xFFDC2626),
      Color(0xFF260606),
      image: 'assets/modes/bgmi/tdm_4_vs_4.png',
    ),
  ];

  static const List<ModeInfo> cod = [
    ModeInfo(
      'BATTLE ROYALE',
      Icons.public,
      Color(0xFF2E7D32),
      Color(0xFF0B2A10),
    ),
    ModeInfo('MULTIPLAYER', Icons.groups, Color(0xFF388E3C), Color(0xFF0E3014)),
  ];

  static const List<ModeInfo> chess = [
    ModeInfo('BLITZ', Icons.bolt, Color(0xFF6A1B9A), Color(0xFF220A33)),
    ModeInfo('RAPID', Icons.timer, Color(0xFF7B1FA2), Color(0xFF26093A)),
  ];

  static const List<ModeInfo> other = [
    ModeInfo(
      'GENERAL',
      Icons.sports_esports,
      Color(0xFF455A64),
      Color(0xFF1B2327),
    ),
  ];

  // Naam bade-chhote akshar se nahi bigdega (free fire / Free Fire / FREE FIRE)
  static List<ModeInfo> forGame(String game) {
    switch (game.trim().toLowerCase()) {
      case 'free fire':
        return freeFire;
      case 'bgmi':
        return bgmi;
      case 'call of duty mobile':
        return cod;
      case 'chess':
        return chess;
      default:
        return other;
    }
  }

  // Mode se team ka size: 1 = solo, 2 = duo, 4 = squad
  static int teamSizeOf(String game, String mode) {
    final m = mode.toUpperCase();
    if (game == 'Free Fire') {
      if (m == 'CS 2 VS 2' || m == 'LW 2 VS 2') return 2;
      if (m == 'CS 4 VS 4') return 4;
    }
    if (game == 'BGMI') {
      if (m == 'CLASSIC DUO') return 2;
      if (m == 'CLASSIC SQUAD' || m == 'TDM 4 VS 4') return 4;
    }
    return 1;
  }

  // Tournament ke data se team size (teamSize field ho to wahi, warna mode se)
  static int teamSizeFor(Map<String, dynamic> data) {
    final t = data['teamSize'];
    if (t is int && t >= 1) return t;
    return teamSizeOf(
      (data['game'] ?? '').toString(),
      (data['mode'] ?? '').toString(),
    );
  }

  static List<String> labelsFor(String game) {
    return forGame(game).map((m) => m.label).toList();
  }
}

// ===== FILE END =====
