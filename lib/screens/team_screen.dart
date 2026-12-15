import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

class TeamScreen extends StatefulWidget {
  final String game;
  const TeamScreen({super.key, this.game = 'Free Fire'});

  @override
  State<TeamScreen> createState() => _TeamScreenState();
}

class _TeamScreenState extends State<TeamScreen> {
  static const List<String> teamGames = ['Free Fire', 'BGMI'];

  late String game;
  late final String uid;
  late final DocumentReference<Map<String, dynamic>> teamRef;
  late final DocumentReference<Map<String, dynamic>> profileRef;

  final duoNameC = TextEditingController();
  final duoUidC = TextEditingController();
  final duoWaC = TextEditingController();
  final squadNameC = List.generate(3, (_) => TextEditingController());
  final squadUidC = List.generate(3, (_) => TextEditingController());

  Map<String, dynamic> allGames = {};
  Map<String, dynamic> profile = {};

  bool loading = true;
  bool savingDuo = false;
  bool savingSquad = false;

  @override
  void initState() {
    super.initState();
    game = teamGames.contains(widget.game) ? widget.game : 'Free Fire';
    uid = FirebaseAuth.instance.currentUser!.uid;
    final db = FirebaseFirestore.instance;
    teamRef = db.collection('teams').doc(uid);
    profileRef = db.collection('profiles').doc(uid);
    load();
  }

  Future<void> load() async {
    try {
      final t = await teamRef.get();
      final g = t.data()?['games'];
      if (g is Map) allGames = Map<String, dynamic>.from(g);
    } catch (_) {}

    try {
      final p = await profileRef.get();
      profile = p.data() ?? {};
    } catch (_) {}

    fill();
    if (mounted) setState(() => loading = false);
  }

  // Is game mein tumhari apni UID
  String get myGameUid {
    final g = profile['games'];
    if (g is Map) {
      final acc = g[game];
      if (acc is Map) return (acc['gameId'] ?? '').toString();
      if (g.isNotEmpty) return '';
    }
    return game == 'Free Fire' ? (profile['gameId'] ?? '').toString() : '';
  }

  // Saved team ko text boxes mein bharo
  void fill() {
    final g = allGames[game];

    final duo = (g is Map) ? g['duo'] : null;
    duoNameC.text = (duo is Map) ? (duo['name'] ?? '').toString() : '';
    duoUidC.text = (duo is Map) ? (duo['uid'] ?? '').toString() : '';
    duoWaC.text = (duo is Map) ? (duo['whatsapp'] ?? '').toString() : '';

    final squad = (g is Map) ? g['squad'] : null;
    for (int i = 0; i < 3; i++) {
      Map? m;
      if (squad is List && i < squad.length && squad[i] is Map) {
        m = squad[i] as Map;
      }
      squadNameC[i].text = (m?['name'] ?? '').toString();
      squadUidC[i].text = (m?['uid'] ?? '').toString();
    }
  }

  void showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  // Dost ka naam aur UID check karo
  String? checkMember(String name, String tUid) {
    if (name.length < 2 || name.length > 30) {
      return 'Dost ka game name 2 se 30 akshar ka hona chahiye';
    }
    if (!RegExp(r'^[0-9]{5,15}$').hasMatch(tUid)) {
      return 'Dost ki UID sirf ank mein likho (5 se 15 ank)';
    }
    if (myGameUid.isNotEmpty && tUid == myGameUid) {
      return 'Ye tumhari apni UID hai. Dost ki UID likho';
    }
    return null;
  }

  // Mobile number: 10 ank ka ho to +91 laga do
  String? normalizeMobile(String raw) {
    var s = raw.replaceAll(RegExp(r'[\s\-()]'), '');
    if (s.startsWith('00')) s = '+${s.substring(2)}';

    final digits = s.startsWith('+') ? s.substring(1) : s;
    if (!RegExp(r'^[0-9]+$').hasMatch(digits)) return null;

    if (!s.startsWith('+')) {
      if (digits.length == 10) return '+91$digits';
      if (digits.length == 12 && digits.startsWith('91')) return '+$digits';
      return null;
    }

    if (digits.length < 10 || digits.length > 15) return null;
    return s;
  }

  Map<String, dynamic> gameMap() {
    final cur = allGames[game];
    return cur is Map ? Map<String, dynamic>.from(cur) : <String, dynamic>{};
  }

  // ===== Duo save =====
  Future<void> saveDuo() async {
    final name = duoNameC.text.trim();
    final tUid = duoUidC.text.trim();
    final waRaw = duoWaC.text.trim();

    final err = checkMember(name, tUid);
    if (err != null) {
      showMessage(err);
      return;
    }

    String wa = '';
    if (waRaw.isNotEmpty) {
      final n = normalizeMobile(waRaw);
      if (n == null) {
        showMessage('Sahi WhatsApp number likho (country code ke saath ho to +...)');
        return;
      }
      wa = n;
    }

    setState(() => savingDuo = true);

    try {
      final duo = {'name': name, 'uid': tUid, 'whatsapp': wa};

      await teamRef.set({
        'games': {
          game: {'duo': duo},
        },
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      final m = gameMap();
      m['duo'] = duo;
      allGames[game] = m;

      showMessage('Duo teammate save ho gaya!');
    } catch (e) {
      showMessage('Error: $e');
    } finally {
      if (mounted) setState(() => savingDuo = false);
    }
  }

  Future<void> removeDuo() async {
    try {
      await teamRef.update({
        FieldPath(['games', game, 'duo']): FieldValue.delete(),
      });
      final m = gameMap();
      m.remove('duo');
      allGames[game] = m;
      if (!mounted) return;
      setState(fill);
      showMessage('Duo teammate hata diya');
    } catch (e) {
      showMessage('Error: $e');
    }
  }

  // ===== Squad save =====
  Future<void> saveSquad() async {
    final members = <Map<String, String>>[];
    final seen = <String>{};

    for (int i = 0; i < 3; i++) {
      final name = squadNameC[i].text.trim();
      final tUid = squadUidC[i].text.trim();

      final err = checkMember(name, tUid);
      if (err != null) {
        showMessage('Teammate ${i + 1}: $err');
        return;
      }
      if (!seen.add(tUid)) {
        showMessage('Teammate ${i + 1} ki UID dobara likhi hai. Har dost ki UID alag honi chahiye');
        return;
      }
      members.add({'name': name, 'uid': tUid});
    }

    setState(() => savingSquad = true);

    try {
      await teamRef.set({
        'games': {
          game: {'squad': members},
        },
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      final m = gameMap();
      m['squad'] = members;
      allGames[game] = m;

      showMessage('Squad team save ho gayi!');
    } catch (e) {
      showMessage('Error: $e');
    } finally {
      if (mounted) setState(() => savingSquad = false);
    }
  }

  Future<void> removeSquad() async {
    try {
      await teamRef.update({
        FieldPath(['games', game, 'squad']): FieldValue.delete(),
      });
      final m = gameMap();
      m.remove('squad');
      allGames[game] = m;
      if (!mounted) return;
      setState(fill);
      showMessage('Squad team hata di');
    } catch (e) {
      showMessage('Error: $e');
    }
  }

  @override
  void dispose() {
    duoNameC.dispose();
    duoUidC.dispose();
    duoWaC.dispose();
    for (final c in squadNameC) {
      c.dispose();
    }
    for (final c in squadUidC) {
      c.dispose();
    }
    super.dispose();
  }

  Widget sectionCard(
    String title,
    IconData icon,
    bool saved,
    List<Widget> children,
  ) {
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: Colors.red, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (saved)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.green,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Text(
                      '✓ SAVED',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final g = allGames[game];
    final duo = (g is Map) ? g['duo'] : null;
    final squad = (g is Map) ? g['squad'] : null;
    final hasDuo = duo is Map && (duo['name'] ?? '').toString().isNotEmpty;
    final hasSquad = squad is List && squad.length >= 3;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'My Team',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.red,
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                DropdownButtonFormField<String>(
                  initialValue: game,
                  decoration: const InputDecoration(
                    labelText: 'Game',
                    prefixIcon: Icon(Icons.sports_esports),
                    border: OutlineInputBorder(),
                  ),
                  items: teamGames
                      .map((x) => DropdownMenuItem(value: x, child: Text(x)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      setState(() {
                        game = v;
                        fill();
                      });
                    }
                  },
                ),
                const SizedBox(height: 12),

                // Apni UID ki jaankari
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: myGameUid.isEmpty
                        ? const Color(0x33FF9800)
                        : const Color(0x1F4CAF50),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    myGameUid.isEmpty
                        ? 'Tumhari $game UID abhi save nahi hai. Pehle My Profile mein apna game name aur UID save karo.'
                        : 'Tumhari $game UID: $myGameUid',
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
                const SizedBox(height: 16),

                // ===== Duo =====
                sectionCard('Duo teammate', Icons.people, hasDuo, [
                  const Text(
                    'Duo match mein tum isi dost ke saath join hoge. Dost ko RANZOWIN account banane ki zarurat nahi.',
                    style: TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: duoNameC,
                    decoration: const InputDecoration(
                      labelText: 'Dost ka game name',
                      prefixIcon: Icon(Icons.sports_esports),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: duoUidC,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Dost ki game UID',
                      prefixIcon: Icon(Icons.tag),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: duoWaC,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Dost ka WhatsApp number (optional)',
                      prefixIcon: Icon(Icons.phone_outlined),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: savingDuo ? null : saveDuo,
                      child: savingDuo
                          ? const CircularProgressIndicator(color: Colors.white)
                          : const Text(
                              'SAVE DUO TEAMMATE',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                    ),
                  ),
                  if (hasDuo)
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: removeDuo,
                        icon: const Icon(Icons.delete_outline, size: 18),
                        label: const Text('Hatao'),
                      ),
                    ),
                ]),

                // ===== Squad =====
                sectionCard(
                  'Squad team (tum + 3 dost)',
                  Icons.groups,
                  hasSquad,
                  [
                    const Text(
                      'Squad match mein tumhare saath ye 3 dost join honge (kul 4 players).',
                      style: TextStyle(color: Colors.grey, fontSize: 12),
                    ),
                    const SizedBox(height: 14),
                    for (int i = 0; i < 3; i++) ...[
                      Text(
                        'Teammate ${i + 1}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: squadNameC[i],
                        decoration: const InputDecoration(
                          labelText: 'Game name',
                          prefixIcon: Icon(Icons.sports_esports),
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: squadUidC[i],
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Game UID',
                          prefixIcon: Icon(Icons.tag),
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.red,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: savingSquad ? null : saveSquad,
                        child: savingSquad
                            ? const CircularProgressIndicator(
                                color: Colors.white,
                              )
                            : const Text(
                                'SAVE SQUAD TEAM',
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                      ),
                    ),
                    if (hasSquad)
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                          onPressed: removeSquad,
                          icon: const Icon(Icons.delete_outline, size: 18),
                          label: const Text('Hatao'),
                        ),
                      ),
                  ],
                ),
              ],
            ),
    );
  }
}

// ===== FILE END =====