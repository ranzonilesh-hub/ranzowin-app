import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../services/ban_service.dart';

class AdminBanScreen extends StatefulWidget {
  const AdminBanScreen({super.key});

  @override
  State<AdminBanScreen> createState() => _AdminBanScreenState();
}

class _AdminBanScreenState extends State<AdminBanScreen> {
  static const _banPageSize = 100;
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _bansStream;
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> _olderBans = [];
  bool _hasMoreBans = false;
  bool _loadingMoreBans = false;
  static const types = {
    'email': 'Email ID',
    'device': 'Device ID',
    'upi': 'UPI ID',
    'bank': 'Bank account',
    'ff': 'Free Fire UID',
  };

  final db = FirebaseFirestore.instance;
  final searchController = TextEditingController();
  final reasonController = TextEditingController();

  String type = 'email';
  bool searching = false;
  bool banning = false;
  bool searched = false;

  String? foundUid;
  String foundName = '';
  String foundFfName = '';
  List<Map<String, dynamic>> identifiers = [];

  @override
  void initState() {
    super.initState();
    _bansStream = db
        .collection('bans')
        .orderBy('bannedAt', descending: true)
        .limit(_banPageSize)
        .snapshots();
  }

  Future<void> _loadMoreBans(
    QueryDocumentSnapshot<Map<String, dynamic>> cursor,
  ) async {
    if (_loadingMoreBans) return;
    setState(() => _loadingMoreBans = true);
    try {
      final page = await db
          .collection('bans')
          .orderBy('bannedAt', descending: true)
          .startAfterDocument(cursor)
          .limit(_banPageSize)
          .get();
      if (!mounted) return;
      setState(() {
        _olderBans.addAll(page.docs);
        _hasMoreBans = page.docs.length == _banPageSize;
        _loadingMoreBans = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingMoreBans = false);
      showMessage('Error loading bans: $e');
    }
  }

  @override
  void dispose() {
    searchController.dispose();
    reasonController.dispose();
    super.dispose();
  }

  void showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  String cleanValue(String t, String v) {
    final s = v.trim();
    if (t == 'email' || t == 'upi' || t == 'device') return s.toLowerCase();
    return s;
  }

  Future<Map<String, dynamic>> getDoc(String col, String uid) async {
    try {
      final d = await db.collection(col).doc(uid).get();
      return d.data() ?? {};
    } catch (_) {
      return {};
    }
  }

  Future<String?> findUid(String t, String v) async {
    QuerySnapshot<Map<String, dynamic>> q;
    switch (t) {
      case 'email':
        q = await db
            .collection('devices')
            .where('email', isEqualTo: v)
            .limit(1)
            .get();
        break;
      case 'device':
        q = await db
            .collection('devices')
            .where('deviceId', isEqualTo: v)
            .limit(1)
            .get();
        break;
      case 'upi':
        q = await db
            .collection('payout_details')
            .where('upiId', isEqualTo: v)
            .limit(1)
            .get();
        break;
      case 'bank':
        q = await db
            .collection('payout_details')
            .where('bankAccount', isEqualTo: v)
            .limit(1)
            .get();
        break;
      default:
        q = await db
            .collection('profiles')
            .where('gameId', isEqualTo: v)
            .limit(1)
            .get();
    }
    return q.docs.isEmpty ? null : q.docs.first.id;
  }

  Future<void> search() async {
    final v = cleanValue(type, searchController.text);
    if (v.isEmpty) {
      showMessage('Pehle value likho');
      return;
    }

    setState(() {
      searching = true;
      searched = false;
      foundUid = null;
      identifiers = [];
    });

    try {
      final uid = await findUid(type, v);

      if (uid != null) {
        final dev = await getDoc('devices', uid);
        final pay = await getDoc('payout_details', uid);
        final prof = await getDoc('profiles', uid);
        final det = await getDoc('user_details', uid);

        final list = <Map<String, dynamic>>[];
        void add(String t, dynamic val) {
          final s = (val ?? '').toString().trim();
          if (s.isNotEmpty) {
            list.add({'type': t, 'value': s, 'checked': true});
          }
        }

        add('email', dev['email']);
        add('device', dev['deviceId']);
        add('upi', pay['upiId']);
        add('bank', pay['bankAccount']);
        add('ff', prof['gameId']);

        foundUid = uid;
        foundName = (det['fullName'] ?? '').toString();
        foundFfName = (prof['inGameName'] ?? '').toString();
        identifiers = list;
      }
    } catch (e) {
      showMessage('Error: $e');
    }

    if (mounted) {
      setState(() {
        searching = false;
        searched = true;
      });
    }
  }

  Future<bool> confirm(String title, String text) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Haan', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    return r == true;
  }

  Future<void> banPlayer() async {
    final uid = foundUid;
    if (uid == null) return;

    final admin = FirebaseAuth.instance.currentUser;
    if (admin?.uid == uid) {
      showMessage('Apne aap ko ban nahi kar sakte');
      return;
    }

    final picked = identifiers.where((i) => i['checked'] == true).toList();
    final ok = await confirm(
      'Player ban karein?',
      'Is player ka account band ho jayega aur ${picked.length} pehchaan ban list mein judengi.',
    );
    if (!ok) return;

    setState(() => banning = true);

    try {
      final reason = reasonController.text.trim();
      final batch = db.batch();

      for (final i in picked) {
        batch.set(
          db.collection('bans').doc(BanService.key(i['type'], i['value'])),
          {
            'type': i['type'],
            'value': i['value'].toString().toLowerCase(),
            'uid': uid,
            'reason': reason,
            'bannedBy': admin?.uid ?? '',
            'bannedAt': FieldValue.serverTimestamp(),
          },
        );
      }

      batch.set(db.collection('banned_users').doc(uid), {
        'reason': reason,
        'bannedBy': admin?.uid ?? '',
        'bannedAt': FieldValue.serverTimestamp(),
      });

      await batch.commit();

      showMessage('Player ban ho gaya');
      if (mounted) {
        setState(() {
          foundUid = null;
          identifiers = [];
          searched = false;
          searchController.clear();
          reasonController.clear();
        });
      }
    } catch (e) {
      showMessage('Error: $e');
    } finally {
      if (mounted) setState(() => banning = false);
    }
  }

  // Player nahi mila, par ye identifier ban karna hai
  Future<void> banOnlyTyped() async {
    final v = cleanValue(type, searchController.text);
    if (v.isEmpty) return;

    final ok = await confirm('Ye identifier ban karein?', '${types[type]}: $v');
    if (!ok) return;

    try {
      await db.collection('bans').doc(BanService.key(type, v)).set({
        'type': type,
        'value': v,
        'uid': '',
        'reason': reasonController.text.trim(),
        'bannedBy': FirebaseAuth.instance.currentUser?.uid ?? '',
        'bannedAt': FieldValue.serverTimestamp(),
      });
      showMessage('Ban list mein jod diya');
      if (mounted) {
        setState(() {
          searched = false;
          searchController.clear();
          reasonController.clear();
        });
      }
    } catch (e) {
      showMessage('Error: $e');
    }
  }

  Future<void> unban(QueryDocumentSnapshot<Map<String, dynamic>> doc) async {
    final uid = (doc.data()['uid'] ?? '').toString();

    final ok = await confirm(
      'Unban karein?',
      uid.isNotEmpty
          ? 'Is player ki saari pehchaan ban list se hat jayengi aur account khul jayega.'
          : 'Ye identifier ban list se hat jayega.',
    );
    if (!ok) return;

    try {
      final batch = db.batch();
      if (uid.isNotEmpty) {
        final all = await db
            .collection('bans')
            .where('uid', isEqualTo: uid)
            .get();
        for (final d in all.docs) {
          batch.delete(d.reference);
        }
        batch.delete(db.collection('banned_users').doc(uid));
      } else {
        batch.delete(doc.reference);
      }
      await batch.commit();
      showMessage('Unban ho gaya');
    } catch (e) {
      showMessage('Error: $e');
    }
  }

  Widget banTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        DropdownButtonFormField<String>(
          initialValue: type,
          decoration: const InputDecoration(
            labelText: 'Kis se dhoondhna hai',
            border: OutlineInputBorder(),
          ),
          items: types.entries
              .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
              .toList(),
          onChanged: (v) => setState(() {
            type = v ?? 'email';
            searched = false;
            foundUid = null;
          }),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: searchController,
          autocorrect: false,
          decoration: InputDecoration(
            labelText: types[type],
            border: const OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 48,
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            onPressed: searching ? null : search,
            child: searching
                ? const CircularProgressIndicator(color: Colors.white)
                : const Text(
                    'PLAYER DHOONDHO',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
          ),
        ),
        const SizedBox(height: 16),

        if (searched && foundUid == null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Is value ka koi player nahi mila.',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Chaho to sirf ye identifier ban kar sakte ho. Jo bhi ise use karega, pakda jayega.',
                    style: TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: reasonController,
                    decoration: const InputDecoration(
                      labelText: 'Wajah (optional)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton(
                    onPressed: banOnlyTyped,
                    child: const Text('SIRF YE IDENTIFIER BAN KARO'),
                  ),
                ],
              ),
            ),
          ),

        if (foundUid != null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    foundName.isEmpty ? 'Player mila' : foundName,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (foundFfName.isNotEmpty)
                    Text(
                      'Free Fire: $foundFfName',
                      style: const TextStyle(color: Colors.grey),
                    ),
                  const SizedBox(height: 8),
                  const Text(
                    'Jo pehchaan ban karni hai us par tick rakho:',
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  for (final i in identifiers)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      value: i['checked'] == true,
                      title: Text(types[i['type']] ?? i['type']),
                      subtitle: Text(i['value'].toString()),
                      onChanged: (v) =>
                          setState(() => i['checked'] = v ?? false),
                    ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: reasonController,
                    decoration: const InputDecoration(
                      labelText: 'Wajah (optional)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: banning ? null : banPlayer,
                      child: banning
                          ? const CircularProgressIndicator(color: Colors.white)
                          : const Text(
                              'PLAYER KO BAN KARO',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget listTab() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _bansStream,
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(child: Text('Error: ${snap.error}'));
        }
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final firstPage = snap.data!.docs;
        final byId = <String, QueryDocumentSnapshot<Map<String, dynamic>>>{};
        for (final doc in firstPage) {
          byId[doc.id] = doc;
        }
        for (final doc in _olderBans) {
          byId.putIfAbsent(doc.id, () => doc);
        }
        final docs = byId.values.toList();
        if (docs.isEmpty) {
          return const Center(child: Text('Ban list khali hai'));
        }
        final cursor = _olderBans.isNotEmpty
            ? _olderBans.last
            : (firstPage.isNotEmpty ? firstPage.last : null);
        final canLoadMore = cursor != null &&
            (_olderBans.isEmpty
                ? firstPage.length == _banPageSize
                : _hasMoreBans);
        return ListView.separated(
          padding: const EdgeInsets.all(8),
          itemCount: docs.length + (canLoadMore ? 1 : 0),
          separatorBuilder: (_, _) => const Divider(height: 1),
          itemBuilder: (context, i) {
            if (canLoadMore && i == docs.length) {
              return TextButton(
                onPressed: _loadingMoreBans ? null : () => _loadMoreBans(cursor),
                child: Text(
                  _loadingMoreBans ? 'Loading bans...' : 'Load more bans',
                ),
              );
            }
            final d = docs[i];
            final data = d.data();
            final t = (data['type'] ?? '').toString();
            final reason = (data['reason'] ?? '').toString();
            return ListTile(
              leading: const Icon(Icons.block, color: Colors.red),
              title: Text('${types[t] ?? t}: ${data['value']}'),
              subtitle: reason.isEmpty ? null : Text('Wajah: $reason'),
              trailing: TextButton(
                onPressed: () => unban(d),
                child: const Text('Unban'),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text(
            'Ban system',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          backgroundColor: Colors.red,
          bottom: const TabBar(
            indicatorColor: Colors.white,
            tabs: [
              Tab(text: 'Ban karo'),
              Tab(text: 'Ban list'),
            ],
          ),
        ),
        body: TabBarView(children: [banTab(), listTab()]),
      ),
    );
  }
}

// ===== FILE END =====
