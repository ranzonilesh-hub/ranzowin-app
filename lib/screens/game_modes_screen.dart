import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/firestore_rest_service.dart';
import 'game_modes.dart';
import 'tournament_list_screen.dart';
import 'tournament_ui.dart';

class _Tile {
  final String label;
  final String slug;
  final IconData icon;
  final Color c1;
  final Color c2;
  final String? mode; // null = sabhi tournaments
  final ModeInfo? info; // null = ALL tile (iske rules nahi hote)

  const _Tile(
    this.label,
    this.slug,
    this.icon,
    this.c1,
    this.c2,
    this.mode,
    this.info,
  );
}

// "CS 1 VS 1" -> "cs_1_vs_1"
String slugOf(String s) {
  return s
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
}

class GameModesScreen extends StatefulWidget {
  final String game;
  const GameModesScreen({super.key, required this.game});

  @override
  State<GameModesScreen> createState() => _GameModesScreenState();
}

class _GameModesScreenState extends State<GameModesScreen> {
  late final Future<List<String>> assetsFuture;
  late final Stream<QuerySnapshot<Map<String, dynamic>>> tournamentsStream;
  final List<Map<String, dynamic>> _webTournaments = [];
  Timer? _webRefreshTimer;
  bool _webLoaded = false;
  String? _webError;

  @override
  void initState() {
    super.initState();
    assetsFuture = loadAssets();
    // Read a bounded set without filtering on inconsistent status values.
    tournamentsStream = FirebaseFirestore.instance
        .collection('tournaments')
        .orderBy('dateTime', descending: true)
        .limit(100)
        .snapshots();
    if (kIsWeb) {
      _loadWebTournaments();
      _webRefreshTimer = Timer.periodic(
        const Duration(seconds: 20),
        (_) => _loadWebTournaments(),
      );
    }
  }

  @override
  void dispose() {
    _webRefreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadWebTournaments() async {
    try {
      final rest = FirestoreRestService();
      final rows = await rest
          .listDocuments(collection: 'tournaments', orderBy: 'dateTime')
          .timeout(const Duration(seconds: 8));
      final docs = rows
          .map(
            (row) => rest.decodeFields(
              Map<String, dynamic>.from(row['fields'] as Map),
            ),
          )
          .toList();
      if (!mounted) return;
      setState(() {
        _webTournaments
          ..clear()
          ..addAll(docs);
        _webLoaded = true;
        _webError = null;
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _webLoaded = true;
          _webError = error.toString();
        });
      }
    }
  }

  // App ke andar jitni images bundle hui hain unki list
  Future<List<String>> loadAssets() async {
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      return manifest.listAssets();
    } catch (_) {
      return [];
    }
  }

  // Is tile ki image dhoondho (kisi bhi extension mein)
  String? imageFor(List<String> assets, String tileSlug) {
    final prefix = 'assets/modes/${slugOf(widget.game)}/$tileSlug.';
    for (final a in assets) {
      if (a.startsWith(prefix)) return a;
    }
    return null;
  }

  // ALL ho to seedha list, nahi to pehle us mode ke rules
  void openTile(BuildContext context, _Tile t) {
    final info = t.info;

    if (info == null) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => TournamentListScreen(game: widget.game, mode: t.mode),
        ),
      );
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            TournamentListScreen(game: widget.game, mode: info.label),
      ),
    );
  }

  Widget _buildGrid(
    List<String> assets,
    List<Map<String, dynamic>> docs,
    List<_Tile> tiles,
    String gameKey,
  ) {
    int countFor(String? mode) {
      return docs.where((m) {
        final status = normalizeTournamentStatus(m['status']);
        if (status == 'completed' || status == 'cancelled') return false;
        final game = (m['game'] ?? '').toString().trim().toLowerCase();
        if (game != gameKey) return false;
        if (mode == null) return true;
        return (m['mode'] ?? '').toString().trim().toLowerCase() ==
            mode.trim().toLowerCase();
      }).length;
    }

    return GridView.builder(
      padding: const EdgeInsets.all(16),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 0.82,
      ),
      itemCount: tiles.length,
      itemBuilder: (context, i) {
        final t = tiles[i];
        final count = countFor(t.mode);
        final image = imageFor(assets, t.slug);

        return GestureDetector(
          onTap: () => openTile(context, t),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Column(
              children: [
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (image != null)
                        Image.asset(
                          image,
                          fit: BoxFit.cover,
                          filterQuality: FilterQuality.high,
                          errorBuilder: (context, error, stack) =>
                              Container(color: t.c2),
                        )
                      else
                        Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [t.c1, t.c2],
                            ),
                          ),
                          child: Center(
                            child: Icon(
                              t.icon,
                              size: 44,
                              color: Colors.white70,
                            ),
                          ),
                        ),
                      Positioned(
                        top: 8,
                        right: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black54,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.circle,
                                size: 7,
                                color: count > 0
                                    ? Colors.greenAccent
                                    : Colors.grey,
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
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  width: double.infinity,
                  height: 36,
                  alignment: Alignment.center,
                  color: Colors.red,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    t.label,
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final game = widget.game;
    final gameKey = game.trim().toLowerCase();
    final modes = GameModes.forGame(game);

    final tiles = <_Tile>[
      const _Tile(
        'ALL',
        'all',
        Icons.apps,
        Color(0xFF424242),
        Color(0xFF111111),
        null,
        null,
      ),
      for (final m in modes)
        _Tile(m.label, slugOf(m.label), m.icon, m.c1, m.c2, m.label, m),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(
          game.toUpperCase(),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.red,
      ),
      body: FutureBuilder<List<String>>(
        future: assetsFuture,
        builder: (context, assetSnap) {
          final assets = assetSnap.data ?? const <String>[];

          if (kIsWeb) {
            if (!_webLoaded) {
              return const Center(child: CircularProgressIndicator());
            }
            if (_webError != null) {
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Tournament count load nahi ho paya: $_webError',
                      textAlign: TextAlign.center,
                    ),
                    TextButton(
                      onPressed: _loadWebTournaments,
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              );
            }
            return _buildGrid(assets, _webTournaments, tiles, gameKey);
          }

          return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: tournamentsStream,
            builder: (context, snapshot) {
              final docs = snapshot.data?.docs ?? [];

              int countFor(String? mode) {
                return docs.where((d) {
                  final m = d.data();
                  final status = normalizeTournamentStatus(m['status']);
                  if (status == 'completed' || status == 'cancelled') {
                    return false;
                  }
                  final g = (m['game'] ?? '').toString().trim().toLowerCase();
                  if (g != gameKey) return false;
                  if (mode == null) return true;
                  return m['mode'] == mode;
                }).length;
              }

              return GridView.builder(
                padding: const EdgeInsets.all(16),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  childAspectRatio: 0.82,
                ),
                itemCount: tiles.length,
                itemBuilder: (context, i) {
                  final t = tiles[i];
                  final count = countFor(t.mode);
                  final image = imageFor(assets, t.slug);

                  return GestureDetector(
                    onTap: () => openTile(context, t),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Column(
                        children: [
                          Expanded(
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                if (image != null)
                                  Image.asset(
                                    image,
                                    fit: BoxFit.cover,
                                    filterQuality: FilterQuality.high,
                                    errorBuilder: (context, error, stack) =>
                                        Container(color: t.c2),
                                  )
                                else
                                  Container(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: [t.c1, t.c2],
                                      ),
                                    ),
                                    child: Center(
                                      child: Icon(
                                        t.icon,
                                        size: 44,
                                        color: Colors.white70,
                                      ),
                                    ),
                                  ),
                                Positioned(
                                  top: 8,
                                  right: 8,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.black54,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.circle,
                                          size: 7,
                                          color: count > 0
                                              ? Colors.greenAccent
                                              : Colors.grey,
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
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            width: double.infinity,
                            height: 36,
                            alignment: Alignment.center,
                            color: Colors.red,
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Text(
                              t.label,
                              maxLines: 2,
                              textAlign: TextAlign.center,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          );
        },
      ),
    );
  }
}

// ===== FILE END =====
