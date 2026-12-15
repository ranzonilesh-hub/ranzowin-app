import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../services/device_service.dart';
import 'team_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final ffNameController = TextEditingController();
  final ffUidController = TextEditingController();
  final upiController = TextEditingController();
  final holderController = TextEditingController();

  late final String uid;
  late final DocumentReference<Map<String, dynamic>> profileRef;
  late final DocumentReference<Map<String, dynamic>> payoutRef;

  Map<String, dynamic> games = {};
  String fullName = '';
  String mobile = '';
  String deviceId = '';

  bool isLoading = true;
  bool savingFf = false;
  bool savingPayout = false;

  @override
  void initState() {
    super.initState();
    uid = FirebaseAuth.instance.currentUser!.uid;
    final db = FirebaseFirestore.instance;
    profileRef = db.collection('profiles').doc(uid);
    payoutRef = db.collection('payout_details').doc(uid);
    loadAll();
  }

  Future<Map<String, dynamic>> safeGet(
    DocumentReference<Map<String, dynamic>> ref,
  ) async {
    try {
      final d = await ref.get();
      return d.data() ?? {};
    } catch (_) {
      return {};
    }
  }

  Future<void> loadAll() async {
    final db = FirebaseFirestore.instance;

    final profile = await safeGet(profileRef);
    final payout = await safeGet(payoutRef);
    final details = await safeGet(db.collection('user_details').doc(uid));
    final dev = await DeviceService.getDeviceId();

    // Free Fire ka naam aur UID
    final g = profile['games'];
    if (g is Map) games = Map<String, dynamic>.from(g);

    String ffName = '';
    String ffId = '';
    final ff = games['Free Fire'];
    if (ff is Map) {
      ffName = (ff['inGameName'] ?? '').toString();
      ffId = (ff['gameId'] ?? '').toString();
    } else if (games.isEmpty) {
      ffName = (profile['inGameName'] ?? '').toString();
      ffId = (profile['gameId'] ?? '').toString();
    }

    ffNameController.text = ffName;
    ffUidController.text = ffId;

    final upi = (payout['upiId'] ?? '').toString();
    final holder = (payout['bankHolder'] ?? '').toString();
    upiController.text = upi;
    holderController.text = holder;

    // Purana bank account number aur IFSC mita do (ab ye details nahi leni)
    final oldAccount = (payout['bankAccount'] ?? '').toString();
    final oldIfsc = (payout['ifsc'] ?? '').toString();
    if (oldAccount.isNotEmpty || oldIfsc.isNotEmpty) {
      try {
        await payoutRef.set({
          'upiId': upi,
          'bankHolder': holder,
          'bankAccount': '',
          'ifsc': '',
          'updatedAt': FieldValue.serverTimestamp(),
        });
      } catch (_) {}
    }

    fullName = (details['fullName'] ?? '').toString();
    mobile = (details['mobile'] ?? '').toString();
    deviceId = dev ?? '';

    if (mounted) setState(() => isLoading = false);
  }

  void showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  // ===== Free Fire details save =====
  Future<void> saveFreeFire() async {
    final name = ffNameController.text.trim();
    final ff = ffUidController.text.trim();

    if (name.length < 2 || name.length > 30) {
      showMessage('Free Fire name 2 se 30 akshar ka hona chahiye');
      return;
    }
    if (!RegExp(r'^[0-9]{5,15}$').hasMatch(ff)) {
      showMessage('Free Fire UID sirf ank mein likho (5 se 15 ank)');
      return;
    }

    setState(() => savingFf = true);

    try {
      await profileRef.set({
        'inGameName': name,
        'gameId': ff,
        'games': {
          'Free Fire': {'inGameName': name, 'gameId': ff},
        },
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      games['Free Fire'] = {'inGameName': name, 'gameId': ff};
      showMessage('Free Fire details save ho gayi!');
    } catch (e) {
      showMessage('Error: $e');
    } finally {
      if (mounted) setState(() => savingFf = false);
    }
  }

  // ===== Payout details save (sirf UPI ID aur holder ka naam) =====
  Future<void> savePayout() async {
    final upi = upiController.text.trim().toLowerCase();
    final holder = holderController.text.trim();

    if (!RegExp(r'^[a-zA-Z0-9.\-_]{2,64}@[a-zA-Z]{2,32}$').hasMatch(upi)) {
      showMessage('Sahi UPI ID likho (jaise name@bank)');
      return;
    }
    if (holder.length < 2 || holder.length > 80) {
      showMessage('Account holder ka naam likho');
      return;
    }

    setState(() => savingPayout = true);

    try {
      await payoutRef.set({
        'upiId': upi,
        'bankHolder': holder,
        'bankAccount': '',
        'ifsc': '',
        'updatedAt': FieldValue.serverTimestamp(),
      });
      showMessage('Payout details save ho gayi!');
    } catch (e) {
      showMessage('Error: $e');
    } finally {
      if (mounted) setState(() => savingPayout = false);
    }
  }

  Future<void> removeGame(String game) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('$game account hatayein?'),
        content: const Text(
          'Agle join par naam aur Game ID dobara poochhi jayegi.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hatao', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await profileRef.update({
        FieldPath(['games', game]): FieldValue.delete(),
      });
      if (!mounted) return;
      setState(() => games.remove(game));
      showMessage('$game account hata diya');
    } catch (e) {
      showMessage('Error: $e');
    }
  }

  @override
  void dispose() {
    ffNameController.dispose();
    ffUidController.dispose();
    upiController.dispose();
    holderController.dispose();
    super.dispose();
  }

  Widget sectionCard(String title, IconData icon, List<Widget> children) {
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
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget readRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Icon(icon, size: 20, color: Colors.grey),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(color: Colors.grey, fontSize: 12),
                ),
                const SizedBox(height: 2),
                Text(
                  value.isEmpty ? '-' : value,
                  style: const TextStyle(fontWeight: FontWeight.w600),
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
    final email = FirebaseAuth.instance.currentUser?.email ?? '';
    final shownName = fullName.isNotEmpty ? fullName : email.split('@').first;
    final initial = shownName.isEmpty ? 'P' : shownName[0].toUpperCase();

    final maskedDevice = deviceId.length > 10
        ? '${deviceId.substring(0, 6)}••••${deviceId.substring(deviceId.length - 4)}'
        : deviceId;

    final otherGames = games.keys.where((g) => g != 'Free Fire').toList()
      ..sort();

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'My Profile',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.red,
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // ===== Header =====
                Center(
                  child: Column(
                    children: [
                      CircleAvatar(
                        radius: 42,
                        backgroundColor: Colors.red,
                        child: Text(
                          initial,
                          style: const TextStyle(
                            fontSize: 36,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        shownName,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(email, style: const TextStyle(color: Colors.grey)),
                    ],
                  ),
                ),
                const SizedBox(height: 22),

                // ===== Personal details =====
                sectionCard('Personal details', Icons.person, [
                  readRow(Icons.badge_outlined, 'Name', fullName),
                  readRow(Icons.mail_outline, 'Email', email),
                  readRow(Icons.phone_outlined, 'WhatsApp number', mobile),
                ]),

                // ===== Free Fire account =====
                sectionCard('Free Fire account', Icons.sports_esports, [
                  TextField(
                    controller: ffNameController,
                    decoration: const InputDecoration(
                      labelText: 'Free Fire name',
                      hintText: 'Tumhara game name',
                      prefixIcon: Icon(Icons.sports_esports),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: ffUidController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Free Fire UID',
                      hintText: 'Tumhari game ID',
                      prefixIcon: Icon(Icons.tag),
                      border: OutlineInputBorder(),
                      helperText: 'Ye sirf tum aur admin dekh sakte hain',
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
                      onPressed: savingFf ? null : saveFreeFire,
                      child: savingFf
                          ? const CircularProgressIndicator(color: Colors.white)
                          : const Text(
                              'SAVE CHANGES',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                    ),
                  ),
                ]),

                // ===== Payout details (UPI ID + holder ka naam) =====
                sectionCard(
                  'Payout details (optional)',
                  Icons.account_balance,
                  [
                    const Text(
                      'Sirf prize payout ke liye. Zaroori nahi hai. Ye sirf tum aur admin dekh sakte hain.',
                      style: TextStyle(color: Colors.grey, fontSize: 12),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: upiController,
                      keyboardType: TextInputType.emailAddress,
                      autocorrect: false,
                      decoration: const InputDecoration(
                        labelText: 'UPI ID',
                        hintText: 'name@bank',
                        prefixIcon: Icon(Icons.qr_code_2),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: holderController,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Account holder name',
                        prefixIcon: Icon(Icons.person_outline),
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
                        onPressed: savingPayout ? null : savePayout,
                        child: savingPayout
                            ? const CircularProgressIndicator(
                                color: Colors.white,
                              )
                            : const Text(
                                'SAVE PAYOUT DETAILS',
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                      ),
                    ),
                  ],
                ),

                // ===== Dusre games ke saved accounts =====
                if (otherGames.isNotEmpty)
                  sectionCard('Saved game accounts', Icons.videogame_asset, [
                    const Text(
                      'Kisi game ka account hatane par agle join par naam aur ID dobara poochhi jayegi.',
                      style: TextStyle(color: Colors.grey, fontSize: 12),
                    ),
                    const SizedBox(height: 8),
                    for (final g in otherGames)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(
                          Icons.sports_esports,
                          color: Colors.red,
                        ),
                        title: Text(
                          g,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(
                          'Naam: ${(games[g] is Map ? games[g]['inGameName'] : '') ?? ''}\n'
                          'ID: ${(games[g] is Map ? games[g]['gameId'] : '') ?? ''}',
                        ),
                        isThreeLine: true,
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline),
                          tooltip: 'Hatao',
                          onPressed: () => removeGame(g),
                        ),
                      ),
                  ]),

                                // ===== Duo / Squad team =====
                sectionCard('Duo & Squad team', Icons.groups, [
                  const Text(
                    'Duo ya Squad match mein jin dosto ke saath join karna hai, unka game name aur UID yahan ek baar save karo.',
                    style: TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const TeamScreen(),
                          ),
                        );
                      },
                      icon: const Icon(Icons.groups),
                      label: const Text('MANAGE TEAM'),
                    ),
                  ),
                ]),
                // ===== Account and security =====
                sectionCard('Account & security', Icons.security, [
                  readRow(Icons.mail_outline, 'Email ID', email),
                  readRow(
                    Icons.phone_android,
                    'Device ID',
                    maskedDevice.isEmpty ? 'Nahi mili' : maskedDevice,
                  ),
                  const Text(
                    'Email aur Device ID account ki suraksha ke liye record hote hain, taaki ban kiye gaye players dobara wapas na aa sakein.',
                    style: TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                ]),
              ],
            ),
    );
  }
}

// ===== FILE END =====
