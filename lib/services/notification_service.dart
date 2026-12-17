import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_navigation.dart';
import '../screens/tournament_detail_screen.dart';
import '../screens/tournament_ui.dart';

class NotificationService {
  static StreamSubscription<RemoteMessage>? _openedAppSub;
  static StreamSubscription<RemoteMessage>? _foregroundMessageSub;
  static StreamSubscription<String>? _tokenRefreshSub;
  static StreamSubscription<String>? _tokenUnregisteredSub;
  static StreamSubscription<User?>? _authUserSub;
  static String? _registeredUid;
  static String? _registeredToken;
  static bool _showingForegroundMessage = false;

  // Login ke baad ek baar chalta hai
  static Future<void> init() async {
    try {
      final messaging = FirebaseMessaging.instance;

      // Notification dikhane ki permission maango
      await messaging.requestPermission(alert: true, badge: true, sound: true);

      _openedAppSub ??= FirebaseMessaging.onMessageOpenedApp.listen(
        _handleMessageAction,
      );
      _foregroundMessageSub ??= FirebaseMessaging.onMessage.listen(
        _showForegroundMessage,
      );
      if (!kIsWeb) {
        _authUserSub ??= FirebaseAuth.instance.authStateChanges().listen((
          user,
        ) {
          unawaited(_syncDeviceRegistration(messaging, user?.uid));
        });
      }

      // Sabhi players ke liye announcement topic
      await messaging.subscribeToTopic('all');

      // Agar player ne kisi push notification (e.g. app update) par tap karke app khola ho
      final initialMsg = await messaging.getInitialMessage();
      if (initialMsg != null) {
        await _handleMessageAction(initialMsg);
      }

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

  static Future<void> _syncDeviceRegistration(
    FirebaseMessaging messaging,
    String? uid,
  ) async {
    if (_registeredUid == uid) return;
    final oldUid = _registeredUid;
    final oldToken = _registeredToken;
    await _tokenRefreshSub?.cancel();
    await _tokenUnregisteredSub?.cancel();
    _registeredUid = uid;
    _registeredToken = null;

    if (oldUid != null && oldToken != null) {
      await _deleteToken(oldUid, oldToken);
    }
    if (uid == null) return;
    if (oldToken != null) {
      await _saveToken(uid, oldToken);
      _registeredToken = oldToken;
    }

    try {
      _tokenRefreshSub = messaging.onRegistered.listen((token) {
        if (FirebaseAuth.instance.currentUser?.uid == uid) {
          _registeredToken = token;
          unawaited(_saveToken(uid, token));
        }
      });
      _tokenUnregisteredSub = messaging.onUnregistered.listen((token) {
        if (FirebaseAuth.instance.currentUser?.uid == uid) {
          _registeredToken = null;
          unawaited(_deleteToken(uid, token));
        }
      });
      await messaging.register();
    } catch (_) {
      // FCM token registration must not block login.
    }
  }

  static Future<void> _saveToken(String uid, String token) async {
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('fcm_tokens')
          .doc(token)
          .set({'updatedAt': FieldValue.serverTimestamp()});
    } catch (error) {
      debugPrint('FCM token could not be saved: $error');
    }
  }

  static Future<void> _deleteToken(String uid, String token) async {
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('fcm_tokens')
          .doc(token)
          .delete();
    } catch (error) {
      debugPrint('Unregistered FCM token could not be removed: $error');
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
    try {
      await FirebaseMessaging.instance.subscribeToTopic('t_$tournamentId');
    } catch (_) {}
  }
}

// ===== FILE END =====
