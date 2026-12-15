import 'package:android_id/android_id.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class DeviceService {
  // Phone ki device ID (Android ID) lo
  static Future<String?> getDeviceId() async {
    try {
      return await const AndroidId().getId();
    } catch (_) {
      return null;
    }
  }

  // Login ke baad device ID aur email Firestore mein save karo
  static Future<void> register() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      final id = await getDeviceId();
      if (user == null || id == null || id.length < 8) return;

      await FirebaseFirestore.instance
          .collection('devices')
          .doc(user.uid)
          .set({
        'deviceId': id,
        'email': (user.email ?? '').toLowerCase(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (_) {
      // Device ID fail ho to bhi app chalta rahe
    }
  }
}

// ===== FILE END =====