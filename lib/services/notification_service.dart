import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:url_launcher/url_launcher.dart';

import '../screens/tournament_ui.dart';

class NotificationService {
  static StreamSubscription<RemoteMessage>? _openedAppSub;

  // Login ke baad ek baar chalta hai
  static Future<void> init() async {
    try {
      final messaging = FirebaseMessaging.instance;

      // Notification dikhane ki permission maango
      await messaging.requestPermission(alert: true, badge: true, sound: true);

      // Sabhi players ke liye announcement topic
      await messaging.subscribeToTopic('all');

      // Agar player ne kisi push notification (e.g. app update) par tap karke app khola ho
      final initialMsg = await messaging.getInitialMessage();
      if (initialMsg != null) {
        await _handleMessageAction(initialMsg);
      }
      _openedAppSub ??= FirebaseMessaging.onMessageOpenedApp.listen(
        _handleMessageAction,
      );

      // Jin tournaments mein pehle se joined ho, unke topics bhi jod do
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid != null) {
        final snap = await FirebaseFirestore.instance
            .collection('tournaments')
            .where('players', arrayContains: uid)
            .limit(50)
            .get();

        for (final d in snap.docs) {
          final status = normalizeTournamentStatus(d.data()['status']);
          if (status == 'completed' || status == 'cancelled') continue;
          await messaging.subscribeToTopic('t_${d.id}');
        }
      }
    } catch (_) {
      // Notification fail ho to app chalta rahe
    }
  }

  static Future<void> _handleMessageAction(RemoteMessage message) async {
    final rawUrl = (message.data['url'] ?? message.data['downloadUrl'] ?? '')
        .toString()
        .trim();
    if (!rawUrl.startsWith('https://') && !rawUrl.startsWith('http://')) {
      return;
    }
    try {
      await launchUrl(
        Uri.parse(rawUrl),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {}
  }

  // Kisi tournament mein join karne par us tournament ka topic jodo
  static Future<void> subscribeToTournament(String tournamentId) async {
    try {
      await FirebaseMessaging.instance.subscribeToTopic('t_$tournamentId');
    } catch (_) {}
  }
}

// ===== FILE END =====