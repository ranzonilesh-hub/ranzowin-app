import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_navigation.dart';
import '../screens/tournament_detail_screen.dart';
import '../screens/tournament_ui.dart';

class NotificationService {
  static StreamSubscription<RemoteMessage>? _openedAppSub;
  static StreamSubscription<RemoteMessage>? _foregroundMessageSub;
  static StreamSubscription<User?>? _authUserSub;
  static final Map<
    String,
    StreamSubscription<QuerySnapshot<Map<String, dynamic>>>
  >
  _roomAlertSubscriptions = {};
  static final Set<String> _activeRoomAlerts = {};
  static String? _roomWatchUid;
  static bool _showingForegroundMessage = false;

  // Login ke baad ek baar chalta hai
  static Future<void> init() async {
    final messaging = FirebaseMessaging.instance;
    try {
      await messaging.requestPermission(alert: true, badge: true, sound: true);
    } catch (error) {
      debugPrint('Notification permission request failed: $error');
    }

    _openedAppSub ??= FirebaseMessaging.onMessageOpenedApp.listen(
      _handleMessageAction,
    );
    _foregroundMessageSub ??= FirebaseMessaging.onMessage.listen(
      _showForegroundMessage,
    );
    _authUserSub ??= FirebaseAuth.instance.authStateChanges().listen((user) {
      final uid = user?.uid;
      if (uid == null) {
        unawaited(_clearRoomAlertSubscriptions());
      } else {
        unawaited(_watchJoinedTournaments(uid, messaging));
      }
    });

    try {
      await messaging.subscribeToTopic('all');
    } catch (error) {
      debugPrint('Announcement topic subscription failed: $error');
    }

    try {
      final initialMsg = await messaging.getInitialMessage();
      if (initialMsg != null) {
        await _handleMessageAction(initialMsg);
      }
    } catch (error) {
      debugPrint('Initial notification could not be handled: $error');
    }

    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) {
      await _watchJoinedTournaments(uid, messaging);
    }
  }

  static Future<void> _watchJoinedTournaments(
    String uid,
    FirebaseMessaging messaging,
  ) async {
    if (_roomWatchUid == uid) return;
    _roomWatchUid = uid;
    final oldSubscriptions = _roomAlertSubscriptions.values.toList();
    _roomAlertSubscriptions.clear();
    await Future.wait(
      oldSubscriptions.map((subscription) => subscription.cancel()),
    );

    try {
      final tournaments = await FirebaseFirestore.instance
          .collection('tournaments')
          .where('players', arrayContains: uid)
          .limit(50)
          .get();
      if (_roomWatchUid != uid) return;

      for (final tournament in tournaments.docs) {
        final status = normalizeTournamentStatus(tournament.data()['status']);
        if (status == 'completed' || status == 'cancelled') continue;
        try {
          await messaging.subscribeToTopic('t_${tournament.id}');
        } catch (error) {
          debugPrint('Tournament topic subscription failed: $error');
        }
        _watchTournamentRoomAlerts(uid, tournament.id);
      }
    } catch (error) {
      debugPrint('Joined match alerts could not be loaded: $error');
    }
  }

  static Future<void> _clearRoomAlertSubscriptions() async {
    _roomWatchUid = null;
    final subscriptions = _roomAlertSubscriptions.values.toList();
    _roomAlertSubscriptions.clear();
    await Future.wait(
      subscriptions.map((subscription) => subscription.cancel()),
    );
  }

  static void _watchTournamentRoomAlerts(String uid, String tournamentId) {
    if (_roomAlertSubscriptions.containsKey(tournamentId)) return;
    final stream = FirebaseFirestore.instance
        .collection('tournaments')
        .doc(tournamentId)
        .collection('room_notification_requests')
        .where('status', isEqualTo: 'sent')
        .snapshots();
    _roomAlertSubscriptions[tournamentId] = stream.listen(
      (snapshot) {
        for (final request in snapshot.docs) {
          unawaited(
            _showRoomDetailsAlert(
              uid,
              tournamentId,
              request.id,
              request.data(),
            ),
          );
        }
      },
      onError: (Object error) {
        debugPrint('Joined match alert stream failed: $error');
      },
    );
  }

  static Future<void> _showRoomDetailsAlert(
    String uid,
    String tournamentId,
    String requestId,
    Map<String, dynamic> request,
  ) async {
    final alertKey = '$tournamentId/$requestId/$uid';
    if (_activeRoomAlerts.contains(alertKey) ||
        FirebaseAuth.instance.currentUser?.uid != uid) {
      return;
    }
    _activeRoomAlerts.add(alertKey);

    try {
      final sentAt = (request['sentAt'] as Timestamp?)?.toDate();
      if (sentAt == null ||
          DateTime.now().difference(sentAt) > const Duration(minutes: 30)) {
        return;
      }

      final requestRef = FirebaseFirestore.instance
          .collection('tournaments')
          .doc(tournamentId)
          .collection('room_notification_requests')
          .doc(requestId);
      final seenRef = requestRef.collection('seen').doc(uid);
      final room = await FirebaseFirestore.instance
          .collection('tournaments')
          .doc(tournamentId)
          .collection('private')
          .doc('room')
          .get();
      final roomData = room.data();
      final roomId = (roomData?['roomId'] ?? '').toString().trim();
      final roomPassword = (roomData?['roomPassword'] ?? '').toString().trim();
      if (roomId.isEmpty || roomPassword.isEmpty) return;

      final navigator = appNavigatorKey.currentState;
      if (navigator == null) {
        _activeRoomAlerts.remove(alertKey);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          unawaited(
            _showRoomDetailsAlert(uid, tournamentId, requestId, request),
          );
        });
        return;
      }

      final shouldShow = await FirebaseFirestore.instance.runTransaction<bool>((
        transaction,
      ) async {
        final seen = await transaction.get(seenRef);
        if (seen.exists) return false;
        transaction.set(seenRef, {'seenAt': FieldValue.serverTimestamp()});
        return true;
      });
      if (!shouldShow) return;

      final tournament = await FirebaseFirestore.instance
          .collection('tournaments')
          .doc(tournamentId)
          .get();
      if (!navigator.mounted) return;
      final title = (tournament.data()?['name'] ?? 'Match').toString();
      await showDialog<void>(
        context: navigator.context,
        builder: (dialogContext) => AlertDialog(
          title: Text('$title room details'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Match live hone wala hai. Room mein join karein:'),
                const SizedBox(height: 12),
                SelectableText('Room ID: $roomId'),
                const SizedBox(height: 8),
                SelectableText('Room Password: $roomPassword'),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    } catch (error) {
      debugPrint('Joined player room alert could not be shown: $error');
    } finally {
      _activeRoomAlerts.remove(alertKey);
    }
  }

  static Future<void> _showForegroundMessage(RemoteMessage message) async {
    if (_showingForegroundMessage) return;
    final notification = message.notification;
    final title = (notification?.title ?? message.data['title'] ?? '')
        .toString()
        .trim();
    final body = (notification?.body ?? message.data['body'] ?? '')
        .toString()
        .trim();
    if (title.isEmpty && body.isEmpty) return;

    final context = appNavigatorKey.currentState?.overlay?.context;
    if (context == null) return;
    _showingForegroundMessage = true;
    try {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(title.isEmpty ? 'RANZOWIN' : title),
          content: Text(body),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    } finally {
      _showingForegroundMessage = false;
    }
  }

  static Future<void> _handleMessageAction(RemoteMessage message) async {
    if (message.data['type'] == 'tournament_room_details') {
      final tournamentId = (message.data['tournamentId'] ?? '').toString();
      if (tournamentId.isNotEmpty) {
        appNavigatorKey.currentState?.push(
          MaterialPageRoute<void>(
            builder: (_) => TournamentDetailScreen(tournamentId: tournamentId),
          ),
        );
      }
      return;
    }

    final rawUrl = (message.data['url'] ?? message.data['downloadUrl'] ?? '')
        .toString()
        .trim();
    if (!rawUrl.startsWith('https://') && !rawUrl.startsWith('http://')) {
      return;
    }
    try {
      await launchUrl(Uri.parse(rawUrl), mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  // Kisi tournament mein join karne par us tournament ka topic jodo
  static Future<void> subscribeToTournament(String tournamentId) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    try {
      await FirebaseMessaging.instance.subscribeToTopic('t_$tournamentId');
    } catch (error) {
      debugPrint('Tournament topic subscription failed: $error');
    }
    if (uid != null) _watchTournamentRoomAlerts(uid, tournamentId);
  }
}

// ===== FILE END =====
