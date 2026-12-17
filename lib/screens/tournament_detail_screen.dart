import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'add_coins_screen.dart';
import 'join_helper.dart';
import 'joined_players_list.dart';
import 'mode_rules.dart';
import 'results_section.dart';
import '../services/room_notification_policy.dart';
import 'tournament_ui.dart';

class TournamentDetailScreen extends StatefulWidget {
  final String tournamentId;
  const TournamentDetailScreen({super.key, required this.tournamentId});

  @override
  State<TournamentDetailScreen> createState() => _TournamentDetailScreenState();
}

class _TournamentDetailScreenState extends State<TournamentDetailScreen> {
  final roomIdController = TextEditingController();
  final roomPasswordController = TextEditingController();

  late Stream<QuerySnapshot> _tournamentStream;
  late Stream<DocumentSnapshot> _roomStream;
  late Stream<QuerySnapshot<Map<String, dynamic>>> _roomNotificationStream;
  Timer? _countdownTimer;
  String? _uid;
  StreamSubscription<User?>? _authSub;
  Stream<DocumentSnapshot>? _walletStream;

  bool isAdmin = false;
  bool isSaving = false;
  bool isCancelling = false;
  bool isSendingRoomNotification = false;
  int tab = 0; // 0 = Rules, 1 = Players, 2 = Result

  @override
  void initState() {
    super.initState();
    _initTournamentStreams();
    _syncUser(FirebaseAuth.instance.currentUser?.uid);
    _authSub = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (!mounted) return;
      final nextUid = user?.uid;
      if (nextUid == _uid) return;
      setState(() => _syncUser(nextUid));
    });
    loadRole();
  }

  @override
  void didUpdateWidget(covariant TournamentDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tournamentId != widget.tournamentId) {
      _initTournamentStreams();
    }
  }

  void _initTournamentStreams() {
    final db = FirebaseFirestore.instance;
    _tournamentStream = db
        .collection('tournaments')
        .where(FieldPath.documentId, isEqualTo: widget.tournamentId)
        .snapshots();
    _roomStream = db
        .collection('tournaments')
        .doc(widget.tournamentId)
        .collection('private')
        .doc('room')
        .snapshots();
    _roomNotificationStream = db
        .collection('tournaments')
        .doc(widget.tournamentId)
        .collection('room_notification_requests')
        .orderBy('createdAt', descending: true)
        .limit(1)
        .snapshots();
  }

  void _syncUser(String? uid) {
    _uid = uid;
    _walletStream = uid == null
        ? null
        : FirebaseFirestore.instance.collection('wallets').doc(uid).snapshots();
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _countdownTimer?.cancel();
    roomIdController.dispose();
    roomPasswordController.dispose();
    super.dispose();
  }

  Future<void> loadRole() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .get();
      final admin = doc.data()?['role'] == 'admin';
      if (mounted) {
        setState(() {
          isAdmin = admin;
          if (admin) {
            _countdownTimer ??= Timer.periodic(const Duration(seconds: 1), (_) {
              if (mounted) setState(() {});
            });
          }
        });
      }
    } catch (_) {}
  }

  void showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> saveRoom() async {
    final roomId = roomIdController.text.trim();
    final roomPassword = roomPasswordController.text.trim();
    if (roomId.isEmpty) {
      showMessage('Room ID likho');
      return;
    }
    setState(() => isSaving = true);
    try {
      await FirebaseFirestore.instance
          .collection('tournaments')
          .doc(widget.tournamentId)
          .collection('private')
          .doc('room')
          .set({
            'roomId': roomId,
            'roomPassword': roomPassword,
            'updatedAt': FieldValue.serverTimestamp(),
          });
      roomIdController.clear();
      roomPasswordController.clear();
      showMessage('Room details save ho gayi');
    } catch (e) {
      showMessage('Error: $e');
    } finally {
      if (mounted) setState(() => isSaving = false);
    }
  }

  Future<void> _sendRoomDetailsNotification(
    Map<String, dynamic> tournamentData,
  ) async {
    if (isSendingRoomNotification) return;
    final startAt = (tournamentData['dateTime'] as Timestamp?)?.toDate();
    if (startAt == null ||
        (tournamentData['status'] ?? 'upcoming').toString() != 'upcoming' ||
        !isRoomNotificationWindow(startAt, DateTime.now())) {
      showMessage(
        'Ye notification match live hone se 7 minute pehle bheji ja sakti hai',
      );
      return;
    }

    final players = List<String>.from(tournamentData['players'] ?? [])
        .where((uid) => !RegExp(r'_m[1-3]$').hasMatch(uid))
        .toSet();
    if (players.isEmpty) {
      showMessage('Is match mein abhi koi player join nahi hua');
      return;
    }

    setState(() => isSendingRoomNotification = true);
    try {
      final db = FirebaseFirestore.instance;
      final room = await db
          .collection('tournaments')
          .doc(widget.tournamentId)
          .collection('private')
          .doc('room')
          .get();
      final roomData = room.data();
      final roomId = (roomData?['roomId'] ?? '').toString().trim();
      final roomPassword = (roomData?['roomPassword'] ?? '').toString().trim();
      if (roomId.isEmpty || roomPassword.isEmpty) {
        showMessage('Pehle Room ID aur password save karo');
        return;
      }

      if (!isRoomNotificationWindow(startAt, DateTime.now())) {
        showMessage('7 minute notification window khatam ho gayi');
        return;
      }

      final requestRef = db
          .collection('tournaments')
          .doc(widget.tournamentId)
          .collection('room_notification_requests')
          .doc('room_${startAt.millisecondsSinceEpoch}');
      await db.runTransaction((transaction) async {
        final request = await transaction.get(requestRef);
        final oldData = request.data();
        if (request.exists &&
            (oldData?['status'] ?? '').toString() != 'failed') {
          throw StateError('Room notification already requested');
        }

        if (!request.exists) {
          transaction.set(requestRef, {
            'requestedBy': FirebaseAuth.instance.currentUser?.uid ?? '',
            'scheduledFor': Timestamp.fromDate(startAt),
            'status': 'pending',
            'attempts': 1,
            'createdAt': FieldValue.serverTimestamp(),
          });
        } else {
          final attempts = (oldData?['attempts'] as num?)?.toInt() ?? 1;
          transaction.update(requestRef, {
            'status': 'pending',
            'attempts': attempts + 1,
            'updatedAt': FieldValue.serverTimestamp(),
          });
        }
      });
      showMessage('Joined players ko room details bhejne ki request bhej di');
    } catch (e) {
      showMessage(
        e is StateError
            ? e.message
            : 'Room notification bheji nahi ja saki: $e',
      );
    } finally {
      if (mounted) setState(() => isSendingRoomNotification = false);
    }
  }

  Future<void> cancelAndRefund(Map<String, dynamic> data) async {
    final status = (data['status'] ?? 'upcoming').toString();
    if (status == 'cancelled') {
      showMessage('Pehle hi cancel ho chuka hai!');
      return;
    }
    if (status == 'completed') {
      showMessage('Completed match cancel nahi ho sakta!');
      return;
    }

    final name = (data['name'] ?? 'Tournament').toString();
    final isPaid = data['isPaid'] == true;
    final entryFee = (data['entryFee'] as num?)?.toInt() ?? 0;
    final players = List<String>.from(data['players'] ?? []);
    // Team match mein teammates ke placeholder ids (uid_m1...) ko hatao, wo asli players nahi hain
    final realPlayers = players
        .where((p) => !RegExp(r'_m[1-3]$').hasMatch(p))
        .toList();
    final reasonCtrl = TextEditingController(
      text: 'Room issue / Slots not full',
    );

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel Custom & Refund?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isPaid && entryFee > 0 && realPlayers.isNotEmpty
                  ? 'Sabhi ${realPlayers.length} players ko unki entry fee wapas mil jayegi.'
                  : 'Yeh tournament Cancelled mark ho jayega.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonCtrl,
              decoration: const InputDecoration(
                labelText: 'Cancel Reason',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Back'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Confirm & Refund',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );

    if (confirm != true) return;
    if (!mounted) return;

    final reason = reasonCtrl.text.trim().isEmpty
        ? 'Cancelled by Admin'
        : reasonCtrl.text.trim();
    setState(() => isCancelling = true);

    try {
      final db = FirebaseFirestore.instance;

      // Har player ne asli mein kitne coins diye (team match mein fee x team size)
      final refunds = <String, int>{};
      if (isPaid && entryFee > 0) {
        for (final u in realPlayers) {
          int amt = entryFee;
          try {
            final tx = await db
                .collection('wallet_transactions')
                .doc('join_${widget.tournamentId}_$u')
                .get();
            final a = tx.data()?['amount'];
            if (a is num && a > 0) amt = a.toInt();
          } catch (_) {}
          refunds[u] = amt;
        }
      }

      final batch = db.batch();
      int count = 0;

      if (isPaid && entryFee > 0 && realPlayers.isNotEmpty) {
        for (int i = 0; i < realPlayers.length; i++) {
          final uid = realPlayers[i];
          final refund = refunds[uid] ?? entryFee;
          batch.set(db.collection('wallets').doc(uid), {
            'balance': FieldValue.increment(refund),
            'updatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
          batch.set(
            db
                .collection('wallet_transactions')
                .doc('refund_${widget.tournamentId}_$uid'),
            {
              'uid': uid,
              'type': 'refund',
              'tournamentId': widget.tournamentId,
              'tournamentName': '$name (Cancelled: $reason)',
              'amount': refund,
              'createdAt': FieldValue.serverTimestamp(),
            },
          );
          count++;
        }
      }

      batch.update(db.collection('tournaments').doc(widget.tournamentId), {
        'status': 'cancelled',
        'cancelReason': reason,
        'cancelledAt': FieldValue.serverTimestamp(),
      });

      await batch.commit();
      showMessage('Cancelled! $count players ko refund ho gaya.');
    } catch (e) {
      showMessage('Error: $e');
    } finally {
      if (mounted) setState(() => isCancelling = false);
    }
  }

  // ---------- Chhote widgets ----------

  Widget shell(Widget body) {
    return Scaffold(
      backgroundColor: TUI.bg,
      appBar: AppBar(
        backgroundColor: TUI.bg,
        foregroundColor: TUI.text,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: const Text(
          'Match Details',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
        ),
      ),
      body: body,
    );
  }

  Widget infoRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(icon, size: 18, color: TUI.red),
          const SizedBox(width: 12),
          Text(label, style: const TextStyle(color: TUI.sub, fontSize: 14)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                color: TUI.text,
                fontSize: 14,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget roomField(String label, String value, {required bool reveal}) {
    final shown = reveal ? (value.isEmpty ? '--' : value) : '........';
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
      decoration: BoxDecoration(
        color: TUI.field,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: TUI.line),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(color: TUI.sub, fontSize: 11),
                ),
                const SizedBox(height: 2),
                Text(
                  shown,
                  style: TextStyle(
                    color: TUI.text,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    letterSpacing: reveal ? 0.5 : 3,
                  ),
                ),
              ],
            ),
          ),
          if (reveal && value.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.copy, size: 18, color: TUI.sub),
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: value));
                showMessage('$label copy ho gaya');
              },
            ),
        ],
      ),
    );
  }

  Widget roomCard(bool canSee) {
    return tuiCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.lock, size: 20, color: TUI.text),
              SizedBox(width: 8),
              Text(
                'Custom Room ID & Password',
                style: TextStyle(
                  color: TUI.text,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'After you join this match, your custom room ID and password will appear in this section. Only joined players can view them.',
            style: TextStyle(color: TUI.sub, fontSize: 13, height: 1.4),
          ),
          const SizedBox(height: 12),
          if (canSee)
            StreamBuilder<DocumentSnapshot>(
              stream: _roomStream,
              builder: (context, snap) {
                final d = snap.data?.data() as Map<String, dynamic>?;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    roomField(
                      'Room ID',
                      (d?['roomId'] ?? '').toString(),
                      reveal: true,
                    ),
                    roomField(
                      'Room Password',
                      (d?['roomPassword'] ?? '').toString(),
                      reveal: true,
                    ),
                    if (d == null)
                      const Text(
                        'Admin ne abhi Room ID nahi daali hai.',
                        style: TextStyle(color: TUI.sub, fontSize: 12.5),
                      ),
                  ],
                );
              },
            )
          else
            Column(
              children: [
                roomField('Room ID', '', reveal: false),
                roomField('Room Password', '', reveal: false),
              ],
            ),
        ],
      ),
    );
  }

  Widget tabsHeader(List<String> names, int active) {
    return Row(
      children: [
        for (int i = 0; i < names.length; i++)
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => tab = i),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 14),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: active == i ? TUI.red : TUI.line,
                      width: active == i ? 2.5 : 1,
                    ),
                  ),
                ),
                child: Text(
                  names[i],
                  style: TextStyle(
                    color: active == i ? TUI.text : TUI.sub,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget rulesBody(String modeLabel) {
    final sections = ModeRules.forMode(modeLabel);
    int n = 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Rules',
          style: TextStyle(
            color: TUI.text,
            fontSize: 20,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 6),
        for (final s in sections) ...[
          Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 6),
            child: Text(
              s.title,
              style: const TextStyle(
                color: TUI.red,
                fontSize: 14,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          for (final p in s.points)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                '${++n}. $p',
                style: const TextStyle(
                  color: TUI.text,
                  fontSize: 13.5,
                  height: 1.4,
                ),
              ),
            ),
        ],
      ],
    );
  }

  Widget adminCard(Map<String, dynamic> data) {
    final rawStatus = (data['status'] ?? 'upcoming').toString();
    final canCancel = rawStatus != 'cancelled' && rawStatus != 'completed';

    return tuiCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.admin_panel_settings, size: 20, color: TUI.red),
              SizedBox(width: 8),
              Text(
                'Admin Controls',
                style: TextStyle(
                  color: TUI.text,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: roomIdController,
            style: const TextStyle(color: TUI.text),
            decoration: const InputDecoration(
              labelText: 'Room ID',
              labelStyle: TextStyle(color: TUI.sub),
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: roomPasswordController,
            style: const TextStyle(color: TUI.text),
            decoration: const InputDecoration(
              labelText: 'Room Password',
              labelStyle: TextStyle(color: TUI.sub),
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: TUI.red,
                foregroundColor: Colors.white,
              ),
              onPressed: isSaving ? null : saveRoom,
              child: const Text('SAVE ROOM DETAILS'),
            ),
          ),
          const SizedBox(height: 12),
          StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: _roomNotificationStream,
            builder: (context, snapshot) {
              final startAt = (data['dateTime'] as Timestamp?)?.toDate();
              final latest = snapshot.data?.docs.isNotEmpty == true
                  ? snapshot.data!.docs.first.data()
                  : null;
              final latestStart = (latest?['scheduledFor'] as Timestamp?)
                  ?.toDate();
              final requestMatchesMatch =
                  startAt != null &&
                  latestStart?.isAtSameMomentAs(startAt) == true;
              final requestStatus = requestMatchesMatch
                  ? (latest?['status'] ?? '').toString()
                  : '';
              final canRetry = requestStatus == 'failed';
              final alreadySent = requestStatus == 'sent';
              final isPending =
                  requestStatus == 'pending' || requestStatus == 'sending';
              final inWindow =
                  startAt != null &&
                  (data['status'] ?? 'upcoming').toString() == 'upcoming' &&
                  isRoomNotificationWindow(startAt, DateTime.now());
              final players = List<String>.from(data['players'] ?? [])
                  .where((uid) => !RegExp(r'_m[1-3]$').hasMatch(uid))
                  .toList();
              final enabled =
                  !snapshot.hasError &&
                  inWindow &&
                  players.isNotEmpty &&
                  !alreadySent &&
                  !isPending &&
                  !isSendingRoomNotification;
              final startLabel = startAt == null
                  ? 'Match start time set nahi hai'
                  : formatMatchCountdown(startAt, DateTime.now());
              final statusMessage = alreadySent
                  ? 'Room details ${latest?['sentPlayerCount'] ?? 0} joined players ko bhej di gayi'
                  : isPending
                  ? 'Room details bheji ja rahi hain...'
                  : requestStatus == 'failed'
                  ? 'Pichhli koshish fail hui: ${latest?['error'] ?? 'unknown error'}'
                  : 'Button sirf match live hone se 7 minute pehle unlock hoga';

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    startLabel,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    snapshot.hasError
                        ? 'Notification status load nahi hua: ${snapshot.error}'
                        : statusMessage,
                    style: const TextStyle(fontSize: 12, color: TUI.sub),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 46,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: TUI.green,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: enabled
                          ? () => _sendRoomDetailsNotification(data)
                          : null,
                      icon: const Icon(Icons.notifications_active),
                      label: Text(
                        isSendingRoomNotification
                            ? 'SENDING...'
                            : canRetry
                            ? 'RETRY ROOM DETAILS NOTIFICATION'
                            : alreadySent
                            ? 'ROOM DETAILS SENT'
                            : 'SEND ROOM DETAILS TO JOINED PLAYERS',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
          if (canCancel) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: OutlinedButton.icon(
                icon: const Icon(
                  Icons.replay_circle_filled,
                  color: Colors.orange,
                ),
                label: Text(
                  isCancelling ? 'REFUNDING...' : 'CANCEL & REFUND COINS',
                  style: const TextStyle(color: TUI.text),
                ),
                onPressed: isCancelling ? null : () => cancelAndRefund(data),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget walletBox() {
    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const AddCoinsScreen()),
        );
      },
      child: Container(
        width: 98,
        height: 54,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: TUI.field,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Wallet',
              style: TextStyle(color: TUI.sub, fontSize: 11),
            ),
            const SizedBox(height: 2),
            StreamBuilder<DocumentSnapshot>(
              stream: _walletStream,
              builder: (context, snap) {
                final m = snap.data?.data() as Map<String, dynamic>?;
                final bal = ((m?['balance'] ?? 0) as num).toInt();
                return statValue('$bal', coin: true, size: 15);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget bottomBar({
    required QueryDocumentSnapshot doc,
    required String state,
    required bool joined,
    required bool full,
    required bool isPaid,
    required int fee,
  }) {
    String label = 'JOIN NOW';
    Color bg = TUI.red;
    bool enabled = true;

    if (state == 'cancelled') {
      label = 'CANCELLED';
      bg = TUI.grey;
      enabled = false;
    } else if (state == 'completed') {
      label = 'COMPLETED';
      bg = TUI.grey;
      enabled = false;
    } else if (joined) {
      label = 'JOINED';
      bg = TUI.green;
      enabled = false;
    } else if (full) {
      label = 'FULL';
      bg = TUI.grey;
      enabled = false;
    }

    final paid = isPaid && fee > 0;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: TUI.card,
        border: Border(top: BorderSide(color: TUI.line)),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            walletBox(),
            const SizedBox(width: 10),
            Expanded(
              child: GestureDetector(
                onTap: enabled ? () => joinWithName(context, doc) : null,
                child: Container(
                  height: 54,
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        label,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.5,
                        ),
                      ),
                      if (enabled) ...[
                        const SizedBox(height: 2),
                        if (paid)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text(
                                'Entry ',
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 11,
                                ),
                              ),
                              coinIcon(13),
                              Text(
                                ' $fee',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          )
                        else
                          const Text(
                            'Free entry',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 11,
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------- Screen ----------

  @override
  Widget build(BuildContext context) {
    final uid = _uid;

    return StreamBuilder<QuerySnapshot>(
      // doc ko query se le rahe hain taaki join_helper ko QueryDocumentSnapshot mil sake
      stream: _tournamentStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return shell(
            Center(
              child: Text(
                'Error: ${snapshot.error}',
                style: const TextStyle(color: TUI.sub),
              ),
            ),
          );
        }
        if (!snapshot.hasData) {
          return shell(const Center(child: CircularProgressIndicator()));
        }
        final docs = snapshot.data!.docs;
        if (docs.isEmpty) {
          return shell(
            const Center(
              child: Text(
                'Tournament nahi mila',
                style: TextStyle(color: TUI.sub),
              ),
            ),
          );
        }

        final doc = docs.first;
        final data = doc.data() as Map<String, dynamic>;

        final players = List<String>.from(data['players'] ?? []);
        final maxPlayers = ((data['maxPlayers'] ?? 0) as num).toInt();
        final isPaid = data['isPaid'] == true;
        final fee = ((data['entryFee'] ?? 0) as num).toInt();
        final prize = (data['prize'] ?? '').toString().trim();
        final dateTime = (data['dateTime'] as Timestamp?)?.toDate();
        final name = (data['name'] ?? '').toString();
        final gameName = (data['game'] ?? '').toString();
        final modeLabel = (data['mode'] ?? '').toString();
        final perKill = textOf(data, 'perKill');
        final version = textOf(data, 'version');
        final mapName = textOf(data, 'map');
        final type = typeOf(data);
        final cancelReason = (data['cancelReason'] ?? 'Room issue').toString();

        final state = matchState(data);
        final isCancelled = state == 'cancelled';
        final isCompleted = state == 'completed';
        final joined = uid != null && players.contains(uid);
        final ts = teamSizeFor(data);
        final full = maxPlayers > 0 && players.length + ts > maxPlayers;
        final spotsLeft = maxPlayers > players.length
            ? maxPlayers - players.length
            : 0;
        final progress = maxPlayers == 0
            ? 0.0
            : (players.length / maxPlayers).clamp(0.0, 1.0).toDouble();

        // Tabs: Rules, Players, (Result - completed ho ya admin ho tab)
        final tabNames = <String>['RULES', 'PLAYERS'];
        if (!isCancelled && (isCompleted || isAdmin)) tabNames.add('RESULT');
        final active = tab < tabNames.length ? tab : 0;

        Widget tabBody;
        if (active == 0) {
          tabBody = rulesBody(modeLabel);
        } else if (active == 1) {
          tabBody = JoinedPlayersList(
            tournamentId: widget.tournamentId,
            game: gameName,
            isAdmin: isAdmin,
          );
        } else {
          tabBody = ResultsSection(
            tournamentId: widget.tournamentId,
            isAdmin: isAdmin,
          );
        }

        final headerStats = <Widget>[
          statCell(
            'Prize',
            statValue(
              prize.isEmpty ? '-' : prize,
              coin: int.tryParse(prize) != null,
            ),
            muted: true,
          ),
          if (perKill != null)
            statCell(
              'Per Kill',
              statValue(perKill, coin: int.tryParse(perKill) != null),
              muted: true,
            ),
          statCell(
            'Entry',
            isPaid && fee > 0
                ? statValue('${fee * ts}', coin: true)
                : statValue('FREE'),
            muted: true,
          ),
        ];

        String spotsText;
        if (spotsLeft == 0) {
          spotsText = 'Full';
        } else if (spotsLeft == 1) {
          spotsText = '1 spot left';
        } else {
          spotsText = '$spotsLeft spots left';
        }

        return Scaffold(
          backgroundColor: TUI.bg,
          appBar: AppBar(
            backgroundColor: TUI.bg,
            foregroundColor: TUI.text,
            elevation: 0,
            scrolledUnderElevation: 0,
            title: const Text(
              'Match Details',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
          ),
          bottomNavigationBar: bottomBar(
            doc: doc,
            state: state,
            joined: joined,
            full: full,
            isPaid: isPaid,
            fee: fee * ts,
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
            children: [
              if (isCancelled)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.red.shade900,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'TOURNAMENT CANCELLED',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Reason: $cancelReason',
                        style: const TextStyle(color: Colors.white70),
                      ),
                      if (joined && isPaid)
                        const Padding(
                          padding: EdgeInsets.only(top: 6),
                          child: Text(
                            'Aapki entry fee wallet mein refund kar di gayi hai.',
                            style: TextStyle(
                              color: Colors.greenAccent,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),

              // Header card
              tuiCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const TuiAvatar(size: 46),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                name,
                                style: const TextStyle(
                                  color: TUI.text,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                dateTime != null
                                    ? formatWhen(dateTime)
                                    : 'Time not set',
                                style: const TextStyle(
                                  color: TUI.sub,
                                  fontSize: 12.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        statusChip(state),
                        if (joined && !isCancelled)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: TUI.green.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Text(
                              'JOINED',
                              style: TextStyle(
                                color: TUI.green,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.4,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: headerStats,
                    ),
                  ],
                ),
              ),

              // Info card
              tuiCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    infoRow(Icons.sports_esports, 'Game', gameName),
                    if (modeLabel.isNotEmpty)
                      infoRow(Icons.groups, 'Mode', modeLabel),
                    if (type != null) infoRow(Icons.person, 'Type', type),
                    if (version != null)
                      infoRow(Icons.layers, 'Version', version),
                    if (mapName != null) infoRow(Icons.map, 'Map', mapName),
                    infoRow(
                      Icons.event_seat,
                      'Slots',
                      '${players.length}/$maxPlayers',
                    ),
                    const SizedBox(height: 4),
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
                    Text(
                      spotsText,
                      style: const TextStyle(color: TUI.sub, fontSize: 12),
                    ),
                  ],
                ),
              ),

              if (!isCancelled) roomCard(isAdmin || joined),

              // Rules / Players / Result
              tuiCard(
                padding: EdgeInsets.zero,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    tabsHeader(tabNames, active),
                    Padding(padding: const EdgeInsets.all(16), child: tabBody),
                  ],
                ),
              ),

              if (isAdmin) adminCard(data),
            ],
          ),
        );
      },
    );
  }
}
