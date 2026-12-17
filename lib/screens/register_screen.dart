import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'info_page.dart';
import '../services/ban_service.dart';
import '../services/device_service.dart';
import '../services/firestore_rest_service.dart';
import '../services/registration_coordinator.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final nameController = TextEditingController();
  final emailController = TextEditingController();
  final mobileController = TextEditingController();
  final passwordController = TextEditingController();

  DateTime? dob;
  bool hidePassword = true;
  bool agreed = false;
  bool isLoading = false;

  void showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  bool isAdult(DateTime birth) {
    final now = DateTime.now();
    var age = now.year - birth.year;
    if (now.month < birth.month ||
        (now.month == birth.month && now.day < birth.day)) {
      age--;
    }
    return age >= 18;
  }

  String formatDate(DateTime d) {
    final day = d.day.toString().padLeft(2, '0');
    final month = d.month.toString().padLeft(2, '0');
    return '$day/$month/${d.year}';
  }

  Future<void> pickDob() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: dob ?? DateTime(now.year - 18, now.month, now.day),
      firstDate: DateTime(1940),
      lastDate: now,
      helpText: 'Date of birth chuno',
    );
    if (picked != null) setState(() => dob = picked);
  }

  // Mobile number theek karo: 10 ank ka ho to +91 laga do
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

  Future<void> register() async {
    final name = nameController.text.trim();
    final email = emailController.text.trim();
    final mobile = normalizeMobile(mobileController.text);
    final password = passwordController.text;

    if (name.length < 2) {
      showMessage('Apna poora naam likho');
      return;
    }
    if (name.length > 60) {
      showMessage('Naam 60 akshar se chhota rakho');
      return;
    }
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email) ||
        email.length > 120) {
      showMessage('Sahi email likho');
      return;
    }
    if (mobile == null) {
      showMessage(
        'Sahi mobile number likho. India ke bahar ho to country code ke saath (+...) likho',
      );
      return;
    }
    if (password.length < 6) {
      showMessage('Password kam se kam 6 akshar ka hona chahiye');
      return;
    }
    if (dob == null) {
      showMessage('Date of birth chuno');
      return;
    }
    if (!isAdult(dob!)) {
      showMessage(
        'RANZOWIN use karne ke liye 18 saal ya usse zyada umar honi chahiye',
      );
      return;
    }
    if (!agreed) {
      showMessage(
        'Terms of Service aur Privacy Policy se sahmat hona zaroori hai',
      );
      return;
    }

    setState(() => isLoading = true);

    try {
      final blocked = await BanService.blockedReason(email, phone: mobile);
      if (blocked != null) {
        showMessage(blocked);
        return;
      }

      RegistrationCoordinator.begin();
      final cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: email,
        password: password,
      ).timeout(const Duration(seconds: 15));

      final user = cred.user;
      if (user != null) {
        final normalizedEmail = email.toLowerCase();
        final rawDeviceId = await DeviceService.getDeviceId();
        final deviceId =
            (rawDeviceId != null &&
                RegExp(r'^[A-Za-z0-9_-]{8,64}$').hasMatch(rawDeviceId))
            ? rawDeviceId
            : null;
        final db = FirebaseFirestore.instance;

        try {
          if (kIsWeb) {
            final rest = FirestoreRestService();
            final normalizedDob = DateTime(dob!.year, dob!.month, dob!.day);
            await rest.commitWrites([
              rest.writeDocument(
                'registration_claims/email_$normalizedEmail',
                {
                  'claimKey': 'email_$normalizedEmail',
                  'uid': user.uid,
                  'email': normalizedEmail,
                },
                serverTimestampFields: const ['createdAt'],
              ),
              rest.writeDocument(
                'registration_claims/phone_$mobile',
                {
                  'claimKey': 'phone_$mobile',
                  'uid': user.uid,
                  'phone': mobile,
                },
                serverTimestampFields: const ['createdAt'],
              ),
              rest.writeDocument(
                'users/${user.uid}',
                {
                  'email': normalizedEmail,
                  'role': 'player',
                },
                serverTimestampFields: const ['createdAt'],
              ),
              rest.writeDocument(
                'user_details/${user.uid}',
                {
                  'fullName': name,
                  'email': normalizedEmail,
                  'mobile': mobile,
                  'dob': normalizedDob,
                  'termsAccepted': true,
                },
                serverTimestampFields: const [
                  'termsAcceptedAt',
                  'createdAt',
                ],
              ),
              rest.writeDocument(
                'wallets/${user.uid}',
                {
                  'balance': 10,
                  'winnings': 0,
                  'joiningBonus': 10,
                },
                serverTimestampFields: const ['updatedAt'],
              ),
              rest.writeDocument(
                'wallet_transactions/signup_${user.uid}',
                {
                  'uid': user.uid,
                  'type': 'signup',
                  'amount': 10,
                },
                serverTimestampFields: const ['createdAt'],
              ),
            ]).timeout(const Duration(seconds: 15));
          } else {
            await db.runTransaction((tx) async {
            final emailRef = db
                .collection('registration_claims')
                .doc('email_$normalizedEmail');
            final phoneRef = db
                .collection('registration_claims')
                .doc('phone_$mobile');
            final deviceRef = deviceId != null
                ? db.collection('registration_claims').doc('device_$deviceId')
                : null;

            final emailSnap = await tx.get(emailRef);
            final phoneSnap = await tx.get(phoneRef);
            final deviceSnap = deviceRef == null ? null : await tx.get(deviceRef);

            if (emailSnap.exists) {
              throw Exception('Ye email pehle se registered hai.');
            }
            if (phoneSnap.exists) {
              throw Exception('Ye mobile number pehle se registered hai.');
            }
            if (deviceSnap?.exists == true) {
              throw Exception('Is device par account pehle se registered hai.');
            }

            tx.set(emailRef, {
              'claimKey': 'email_$normalizedEmail',
              'uid': user.uid,
              'email': normalizedEmail,
              'createdAt': FieldValue.serverTimestamp(),
            });
            tx.set(phoneRef, {
              'claimKey': 'phone_$mobile',
              'uid': user.uid,
              'phone': mobile,
              'createdAt': FieldValue.serverTimestamp(),
            });
            if (deviceRef != null && deviceId != null) {
              tx.set(deviceRef, {
                'claimKey': 'device_$deviceId',
                'uid': user.uid,
                'deviceId': deviceId,
                'createdAt': FieldValue.serverTimestamp(),
              });
              tx.set(db.collection('devices').doc(user.uid), {
                'deviceId': deviceId,
                'email': normalizedEmail,
                'updatedAt': FieldValue.serverTimestamp(),
              });
            }

            tx.set(db.collection('users').doc(user.uid), {
              'email': normalizedEmail,
              'role': 'player',
              'createdAt': FieldValue.serverTimestamp(),
            });
            tx.set(db.collection('user_details').doc(user.uid), {
              'fullName': name,
              'email': normalizedEmail,
              'mobile': mobile,
              'dob': Timestamp.fromDate(
                DateTime(dob!.year, dob!.month, dob!.day),
              ),
              'termsAccepted': true,
              'termsAcceptedAt': FieldValue.serverTimestamp(),
              'createdAt': FieldValue.serverTimestamp(),
            });
            tx.set(db.collection('wallets').doc(user.uid), {
              'balance': 10,
              'winnings': 0,
              'joiningBonus': 10,
              'updatedAt': FieldValue.serverTimestamp(),
            });
            tx.set(
              db.collection('wallet_transactions').doc('signup_${user.uid}'),
              {
                'uid': user.uid,
                'type': 'signup',
                'amount': 10,
                'createdAt': FieldValue.serverTimestamp(),
              },
            );
          });
          }
        } catch (e) {
          try {
            await user.delete();
          } catch (_) {
            try {
              await FirebaseAuth.instance.signOut();
            } catch (_) {}
          }
          rethrow;
        }

        try {
          await user.updateDisplayName(name);
        } catch (_) {}
      }

      RegistrationCoordinator.end();
      if (!mounted) return;
      // Register screen band karo, peeche app khul jayega
      Navigator.of(context).popUntil((r) => r.isFirst);
    } on FirebaseAuthException catch (e) {
      showMessage(e.message ?? 'Account nahi ban paya');
    } catch (e) {
      final msg = e is FirebaseException && e.code == 'permission-denied'
          ? 'Unable to complete registration with these details. Please verify and try again.'
          : e.toString().replaceFirst('Exception: ', '');
      showMessage(msg);
    } finally {
      RegistrationCoordinator.end();
      if (mounted) setState(() => isLoading = false);
    }
  }

  @override
  void dispose() {
    nameController.dispose();
    emailController.dispose();
    mobileController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  Widget linkText(String label, String title, String body) {
    return InkWell(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => InfoPage(title: title, body: body),
          ),
        );
      },
      child: Text(
        label,
        style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.asset(
                'assets/icon/icon.png',
                width: 30,
                height: 30,
                errorBuilder: (context, error, stackTrace) =>
                    const Icon(Icons.sports_esports, color: Colors.red),
              ),
            ),
            const SizedBox(width: 10),
            const Text(
              'RANZOWIN',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                letterSpacing: 2,
                fontSize: 16,
              ),
            ),
          ],
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 30),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Create account',
              style: TextStyle(fontSize: 30, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            const Text(
              'Apni details bharke sign up karo.',
              style: TextStyle(color: Colors.grey),
            ),
            const SizedBox(height: 24),

            // ===== Full name =====
            TextField(
              controller: nameController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Full name',
                prefixIcon: Icon(Icons.person_outline),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 14),

            // ===== Email =====
            TextField(
              controller: emailController,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: 'Email address',
                prefixIcon: Icon(Icons.mail_outline),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 14),

            // ===== Mobile =====
            TextField(
              controller: mobileController,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Mobile number',
                prefixIcon: Icon(Icons.phone_outlined),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 14),

            // ===== Password =====
            TextField(
              controller: passwordController,
              obscureText: hidePassword,
              decoration: InputDecoration(
                labelText: 'Password (min 6 characters)',
                prefixIcon: const Icon(Icons.lock_outline),
                border: const OutlineInputBorder(),
                suffixIcon: TextButton(
                  onPressed: () => setState(() => hidePassword = !hidePassword),
                  child: Text(hidePassword ? 'Show' : 'Hide'),
                ),
              ),
            ),
            const SizedBox(height: 14),

            // ===== Date of birth =====
            InkWell(
              onTap: pickDob,
              borderRadius: BorderRadius.circular(4),
              child: InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Date of birth',
                  prefixIcon: Icon(Icons.calendar_today_outlined),
                  suffixIcon: Icon(Icons.keyboard_arrow_down),
                  border: OutlineInputBorder(),
                ),
                child: Text(
                  dob == null ? 'DD/MM/YYYY' : formatDate(dob!),
                  style: TextStyle(color: dob == null ? Colors.grey : null),
                ),
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'You must be 18 or above to use RANZOWIN. Date of birth is saved in your profile.',
              style: TextStyle(color: Colors.grey, fontSize: 12),
            ),
            const SizedBox(height: 6),
            const Text(
              'Mobile number is used for tournament updates on WhatsApp. Include country code if outside India.',
              style: TextStyle(color: Colors.grey, fontSize: 12),
            ),
            const SizedBox(height: 16),

            // ===== Terms checkbox =====
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Checkbox(
                  value: agreed,
                  activeColor: Colors.red,
                  onChanged: (v) => setState(() => agreed = v ?? false),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const Text('I have read and agree to the '),
                        linkText(
                          'Terms of Service',
                          'Terms & Conditions',
                          LegalTexts.terms,
                        ),
                        const Text(' and '),
                        linkText(
                          'Privacy Policy',
                          'Privacy Policy',
                          LegalTexts.privacy,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // ===== Create account =====
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red,
                  foregroundColor: Colors.white,
                ),
                onPressed: isLoading ? null : register,
                child: isLoading
                    ? const CircularProgressIndicator(color: Colors.white)
                    : const Text(
                        'Create account',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 14),
            Center(
              child: TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Already have an account? Log in'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ===== FILE END =====
