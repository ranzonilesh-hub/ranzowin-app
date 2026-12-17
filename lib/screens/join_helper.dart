import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../services/firestore_rest_service.dart';
import '../services/notification_service.dart';
import 'add_coins_screen.dart';
import 'team_screen.dart';

const bool requireGameId = true;

// Is match mein ek team mein kitne players hote hain (khud ko milake)
int teamSizeFor(Map<String, dynamic> data) {
  final explicit = data['teamSize'];
  if (explicit is num && explicit >= 1) return explicit.toInt();

  final mode = (data['mode'] ?? '').toString().toUpperCase();
  final vs = RegExp(r'(\d+)\s*VS\s*(\d+)').firstMatch(mode);
  if (vs != null) return int.tryParse(vs.group(1) ?? '') ?? 1;
  if (mode.contains('SQUAD')) return 4;
  if (mode.contains('DUO')) return 2;
  return 1;
}

Map<String, String>? _person(dynamic m) {
  if (m is! Map) return null;
  final name = (m['name'] ?? '').toString().trim();
  final tUid = (m['uid'] ?? '').toString().trim();
  if (name.isEmpty || tUid.isEmpty) return null;
  return {
    'name': name,
    'uid': tUid,
    'whatsapp': (m['whatsapp'] ?? '').toString(),
  };
}

// Saved teammates: pehle teams/{uid} (My Team screen), na mile to purana profile data
Future<List<Map<String, String>>> loadTeammates(
  String uid,
  String game,
  int need,
) async {
  final db = FirebaseFirestore.instance;
  final out = <Map<String, String>>[];

  if (kIsWeb) {
    try {
      final rest = FirestoreRestService();
      final t = await rest.getDocument('teams/$uid');
      final games = t == null
          ? null
          : rest.decodeFields(
              Map<String, dynamic>.from(t['fields'] as Map),
            )['games'];
      final g = games is Map ? games[game] : null;
      if (g is Map) {
        if (need == 1) {
          final p = _person(g['duo']);
          if (p != null) out.add(p);
        } else {
          final squad = g['squad'];
          if (squad is List) {
            for (final member in squad) {
              final p = _person(member);
              if (p != null) out.add(p);
            }
          }
        }
      }
      if (out.length >= need) return out.take(need).toList();
      out.clear();

      final p = await rest.getDocument('profiles/$uid');
      final profile = p == null
          ? null
          : rest.decodeFields(Map<String, dynamic>.from(p['fields'] as Map));
      if (need == 1) {
        final teammate = _person(profile?['duoTeammate']);
        if (teammate != null) out.add(teammate);
      } else {
        final squad = profile?['squad'];
        final members = squad is Map ? squad['members'] : null;
        if (members is List) {
          for (final member in members) {
            final teammate = _person(member);
            if (teammate != null) out.add(teammate);
          }
        }
      }
      return out.length >= need ? out.take(need).toList() : [];
    } catch (error) {
      throw Exception('Team info load failed: $error');
    }
  }

  try {
    final t = await db.collection('teams').doc(uid).get();
    final games = t.data()?['games'];
    final g = games is Map ? games[game] : null;
    if (g is Map) {
      if (need == 1) {
        final p = _person(g['duo']);
        if (p != null) out.add(p);
      } else {
        final sq = g['squad'];
        if (sq is List) {
          for (final m in sq) {
            final p = _person(m);
            if (p != null) out.add(p);
          }
        }
      }
    }
  } catch (_) {}

  if (out.length >= need) return out.take(need).toList();

  out.clear();
  try {
    final p = await db.collection('profiles').doc(uid).get();
    final d = p.data();
    if (need == 1) {
      final x = _person(d?['duoTeammate']);
      if (x != null) out.add(x);
    } else {
      final sq = d?['squad'];
      final members = sq is Map ? sq['members'] : null;
      if (members is List) {
        for (final m in members) {
          final x = _person(m);
          if (x != null) out.add(x);
        }
      }
    }
  } catch (_) {}

  return out.length >= need ? out.take(need).toList() : <Map<String, String>>[];
}

Future<void> joinWithName(
  BuildContext context,
  QueryDocumentSnapshot doc,
) async {
  await joinTournamentData(context, doc.id, doc.data() as Map<String, dynamic>);
}

Future<void> joinTournamentData(
  BuildContext context,
  String tournamentId,
  Map<String, dynamic> data,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  final uid = FirebaseAuth.instance.currentUser?.uid;
  if (uid == null) return;

  final status = (data['status'] ?? 'upcoming').toString();
  final players = List<String>.from(data['players'] ?? []);
  final maxPlayers = data['maxPlayers'] ?? 0;
  final fee = ((data['entryFee'] ?? 0) as num).toInt();
  final isPaid = (data['isPaid'] ?? false) == true && fee > 0;
  final tournamentName = (data['name'] ?? '').toString();

  final gameNameRaw = (data['game'] ?? '').toString().trim();
  final gameName = gameNameRaw.isEmpty ? 'Other' : gameNameRaw;

  if (status == 'cancelled') {
    messenger.showSnackBar(
      const SnackBar(content: Text('Yeh tournament cancel ho chuka hai')),
    );
    return;
  }
  if (status == 'completed') {
    messenger.showSnackBar(
      const SnackBar(content: Text('Yeh tournament khatam ho chuka hai')),
    );
    return;
  }
  if (players.contains(uid)) {
    messenger.showSnackBar(
      const SnackBar(content: Text('Aap pehle se join kar chuke ho')),
    );
    return;
  }
  // Team match mein poori team ke liye spots aur fee lagti hai (duo = 2, squad = 4)
  final teamSize = teamSizeFor(data);
  final needMates = teamSize - 1;
  final totalFee = fee * teamSize;
  final feeText = teamSize > 1
      ? '$totalFee coins ($fee x $teamSize players)'
      : '$fee coins';

  if (players.length >= maxPlayers) {
    messenger.showSnackBar(
      const SnackBar(content: Text('Tournament full ho gaya')),
    );
    return;
  }
  if (players.length + teamSize > maxPlayers) {
    final left = maxPlayers - players.length;
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          'Is team ke liye $teamSize spots chahiye, sirf $left bachi hain',
        ),
      ),
    );
    return;
  }

  // ===== Team match (Duo / Squad): saved teammates chahiye =====
  var teammates = <Map<String, String>>[];

  if (needMates > 0) {
    try {
      teammates = await loadTeammates(uid, gameName, needMates);
    } catch (error) {
      if (context.mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text('Team details load nahi hue: $error')),
        );
      }
      return;
    }
    if (!context.mounted) return;

    if (teammates.length < needMates) {
      final goTeam = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Teammate chahiye'),
          content: Text(
            'Is match mein $teamSize players ki team khelti hai.\n\n'
            'Pehle My Team mein '
            '${needMates == 1 ? 'apna dost' : '$needMates dost'} add karo, '
            'phir join karo.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('MY TEAM'),
            ),
          ],
        ),
      );
      if (goTeam == true) {
        navigator.push(
          MaterialPageRoute(builder: (_) => TeamScreen(game: gameName)),
        );
      }
      return;
    }
  }
  final mateNames = teammates.map((t) => t['name'] ?? '').join(', ');

  final db = FirebaseFirestore.instance;
  final walletRef = db.collection('wallets').doc(uid);

  int balance = 0;
  if (isPaid) {
    try {
      if (kIsWeb) {
        final rest = FirestoreRestService();
        final wallet = await rest.getDocument('wallets/$uid');
        final fields = wallet == null
            ? <String, dynamic>{}
            : rest.decodeFields(
                Map<String, dynamic>.from(wallet['fields'] as Map),
              );
        balance = ((fields['balance'] ?? 0) as num).toInt();
      } else {
        final w = await walletRef.get();
        balance = ((w.data()?['balance'] ?? 0) as num).toInt();
      }
    } catch (error) {
      if (kIsWeb) {
        if (context.mounted) {
          messenger.showSnackBar(
            SnackBar(content: Text('Wallet load nahi hua: $error')),
          );
        }
        return;
      }
    }

    if (!context.mounted) return;

    if (balance < totalFee) {
      final goAdd = await showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Coins kam hain'),
          content: Text(
            'Is tournament ki entry $feeText hai.\n'
            'Aapke wallet mein $balance coins hain.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('ADD COINS'),
            ),
          ],
        ),
      );

      if (goAdd == true) {
        navigator.push(
          MaterialPageRoute(builder: (_) => const AddCoinsScreen()),
        );
      }
      return;
    }
  }

  final profileRef = db.collection('profiles').doc(uid);

  Map<String, dynamic> profile = {};
  try {
    if (kIsWeb) {
      final rest = FirestoreRestService();
      final profileDoc = await rest.getDocument('profiles/$uid');
      profile = profileDoc == null
          ? <String, dynamic>{}
          : rest.decodeFields(
              Map<String, dynamic>.from(profileDoc['fields'] as Map),
            );
    } else {
      final profileDoc = await profileRef.get();
      profile = profileDoc.data() ?? {};
    }
  } catch (error) {
    if (kIsWeb) {
      if (context.mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text('Profile load nahi hua: $error')),
        );
      }
      return;
    }
  }

  final gamesRaw = profile['games'];
  final games = gamesRaw is Map
      ? Map<String, dynamic>.from(gamesRaw)
      : <String, dynamic>{};
  final savedRaw = games[gameName];
  final saved = savedRaw is Map
      ? Map<String, dynamic>.from(savedRaw)
      : <String, dynamic>{};

  final savedName = (saved['inGameName'] ?? '').toString();
  final savedGameId = (saved['gameId'] ?? '').toString();
  final hasSaved =
      savedName.length >= 2 && (!requireGameId || savedGameId.isNotEmpty);

  if (!context.mounted) return;

  String inGameName;
  String gameId;

  if (hasSaved) {
    inGameName = savedName;
    gameId = savedGameId;

    if (isPaid || teammates.isNotEmpty) {
      final lines = <String>[
        if (isPaid)
          'Entry fee: $feeText\n'
              'Aapke wallet mein: $balance coins\n'
              'Join ke baad bachenge: ${balance - totalFee} coins',
        if (teammates.isNotEmpty) 'Team: aap + $mateNames',
        '$gameName account: $inGameName',
      ];

      final confirm = await showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Join karein?'),
          content: Text(lines.join('\n\n')),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Join'),
            ),
          ],
        ),
      );
      if (confirm != true) return;
    }
  } else {
    final nameController = TextEditingController(
      text: (profile['inGameName'] ?? '').toString(),
    );
    final gameIdController = TextEditingController(
      text: (profile['gameId'] ?? '').toString(),
    );

    final result = await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('$gameName mein join karo'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (isPaid) ...[
                Text(
                  'Entry fee: $feeText\n'
                  'Aapke wallet mein: $balance coins\n'
                  'Join ke baad bachenge: ${balance - totalFee} coins',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
              ],
              if (teammates.isNotEmpty) ...[
                Text(
                  'Team: aap + $mateNames',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
              ],
              TextField(
                controller: nameController,
                decoration: const InputDecoration(
                  labelText: 'In-game name',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: gameIdController,
                decoration: InputDecoration(
                  labelText: requireGameId
                      ? 'Game ID / UID'
                      : 'Game ID / UID (optional)',
                  helperText:
                      'Ek baar save hoga. $gameName ke agle matches mein dobara nahi poochhenge. '
                      'Sirf tum aur admin dekh sakte hain.',
                  helperMaxLines: 3,
                  border: const OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, {
              'name': nameController.text.trim(),
              'gameId': gameIdController.text.trim(),
            }),
            child: const Text('Join'),
          ),
        ],
      ),
    );

    if (result == null || result is! Map) return;

    inGameName = (result['name'] ?? '').toString();
    gameId = (result['gameId'] ?? '').toString();

    if (inGameName.length < 2 || inGameName.length > 30) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('In-game name 2 se 30 akshar ka hona chahiye'),
        ),
      );
      return;
    }

    if (requireGameId && gameId.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Game ID likhna zaroori hai')),
      );
      return;
    }

    if (gameId.length > 30) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Game ID 30 akshar se chhoti rakho')),
      );
      return;
    }
  }

  try {
    final batch = db.batch();

    if (isPaid) {
      batch.update(walletRef, {
        'balance': FieldValue.increment(-totalFee),
        'updatedAt': FieldValue.serverTimestamp(),
        'lastJoin': tournamentId,
      });

      final shortName = tournamentName.length > 60
          ? tournamentName.substring(0, 60)
          : tournamentName;
      batch.set(
        db.collection('wallet_transactions').doc('join_${tournamentId}_$uid'),
        {
          'uid': uid,
          'type': 'join',
          'tournamentId': tournamentId,
          'tournamentName': shortName,
          'amount': totalFee,
          'createdAt': FieldValue.serverTimestamp(),
        },
      );
    }

    // Captain + teammates ke spots (teammates ke liye uid_m1, uid_m2... placeholder)
    final teamIds = <String>[
      uid,
      for (var i = 1; i <= needMates; i++) '${uid}_m$i',
    ];
    final tournamentRef = db.collection('tournaments').doc(tournamentId);
    batch.update(tournamentRef, {'players': FieldValue.arrayUnion(teamIds)});

    batch.set(tournamentRef.collection('entries').doc(uid), {
      'uid': uid,
      'inGameName': inGameName,
      // Sirf teammates ke naam (entries sabko dikhti hain), UID/WhatsApp nahi
      if (teammates.isNotEmpty) 'teamSize': teamSize,
      if (teammates.isNotEmpty)
        'teammates': teammates.map((t) => {'name': t['name'] ?? ''}).toList(),
      'joinedAt': FieldValue.serverTimestamp(),
    });

    if (!hasSaved) {
      batch.set(profileRef, {
        'inGameName': inGameName,
        'gameId': gameId,
        'games': {
          gameName: {'inGameName': inGameName, 'gameId': gameId},
        },
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    }

    await batch.commit();
    NotificationService.subscribeToTournament(tournamentId);

    final base = isPaid
        ? 'Join ho gaya! $totalFee coins kate.'
        : 'Join ho gaya!';
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          teammates.isNotEmpty ? '$base Team: aap + $mateNames' : base,
        ),
      ),
    );
  } on FirebaseException catch (e) {
    if (e.code == 'permission-denied') {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            isPaid
                ? 'Join nahi ho paya. Coins kam ho sakte hain, ya tournament full ya band ho gaya hai.'
                : 'Join nahi ho paya. Tournament full ya band ho sakta hai.',
          ),
        ),
      );
    } else {
      messenger.showSnackBar(SnackBar(content: Text('Error: ${e.message}')));
    }
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('Error: $e')));
  }
}

// ===== FILE END =====
