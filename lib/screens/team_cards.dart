import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'team_screen.dart';

class TeamPerson {
  final String name;
  final String uid;
  final String whatsapp;

  const TeamPerson({
    required this.name,
    required this.uid,
    required this.whatsapp,
  });

  Map<String, dynamic> toMap() => {
    'name': name,
    'uid': uid,
    'whatsapp': whatsapp,
  };

  static TeamPerson? fromMap(dynamic m) {
    if (m is! Map) return null;
    return TeamPerson(
      name: (m['name'] ?? '').toString(),
      uid: (m['uid'] ?? '').toString(),
      whatsapp: (m['whatsapp'] ?? '').toString(),
    );
  }
}

String cleanPhone(String s) => s.trim().replaceAll(RegExp(r'[\s+-]'), '');

String? validatePerson(String name, String uid, String whatsapp) {
  if (name.isEmpty) return 'Game name is required';
  if (!RegExp(r'^[0-9]{6,15}$').hasMatch(uid)) {
    return 'Game UID: only digits (6 to 15)';
  }
  if (!RegExp(r'^[0-9]{10,15}$').hasMatch(whatsapp)) {
    return 'WhatsApp number: only digits (10 to 15)';
  }
  return null;
}

DocumentReference<Map<String, dynamic>> profileRef(String uid) =>
    FirebaseFirestore.instance.collection('profiles').doc(uid);

Future<String> ownGameId(String uid) async {
  try {
    final p = await profileRef(uid).get();
    return (p.data()?['gameId'] ?? '').toString();
  } catch (_) {
    return '';
  }
}

Widget teamField(
  TextEditingController c,
  String label,
  IconData icon, {
  TextInputType type = TextInputType.text,
}) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      controller: c,
      keyboardType: type,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: Colors.red),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
  );
}

Future<bool> confirmRemove(BuildContext context, String what) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Remove $what?'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Remove', style: TextStyle(color: Colors.red)),
        ),
      ],
    ),
  );
  return r == true;
}

// ===================== DUO TEAMMATE =====================

class DuoTeammateCard extends StatefulWidget {
  final String uid;
  final Stream<DocumentSnapshot<Map<String, dynamic>>>? profileStream;
  const DuoTeammateCard({
    super.key,
    required this.uid,
    this.profileStream,
  });

  @override
  State<DuoTeammateCard> createState() => _DuoTeammateCardState();
}

class _DuoTeammateCardState extends State<DuoTeammateCard> {
  late Stream<DocumentSnapshot<Map<String, dynamic>>> _stream;

  @override
  void initState() {
    super.initState();
    _stream = widget.profileStream ?? profileRef(widget.uid).snapshots();
  }

  @override
  void didUpdateWidget(covariant DuoTeammateCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.profileStream != widget.profileStream ||
        oldWidget.uid != widget.uid) {
      _stream = widget.profileStream ?? profileRef(widget.uid).snapshots();
    }
  }

  Future<void> _openDialog(BuildContext context, TeamPerson? current) async {
    await showDialog<bool>(
      context: context,
      builder: (_) => _DuoDialog(uid: widget.uid, current: current),
    );
  }

  Future<void> _remove(BuildContext context) async {
    final ok = await confirmRemove(context, 'teammate');
    if (!ok) return;
    await profileRef(widget.uid)
        .set({'duoTeammate': FieldValue.delete()}, SetOptions(merge: true));
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _stream,
      builder: (context, snapshot) {
        final mate = TeamPerson.fromMap(snapshot.data?.data()?['duoTeammate']);

        return Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: mate == null
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'No teammate yet. Add 1 friend (game name, game UID '
                        'and WhatsApp number) to join Duo tournaments.',
                        style: TextStyle(color: Colors.grey),
                      ),
                      const SizedBox(height: 12),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.red,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: () => _openDialog(context, null),
                        icon: const Icon(Icons.add),
                        label: const Text('Add teammate'),
                      ),
                    ],
                  )
                : Row(
                    children: [
                      const CircleAvatar(
                        backgroundColor: Colors.red,
                        child: Icon(Icons.person, color: Colors.white),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              mate.name,
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'UID: ${mate.uid}',
                              style: const TextStyle(color: Colors.grey),
                            ),
                            Text(
                              'WhatsApp: ${mate.whatsapp}',
                              style: const TextStyle(color: Colors.grey),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Edit',
                        onPressed: () => _openDialog(context, mate),
                        icon: const Icon(Icons.edit),
                      ),
                      IconButton(
                        tooltip: 'Remove',
                        onPressed: () => _remove(context),
                        icon: const Icon(Icons.delete, color: Colors.red),
                      ),
                    ],
                  ),
          ),
        );
      },
    );
  }
}

class _DuoDialog extends StatefulWidget {
  final String uid;
  final TeamPerson? current;
  const _DuoDialog({required this.uid, this.current});

  @override
  State<_DuoDialog> createState() => _DuoDialogState();
}

class _DuoDialogState extends State<_DuoDialog> {
  late final TextEditingController nameC = TextEditingController(
    text: widget.current?.name ?? '',
  );
  late final TextEditingController uidC = TextEditingController(
    text: widget.current?.uid ?? '',
  );
  late final TextEditingController waC = TextEditingController(
    text: widget.current?.whatsapp ?? '',
  );
  String? error;
  bool busy = false;

  @override
  void dispose() {
    nameC.dispose();
    uidC.dispose();
    waC.dispose();
    super.dispose();
  }

  Future<void> save() async {
    final name = nameC.text.trim();
    final mateUid = uidC.text.trim();
    final wa = cleanPhone(waC.text);

    final err = validatePerson(name, mateUid, wa);
    if (err != null) {
      setState(() => error = err);
      return;
    }

    setState(() {
      busy = true;
      error = null;
    });

    try {
      final own = await ownGameId(widget.uid);
      if (own.isNotEmpty && own == mateUid) {
        setState(() {
          busy = false;
          error = 'Teammate UID cannot be same as your own UID';
        });
        return;
      }

      await profileRef(widget.uid).set({
        'duoTeammate': TeamPerson(
          name: name,
          uid: mateUid,
          whatsapp: wa,
        ).toMap(),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        busy = false;
        error = 'Save failed: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.current == null ? 'Add teammate' : 'Edit teammate'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 4),
            teamField(nameC, 'Game name', Icons.sports_esports),
            teamField(uidC, 'Game UID', Icons.tag, type: TextInputType.number),
            teamField(
              waC,
              'WhatsApp number',
              Icons.phone,
              type: TextInputType.phone,
            ),
            if (error != null)
              Text(error!, style: const TextStyle(color: Colors.red)),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.red,
            foregroundColor: Colors.white,
          ),
          onPressed: busy ? null : save,
          child: busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('Save'),
        ),
      ],
    );
  }
}

// ===================== SQUAD TEAM =====================

class SquadTeamCard extends StatefulWidget {
  final String uid;
  final Stream<DocumentSnapshot<Map<String, dynamic>>>? profileStream;
  const SquadTeamCard({
    super.key,
    required this.uid,
    this.profileStream,
  });

  @override
  State<SquadTeamCard> createState() => _SquadTeamCardState();
}

class _SquadTeamCardState extends State<SquadTeamCard> {
  late Stream<DocumentSnapshot<Map<String, dynamic>>> _stream;

  @override
  void initState() {
    super.initState();
    _stream = widget.profileStream ?? profileRef(widget.uid).snapshots();
  }

  @override
  void didUpdateWidget(covariant SquadTeamCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.profileStream != widget.profileStream ||
        oldWidget.uid != widget.uid) {
      _stream = widget.profileStream ?? profileRef(widget.uid).snapshots();
    }
  }

  Future<void> _openPage(
    BuildContext context,
    String teamName,
    List<TeamPerson> members,
  ) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SquadTeamPage(
          uid: widget.uid,
          teamName: teamName,
          members: members,
        ),
      ),
    );
  }

  Future<void> _remove(BuildContext context) async {
    final ok = await confirmRemove(context, 'squad team');
    if (!ok) return;
    await profileRef(widget.uid)
        .set({'squad': FieldValue.delete()}, SetOptions(merge: true));
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _stream,
      builder: (context, snapshot) {
        final squad = snapshot.data?.data()?['squad'];
        String teamName = '';
        final members = <TeamPerson>[];
        if (squad is Map) {
          teamName = (squad['teamName'] ?? '').toString();
          final raw = squad['members'];
          if (raw is List) {
            for (final m in raw) {
              final p = TeamPerson.fromMap(m);
              if (p != null) members.add(p);
            }
          }
        }
        final hasTeam = members.isNotEmpty;

        return Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: !hasTeam
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Squad tournaments need a team of 4 players '
                        '(you + 3 teammates). Create your team once, then '
                        'join any Squad match.',
                        style: TextStyle(color: Colors.grey),
                      ),
                      const SizedBox(height: 12),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.red,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const TeamScreen(),
                            ),
                          );
                        },
                        icon: const Icon(Icons.groups),
                        label: const Text('Create Team'),
                      ),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.shield, color: Colors.red),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              teamName.isEmpty ? 'My Squad' : teamName,
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Edit',
                            onPressed: () =>
                                _openPage(context, teamName, members),
                            icon: const Icon(Icons.edit),
                          ),
                          IconButton(
                            tooltip: 'Delete',
                            onPressed: () => _remove(context),
                            icon: const Icon(Icons.delete, color: Colors.red),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      for (final m in members)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: const CircleAvatar(
                            radius: 16,
                            backgroundColor: Colors.red,
                            child: Icon(
                              Icons.person,
                              size: 18,
                              color: Colors.white,
                            ),
                          ),
                          title: Text(
                            m.name,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Text('UID: ${m.uid}  |  ${m.whatsapp}'),
                        ),
                    ],
                  ),
          ),
        );
      },
    );
  }
}

class SquadTeamPage extends StatefulWidget {
  final String uid;
  final String teamName;
  final List<TeamPerson> members;

  const SquadTeamPage({
    super.key,
    required this.uid,
    required this.teamName,
    required this.members,
  });

  @override
  State<SquadTeamPage> createState() => _SquadTeamPageState();
}

class _SquadTeamPageState extends State<SquadTeamPage> {
  late final TextEditingController teamC = TextEditingController(
    text: widget.teamName,
  );
  late final List<TextEditingController> nameC = List.generate(
    3,
    (i) => TextEditingController(
      text: i < widget.members.length ? widget.members[i].name : '',
    ),
  );
  late final List<TextEditingController> uidC = List.generate(
    3,
    (i) => TextEditingController(
      text: i < widget.members.length ? widget.members[i].uid : '',
    ),
  );
  late final List<TextEditingController> waC = List.generate(
    3,
    (i) => TextEditingController(
      text: i < widget.members.length ? widget.members[i].whatsapp : '',
    ),
  );
  bool busy = false;

  @override
  void dispose() {
    teamC.dispose();
    for (final c in [...nameC, ...uidC, ...waC]) {
      c.dispose();
    }
    super.dispose();
  }

  void toast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> save() async {
    final team = teamC.text.trim();
    if (team.isEmpty) {
      toast('Team name is required');
      return;
    }

    final people = <TeamPerson>[];
    for (var i = 0; i < 3; i++) {
      final name = nameC[i].text.trim();
      final u = uidC[i].text.trim();
      final wa = cleanPhone(waC[i].text);
      final err = validatePerson(name, u, wa);
      if (err != null) {
        toast('Teammate ${i + 1}: $err');
        return;
      }
      people.add(TeamPerson(name: name, uid: u, whatsapp: wa));
    }

    final uids = people.map((p) => p.uid).toSet();
    if (uids.length != people.length) {
      toast('Each teammate must have a different UID');
      return;
    }

    setState(() => busy = true);
    try {
      final own = await ownGameId(widget.uid);
      if (own.isNotEmpty && uids.contains(own)) {
        if (!mounted) return;
        setState(() => busy = false);
        toast('A teammate UID is same as your own UID');
        return;
      }

      await profileRef(widget.uid).set({
        'squad': {
          'teamName': team,
          'members': people.map((p) => p.toMap()).toList(),
        },
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => busy = false);
      toast('Save failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Squad team',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.red,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'A Squad team has 4 players: you + 3 teammates.',
            style: TextStyle(color: Colors.grey),
          ),
          const SizedBox(height: 14),
          teamField(teamC, 'Team name', Icons.shield),
          for (var i = 0; i < 3; i++) ...[
            const SizedBox(height: 6),
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Teammate ${i + 1}',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    teamField(nameC[i], 'Game name', Icons.sports_esports),
                    teamField(
                      uidC[i],
                      'Game UID',
                      Icons.tag,
                      type: TextInputType.number,
                    ),
                    teamField(
                      waC[i],
                      'WhatsApp number',
                      Icons.phone,
                      type: TextInputType.phone,
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 18),
          SizedBox(
            height: 50,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
              ),
              onPressed: busy ? null : save,
              child: busy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text(
                      'Save team',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
            ),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }
}
