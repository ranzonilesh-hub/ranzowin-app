import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'join_helper.dart';
import 'player_profile_screen.dart';
import 'tournament_detail_screen.dart';
import 'tournament_ui.dart';

class TournamentListScreen extends StatefulWidget {
  final bool showLogout;
  final String? game;
  final String? mode;

  const TournamentListScreen({
    super.key,
    this.showLogout = false,
    this.game,
    this.mode,
  });

  @override
  State<TournamentListScreen> createState() => _TournamentListScreenState();
}

class _TournamentListScreenState extends State<TournamentListScreen> {
  static const _pageSize = 100;

  int tab = 1; // 0 = Live, 1 = Upcoming, 2 = Result
  late final Future<List<String>> assetsFuture;
  late final Stream<QuerySnapshot<Map<String, dynamic>>> tournamentsStream;
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> _olderTournaments =
      [];
  bool _hasMoreTournaments = false;
  bool _loadingMore = false;
  Timer? timer;
  Map<String, String> _lastStatesById = const {};

  @override
  void initState() {
    super.initState();
    assetsFuture = loadAssetList();
    tournamentsStream = FirebaseFirestore.instance
        .collection('tournaments')
        .orderBy(FieldPath.documentId)
        .limit(_pageSize)
        .snapshots();
    // Match ka time aate hi Upcoming se Live mein chala jaye (sirf state badalne par rebuild)
    timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted) return;
      final docs = _latestDocs;
      if (docs.isEmpty) return;
      for (final doc in docs) {
        final next = matchState(doc.data());
        if (_lastStatesById[doc.id] != next) {
          setState(() {});
          break;
        }
      }
    });
  }

  List<QueryDocumentSnapshot<Map<String, dynamic>>> _latestDocs = const [];

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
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
    } catch (error) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('More tournaments could not be loaded: $error')),
      );
    }
  }

  String norm(dynamic v) => (v ?? '').toString().trim().toLowerCase();

  String get screenTitle {
    if (widget.mode != null) return widget.mode!.toUpperCase();
    if (widget.game != null) return widget.game!.toUpperCase();
    return 'TOURNAMENTS';
  }

  DateTime? whenOf(QueryDocumentSnapshot d) {
    final t = (d.data() as Map<String, dynamic>)['dateTime'];
    return t is Timestamp ? t.toDate() : null;
  }

  int byTime(QueryDocumentSnapshot a, QueryDocumentSnapshot b) {
    final ta = whenOf(a);
    final tb = whenOf(b);
    if (ta == null && tb == null) return 0;
    if (ta == null) return 1;
    if (tb == null) return -1;
    return ta.compareTo(tb);
  }

  Widget tabBar(Map<String, List<QueryDocumentSnapshot>> g) {
    Widget item(int i, IconData icon, String label, int? count) {
      final sel = tab == i;
      final fg = sel ? Colors.white : TUI.sub;
      return Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => tab = i),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: sel ? TUI.red : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 15, color: fg),
                  const SizedBox(width: 5),
                  Text(
                    label,
                    style: TextStyle(
                      color: fg,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                  if (count != null && count > 0) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: sel ? Colors.white24 : TUI.line,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '$count',
                        style: TextStyle(
                          color: fg,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: TUI.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: TUI.line),
      ),
      child: Row(
        children: [
          item(0, Icons.sensors, 'Live', g['live']!.length),
          item(1, Icons.schedule, 'Upcoming', g['upcoming']!.length),
          item(2, Icons.emoji_events_outlined, 'Result', null),
        ],
      ),
    );
  }

  Widget bannerFallback() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFFB71C1C), Color(0xFF2A0707)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: const Center(
        child: Icon(Icons.sports_esports, size: 48, color: Colors.white54),
      ),
    );
  }

  Widget banner(List<String> assets, String game, String mode) {
    final img = modeImage(assets, game, mode);
    return SizedBox(
      height: 140,
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (img != null)
            Image.asset(
              img,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stack) => bannerFallback(),
            )
          else
            bannerFallback(),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.transparent, Color(0x99000000)],
              ),
            ),
          ),
          if (mode.isNotEmpty)
            Positioned(
              left: 12,
              bottom: 10,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  mode,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget tournamentCard(
    QueryDocumentSnapshot doc,
    List<String> assets,
    String? uid,
  ) {
    final data = doc.data() as Map<String, dynamic>;

    final players = List<String>.from(data['players'] ?? []);
    final maxPlayers = ((data['maxPlayers'] ?? 0) as num).toInt();
    final isPaid = data['isPaid'] == true;
    final fee = ((data['entryFee'] ?? 0) as num).toInt();
    final prize = (data['prize'] ?? '').toString().trim();
    final dateTime = (data['dateTime'] as Timestamp?)?.toDate();
    final name = (data['name'] ?? '').toString();
    final modeLabel = (data['mode'] ?? '').toString();
    final gameName = (data['game'] ?? '').toString();
    final perKill = textOf(data, 'perKill');
    final version = textOf(data, 'version');
    final mapName = textOf(data, 'map');
    final type = typeOf(data);

    final state = matchState(data);
    final joined = uid != null && players.contains(uid);
    final ts = teamSizeFor(data);
    final full = maxPlayers > 0 && players.length + ts > maxPlayers;
    final spotsLeft = maxPlayers > players.length
        ? maxPlayers - players.length
        : 0;

    // Button
    String btnText = 'JOIN';
    Color btnColor = TUI.red;
    bool enabled = true;
    if (state == 'cancelled') {
      btnText = 'CANCELLED';
      btnColor = TUI.grey;
      enabled = false;
    } else if (state == 'completed') {
      btnText = 'COMPLETED';
      btnColor = TUI.grey;
      enabled = false;
    } else if (joined) {
      btnText = 'JOINED';
      btnColor = TUI.green;
      enabled = false;
    } else if (full) {
      btnText = 'FULL';
      btnColor = TUI.grey;
      enabled = false;
    }

    String spotsText;
    if (state == 'completed' || state == 'cancelled') {
      spotsText = '${players.length} players';
    } else if (spotsLeft == 0) {
      spotsText = 'Full';
    } else if (spotsLeft == 1) {
      spotsText = 'Only 1 spot left';
    } else {
      spotsText = 'Only $spotsLeft spots left';
    }

    final progress = maxPlayers == 0
        ? 0.0
        : (players.length / maxPlayers).clamp(0.0, 1.0).toDouble();

    final row1 = <Widget>[
      statCell(
        'PRIZE POOL',
        statValue(
          prize.isEmpty ? '-' : prize,
          coin: int.tryParse(prize) != null,
        ),
      ),
      if (perKill != null)
        statCell(
          'PER KILL',
          statValue(perKill, coin: int.tryParse(perKill) != null),
        ),
      statCell(
        'ENTRY FEE',
        isPaid && fee > 0
            ? statValue('${fee * ts}', coin: true)
            : statValue('FREE'),
      ),
    ];

    final row2 = <Widget>[
      if (type != null)
        statCell('TYPE', statValue(type, size: 14), muted: true),
      if (version != null)
        statCell('VERSION', statValue(version, size: 14), muted: true),
      if (mapName != null)
        statCell('MAP', statValue(mapName, size: 14), muted: true),
    ];

    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => TournamentDetailScreen(tournamentId: doc.id),
          ),
        );
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 16),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: TUI.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: TUI.line),
          boxShadow: kLightLook
              ? const [
                  BoxShadow(
                    color: Color(0x14000000),
                    blurRadius: 12,
                    offset: Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            banner(assets, gameName, modeLabel),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const TuiAvatar(size: 40),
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
                                color: TUI.text,
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              dateTime != null
                                  ? 'Time: ${formatWhen(dateTime)}'
                                  : 'Time not set',
                              style: const TextStyle(
                                color: TUI.sub,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: row1,
                  ),
                  if (row2.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: row2,
                    ),
                  ],
                  const SizedBox(height: 16),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: progress,
                                minHeight: 5,
                                color: TUI.red,
                                backgroundColor: TUI.line,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  spotsText,
                                  style: const TextStyle(
                                    color: TUI.sub,
                                    fontSize: 11.5,
                                  ),
                                ),
                                Text(
                                  '${players.length}/$maxPlayers',
                                  style: const TextStyle(
                                    color: TUI.text,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 14),
                      GestureDetector(
                        onTap: enabled
                            ? () => joinWithName(context, doc)
                            : null,
                        child: Container(
                          height: 40,
                          padding: const EdgeInsets.symmetric(horizontal: 22),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: btnColor,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            btnText,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;

    return Scaffold(
      backgroundColor: TUI.bg,
      appBar: AppBar(
        backgroundColor: TUI.bg,
        foregroundColor: TUI.text,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(
          screenTitle,
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
        ),
        actions: [
          IconButton(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const PlayerProfileScreen()),
              );
            },
            icon: const Icon(Icons.person),
            tooltip: 'My Profile',
          ),
          if (widget.showLogout)
            IconButton(
              onPressed: () => FirebaseAuth.instance.signOut(),
              icon: const Icon(Icons.logout),
              tooltip: 'Logout',
            ),
        ],
      ),
      body: FutureBuilder<List<String>>(
        future: assetsFuture,
        builder: (context, assetSnap) {
          final assets = assetSnap.data ?? const <String>[];

          return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: tournamentsStream,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(
                  child: Text(
                    'Error: ${snapshot.error}',
                    style: const TextStyle(color: TUI.sub),
                  ),
                );
              }
              if (snapshot.connectionState == ConnectionState.waiting &&
                  !snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }

              final firstPage = snapshot.data?.docs ?? [];
              final allById =
                  <String, QueryDocumentSnapshot<Map<String, dynamic>>>{
                    for (final doc in _olderTournaments) doc.id: doc,
                    for (final doc in firstPage) doc.id: doc,
                  };
              _latestDocs = allById.values.toList();
              final nextStates = <String, String>{};
              final all = allById.values.where((d) {
                final m = d.data();
                if (widget.game != null &&
                    norm(m['game']) != norm(widget.game)) {
                  return false;
                }
                if (widget.mode != null &&
                    norm(m['mode']) != norm(widget.mode)) {
                  return false;
                }
                return true;
              }).toList();

              final groups = <String, List<QueryDocumentSnapshot>>{
                'live': [],
                'upcoming': [],
                'result': [],
              };
              for (final d in all) {
                final s = matchState(d.data());
                nextStates[d.id] = s;
                if (s == 'live') {
                  groups['live']!.add(d);
                } else if (s == 'upcoming') {
                  groups['upcoming']!.add(d);
                } else {
                  groups['result']!.add(d);
                }
              }
              _lastStatesById = nextStates;
              groups['live']!.sort(byTime);
              groups['upcoming']!.sort(byTime);
              groups['result']!.sort((a, b) => byTime(b, a));

              const keys = ['live', 'upcoming', 'result'];
              const emptyTexts = [
                'Abhi koi live match nahi hai',
                'Abhi koi upcoming match nahi hai',
                'Abhi koi result nahi hai',
              ];
              final current = groups[keys[tab]]!;
              final cursor = _olderTournaments.isNotEmpty
                  ? _olderTournaments.last
                  : firstPage.isNotEmpty
                  ? firstPage.last
                  : null;
              final canLoadMore =
                  cursor != null &&
                  (_olderTournaments.isEmpty
                      ? firstPage.length == _pageSize
                      : _hasMoreTournaments);
              final emptyOffset = current.isEmpty ? 1 : 0;

              return Column(
                children: [
                  tabBar(groups),
                  Expanded(
                    child: ListView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                      itemCount:
                          current.length + emptyOffset + (canLoadMore ? 1 : 0),
                      itemBuilder: (context, i) {
                        if (current.isEmpty && i == 0) {
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 32),
                            child: Center(
                              child: Text(
                                emptyTexts[tab],
                                style: const TextStyle(color: TUI.sub),
                              ),
                            ),
                          );
                        }
                        if (canLoadMore && i == current.length + emptyOffset) {
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Center(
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
                            ),
                          );
                        }
                        return tournamentCard(
                          current[i - emptyOffset],
                          assets,
                          uid,
                        );
                      },
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}
