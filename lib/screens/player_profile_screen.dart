import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../app_version.dart';

import 'profile_screen.dart';
import 'info_page.dart';
import 'team_cards.dart';

class _ProfileData {
  final String fullName;
  final String name;
  final String gameId;
  final int matches;
  final int wins;
  final int kills;

  const _ProfileData({
    required this.fullName,
    required this.name,
    required this.gameId,
    required this.matches,
    required this.wins,
    required this.kills,
  });
}

class PlayerProfileScreen extends StatefulWidget {
  const PlayerProfileScreen({super.key});

  @override
  State<PlayerProfileScreen> createState() => _PlayerProfileScreenState();
}

class _PlayerProfileScreenState extends State<PlayerProfileScreen> {
  late final User user;
  late Future<_ProfileData> future;
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _profileStream;

  final nameCtrl = TextEditingController();
  final usernameCtrl = TextEditingController();
  final whatsappCtrl = TextEditingController();
  final ffNameCtrl = TextEditingController();
  final ffUidCtrl = TextEditingController();
  bool saving = false;

  @override
  void initState() {
    super.initState();
    user = FirebaseAuth.instance.currentUser!;
    _profileStream = FirebaseFirestore.instance
        .collection('profiles')
        .doc(user.uid)
        .snapshots()
        .asBroadcastStream();
    future = loadData();
  }

  @override
  void dispose() {
    nameCtrl.dispose();
    usernameCtrl.dispose();
    whatsappCtrl.dispose();
    ffNameCtrl.dispose();
    ffUidCtrl.dispose();
    super.dispose();
  }

  Future<_ProfileData> loadData() async {
    final db = FirebaseFirestore.instance;

    String fullName = '';
    String name = '';
    String gameId = '';
    try {
      final p = await db.collection('profiles').doc(user.uid).get();
      final data = p.data();
      fullName = (data?['fullName'] ?? '').toString();
      name = (data?['inGameName'] ?? '').toString();
      gameId = (data?['gameId'] ?? '').toString();
      nameCtrl.text = fullName;
      usernameCtrl.text = (data?['username'] ?? '').toString();
      whatsappCtrl.text = (data?['whatsapp'] ?? '').toString();
      ffNameCtrl.text = name;
      ffUidCtrl.text = gameId;
    } catch (_) {}

    int matches = 0;
    int wins = 0;
    int kills = 0;
    try {
      final leaderboard =
          await db.collection('leaderboards').doc(user.uid).get();
      final data = leaderboard.data();
      matches = ((data?['matches'] ?? 0) as num).toInt();
      wins = ((data?['wins'] ?? 0) as num).toInt();
      kills = ((data?['kills'] ?? 0) as num).toInt();
    } catch (_) {}

    return _ProfileData(
      fullName: fullName,
      name: name,
      gameId: gameId,
      matches: matches,
      wins: wins,
      kills: kills,
    );
  }

  Future<void> refresh() async {
    if (!mounted) return;
    setState(() => future = loadData());
    await future;
  }

  void toast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> saveDetails() async {
    final fullName = nameCtrl.text.trim();
    final username = usernameCtrl.text.trim().toLowerCase();
    final whatsapp = whatsappCtrl.text.trim().replaceAll(RegExp(r'[\s+-]'), '');
    final ffName = ffNameCtrl.text.trim();
    final ffUid = ffUidCtrl.text.trim();

    if (username.isNotEmpty &&
        !RegExp(r'^[a-z0-9_.]{3,20}$').hasMatch(username)) {
      toast('Username: 3-20 characters, only a-z, 0-9, _ and .');
      return;
    }
    if (whatsapp.isNotEmpty && !RegExp(r'^[0-9]{10,15}$').hasMatch(whatsapp)) {
      toast('WhatsApp number: only digits (10 to 15)');
      return;
    }
    if (ffUid.isNotEmpty && !RegExp(r'^[0-9]{6,15}$').hasMatch(ffUid)) {
      toast('Free Fire UID: only digits (6 to 15)');
      return;
    }

    setState(() => saving = true);
    try {
      await FirebaseFirestore.instance.collection('profiles').doc(user.uid).set(
        {
          'fullName': fullName,
          'username': username,
          'whatsapp': whatsapp,
          'inGameName': ffName,
          'gameId': ffUid,
          'updatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );

      if (!mounted) return;
      toast('Profile saved');
      await refresh();
    } catch (e) {
      if (!mounted) return;
      toast('Save failed: $e');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  void showInfo(String title, String text) {
    String body = text;
    if (title == 'Privacy Policy') body = LegalTexts.privacy;
    if (title == 'Terms & Conditions') body = LegalTexts.terms;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => InfoPage(title: title, body: body),
      ),
    );
  }

  Widget statCard(String value, String label) {
    return Expanded(
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 18),
          child: Column(
            children: [
              Text(
                value,
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Text(label, style: const TextStyle(color: Colors.grey)),
            ],
          ),
        ),
      ),
    );
  }

  Widget sectionTitle(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 22, bottom: 8),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.bold,
          color: Colors.grey,
        ),
      ),
    );
  }

  Widget menuTile(
    IconData icon,
    String title, {
    String? trailingText,
    VoidCallback? onTap,
  }) {
    return ListTile(
      leading: Icon(icon, color: Colors.red),
      title: Text(title),
      trailing: trailingText != null
          ? Text(trailingText, style: const TextStyle(color: Colors.grey))
          : const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }

  Widget inputField(
    TextEditingController ctrl,
    String label,
    String hint,
    IconData icon, {
    TextInputType type = TextInputType.text,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: ctrl,
        keyboardType: type,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          prefixIcon: Icon(icon, color: Colors.red),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
    );
  }

  Widget detailsCard() {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            inputField(nameCtrl, 'Name', 'Your full name', Icons.person),
            inputField(
              usernameCtrl,
              'Username',
              'e.g. nilesh_maurya',
              Icons.alternate_email,
            ),
            inputField(
              whatsappCtrl,
              'WhatsApp number',
              'e.g. 9876543210',
              Icons.phone,
              type: TextInputType.phone,
            ),
            inputField(
              ffNameCtrl,
              'Free Fire name',
              'Your game name',
              Icons.sports_esports,
            ),
            inputField(
              ffUidCtrl,
              'Free Fire UID',
              'Your game UID',
              Icons.tag,
              type: TextInputType.number,
            ),
            Align(
              alignment: Alignment.centerRight,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 12,
                  ),
                ),
                onPressed: saving ? null : saveDetails,
                child: saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text(
                        'Save changes',
                        style: TextStyle(fontWeight: FontWeight.bold),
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
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Profile',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.red,
      ),
      body: FutureBuilder<_ProfileData>(
        future: future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          const empty = _ProfileData(
            fullName: '',
            name: '',
            gameId: '',
            matches: 0,
            wins: 0,
            kills: 0,
          );
          final d = snapshot.data ?? empty;

          final emailName = (user.email ?? 'Player').split('@').first;
          final displayName = d.fullName.isNotEmpty
              ? d.fullName
              : (d.name.isNotEmpty ? d.name : emailName);
          final initial = displayName.isEmpty
              ? 'P'
              : displayName[0].toUpperCase();
          final playerId = user.uid.substring(0, 6).toUpperCase();
          final winPercent = d.matches == 0
              ? 0
              : (d.wins * 100 / d.matches).round();

          return RefreshIndicator(
            onRefresh: refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 28),
                  decoration: BoxDecoration(
                    color: const Color(0xFF9B1B1B),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Column(
                    children: [
                      CircleAvatar(
                        radius: 46,
                        backgroundColor: Colors.black,
                        child: Text(
                          initial,
                          style: const TextStyle(
                            fontSize: 38,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        displayName,
                        style: const TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'ID: $playerId',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.amber,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    statCard('${d.matches}', 'Matches'),
                    const SizedBox(width: 12),
                    statCard('${d.wins}', 'Wins'),
                    const SizedBox(width: 12),
                    statCard('$winPercent%', 'Win %'),
                  ],
                ),
                sectionTitle('Personal details'),
                detailsCard(),
                sectionTitle('Duo teammate'),
                DuoTeammateCard(uid: user.uid, profileStream: _profileStream),
                sectionTitle('Squad team'),
                SquadTeamCard(uid: user.uid, profileStream: _profileStream),
                sectionTitle('Account'),
                Card(
                  margin: EdgeInsets.zero,
                  child: Column(
                    children: [
                      menuTile(
                        Icons.tag,
                        'Game ID',
                        trailingText: d.gameId.isEmpty ? 'Not set' : d.gameId,
                      ),
                      const Divider(height: 1),
                      menuTile(
                        Icons.local_fire_department,
                        'Total Kills',
                        trailingText: '${d.kills}',
                      ),
                    ],
                  ),
                ),
                sectionTitle('Settings'),
                Card(
                  margin: EdgeInsets.zero,
                  child: Column(
                    children: [
                      menuTile(
                        Icons.person,
                        'My Profile',
                        onTap: () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const ProfileScreen(),
                            ),
                          );
                          refresh();
                        },
                      ),
                      const Divider(height: 1),
                      menuTile(
                        Icons.privacy_tip,
                        'Privacy Policy',
                        onTap: () => showInfo(
                          'Privacy Policy',
                          'Privacy Policy jald yahan dikhegi.',
                        ),
                      ),
                      const Divider(height: 1),
                      menuTile(
                        Icons.description,
                        'Terms & Conditions',
                        onTap: () => showInfo(
                          'Terms & Conditions',
                          'Terms & Conditions jald yahan dikhengi.',
                        ),
                      ),
                      const Divider(height: 1),
                      menuTile(
                        Icons.code,
                        'About App',
                        onTap: () => showInfo(
                          'ARENA Tournament',
                          'Version $kAppVersion (Build $kAppBuildNumber)\nGaming tournament app.',
                        ),
                      ),
                      const Divider(height: 1),
                      menuTile(
                        Icons.person_pin,
                        'App Developer',
                        onTap: () => showInfo(
                          'App Developer',
                          '''THIS APP IS PROUDLY DEVELOPED AND OWNED BY MR.NILESH MAURYA.
IF YOU WANT TO BUILD YOUR CUSTOMIZE APP:CONTACT:- EMAIL-nileshmaurya2k3@gmail.com.''',
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 22),
                SizedBox(
                  height: 50,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.red,
                      side: const BorderSide(color: Colors.red),
                    ),
                    onPressed: () async {
                      Navigator.of(context).popUntil((r) => r.isFirst);
                      await FirebaseAuth.instance.signOut();
                    },
                    icon: const Icon(Icons.logout),
                    label: const Text(
                      'Logout',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
              ],
            ),
          );
        },
      ),
    );
  }
}
