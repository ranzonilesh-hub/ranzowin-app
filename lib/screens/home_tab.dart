import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/firestore_rest_service.dart';
import 'tournament_detail_screen.dart';
import 'tournament_list_screen.dart';
import 'tournament_ui.dart';
import 'announcement_bar.dart';
import 'info_page.dart';
import 'wallet_pill.dart';
import 'free_fire_tournament_screen.dart';
import 'game_modes_screen.dart';

class _GameInfo {
  final String name;
  final Color c1;
  final Color c2;
  final String? image;
  const _GameInfo(this.name, this.c1, this.c2, [this.image]);
}

class HomeTab extends StatefulWidget {
  final void Function(int) onOpenTab;
  const HomeTab({super.key, required this.onOpenTab});

  // ===== APNE SOCIAL LINKS YAHAN DAALEIN =====
  static const String youtubeUrl =
      'https://youtube.com/@ranzonilesh?si=U1_nTJXDCl7wi9WF';
  static const String instagramUrl =
      'https://www.instagram.com/ranzonilesh?avpt=MWRiN3ZjaWF1OGs1cA==';
  static const String telegramUrl = 'https://t.me/ranzowin';

  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  static const List<_GameInfo> _games = [
    _GameInfo(
      'Free Fire',
      Color(0xFFDC2626),
      Color(0xFF260606),
      'assets/games/free_fire.jpeg',
    ),
    _GameInfo(
      'BGMI',
      Color(0xFFDC2626),
      Color(0xFF260606),
      'assets/games/bgmi.png',
    ),
  ];

  String? _uid;
  String _emailName = 'Player';
  StreamSubscription<User?>? _authSub;
  Stream<DocumentSnapshot>? _profileStream;
  late final Stream<QuerySnapshot> _tournamentsStream;
  final List<Map<String, dynamic>> _webTournamentRows = [];
  Timer? _webRefreshTimer;
  bool _webTournamentsLoaded = false;
  String? _webTournamentsError;

  @override
  void initState() {
    super.initState();
    _tournamentsStream = FirebaseFirestore.instance
        .collection('tournaments')
        .orderBy('dateTime', descending: true)
        .limit(60)
        .snapshots();
    if (kIsWeb) {
      _loadWebTournaments();
      _webRefreshTimer = Timer.periodic(
        const Duration(seconds: 20),
        (_) => _loadWebTournaments(),
      );
    }
    _syncUser(FirebaseAuth.instance.currentUser);
    _authSub = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (!mounted) return;
      final nextEmailName = (user?.email ?? 'Player').split('@').first;
      if (user?.uid == _uid && nextEmailName == _emailName) return;
      setState(() => _syncUser(user));
    });
  }

  void _syncUser(User? user) {
    _uid = user?.uid;
    _emailName = (user?.email ?? 'Player').split('@').first;
    _profileStream = _uid == null
        ? null
        : FirebaseFirestore.instance
              .collection('profiles')
              .doc(_uid)
              .snapshots();
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _webRefreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadWebTournaments() async {
    try {
      final rest = FirestoreRestService();
      final rows = await rest
          .listDocuments(collection: 'tournaments', orderBy: 'dateTime')
          .timeout(const Duration(seconds: 8));
      final docs = rows.map((row) {
        final fields = rest.decodeFields(
          Map<String, dynamic>.from(row['fields'] as Map),
        );
        fields['id'] = row['id'].toString();
        return fields;
      }).toList();
      if (!mounted) return;
      setState(() {
        _webTournamentRows
          ..clear()
          ..addAll(docs);
        _webTournamentsLoaded = true;
        _webTournamentsError = null;
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _webTournamentsLoaded = true;
          _webTournamentsError = error.toString();
        });
      }
    }
  }

  static String formatDateTime(DateTime d) {
    final hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final minute = d.minute.toString().padLeft(2, '0');
    final period = d.hour >= 12 ? 'PM' : 'AM';
    return '${d.day}/${d.month}/${d.year}  $hour:$minute $period';
  }

  void openList(BuildContext context, {String? game}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => game == null
            ? const TournamentListScreen()
            : GameModesScreen(game: game),
      ),
    );
  }

  Future<void> openSocialLink(BuildContext context, String url) async {
    final uri = Uri.parse(url);
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Link nahi khul paya: $url')));
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Link open error: $e')));
      }
    }
  }

  void showSupport(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('RANZOWIN Support'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Tournament, payment, account, room credential ya technical problem ke liye support team se baat karein.',
            ),
            const SizedBox(height: 16),
            Text(LegalTexts.support),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ElevatedButton.icon(
                  onPressed: () => openSocialLink(
                    context,
                    'https://wa.me/919026946281?text=Hello%20RANZOWIN%20Support',
                  ),
                  icon: const Icon(Icons.chat),
                  label: const Text('WhatsApp'),
                ),
                OutlinedButton.icon(
                  onPressed: () => openSocialLink(
                    context,
                    'mailto:nileshmaurya2k3@gmail.com?subject=RANZOWIN%20Support',
                  ),
                  icon: const Icon(Icons.email),
                  label: const Text('Email'),
                ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Widget quickAction(
    IconData icon,
    String label,
    VoidCallback onTap, {
    Color bgColor = const Color(0xFFDC2626),
  }) {
    return Column(
      children: [
        Material(
          color: bgColor,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: onTap,
            child: SizedBox(
              width: 62,
              height: 62,
              child: Icon(icon, color: Colors.white, size: 28),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          label,
          style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
        ),
      ],
    );
  }

  Widget sectionHeader(String title, String subtitle, {Widget? trailing}) {
    return Row(
      children: [
        Container(
          width: 4,
          height: 38,
          decoration: BoxDecoration(
            color: Colors.red,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFFF8FAFC),
                ),
              ),
              Text(
                subtitle,
                style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
              ),
            ],
          ),
        ),
        ?trailing,
      ],
    );
  }

  Widget livePill() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.red,
        borderRadius: BorderRadius.circular(20),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.circle, size: 8, color: Colors.white),
          SizedBox(width: 6),
          Text(
            'LIVE',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  Widget imageGameCard(BuildContext context, _GameInfo game, int count) {
    if (game.name == 'BGMI') {
      return GestureDetector(
        onTap: () => openList(context, game: game.name),
        child: Container(
          width: 155,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [game.c1, game.c2],
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Expanded(
                child: Center(
                  child: Container(
                    width: 118,
                    height: 118,
                    padding: const EdgeInsets.all(14),
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: Color(0xFF260606),
                      border: Border.fromBorderSide(
                        BorderSide(color: Color(0xFFF59E0B), width: 3),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Color(0x55000000),
                          blurRadius: 12,
                          offset: Offset(0, 6),
                        ),
                      ],
                    ),
                    child: ClipOval(
                      child: Container(
                        color: const Color(0xFF260606),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        alignment: Alignment.center,
                        child: Image.asset(game.image!, fit: BoxFit.contain),
                      ),
                    ),
                  ),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.circle,
                    size: 8,
                    color: count > 0 ? Colors.greenAccent : Colors.grey,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '$count tournament${count == 1 ? '' : 's'}',
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    shape: const StadiumBorder(),
                  ),
                  onPressed: () => openList(context, game: game.name),
                  child: const Text(
                    'PLAY ▶',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return GestureDetector(
      onTap: () => openList(context, game: game.name),
      child: Container(
        width: 155,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [game.c1, game.c2],
          ),
          image: DecorationImage(
            image: AssetImage(game.image!),
            fit: BoxFit.fitWidth,
            alignment: Alignment.topCenter,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.circle,
                  size: 8,
                  color: count > 0 ? Colors.greenAccent : Colors.grey,
                ),
                const SizedBox(width: 6),
                Text(
                  '$count tournament${count == 1 ? '' : 's'}',
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  shape: const StadiumBorder(),
                ),
                onPressed: () => openList(context, game: game.name),
                child: const Text(
                  'PLAY ▶',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget gameCard(BuildContext context, _GameInfo game, int count) {
    if (game.image != null) {
      return imageGameCard(context, game, count);
    }
    return GestureDetector(
      onTap: () {
        if (game.name.trim().toLowerCase() == 'free fire') {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const FreeFireTournamentScreen()),
          );
        } else {
          openList(context, game: game.name);
        }
      },
      child: Container(
        width: 155,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [game.c1, game.c2],
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Icon(Icons.sports_esports, color: Colors.white70, size: 34),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  game.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$count tournament${count == 1 ? '' : 's'}',
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  shape: const StadiumBorder(),
                ),
                onPressed: () {
                  if (game.name.trim().toLowerCase() == 'free fire') {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const FreeFireTournamentScreen(),
                      ),
                    );
                  } else {
                    openList(context, game: game.name);
                  }
                },
                child: const Text(
                  'PLAY ▶',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget contestCard(BuildContext context, QueryDocumentSnapshot doc) {
    final m = doc.data() as Map<String, dynamic>;
    final status = (m['status'] ?? 'upcoming').toString();
    final completed = status == 'completed';
    final cancelled = status == 'cancelled';
    final dateTime = (m['dateTime'] as Timestamp?)?.toDate();

    Color badgeColor = Colors.amber;
    String badgeText = 'UPCOMING';
    Color textColor = Colors.black;

    if (completed) {
      badgeColor = Colors.green;
      badgeText = 'DONE';
      textColor = Colors.white;
    } else if (cancelled) {
      badgeColor = Colors.red;
      badgeText = 'CANCELLED';
      textColor = Colors.white;
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => TournamentDetailScreen(tournamentId: doc.id),
            ),
          );
        },
        leading: const CircleAvatar(
          backgroundColor: Colors.red,
          child: Icon(Icons.emoji_events, color: Colors.white),
        ),
        title: Text(
          (m['name'] ?? '').toString(),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Text(
          '${m['game'] ?? ''}'
          '${dateTime != null ? '  •  ${formatDateTime(dateTime)}' : ''}',
        ),
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: badgeColor,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            badgeText,
            style: TextStyle(
              color: textColor,
              fontSize: 10,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
    );
  }

  Widget emptyContests() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white12),
      ),
      child: const Column(
        children: [
          Icon(Icons.history, size: 54, color: Colors.red),
          SizedBox(height: 12),
          Text(
            'Abhi tak koi match join nahi kiya',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          SizedBox(height: 4),
          Text(
            'Upar se apna pehla tournament chuno aur join karo',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey),
          ),
        ],
      ),
    );
  }

  Widget _buildWebTournamentSection(String? uid) {
    if (!_webTournamentsLoaded) {
      return const Padding(
        padding: EdgeInsets.all(30),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_webTournamentsError != null) {
      return Text('Tournaments load nahi ho paye: $_webTournamentsError');
    }

    int countFor(String game) => _webTournamentRows.where((m) {
      final status = normalizeTournamentStatus(m['status']);
      return (m['game'] ?? '').toString().trim().toLowerCase() ==
              game.trim().toLowerCase() &&
          status != 'completed' &&
          status != 'cancelled';
    }).length;

    final mine = _webTournamentRows
        .where((m) {
          final players = m['players'];
          return uid != null &&
              players is List &&
              players.map((player) => player.toString()).contains(uid);
        })
        .take(5);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        sectionHeader(
          'Esports Games',
          'Apna game chuno aur khelo',
          trailing: livePill(),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 235,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _games.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final game = _games[index];
              return gameCard(context, game, countFor(game.name));
            },
          ),
        ),
        const SizedBox(height: 26),
        sectionHeader('My Contests', 'Tumhare latest tournaments'),
        const SizedBox(height: 12),
        if (mine.isEmpty)
          emptyContests()
        else
          for (final m in mine)
            Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Colors.red,
                  child: Icon(Icons.emoji_events, color: Colors.white),
                ),
                title: Text(
                  (m['name'] ?? '').toString(),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text((m['game'] ?? '').toString()),
                trailing: Text(
                  (m['status'] ?? 'upcoming').toString().toUpperCase(),
                  style: const TextStyle(fontSize: 10),
                ),
              ),
            ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final uid = _uid;
    final emailName = _emailName;

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          // ===== Header =====
          StreamBuilder<DocumentSnapshot>(
            stream: _profileStream,
            builder: (context, snapshot) {
              final data = snapshot.data?.data() as Map<String, dynamic>?;
              final saved = (data?['inGameName'] ?? '').toString();
              final name = saved.isNotEmpty ? saved : emailName;
              final initial = name.isEmpty ? 'P' : name[0].toUpperCase();

              return Row(
                children: [
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: Colors.black,
                    child: Text(
                      initial,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const Text(
                          'RANZOWIN',
                          style: TextStyle(
                            color: Colors.red,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 2,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const WalletPill(),
                  IconButton(
                    onPressed: () => showSupport(context),
                    icon: const Icon(Icons.headset_mic, size: 28),
                    tooltip: 'Support',
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 14),

          // ===== Announcement =====
          const AnnouncementBar(),
          const SizedBox(height: 16),

          // ===== Banner =====
          Image.asset(
            'assets/banner/home_banner.jpeg',
            width: double.infinity,
            fit: BoxFit.fitWidth,
            filterQuality: FilterQuality.high,
          ),
          const SizedBox(height: 18),

          // ===== Quick actions (Tournaments + YouTube + Instagram + Telegram) =====
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              quickAction(
                Icons.emoji_events,
                'Tournaments',
                () => openList(context),
              ),
              quickAction(
                Icons.play_circle_fill,
                'YouTube',
                () => openSocialLink(context, HomeTab.youtubeUrl),
              ),
              quickAction(
                Icons.camera_alt,
                'Instagram',
                () => openSocialLink(context, HomeTab.instagramUrl),
              ),
              quickAction(
                Icons.send,
                'Telegram',
                () => openSocialLink(context, HomeTab.telegramUrl),
              ),
            ],
          ),
          const SizedBox(height: 26),

          // ===== Esports Games + My Contests =====
          if (kIsWeb)
            _buildWebTournamentSection(uid)
          else
            StreamBuilder<QuerySnapshot>(
              stream: _tournamentsStream,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Text('Error: ${snapshot.error}');
                }
                if (snapshot.connectionState == ConnectionState.waiting &&
                    !snapshot.hasData) {
                  return const Padding(
                    padding: EdgeInsets.all(30),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }

                final docs = snapshot.data?.docs ?? [];

                int countFor(String game) {
                  return docs.where((d) {
                    final m = d.data() as Map<String, dynamic>;
                    final s = normalizeTournamentStatus(m['status']);
                    return m['game'] == game &&
                        s != 'completed' &&
                        s != 'cancelled';
                  }).length;
                }

                final mine = docs
                    .where((d) {
                      final m = d.data() as Map<String, dynamic>;
                      final players = List<String>.from(m['players'] ?? []);
                      return uid != null && players.contains(uid);
                    })
                    .toList()
                    .take(5)
                    .toList();

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    sectionHeader(
                      'Esports Games',
                      'Apna game chuno aur khelo',
                      trailing: livePill(),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 235,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _games.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 12),
                        itemBuilder: (context, i) {
                          final g = _games[i];
                          return gameCard(context, g, countFor(g.name));
                        },
                      ),
                    ),
                    const SizedBox(height: 26),
                    sectionHeader('My Contests', 'Tumhare latest tournaments'),
                    const SizedBox(height: 12),
                    if (mine.isEmpty)
                      emptyContests()
                    else
                      for (final d in mine) contestCard(context, d),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }
}
// END OF FILE
