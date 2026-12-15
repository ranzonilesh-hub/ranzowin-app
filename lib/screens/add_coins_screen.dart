import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'payment_config.dart';

class AddCoinsScreen extends StatefulWidget {
  const AddCoinsScreen({super.key});

  @override
  State<AddCoinsScreen> createState() => _AddCoinsScreenState();
}

class _AddCoinsScreenState extends State<AddCoinsScreen> {
  // QR kitni der tak chalega (seconds). Test ke liye 20 kar sakte ho.
  static const int qrSeconds = 600; // 10 minute

  final amountController = TextEditingController(
    text: '${PaymentConfig.minDeposit}',
  );
  final utrController = TextEditingController();

  Timer? timer;
  int? sessionAmount; // rupaye
  int? sessionPaise; // exact rupaye * 100
  DateTime? expiresAt;
  int remaining = 0;
  bool qrActive = false;
  bool isSubmitting = false;

  int? get typedAmount => int.tryParse(amountController.text.trim());

  bool get amountValid =>
      typedAmount != null &&
      typedAmount! >= PaymentConfig.minDeposit &&
      typedAmount! <= PaymentConfig.maxDeposit;

  String rupees(int paise) {
    final r = paise ~/ 100;
    final p = (paise % 100).toString().padLeft(2, '0');
    return '$r.$p';
  }

  String get clock {
    final m = (remaining ~/ 60).toString().padLeft(2, '0');
    final s = (remaining % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  String get upiLink {
    final pn = Uri.encodeComponent(PaymentConfig.payeeName);
    final tn = Uri.encodeComponent('RANZOWIN coins');
    return 'upi://pay?pa=${PaymentConfig.upiId}&pn=$pn'
        '&am=${rupees(sessionPaise!)}&cu=INR&tn=$tn';
  }

  void showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  // ===== Naya QR banao (timer shuru) =====
  void makeQr() {
    if (!amountValid) {
      showMessage(
        'Rakam ₹${PaymentConfig.minDeposit} se ₹${PaymentConfig.maxDeposit} ke beech likho',
      );
      return;
    }

    final amt = typedAmount!;
    timer?.cancel();
    setState(() {
      sessionAmount = amt;
      sessionPaise = amt * 100;
      expiresAt = DateTime.now().add(const Duration(seconds: qrSeconds));
      remaining = qrSeconds;
      qrActive = true;
    });

    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final left = expiresAt!.difference(DateTime.now()).inSeconds;
      if (left <= 0) {
        timer?.cancel();
        setState(() {
          remaining = 0;
          qrActive = false;
        });
      } else {
        setState(() => remaining = left);
      }
    });
  }

  // ===== Pehle hi payment kar di ho to seedha UTR bharne do =====
  void paidAlready() {
    if (!amountValid) {
      showMessage(
        'Rakam ₹${PaymentConfig.minDeposit} se ₹${PaymentConfig.maxDeposit} ke beech likho',
      );
      return;
    }
    timer?.cancel();
    setState(() {
      sessionAmount = typedAmount;
      sessionPaise = typedAmount! * 100;
      expiresAt = null;
      remaining = 0;
      qrActive = false;
    });
  }

  void resetSession() {
    timer?.cancel();
    setState(() {
      sessionAmount = null;
      sessionPaise = null;
      expiresAt = null;
      remaining = 0;
      qrActive = false;
    });
  }

  Future<void> openUpiApp() async {
    try {
      final ok = await launchUrl(
        Uri.parse(upiLink),
        mode: LaunchMode.externalApplication,
      );
      if (!ok) showMessage('UPI app nahi mila. QR scan karke payment karo.');
    } catch (_) {
      showMessage('UPI app nahi mila. QR scan karke payment karo.');
    }
  }

  Future<void> submit() async {
    final utr = utrController.text.trim();

    if (sessionAmount == null || sessionPaise == null) return;
    if (!RegExp(r'^[0-9]{12}$').hasMatch(utr)) {
      showMessage('UTR / Transaction ID 12 ank ki honi chahiye');
      return;
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    setState(() => isSubmitting = true);

    try {
      await FirebaseFirestore.instance
          .collection('deposit_requests')
          .doc(utr)
          .set({
            'uid': user.uid,
            'email': user.email ?? '',
            'amount': sessionAmount,
            'payPaise': sessionPaise,
            'baseCoins': sessionAmount,
            'bonus': PaymentConfig.depositBonus(sessionAmount!),
            'utr': utr,
            'status': 'pending',
            'createdAt': FieldValue.serverTimestamp(),
          });

      if (!mounted) return;
      showMessage(
        'Request bhej di gayi. Admin check karke coins add kar dega.',
      );
      Navigator.pop(context);
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') {
        showMessage('Ye UTR pehle hi submit ho chuki hai ya galat hai.');
      } else {
        showMessage('Error: ${e.message}');
      }
    } catch (e) {
      showMessage('Error: $e');
    } finally {
      if (mounted) setState(() => isSubmitting = false);
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    amountController.dispose();
    utrController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasSession = sessionAmount != null;
    final expired = hasSession && !qrActive && expiresAt != null;
    final lowTime = qrActive && remaining <= 60;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Add Coins',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.red,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0x1FF44336),
                borderRadius: BorderRadius.circular(14),
              ),
              child: typedAmount == null
                  ? Text(
                      '1 Coin = ₹1\nMinimum ₹${PaymentConfig.minDeposit}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    )
                  : Text(
                      '₹$typedAmount deposit = '
                      '${PaymentConfig.depositCoins(typedAmount!)} coins '
                      '(${typedAmount!} base + '
                      '${PaymentConfig.depositBonus(typedAmount!)} bonus)',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
            ),
            const SizedBox(height: 20),

            // ===== Rakam =====
            TextField(
              controller: amountController,
              enabled: !hasSession,
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Rakam (₹)',
                prefixIcon: Icon(Icons.currency_rupee),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            if (!hasSession)
              Wrap(
                spacing: 8,
                children: [
                  for (final v in [10, 50, 100, 200, 500])
                    ActionChip(
                      label: Text('₹$v'),
                      onPressed: () {
                        amountController.text = '$v';
                        setState(() {});
                      },
                    ),
                ],
              ),
            const SizedBox(height: 16),

            // ===== QR banao button =====
            if (!hasSession) ...[
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: amountValid ? makeQr : null,
                  icon: const Icon(Icons.qr_code_2),
                  label: const Text(
                    'QR BANAO',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              Center(
                child: TextButton(
                  onPressed: amountValid ? paidAlready : null,
                  child: const Text('Pehle hi payment kar di? UTR bharo'),
                ),
              ),
            ],

            // ===== Chalta hua QR + timer =====
            if (qrActive) ...[
              const Text(
                '1. Is QR ko kisi bhi UPI app se scan karke pay karo',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              Center(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: QrImageView(
                    data: upiLink,
                    version: QrVersions.auto,
                    size: 220,
                    backgroundColor: Colors.white,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Center(
                child: Text(
                  'Bilkul ₹${rupees(sessionPaise!)} bhejo',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.amber,
                  ),
                ),
              ),
              Center(
                child: Text(
                  '${sessionAmount!} coins milenge',
                  style: const TextStyle(color: Colors.grey),
                ),
              ),
              const SizedBox(height: 14),

              // Timer
              Row(
                children: [
                  Icon(
                    Icons.timer_outlined,
                    size: 20,
                    color: lowTime ? Colors.red : Colors.grey,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '$clock baaki',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: lowTime ? Colors.red : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: remaining / qrSeconds,
                  minHeight: 8,
                  color: lowTime ? Colors.red : Colors.amber,
                  backgroundColor: Colors.white12,
                ),
              ),
              const SizedBox(height: 14),

              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      'UPI ID: ${PaymentConfig.upiId}',
                      style: const TextStyle(color: Colors.grey),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.copy, size: 18),
                    tooltip: 'UPI ID copy karo',
                    onPressed: () async {
                      await Clipboard.setData(
                        const ClipboardData(text: PaymentConfig.upiId),
                      );
                      showMessage('UPI ID copy ho gayi');
                    },
                  ),
                ],
              ),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: OutlinedButton.icon(
                  onPressed: openUpiApp,
                  icon: const Icon(Icons.open_in_new),
                  label: const Text('UPI APP SE PAY KARO'),
                ),
              ),
              Center(
                child: TextButton(
                  onPressed: resetSession,
                  child: const Text('Rakam badlo / naya QR'),
                ),
              ),
            ],

            // ===== QR ka time khatam =====
            if (expired) ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0x33FF9800),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Text(
                  'QR ka 10 minute ka time khatam ho gaya. Agar tumne payment kar di hai to neeche UTR daal do. Nahi ki hai to naya QR banao.',
                  style: TextStyle(fontSize: 13),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: OutlinedButton.icon(
                  onPressed: resetSession,
                  icon: const Icon(Icons.refresh),
                  label: const Text('NAYA QR BANAO'),
                ),
              ),
            ],

            // ===== UTR =====
            if (hasSession) ...[
              const SizedBox(height: 22),
              Text(
                '2. Payment ke baad 12 ank ki UTR / Transaction ID likho'
                '${sessionPaise != null ? '  (₹${rupees(sessionPaise!)})' : ''}',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: utrController,
                keyboardType: TextInputType.number,
                maxLength: 12,
                decoration: const InputDecoration(
                  labelText: 'UTR / Transaction ID',
                  prefixIcon: Icon(Icons.receipt_long),
                  border: OutlineInputBorder(),
                  helperText: 'Ye UPI app ke payment details mein milti hai',
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: isSubmitting ? null : submit,
                  child: isSubmitting
                      ? const CircularProgressIndicator(color: Colors.white)
                      : const Text(
                          'SUBMIT',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Admin payment check karke coins add karega. Galat ya jhooti UTR dene par request reject ho jayegi.',
                style: TextStyle(color: Colors.grey, fontSize: 12),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ===== FILE END =====
