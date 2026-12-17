import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'device_service.dart';
import 'firestore_rest_service.dart';

class BanService {
  // Ban list ki key: type + value (jaise email_abc@gmail.com)
  static String key(String type, String value) {
    final v = value.trim().toLowerCase().replaceAll('/', '_');
    return '${type}_$v';
  }

  static String normalizePhone(String value) {
    return value.replaceAll(RegExp(r'[\s\-()]'), '');
  }

  // Kya ye identifier ban hai?
  static Future<bool> exists(String type, String value) async {
    if (value.trim().isEmpty) return false;
    final id = key(type, value);
    if (kIsWeb) {
      try {
        final doc = await FirestoreRestService()
            .getDocument('bans/$id')
            .timeout(const Duration(seconds: 10));
        debugPrint('BAN check result: ${doc != null}');
        return doc != null;
      } catch (e) {
        debugPrint('BAN check failed: $e');
        return false;
      }
    }
    try {
      final d =
          await FirebaseFirestore.instance.collection('bans').doc(id).get();
      debugPrint('BAN check result: ${d.exists}');
      return d.exists;
    } catch (e) {
      debugPrint('BAN check failed: $e');
      return false;
    }
  }

  static Future<bool> _claimExists(String claimKey) async {
    if (kIsWeb) {
      try {
        final doc = await FirestoreRestService()
            .getDocument('registration_claims/$claimKey')
            .timeout(const Duration(seconds: 10));
        return doc != null;
      } catch (e) {
        debugPrint('CLAIM check failed: $e');
        return false;
      }
    }
    try {
      final doc = await FirebaseFirestore.instance
          .collection('registration_claims')
          .doc(claimKey)
          .get();
      return doc.exists;
    } catch (e) {
      debugPrint('CLAIM check failed: $e');
      return false;
    }
  }

  // Registration se pehle: email ya is phone ki Device ID ban hai to wajah wapas karo
  static Future<String?> blockedReason(String email, {String? phone}) async {
    if (await exists('email', email)) {
      return 'Ye email ban hai. Naya account nahi ban sakta.';
    }

    final normalizedEmail = email.trim().toLowerCase();
    if (await _claimExists('email_$normalizedEmail')) {
      return 'Ye email pehle se registered hai.';
    }

    if (phone != null && phone.isNotEmpty) {
      final phoneKey = normalizePhone(phone);
      if (await _claimExists('phone_$phoneKey')) {
        return 'Ye mobile number pehle se registered hai.';
      }
    }

    final dev = await DeviceService.getDeviceId();
    if (dev != null && await exists('device', dev)) {
      return 'Is phone par naya account nahi ban sakta.';
    }
    if (dev != null && await _claimExists('device_$dev')) {
      return 'Is phone par account pehle se registered hai.';
    }

    return null;
  }

  // Kya abhi login wala player ban hai? (uid, email ya device se)
  static Future<bool> isCurrentUserBanned() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return false;

    debugPrint('BAN check started for current user');

    if (kIsWeb) {
      final checks = await Future.wait<bool>([
        _isUidBanned(user.uid, useRest: true),
        exists('email', user.email ?? ''),
        _isDeviceBanned(),
      ]);
      return checks.any((banned) => banned);
    }

    final checks = await Future.wait<bool>([
      _isUidBanned(user.uid),
      exists('email', user.email ?? ''),
      _isDeviceBanned(),
    ]);
    final banned = checks.any((value) => value);
    if (!banned) debugPrint('BAN result: not banned');
    return banned;
  }

  static Future<bool> _isUidBanned(String uid, {bool useRest = false}) async {
    try {
      if (useRest) {
        final doc = await FirestoreRestService()
            .getDocument('banned_users/$uid')
            .timeout(const Duration(seconds: 10));
        return doc != null;
      }
      final doc = await FirebaseFirestore.instance
          .collection('banned_users')
          .doc(uid)
          .get();
      debugPrint('BAN banned_users/$uid -> exists=${doc.exists}');
      return doc.exists;
    } catch (e) {
      debugPrint('BAN banned_users -> ERROR: $e');
      return false;
    }
  }

  static Future<bool> _isDeviceBanned() async {
    final deviceId = await DeviceService.getDeviceId();
    debugPrint('BAN device identifier available: ${deviceId != null}');
    return deviceId != null && await exists('device', deviceId);
  }
}

// ===== FILE END =====